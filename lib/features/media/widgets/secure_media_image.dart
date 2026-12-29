import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_providers.dart';
import '../../../core/cache/media_local_store.dart';
import '../../../core/network/media_url_policy.dart';

class SecureMediaImage extends ConsumerStatefulWidget {
  const SecureMediaImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.semanticLabel,
    this.loading,
    this.error,
    this.storageTier = MediaStorageTier.ephemeralCache,
    this.showDownloadProgress = false,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final String? semanticLabel;
  final Widget? loading;
  final Widget? error;
  final MediaStorageTier storageTier;
  final bool showDownloadProgress;

  @override
  ConsumerState<SecureMediaImage> createState() => _SecureMediaImageState();
}

/// Secure avatar/logo renderer for places that previously used
/// CircleAvatar(backgroundImage: NetworkImage(...)).
class SecureMediaAvatar extends StatelessWidget {
  const SecureMediaAvatar({
    super.key,
    required this.url,
    required this.radius,
    this.fallback,
    this.storageTier = MediaStorageTier.ephemeralCache,
  });

  final String url;
  final double radius;
  final Widget? fallback;
  final MediaStorageTier storageTier;

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    final fallbackWidget = fallback ?? const SizedBox.shrink();
    if (url.trim().isEmpty) return fallbackWidget;
    return ClipOval(
      child: SecureMediaImage(
        url: url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        storageTier: storageTier,
        error: fallbackWidget,
      ),
    );
  }
}

