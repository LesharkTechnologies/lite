import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../app/app_providers.dart';
import '../../core/network/connectivity_service.dart';
import '../../core/network/media_url_policy.dart';
import '../../core/security/url_allowlist.dart';
import '../media/widgets/secure_media_image.dart';
import 'data/social_repository.dart';
import 'social_video_pool.dart' show SocialVideoPool;

/// Inline / full-screen video player used by ISPilo Social, Home and profiles.
///
/// UX guarantees:
/// - Always shows a **cover** (uploaded thumbnail, otherwise the decoded first
///   frame, otherwise a styled placeholder) — never a bare black rectangle.
/// - Only the tile closest to the viewport centre autoplays; it **pauses the
///   instant it leaves the screen**, the route is covered, or the app is
///   backgrounded.
/// - Each [surface] (home, feed, reels, detail…) owns its own native player and
///   playback position, so the same video never turns black on a second screen
///   and always starts from 0:00 on a new surface.
class SocialVideoTile extends ConsumerStatefulWidget {
  const SocialVideoTile({
    super.key,
    required this.media,
    this.surface = 'misc',
    this.onOpen,
    this.onDoubleTap,
    this.autoPlay = false,
    this.reel = false,
  });

  final SocialMedia media;
  final String surface;
  final VoidCallback? onOpen;
  final VoidCallback? onDoubleTap;
  final bool autoPlay;
  final bool reel;

  @override
  ConsumerState<SocialVideoTile> createState() => _SocialVideoTileState();
}

