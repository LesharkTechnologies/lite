import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_providers.dart';
import '../core/cache/media_local_store.dart';
import '../core/network/media_url_policy.dart';
import '../core/security/secure_screen.dart';
import '../core/security/url_allowlist.dart';
import '../core/utils/file_download_helper.dart';
import '../features/media/widgets/secure_media_image.dart';
import '../theme/app_tokens.dart';

/// Unified fullscreen viewer & preview cards for photos, PDFs, videos, and
/// screenshot-protected profile pictures.
abstract final class MediaViewer {
  static bool isPdfUrl(String url, {String? contentType}) {
    final ct = contentType?.toLowerCase().trim() ?? '';
    if (ct.contains('pdf')) return true;
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
    return path.endsWith('.pdf');
  }

  static bool isVideoUrl(String url, {String? contentType}) {
    final ct = contentType?.toLowerCase().trim() ?? '';
    if (ct.startsWith('video/')) return true;
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
    return path.endsWith('.mp4') ||
        path.endsWith('.mov') ||
        path.endsWith('.webm') ||
        path.endsWith('.m4v');
  }

  /// Opens a fullscreen photo viewer with pinch-to-zoom and optional download.
  static Future<void> showPhoto(
    BuildContext context, {
    required String url,
    String? title,
    String? subtitle,
    String? fileName,
    bool allowDownload = true,
    bool protectScreen = false,
  }) {
    if (UrlAllowlist.parse(url) == null) return Future<void>.value();
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.94),
      builder: (_) => _FullScreenPhotoViewer(
        url: url,
        title: title,
        subtitle: subtitle,
        fileName: fileName,
        allowDownload: allowDownload && !protectScreen,
        protectScreen: protectScreen,
      ),
    );
  }

  /// Opens a profile photo fullscreen:
  /// - Non-owners: `SecureScreen` enabled (blocks Android screenshots/recording)
  ///   and Download is completely disabled.
  /// - Owner: screenshots & Download are allowed.
  static Future<void> showProfilePhoto(
    BuildContext context, {
    required String url,
    required String displayName,
    required bool isOwner,
  }) {
    return showPhoto(
      context,
      url: url,
      title: displayName.trim().isEmpty ? 'Profile photo' : displayName.trim(),
      subtitle: isOwner ? 'Your profile photo' : 'Protected profile photo',
      fileName: 'ispilo_profile_photo.jpg',
      allowDownload: isOwner,
      protectScreen: !isOwner,
    );
  }

  /// Downloads a media file (image, PDF, or video) through the app's
  /// allowlisted/ticketed download path and saves it via [saveQuotationFile].
  static Future<String?> downloadMedia(
    WidgetRef ref, {
    required String url,
    String? suggestedFileName,
    void Function(MediaTransferProgress progress)? onProgress,
  }) async {
    final parsed = MediaUrlPolicy.parse(url);
    if (parsed == null) {
      throw Exception('Untrusted media URL.');
    }
    Uint8List bytes;
    if (parsed.access == MediaAccess.protected) {
      bytes = await ref
          .read(mediaTicketManagerProvider)
          .fetchImage(parsed.original, onProgress: onProgress);
    } else {
      final cached = await MediaLocalStore.instance.getCachedBytes(
        url,
        tier: MediaStorageTier.ephemeralCache,
      );
      if (cached != null && cached.isNotEmpty) {
        onProgress?.call(
          MediaTransferProgress(
            transferredBytes: cached.length,
            totalBytes: cached.length,
          ),
        );
        bytes = cached;
      } else {
        final targetUri = parsed.access == MediaAccess.publicMedia
            ? MediaUrlPolicy.deliveryUri(parsed.objectKey!)
            : parsed.original;
        final response = await Dio().getUri<List<int>>(
          targetUri,
          onReceiveProgress: (received, total) {
            onProgress?.call(
              MediaTransferProgress(
                transferredBytes: received,
                totalBytes: total > 0 ? total : 0,
              ),
            );
          },
          options: Options(
            responseType: ResponseType.bytes,
            receiveTimeout: const Duration(seconds: 45),
          ),
        );
        final raw = response.data;
        if (raw == null || raw.isEmpty) {
          throw Exception('Empty media response.');
        }
        bytes = Uint8List.fromList(raw);
        await MediaLocalStore.instance.saveBytes(
          url,
          bytes,
          tier: MediaStorageTier.ephemeralCache,
        );
      }
    }

    final fileName = _resolveFileName(url, suggestedFileName);
    return saveQuotationFile(fileName: fileName, bytes: bytes);
  }

  static String _resolveFileName(String url, String? suggested) {
    if (suggested != null && suggested.trim().isNotEmpty) {
      return suggested.trim();
    }
    final uri = Uri.tryParse(url);
    final seg = uri != null && uri.pathSegments.isNotEmpty
        ? uri.pathSegments.last.trim()
        : '';
    if (seg.isNotEmpty && seg.contains('.') && seg.length <= 80) {
      return seg.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    }
    return 'ispilo_media_${DateTime.now().millisecondsSinceEpoch}.jpg';
  }
}

