import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../app/app_providers.dart';
import '../../../core/cache/media_local_store.dart';
import '../../../core/cache/video_file_controller.dart';
import '../../../core/network/media_url_policy.dart';

/// Reusable local-cache-first video player for both **24h Product Stories**
/// and **Product Detail Gallery Videos** across ISPilo Mall.
class MallCachedVideoPlayer extends ConsumerStatefulWidget {
  const MallCachedVideoPlayer({
    super.key,
    required this.url,
    this.isActive = true,
    this.isPaused = false,
    this.isMuted = false,
    this.looping = false,
    this.maxDuration,
    this.showControls = false,
    this.onReady,
    this.onEnded,
  });

  final String url;
  final bool isActive;
  final bool isPaused;
  final bool isMuted;
  final bool looping;
  final Duration? maxDuration;
  final bool showControls;
  final void Function(Duration actualDuration)? onReady;
  final VoidCallback? onEnded;

  @override
  ConsumerState<MallCachedVideoPlayer> createState() =>
      _MallCachedVideoPlayerState();
}

class _MallCachedVideoPlayerState extends ConsumerState<MallCachedVideoPlayer> {
  static const Duration _healthyProgressThreshold = Duration(seconds: 2);

  VideoPlayerController? _controller;
  bool _ready = false;
  bool _error = false;
  bool _recovering = false;
  bool _completedFired = false;
  bool _announcedReady = false;
  bool _activeControllerIsLocal = false;
  bool _autoRetryUsedInCycle = false;

  int _loadGeneration = 0;
  Duration _lastKnownPosition = Duration.zero;
  Duration _recoveryBaselinePosition = Duration.zero;
  late bool _localMuted = widget.isMuted;
  late bool _desiredPlaying =
      widget.isActive && !widget.isPaused && !widget.showControls;

  @override
  void initState() {
    super.initState();
    unawaited(_startLoad());
  }

  @override
  void didUpdateWidget(covariant MallCachedVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.url != widget.url) {
      ++_loadGeneration;
      final previous = _detachActiveController();
      if (previous != null) {
        unawaited(previous.dispose());
      }
      _ready = false;
      _error = false;
      _recovering = false;
      _completedFired = false;
      _announcedReady = false;
      _activeControllerIsLocal = false;
      _autoRetryUsedInCycle = false;
      _lastKnownPosition = Duration.zero;
      _recoveryBaselinePosition = Duration.zero;
      _localMuted = widget.isMuted;
      _desiredPlaying =
          widget.isActive && !widget.isPaused && !widget.showControls;
      unawaited(_startLoad());
      return;
    }

    if (oldWidget.isMuted != widget.isMuted) {
      _localMuted = widget.isMuted;
    }

    if (oldWidget.isActive != widget.isActive) {
      if (widget.isActive) {
        _completedFired = false;
        _announcedReady = false;
        if (!widget.showControls) {
          _desiredPlaying = !widget.isPaused;
        }
      } else {
        _desiredPlaying = false;
        _lastKnownPosition = Duration.zero;
      }
    } else if (widget.isActive && oldWidget.isPaused != widget.isPaused) {
      if (widget.isPaused) {
        _desiredPlaying = false;
      } else if (!widget.showControls) {
        _desiredPlaying = true;
      }
    }

    final ctrl = _controller;
    if (ctrl == null || !_ready || _recovering) return;