class _SocialVideoTileState extends ConsumerState<SocialVideoTile>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  Object? _error;
  bool _muted = SocialVideoPool.instance.userMuted;
  bool _wantPlaying = false;
  bool _screenActive = true;
  ScrollPosition? _scrollPosition;
  Timer? _bufferTimer;
  Timer? _controlsTimer;
  Timer? _scrollSettleTimer;
  int _lastViewportCheckMs = 0;
  int _lastScrollSampleMs = 0;
  double _lastScrollPixels = 0;
  bool _showControls = true;
  bool _recovering = false;
  bool _autoRecoveryUsed = false;
  int _loadGeneration = 0;
  Duration _recoveryBaselinePosition = Duration.zero;
  late final String _tileId;
  String? _poolKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final parsed = MediaUrlPolicy.parse(widget.media.url);
    if (parsed != null) {
      _poolKey = SocialVideoPool.keyFor(
        widget.surface,
        parsed.original.toString(),
      );
      SocialVideoPool.instance.retain(_poolKey!);
    }
    _tileId = '${widget.surface}|${widget.media.url}|${identityHashCode(this)}';
    _wantPlaying = widget.autoPlay && widget.reel;
    if (!widget.reel) {
      SocialVideoPool.instance.addWinnerListener(_applyWinnerState);
    }
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _pauseWhenHidden();
    } else if (_screenActive && widget.autoPlay && !widget.reel) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _evaluateViewportNow(),
      );
    }
  }

  void _pauseWhenHidden() {
    if (!widget.reel) {
      SocialVideoPool.instance.reportViewportDistance(_tileId, null);
    }
    _wantPlaying = false;
    final c = _controller;
    if (c != null && c.value.isInitialized && c.value.isPlaying) {
      c.pause();
      if (mounted) setState(() => _showControls = true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tickersEnabled = TickerMode.valuesOf(context).enabled;
    final routeCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    final nextScreenActive = tickersEnabled && routeCurrent;
    if (nextScreenActive != _screenActive) {
      _screenActive = nextScreenActive;
      if (!_screenActive) {
        _pauseWhenHidden();
      } else if (widget.autoPlay && !widget.reel) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _evaluateViewportNow(),
        );
      }
    }
    // Listen to the *vertical* feed scroll, not the gallery's inner horizontal
    // PageView, otherwise play/pause never reacts to scrolling the list.
    final nextPosition = widget.reel
        ? null
        : Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (!identical(nextPosition, _scrollPosition)) {
      _scrollPosition?.removeListener(_onScrollChanged);
      _scrollPosition = nextPosition;
      _scrollPosition?.addListener(_onScrollChanged);
    }
    if (_screenActive && widget.autoPlay && !widget.reel) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _evaluateViewportNow(),
      );
    }
  }

  @override
  void didUpdateWidget(covariant SocialVideoTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay == widget.autoPlay) return;
    if (!widget.reel) {
      if (!widget.autoPlay) {
        SocialVideoPool.instance.reportViewportDistance(_tileId, null);
        _applyWinnerState();
      } else {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _evaluateViewportNow(),
        );
      }
      return;
    }
    _wantPlaying = widget.autoPlay;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (widget.autoPlay) {
      SocialVideoPool.instance.pauseAllExcept(_poolKey);
      controller.setVolume(_muted ? 0 : 1);
      controller.play();
      _scheduleControlsHide();
    } else {
      controller.pause();
      // Leaving a reel resets it so it restarts from the beginning next time.
      controller.seekTo(Duration.zero);
    }
  }

  void _onScrollChanged() {
    if (!mounted || !widget.autoPlay || widget.reel) return;
    final pos = _scrollPosition;
    final now = DateTime.now().millisecondsSinceEpoch;
    var velocity = 0.0;
    if (pos != null && pos.hasPixels) {
      final dt = now - _lastScrollSampleMs;
      if (_lastScrollSampleMs > 0 && dt > 0 && dt < 250) {
        velocity = ((pos.pixels - _lastScrollPixels).abs() * 1000.0) / dt;
      }
      _lastScrollPixels = pos.pixels;
      _lastScrollSampleMs = now;
    }
    // A playing tile is checked immediately so it pauses the instant it leaves
    // the screen; incoming tiles wait until the fling slows down.
    if (velocity > 1100) {
      if (_wantPlaying) _evaluateViewportNow();
      _scrollSettleTimer?.cancel();
      _scrollSettleTimer = Timer(
        const Duration(milliseconds: 130),
        _evaluateViewportNow,
      );
      return;
    }
    if (now - _lastViewportCheckMs < 70 && !_wantPlaying) {
      _scrollSettleTimer ??= Timer(const Duration(milliseconds: 80), () {
        _scrollSettleTimer = null;
        _evaluateViewportNow();
      });
      return;
    }
    _evaluateViewportNow();
  }

  void _evaluateViewportNow() {
    if (!mounted || widget.reel) return;
    _lastViewportCheckMs = DateTime.now().millisecondsSinceEpoch;
    if (!widget.autoPlay || !_screenActive) {
      SocialVideoPool.instance.reportViewportDistance(_tileId, null);
      return;
    }
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) return;
    final top = renderObject.localToGlobal(Offset.zero).dy;
    final height = renderObject.size.height;
    final bottom = top + height;
    final viewport = MediaQuery.sizeOf(context).height;
    // Must be mostly inside the viewport band to play.
    final visible = bottom > viewport * .24 && top < viewport * .74;
    if (!visible) {
      SocialVideoPool.instance.reportViewportDistance(_tileId, null);
      return;
    }
    final tileCenter = top + height * 0.5;
    final viewportCenter = viewport * 0.48;
    SocialVideoPool.instance.reportViewportDistance(
      _tileId,
      (tileCenter - viewportCenter).abs(),
    );
  }

  void _applyWinnerState() {
    if (!mounted || widget.reel) return;
    final shouldPlay =
        widget.autoPlay &&
        _screenActive &&
        SocialVideoPool.instance.activeFeedWinnerId == _tileId;
    if (shouldPlay == _wantPlaying) return;
    _wantPlaying = shouldPlay;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (shouldPlay) {
      SocialVideoPool.instance.pauseAllExcept(_poolKey);
      _muted = SocialVideoPool.instance.userMuted;
      controller.setVolume(_muted ? 0 : 1);
      controller.play();
      _scheduleControlsHide();
      SocialVideoPool.instance.preloadNextFor(
        widget.media.url,
        ref.read(mediaTicketManagerProvider),
        surface: widget.surface,
      );
    } else {
      controller.pause();
    }
    if (mounted) setState(() {});
  }

  Future<void> _load({bool recover = false, bool manualRetry = false}) async {
    if (recover && _recovering && !manualRetry) return;
    if (manualRetry) {
      _autoRecoveryUsed = false;
    }
    final media = MediaUrlPolicy.parse(widget.media.url);
    if (media == null) {
      if (mounted) setState(() => _error = 'unavailable');
      return;
    }
    final gen = ++_loadGeneration;
    if (recover) {
      _recovering = true;
    }
    final pool = SocialVideoPool.instance;
    try {
      final tickets = ref.read(mediaTicketManagerProvider);
      final shouldPlayNow = _wantPlaying && _screenActive;
      final controller = recover
          ? await pool.recover(
              media.original,
              tickets,
              surface: widget.surface,
              wantPlaying: shouldPlayNow,
              muted: _muted,
            )
          : await pool.acquire(
              media.original,
              tickets,
              surface: widget.surface,
            );
      if (!mounted || gen != _loadGeneration) return;
      _controller?.removeListener(_onPlayerUpdate);
      controller.addListener(_onPlayerUpdate);
      _recoveryBaselinePosition = controller.value.position;
      setState(() {
        _controller = controller;
        _error = null;
        _muted = pool.userMuted;
      });
      if (_wantPlaying && _screenActive) {
        if (!controller.value.isPlaying) {
          pool.pauseAllExcept(_poolKey);
          await controller.setVolume(_muted ? 0 : 1);
          await controller.play();
          _scheduleControlsHide();
        }
      } else if (controller.value.isPlaying) {
        await controller.pause();
      }
      pool.preloadNextFor(widget.media.url, tickets, surface: widget.surface);
    } catch (e) {
      if (mounted && gen == _loadGeneration) {
        setState(() => _error = e);
      }
    } finally {
      if (gen == _loadGeneration) {
        _recovering = false;
      }
    }
  }

  void _onPlayerUpdate() {
    if (!mounted || _recovering) return;
    final c = _controller;
    if (c == null) return;
    if (c.value.hasError) {
      _bufferTimer?.cancel();
      _bufferTimer = null;
      if (_error != null) return;
      if (!_autoRecoveryUsed) {
        _autoRecoveryUsed = true;
        unawaited(_load(recover: true));
      } else {
        setState(() => _error = c.value.errorDescription ?? 'Playback error');
      }
      return;
    }

    if (_autoRecoveryUsed &&
        c.value.isInitialized &&
        c.value.isPlaying &&
        c.value.position >=
            _recoveryBaselinePosition + const Duration(seconds: 2)) {
      _autoRecoveryUsed = false;
    }

    if (c.value.isBuffering && _wantPlaying) {
      if (!_autoRecoveryUsed) {
        _bufferTimer ??= Timer(const Duration(seconds: 8), () {
          _bufferTimer = null;
          if (mounted &&
              !_recovering &&
              !_autoRecoveryUsed &&
              (_controller?.value.isBuffering ?? false)) {
            _autoRecoveryUsed = true;
            unawaited(_load(recover: true));
          }
        });
      }
    } else {
      _bufferTimer?.cancel();
      _bufferTimer = null;
      setState(() {});
    }
  }

  void _togglePlayback() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      // Tapped before the player finished loading: play as soon as it's ready.
      _wantPlaying = true;
      if (mounted) setState(() {});
      return;
    }
    _controlsTimer?.cancel();
    if (controller.value.isPlaying) {
      _wantPlaying = false;
      controller.pause();
      setState(() => _showControls = true);
      return;
    }
    _wantPlaying = true;
    _showControls = true;
    SocialVideoPool.instance.pauseAllExcept(_poolKey);
    controller.setVolume(_muted ? 0 : 1);
    controller.play();
    try {
      SocialVideoPool.instance.preloadNextFor(
        widget.media.url,
        ref.read(mediaTicketManagerProvider),
        surface: widget.surface,
      );
    } on Object {
      // Preload is best-effort (e.g. bare widget tests without ticket provider).
    }
    setState(() {});
    _scheduleControlsHide();
  }

  String _formatVideoClock(Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _scheduleControlsHide() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 2), () {
      if (mounted && (_controller?.value.isPlaying ?? false)) {
        setState(() => _showControls = false);
      }
    });
  }

  @override
  void dispose() {
    ++_loadGeneration;
    WidgetsBinding.instance.removeObserver(this);
    _bufferTimer?.cancel();
    _controlsTimer?.cancel();
    _scrollSettleTimer?.cancel();
    _scrollPosition?.removeListener(_onScrollChanged);
    if (!widget.reel) {
      SocialVideoPool.instance.removeWinnerListener(_applyWinnerState);
      SocialVideoPool.instance.reportViewportDistance(_tileId, null);
    }
    final c = _controller;
    if (c != null) {
      c.removeListener(_onPlayerUpdate);
      if (c.value.isInitialized && c.value.isPlaying) {
        c.pause();
      }
    }
    final key = _poolKey;
    if (key != null) SocialVideoPool.instance.release(key);
    // The controller stays in the pool so scrolling back resumes instantly.
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Auto-recover & resume when internet returns.
    ref.listen<int>(connectivityStateProvider.select((s) => s.recoveryTick), (
      prev,
      next,
    ) {
      if (prev != null && next != prev) {
        final c = _controller;
        if (_error != null ||
            c == null ||
            c.value.hasError ||
            c.value.isBuffering) {
          _load(recover: true);
        }
      }
    });

    final c = _controller;
    if (_error != null) {
      return _VideoUnavailable(
        onRetry: () {
          setState(() => _error = null);
          _load(recover: true, manualRetry: true);
        },
      );
    }
    final ready = c != null && c.value.isInitialized;
    final thumb = (widget.media.thumbnailUrl ?? '').trim();
    final playing = ready && c.value.isPlaying;
    final hasFrame = ready && (playing || c.value.position > Duration.zero);
    // With a real thumbnail we keep it visible until the first frame is
    // decoded; without one we show the decoded first frame as the cover.
    final showVideo = ready && (hasFrame || thumb.isEmpty);
    final buffering = ready && c.value.isBuffering && (_wantPlaying || playing);
    final coverFit = widget.reel ? BoxFit.contain : BoxFit.cover;

    Widget videoLayer() {
      final v = c!;
      return widget.reel
          ? FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: v.value.size.width > 0 ? v.value.size.width : 16,
                height: v.value.size.height > 0 ? v.value.size.height : 9,
                child: VideoPlayer(v),
              ),
            )
          : Center(
              child: AspectRatio(
                aspectRatio: v.value.aspectRatio > 0
                    ? v.value.aspectRatio
                    : 16 / 9,
                child: VideoPlayer(v),
              ),
            );
    }

    final totalDuration = ready
        ? c.value.duration
        : Duration(milliseconds: widget.media.durationMs);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _togglePlayback,
      onDoubleTap: widget.onDoubleTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Cover (thumbnail / placeholder) — always underneath.
          _VideoCover(thumbnailUrl: thumb, fit: coverFit),

          // 2. Live video, faded in once a real frame exists.
          if (ready)
            AnimatedOpacity(
              opacity: showVideo ? 1 : 0,
              duration: const Duration(milliseconds: 220),
              child: videoLayer(),
            ),

          // 3. Centre control: loading ring, buffering spinner, or play/pause.
          if (!ready)
            const Center(child: _PlayBadge(loading: true, size: 56))
          else if (buffering)
            Container(
              color: Colors.black.withValues(alpha: hasFrame ? 0.18 : 0.08),
              alignment: Alignment.center,
              child: const SizedBox.square(
                dimension: 34,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              ),
            )
          else if (!playing || _showControls)
            Center(
              child: AnimatedOpacity(
                opacity: _showControls || !playing ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: IgnorePointer(
                  ignoring: playing && !_showControls,
                  child: _PlayBadge(
                    playing: playing,
                    size: widget.reel ? 64 : 56,
                  ),
                ),
              ),
            ),

          // 4. Corner chips.
          Positioned(
            left: 10,
            top: 10,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.play_circle_outline_rounded,
                      color: Colors.white,
                      size: 14,
                    ),
                    SizedBox(width: 5),
                    Text(
                      'VIDEO',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (widget.onOpen != null)
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filledTonal(
                tooltip: 'Open post details',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.48),
                  foregroundColor: Colors.white,
                ),
                onPressed: widget.onOpen,
                icon: const Icon(Icons.open_in_full_rounded, size: 19),
              ),
            ),

          // 5. Duration / clock.
          if (totalDuration > Duration.zero)
            Positioned(
              left: 10,
              bottom: 14,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    ready && hasFrame && c.value.position > Duration.zero
                        ? '${_formatVideoClock(c.value.position)} / ${_formatVideoClock(totalDuration)}'
                        : _formatVideoClock(totalDuration),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),

          // 6. Mute + progress (need an initialised controller).
          if (ready) ...[
            Positioned(
              right: 8,
              bottom: 14,
              child: Semantics(
                button: true,
                label: _muted ? 'Unmute video' : 'Mute video',
                child: InkWell(
                  onTap: () {
                    _muted = !_muted;
                    SocialVideoPool.instance.setUserMuted(_muted);
                    c.setVolume(_muted ? 0 : 1);
                    setState(() {});
                  },
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: Colors.black54,
                    child: Icon(
                      _muted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                height: 5,
                color: Colors.black.withValues(alpha: 0.35),
                alignment: Alignment.center,
                child: VideoProgressIndicator(
                  c,
                  allowScrubbing: true,
                  padding: EdgeInsets.zero,
                  colors: VideoProgressColors(
                    playedColor: Theme.of(context).colorScheme.primary,
                    bufferedColor: Colors.white.withValues(alpha: 0.6),
                    backgroundColor: Colors.white.withValues(alpha: 0.22),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Cover shown under (and before) the live video.
class _VideoCover extends StatelessWidget {
  const _VideoCover({required this.thumbnailUrl, required this.fit});

  final String thumbnailUrl;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final placeholder = DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF0B1220)],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.videocam_rounded,
          size: 54,
          color: Colors.white.withValues(alpha: 0.14),
        ),
      ),
    );
    if (UrlAllowlist.parse(thumbnailUrl) == null) return placeholder;
    return Stack(
      fit: StackFit.expand,
      children: [
        placeholder,
        SecureMediaImage(
          url: thumbnailUrl,
          fit: fit,
          loading: const SizedBox.shrink(),
          error: const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _PlayBadge extends StatelessWidget {
  const _PlayBadge({
    this.playing = false,
    this.loading = false,
    this.size = 56,
  });

  final bool playing;
  final bool loading;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.52),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.75)),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 16)],
          ),
          child: Icon(
            playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            color: Colors.white,
            size: size * 0.58,
          ),
        ),
        if (loading)
          SizedBox.square(
            dimension: size + 8,
            child: const CircularProgressIndicator(
              strokeWidth: 2.2,
              color: Colors.white70,
            ),
          ),
      ],
    );
  }
}

class _VideoUnavailable extends StatelessWidget {
  const _VideoUnavailable({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0F172A),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off_rounded, color: Colors.white54),
            const SizedBox(height: 6),
            const Text(
              'Video paused (slow or offline network)',
              style: TextStyle(color: Colors.white70, fontSize: 12.5),
              textAlign: TextAlign.center,
            ),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
