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
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _error = false;
  bool _completedFired = false;
  late bool _localMuted = widget.isMuted;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  @override
  void didUpdateWidget(covariant MallCachedVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ctrl = _controller;
    if (ctrl == null || !_ready) return;

    if (oldWidget.isMuted != widget.isMuted) {
      _localMuted = widget.isMuted;
      unawaited(ctrl.setVolume(_localMuted ? 0 : 1));
    }
    if (oldWidget.isActive != widget.isActive) {
      if (widget.isActive) {
        _completedFired = false;
        widget.onReady?.call(ctrl.value.duration);
        if (!widget.isPaused) {
          unawaited(ctrl.play());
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
      } else {
        unawaited(ctrl.play());
      }
    }
  }

  Future<void> _initController() async {
    try {
      final parsed = MediaUrlPolicy.parse(widget.url);
      if (parsed == null) {
        if (mounted) setState(() => _error = true);
        return;
      }
      VideoPlayerController? ctrl;
      final localPath = await MediaLocalStore.instance.getLocalFilePath(
        widget.url,
        tier: MediaStorageTier.ephemeralCache,
      );
      if (localPath != null) {
        ctrl = createLocalVideoController(localPath);
      }
      if (ctrl == null) {
        final uri = parsed.access == MediaAccess.protected
            ? (await ref
                    .read(mediaTicketManagerProvider)
                    .resolveDetailed(parsed.original))
                .uri
            : (parsed.access == MediaAccess.publicMedia
                ? MediaUrlPolicy.deliveryUri(parsed.objectKey!)
                : parsed.original);
        ctrl = VideoPlayerController.networkUrl(
          uri,
          videoPlayerOptions: VideoPlayerOptions(mixWithOthers: false),
        );
        unawaited(
          MediaLocalStore.instance
              .downloadToFile(
                widget.url,
                uri,
                tier: MediaStorageTier.ephemeralCache,
              )
              .catchError((_) => null),
        );
      }
      await ctrl.initialize();
      await ctrl.setLooping(widget.looping);
      await ctrl.setVolume(_localMuted ? 0 : 1);
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      ctrl.addListener(_onTick);
      setState(() {
        _controller = ctrl;
        _ready = true;
      });
      if (widget.isActive) {
        widget.onReady?.call(ctrl.value.duration);
        if (!widget.isPaused && !widget.showControls) {
          await ctrl.play();
        }
      }
    } on Object {
      if (mounted) setState(() => _error = true);
    }
  }

  void _onTick() {
    final ctrl = _controller;
    if (ctrl == null || !widget.isActive || _completedFired) return;
    if (widget.looping) return;
    final v = ctrl.value;
    if (!v.isInitialized || v.duration <= Duration.zero) return;
    final hitCap = widget.maxDuration != null && v.position >= widget.maxDuration!;
    final hitEnd = v.position >= v.duration - const Duration(milliseconds: 150);
    if (hitCap || hitEnd) {
      _completedFired = true;
      widget.onEnded?.call();
    }
  }

  @override
  void dispose() {
    final ctrl = _controller;
    if (ctrl != null) {
      ctrl.removeListener(_onTick);
      unawaited(ctrl.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error) {
      return const Center(
        child: Icon(
          Icons.videocam_off_outlined,
          color: Colors.white54,
          size: 44,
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
      aspectRatio:
          ctrl.value.aspectRatio > 0 ? ctrl.value.aspectRatio : (16 / 9),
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
                    unawaited(ctrl.pause());
                  } else {
                    unawaited(ctrl.play());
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