    if (oldWidget.looping != widget.looping) {
      unawaited(ctrl.setLooping(widget.looping));
    }
    if (oldWidget.isMuted != widget.isMuted) {
      unawaited(ctrl.setVolume(_localMuted ? 0 : 1));
    }
    if (oldWidget.isActive != widget.isActive) {
      if (widget.isActive) {
        _announcedReady = true;
        widget.onReady?.call(ctrl.value.duration);
        if (!widget.isPaused && _desiredPlaying) {
          unawaited(_safePlay(ctrl, _loadGeneration));
        }
      } else {
        unawaited(ctrl.pause());
        unawaited(ctrl.seekTo(Duration.zero));
      }
      return;
    }
    if (widget.isActive && oldWidget.isPaused != widget.isPaused) {
      if (widget.isPaused) {
        unawaited(ctrl.pause());
      } else if (_desiredPlaying || !widget.showControls) {
        _desiredPlaying = true;
        unawaited(_safePlay(ctrl, _loadGeneration));
      }
    }
  }

  VideoPlayerController? _detachActiveController() {
    final ctrl = _controller;
    if (ctrl != null) {
      ctrl.removeListener(_onTick);
      _controller = null;
    }
    return ctrl;
  }

  Future<void> _startLoad({
    bool isRecovery = false,
    bool isManualRetry = false,
    bool invalidateFailedLocal = false,
    String? failedUrlToInvalidate,
    VideoPlayerController? controllerToDisposeFirst,
    Duration? restorePosition,
    bool? restorePlaying,
  }) async {
    final gen = ++_loadGeneration;
    final targetUrl = widget.url;

    if (controllerToDisposeFirst != null) {
      try {
        await controllerToDisposeFirst.dispose();
      } on Object {
        // Ignore disposal errors from already-broken native players.
      }
      if (!mounted || gen != _loadGeneration) return;
    }

    final parsed = MediaUrlPolicy.parse(targetUrl);
    if (parsed == null) {
      if (mounted && gen == _loadGeneration) {
        setState(() {
          _ready = false;
          _recovering = false;
          _error = true;
        });
      }
      return;
    }

    final store = MediaLocalStore.instance;
    if (invalidateFailedLocal) {
      await store.invalidate(
        failedUrlToInvalidate ?? targetUrl,
        tier: MediaStorageTier.ephemeralCache,
        markUnplayable: true,
      );
      if (!mounted || gen != _loadGeneration) return;
    }

    var localAttemptFailed = false;
    final canTryLocal =
        !(isRecovery && invalidateFailedLocal) &&
        !store.isMarkedUnplayable(targetUrl);

    if (canTryLocal) {
      final localPath = await store.getLocalFilePath(
        targetUrl,
        tier: MediaStorageTier.ephemeralCache,
      );
      if (!mounted || gen != _loadGeneration) return;

      if (localPath != null) {
        final localCtrl = createLocalVideoController(localPath);
        if (localCtrl != null) {
          final ok = await _tryInitializeAndActivate(
            localCtrl,
            gen: gen,
            isLocal: true,
            restorePosition: restorePosition,
            restorePlaying: restorePlaying,
          );
          if (!mounted || gen != _loadGeneration) return;
          if (ok) return;

          localAttemptFailed = true;
          await store.invalidate(
            targetUrl,
            tier: MediaStorageTier.ephemeralCache,
            markUnplayable: true,
          );
          if (!mounted || gen != _loadGeneration) return;
        }
      }
    }

    // Network load (or fallback after local initialization failure).
    final maxNetworkAttempts =
        (!isRecovery &&
            !localAttemptFailed &&
            !isManualRetry &&
            !_autoRetryUsedInCycle)
        ? 2
        : 1;

    for (var attempt = 0; attempt < maxNetworkAttempts; attempt++) {
      if (attempt > 0) {
        _autoRetryUsedInCycle = true;
      }
      final forceTicketRefresh =
          parsed.access == MediaAccess.protected && (isRecovery || attempt > 0);

      Uri uri;
      try {
        uri = parsed.access == MediaAccess.protected
            ? (await ref
                      .read(mediaTicketManagerProvider)
                      .resolveDetailed(
                        parsed.original,
                        forceRefresh: forceTicketRefresh,
                      ))
                  .uri
            : (parsed.access == MediaAccess.publicMedia
                  ? MediaUrlPolicy.deliveryUri(parsed.objectKey!)
                  : parsed.original);
      } on Object {
        if (!mounted || gen != _loadGeneration) return;
        if (attempt + 1 < maxNetworkAttempts) continue;
        break;
      }
      if (!mounted || gen != _loadGeneration) return;

      final netCtrl = VideoPlayerController.networkUrl(
        uri,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: false),
      );
      final ok = await _tryInitializeAndActivate(
        netCtrl,
        gen: gen,
        isLocal: false,
        restorePosition: restorePosition,
        restorePlaying: restorePlaying,
      );
      if (!mounted || gen != _loadGeneration) return;
      if (ok) {
        if (!store.isMarkedUnplayable(targetUrl)) {
          unawaited(
            store
                .downloadToFile(
                  targetUrl,
                  uri,
                  tier: MediaStorageTier.ephemeralCache,
                )
                .catchError((_) => null),
          );
        }
        return;
      }
    }

    if (mounted && gen == _loadGeneration) {
      setState(() {
        _ready = false;
        _recovering = false;
        _error = true;
      });
    }
  }

  Future<bool> _tryInitializeAndActivate(
    VideoPlayerController ctrl, {
    required int gen,
    required bool isLocal,
    required Duration? restorePosition,
    required bool? restorePlaying,
  }) async {
    try {
      await ctrl.initialize();
      if (!mounted || gen != _loadGeneration) {
        await ctrl.dispose();
        return false;
      }
      if (ctrl.value.hasError || !ctrl.value.isInitialized) {
        await ctrl.dispose();
        return false;
      }

      await ctrl.setLooping(widget.looping);
      if (!mounted || gen != _loadGeneration) {
        await ctrl.dispose();
        return false;
      }

      await ctrl.setVolume(_localMuted ? 0 : 1);
      if (!mounted || gen != _loadGeneration) {
        await ctrl.dispose();
        return false;
      }

      var resumedAt = Duration.zero;
      if (restorePosition != null && restorePosition > Duration.zero) {
        final duration = ctrl.value.duration;
        var targetPos = restorePosition;
        if (duration > Duration.zero && targetPos >= duration) {
          targetPos = duration > const Duration(milliseconds: 200)
              ? duration - const Duration(milliseconds: 200)
              : Duration.zero;
        }
        if (targetPos > Duration.zero) {
          await ctrl.seekTo(targetPos);
          if (!mounted || gen != _loadGeneration) {
            await ctrl.dispose();
            return false;
          }
          resumedAt = targetPos;
        }
      }

      final previous = _detachActiveController();
      if (previous != null && !identical(previous, ctrl)) {
        unawaited(previous.dispose());
      }

      if (restorePlaying != null) {
        _desiredPlaying = restorePlaying;
      }
      _activeControllerIsLocal = isLocal;
      _lastKnownPosition = resumedAt;
      _recoveryBaselinePosition = resumedAt;

      ctrl.addListener(_onTick);
      setState(() {
        _controller = ctrl;
        _ready = true;
        _error = false;
        _recovering = false;
      });

      if (widget.isActive && !_announcedReady) {
        _announcedReady = true;
        widget.onReady?.call(ctrl.value.duration);
      }

      if (widget.isActive && !widget.isPaused && _desiredPlaying) {
        await _safePlay(ctrl, gen);
      }
      return true;
    } on Object {
      try {
        await ctrl.dispose();
      } on Object {
        // Best-effort cleanup of failed candidate controller.
      }
      return false;
    }
  }

  Future<void> _safePlay(VideoPlayerController ctrl, int gen) async {
    try {
      await ctrl.play();
    } on Object {
      if (mounted && gen == _loadGeneration && identical(_controller, ctrl)) {
        _triggerPlaybackRecovery();
      }
    }
  }

  void _triggerPlaybackRecovery() {
    if (!mounted || _recovering || _error) return;

    final failed = _detachActiveController();
    final failedWasLocal = _activeControllerIsLocal;
    final restorePosition = _lastKnownPosition;
    final restorePlaying = _desiredPlaying;

    if (_autoRetryUsedInCycle) {
      ++_loadGeneration;
      if (failed != null) {
        unawaited(failed.dispose());
      }
      if (failedWasLocal) {
        unawaited(
          MediaLocalStore.instance.invalidate(
            widget.url,
            tier: MediaStorageTier.ephemeralCache,
            markUnplayable: true,
          ),
        );
      }
      setState(() {
        _ready = false;
        _recovering = false;
        _error = true;
      });
      return;
    }

    _recovering = true;
    _autoRetryUsedInCycle = true;
    setState(() {
      _ready = false;
      _error = false;
    });

    unawaited(
      _startLoad(
        isRecovery: true,
        invalidateFailedLocal: failedWasLocal,
        failedUrlToInvalidate: widget.url,
        controllerToDisposeFirst: failed,
        restorePosition: restorePosition,
        restorePlaying: restorePlaying,
      ),
    );
  }

  void _manualRetry() {
    if (!mounted || _recovering) return;
    final previous = _detachActiveController();
    final restorePosition = _lastKnownPosition;
    final shouldPlayOnRetry = widget.showControls
        ? _desiredPlaying
        : (widget.isActive && !widget.isPaused);

    _autoRetryUsedInCycle = false;
    _recovering = true;
    setState(() {
      _ready = false;
      _error = false;
    });

    unawaited(
      _startLoad(
        isManualRetry: true,
        controllerToDisposeFirst: previous,
        restorePosition: restorePosition,
        restorePlaying:
            shouldPlayOnRetry && widget.isActive && !widget.isPaused,
      ),
    );
  }

  void _onTick() {
    final ctrl = _controller;
    if (ctrl == null || _recovering) return;
    final v = ctrl.value;

    if (v.hasError) {
      _triggerPlaybackRecovery();
      return;
    }
    if (!v.isInitialized) return;

    if (v.position >= Duration.zero) {
      _lastKnownPosition = v.position;
    }

    if (_autoRetryUsedInCycle && v.isPlaying) {
      final minAdvance =
          v.duration > Duration.zero && v.duration <= _healthyProgressThreshold
          ? const Duration(milliseconds: 400)
          : _healthyProgressThreshold;
      if (v.position >= _recoveryBaselinePosition + minAdvance) {
        _autoRetryUsedInCycle = false;
      }
    }

    if (!widget.isActive || _completedFired || widget.looping) return;
    if (v.duration <= Duration.zero) return;
    final hitCap =
        widget.maxDuration != null && v.position >= widget.maxDuration!;
    final hitEnd = v.position >= v.duration - const Duration(milliseconds: 150);
    if (hitCap || hitEnd) {
      _completedFired = true;
      widget.onEnded?.call();
    }
  }

  @override
  void dispose() {
    ++_loadGeneration;
    final ctrl = _detachActiveController();
    if (ctrl != null) {
      unawaited(ctrl.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error) {
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.videocam_off_outlined,
                  color: Colors.white54,
                  size: 38,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Video unavailable',
                  style: TextStyle(color: Colors.white70, fontSize: 12.5),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white12,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: _manualRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final ctrl = _controller;
    if (!_ready || ctrl == null) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white70),
      );
    }

    final video = AspectRatio(
      aspectRatio: ctrl.value.aspectRatio > 0
          ? ctrl.value.aspectRatio
          : (16 / 9),
      child: VideoPlayer(ctrl),
    );

    if (!widget.showControls) {
      return Center(child: video);
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        video,
        Positioned.fill(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                setState(() {
                  if (ctrl.value.isPlaying) {
                    _desiredPlaying = false;
                    unawaited(ctrl.pause());
                  } else {
                    _desiredPlaying = true;
                    unawaited(_safePlay(ctrl, _loadGeneration));
                  }
                });
              },
              child: AnimatedOpacity(
                opacity: ctrl.value.isPlaying ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 180),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 36,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 8,
          bottom: 8,
          child: IconButton.filledTonal(
            visualDensity: VisualDensity.compact,
            onPressed: () {
              setState(() => _localMuted = !_localMuted);
              unawaited(ctrl.setVolume(_localMuted ? 0 : 1));
            },
            icon: Icon(
              _localMuted
                  ? Icons.volume_off_outlined
                  : Icons.volume_up_outlined,
              size: 18,
            ),
          ),
        ),
      ],
    );
  }
}