class _FullScreenPhotoViewer extends ConsumerStatefulWidget {
  const _FullScreenPhotoViewer({
    required this.url,
    this.title,
    this.subtitle,
    this.fileName,
    required this.allowDownload,
    required this.protectScreen,
  });

  final String url;
  final String? title;
  final String? subtitle;
  final String? fileName;
  final bool allowDownload;
  final bool protectScreen;

  @override
  ConsumerState<_FullScreenPhotoViewer> createState() =>
      _FullScreenPhotoViewerState();
}

class _FullScreenPhotoViewerState
    extends ConsumerState<_FullScreenPhotoViewer> {
  bool _downloading = false;
  MediaTransferProgress? _downloadProgress;

  Future<void> _download() async {
    if (_downloading || !widget.allowDownload || widget.protectScreen) return;
    setState(() {
      _downloading = true;
      _downloadProgress = null;
    });
    try {
      final savedPath = await MediaViewer.downloadMedia(
        ref,
        url: widget.url,
        suggestedFileName: widget.fileName,
        onProgress: (p) {
          if (mounted) setState(() => _downloadProgress = p);
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            savedPath != null && savedPath.isNotEmpty
                ? 'Saved to $savedPath'
                : 'Download started.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not download this file right now.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
          _downloadProgress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Dialog(
      backgroundColor: Colors.black,
      insetPadding: EdgeInsets.zero,
      child: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: Center(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.5,
                  child: SecureMediaImage(
                    url: widget.url,
                    fit: BoxFit.contain,
                    error: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.broken_image_outlined,
                          color: Colors.white54,
                          size: 40,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Image unavailable',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Top bar with title, optional Download button, and Close button
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.78),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Close',
                      color: Colors.white,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.title != null &&
                              widget.title!.trim().isNotEmpty)
                            Text(
                              widget.title!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                          if (widget.subtitle != null &&
                              widget.subtitle!.trim().isNotEmpty)
                            Text(
                              widget.subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (widget.allowDownload && !widget.protectScreen)
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.16),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                        ),
                        onPressed: _downloading ? null : _download,
                        icon: _downloading
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.download_rounded, size: 18),
                        label: Text(
                          _downloading
                              ? (_downloadProgress?.formatLabel() ??
                                    'Saving...')
                              : 'Download',
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (widget.protectScreen)
              Positioned(
                bottom: 18,
                left: 16,
                right: 16,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 16,
                          color: Colors.white70,
                        ),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Protected profile photo · Screenshots & downloads disabled',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (widget.protectScreen) {
      return SecureScreen(enabled: true, child: content);
    }
    return content;
  }
}

/// Reusable rich media preview card for photos and PDFs inside Stack,
/// posts, and profile cards.
class MediaPreviewCard extends ConsumerStatefulWidget {
  const MediaPreviewCard({
    super.key,
    required this.url,
    this.title,
    this.contentType,
    this.width = 200,
    this.height = 136,
    this.allowDownload = true,
  });

  final String url;
  final String? title;
  final String? contentType;
  final double width;
  final double height;
  final bool allowDownload;

  @override
  ConsumerState<MediaPreviewCard> createState() => _MediaPreviewCardState();
}

class _MediaPreviewCardState extends ConsumerState<MediaPreviewCard> {
  bool _downloading = false;

  Future<void> _downloadPdf() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final path = await MediaViewer.downloadMedia(
        ref,
        url: widget.url,
        suggestedFileName:
            widget.title != null && widget.title!.endsWith('.pdf')
            ? widget.title
            : 'ispilo_document.pdf',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            path != null && path.isNotEmpty
                ? 'PDF saved to $path'
                : 'PDF download started.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not download PDF right now.')),
      );
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final uri = UrlAllowlist.parse(widget.url);
    if (uri == null) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: const Center(child: Icon(Icons.image_not_supported_outlined)),
      );
    }

    if (MediaViewer.isPdfUrl(widget.url, contentType: widget.contentType)) {
      final label = (widget.title != null && widget.title!.trim().isNotEmpty)
          ? widget.title!.trim()
          : (uri.pathSegments.isNotEmpty
                ? uri.pathSegments.last
                : 'PDF Document');
      return InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: widget.allowDownload ? _downloadPdf : null,
        child: Container(
          width: widget.width,
          height: widget.height,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.picture_as_pdf_rounded,
                      color: scheme.onErrorContainer,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'PDF Document',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (widget.allowDownload)
                Row(
                  children: [
                    if (_downloading)
                      const SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      Icon(
                        Icons.download_rounded,
                        size: 16,
                        color: scheme.primary,
                      ),
                    const SizedBox(width: 6),
                    Text(
                      _downloading ? 'Downloading...' : 'Download PDF',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: () => MediaViewer.showPhoto(
        context,
        url: uri.toString(),
        title: widget.title ?? 'Attachment',
        allowDownload: widget.allowDownload,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              SecureMediaImage(
                url: uri.toString(),
                width: widget.width,
                height: widget.height,
                fit: BoxFit.cover,
                error: ColoredBox(
                  color: scheme.surfaceContainerHigh,
                  child: const Center(child: Icon(Icons.broken_image_outlined)),
                ),
              ),
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.62),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.open_in_full_rounded,
                        size: 12,
                        color: Colors.white,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'View',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