class _SecureMediaImageState extends ConsumerState<SecureMediaImage>
    with WidgetsBindingObserver {
  static const _maxAutoRetries = 3;
  static const _retryDelays = [
    Duration(milliseconds: 900),
    Duration(seconds: 2),
    Duration(seconds: 5),
  ];

  Future<Uint8List>? _bytes;
  ImageProvider? _privateProvider;
  Uint8List? _privateBytes;
  int _revision = -1;
  int _retryGeneration = 0;
  MediaTransferProgress? _progress;
  Timer? _retryTimer;
  int _autoRetryAttempt = 0;
  bool _hasFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadIfNeeded();
  }

  @override
  void didUpdateWidget(covariant SecureMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _autoRetryAttempt = 0;
      _hasFailed = false;
      _retryTimer?.cancel();
      _retryTimer = null;
      _loadIfNeeded(force: true, refreshTicket: true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _hasFailed) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _autoRetryAttempt = 0;
      _scheduleAutoRetry(immediate: true);
    }
  }

  void _loadIfNeeded({bool force = false, bool refreshTicket = false}) {
    final revision = ref.read(sessionRevisionProvider);
    if (!force && _bytes != null && _revision == revision) return;
    if (force) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _hasFailed = false;
    }
    _evictPrivateImage();
    _revision = revision;
    _progress = null;
    final parsed = MediaUrlPolicy.parse(widget.url);
    if (force && parsed != null && parsed.access != MediaAccess.protected) {
      _retryGeneration++;
    }
    _bytes = parsed?.access == MediaAccess.protected
        ? ref
              .read(mediaTicketManagerProvider)
              .fetchImage(
                parsed!.original,
                tier: widget.storageTier,
                forceRefresh: refreshTicket,
                onProgress: widget.showDownloadProgress
                    ? (p) {
                        if (mounted) setState(() => _progress = p);
                      }
                    : null,
              )
        : null;
  }

  void _markFailure() {
    _hasFailed = true;
    _scheduleAutoRetry();
  }

  void _scheduleAutoRetry({bool immediate = false}) {
    if (_retryTimer != null || _autoRetryAttempt >= _maxAutoRetries) return;
    final delay = immediate
        ? Duration.zero
        : _retryDelays[math.min(_autoRetryAttempt, _retryDelays.length - 1)];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_hasFailed || _retryTimer != null) return;
      _retryTimer = Timer(delay, () {
        _retryTimer = null;
        if (!mounted || !_hasFailed) return;
        _autoRetryAttempt++;
        _retryImage(automatic: true);
      });
    });
  }

  void _evictPrivateImage() {
    final provider = _privateProvider;
    if (provider != null) provider.evict();
    _privateProvider = null;
    _privateBytes = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _retryTimer?.cancel();
    _evictPrivateImage();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final revision = ref.watch(sessionRevisionProvider);
    if (revision != _revision) _loadIfNeeded(force: true);
    final parsed = MediaUrlPolicy.parse(widget.url);
    Widget child;
    if (parsed == null) {
      child = _error();
    } else if (parsed.access == MediaAccess.protected) {
      child = FutureBuilder<Uint8List>(
        future: _bytes,
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            final bytes = snapshot.data!;
            if (!identical(_privateBytes, bytes)) {
              _evictPrivateImage();
              _privateBytes = bytes;
              final memory = MemoryImage(bytes);
              _privateProvider = ResizeImage.resizeIfNeeded(
                _decodeWidth(context),
                null,
                memory,
              );
            }
            return Image(
              image: _privateProvider!,
              width: widget.width,
              height: widget.height,
              fit: widget.fit,
              gaplessPlayback: false,
              errorBuilder: (_, _, _) => _error(withRetry: true),
            );
          }
          if (snapshot.hasError) {
            _markFailure();
            return _error(withRetry: true);
          }
          if (widget.loading != null) return widget.loading!;
          if (widget.showDownloadProgress && _progress != null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(
                    value: _progress!.totalBytes > 0
                        ? _progress!.fraction
                        : null,
                    strokeWidth: 2.5,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _progress!.formatLabel(),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            );
          }
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        },
      );
    } else {
      final uri = parsed.access == MediaAccess.publicMedia
          ? MediaUrlPolicy.deliveryUri(parsed.objectKey!)
          : parsed.original;
      child = Image.network(
        uri.toString(),
        key: ValueKey(_retryGeneration),
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        cacheWidth: _decodeWidth(context),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;

          return widget.loading ??
              const Center(child: CircularProgressIndicator(strokeWidth: 2));
        },
        errorBuilder: (_, _, _) {
          _markFailure();
          return _error(withRetry: true);
        },
      );
    }
    if (widget.borderRadius != null) {
      child = ClipRRect(borderRadius: widget.borderRadius!, child: child);
    }
    return Semantics(label: widget.semanticLabel, image: true, child: child);
  }

  Future<void> _retryImage({bool automatic = false}) async {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (!automatic) _autoRetryAttempt = 0;

    final parsed = MediaUrlPolicy.parse(widget.url);

    if (parsed == null) return;

    if (parsed.access != MediaAccess.protected) {
      final uri = parsed.access == MediaAccess.publicMedia
          ? MediaUrlPolicy.deliveryUri(parsed.objectKey!)
          : parsed.original;

      final provider = ResizeImage.resizeIfNeeded(
        _decodeWidth(context),
        null,
        NetworkImage(uri.toString()),
      );

      await provider.evict();
    }

    if (!mounted) return;

    setState(() {
      _hasFailed = false;
      _loadIfNeeded(force: true, refreshTicket: true);
    });
  }

  int? _decodeWidth(BuildContext context) {
    final width = widget.width;

    if (width == null || !width.isFinite || width <= 0) {
      return null;
    }

    final pixels = width * MediaQuery.devicePixelRatioOf(context);

    if (!pixels.isFinite || pixels <= 0) {
      return null;
    }

    return pixels.clamp(1.0, 4096.0).round();
  }

  Widget _error({bool withRetry = false}) =>
      widget.error ??
      Center(
        child: withRetry
            ? IconButton(
                tooltip: 'Retry media',
                onPressed: _retryImage,
                icon: const Icon(Icons.refresh_rounded),
              )
            : const Icon(Icons.broken_image_outlined),
      );
}
