import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../core/cache/media_local_store.dart';
import '../../core/security/secure_screen.dart';
import '../../core/security/url_allowlist.dart';
import 'widgets/secure_media_image.dart';

enum MediaKind {
  profile('profile'),
  ispLogo('isp_logo'),
  billingLogo('billing_logo'),
  portfolio('portfolio'),
  jobRequest('job_request'),
  installationProof('installation_proof'),
  identityDocument('identity_document'),
  idPhoto('id_photo'),
  document('document'),
  review('review'),
  promotion('promotion'),
  chat('chat'),
  chatRoomImage('chat_room_image'),
  stackAttachment('stack_attachment'),
  socialImage('social_image'),
  socialVideo('social_video'),
  mallImage('mall_image'),
  mallVideo('mall_video'),
  mallLogo('mall_logo');

  const MediaKind(this.apiValue);
  final String apiValue;
}

class MediaUploadFailure implements Exception {
  const MediaUploadFailure(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
}

/// Frontend display states mapped from the backend upload/moderation lifecycle.
enum MediaModerationState {
  uploading('Uploading', 'File is being transferred'),
  pendingReview('Pending review', 'Waiting for automated moderation'),
  scanning('Scanning', 'Security and content verification'),
  approved('Approved', 'Media is available'),
  rejected('Rejected', 'Media did not meet requirements'),
  failed('Failed', 'Retry when permitted');

  const MediaModerationState(this.label, this.description);
  final String label;
  final String description;

  static MediaModerationState fromBackend(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'uploading' || 'pending' => MediaModerationState.uploading,
      'uploaded' ||
      'pending_review' ||
      'queued' => MediaModerationState.pendingReview,
      'scanning' || 'processing' => MediaModerationState.scanning,
      'approved' || 'published' || 'clean' => MediaModerationState.approved,
      'rejected' || 'blocked' || 'flagged' => MediaModerationState.rejected,
      'failed' || 'error' => MediaModerationState.failed,
      _ => MediaModerationState.pendingReview,
    };
  }
}

class MediaRepository {
  MediaRepository(this._api, {Dio? direct}) : _direct = direct ?? Dio();

  final Dio _api;
  final Dio _direct;
  final Map<String, _PendingFinalization> _pendingFinalizations = {};

  Future<String> upload(
    XFile file,
    MediaKind kind, {
    void Function(double progress)? onProgress,
    void Function(MediaTransferProgress progress)? onTransferProgress,
    CancelToken? cancelToken,
  }) async {
    await SecureScreenChannel.setEnabled(false);
    final length = await file.length();
    final fingerprint = '${file.path}|${file.name}|$length';
    final pending = _pendingFinalizations[fingerprint];
    if (pending != null) {
      try {
        await _finalizeUpload(
          uploadId: pending.uploadId,
          objectKey: pending.objectKey,
          cancelToken: cancelToken,
        );
        _pendingFinalizations.remove(fingerprint);
        onProgress?.call(1.0);
        return pending.publicURL;
      } on MediaUploadFailure {
        rethrow;
      }
    }
    final maxBytes = switch (kind) {
      MediaKind.chat => 25 * 1024 * 1024,
      MediaKind.stackAttachment => 5 * 1024 * 1024,
      MediaKind.socialImage => 10 * 1024 * 1024,
      MediaKind.socialVideo => 100 * 1024 * 1024,
      MediaKind.mallImage => 10 * 1024 * 1024,
      MediaKind.mallVideo => 100 * 1024 * 1024,
      MediaKind.mallLogo => 5 * 1024 * 1024,
      MediaKind.promotion => 10 * 1024 * 1024,
      _ => 15 * 1024 * 1024,
    };
    if (length <= 0 || length > maxBytes) {
      throw MediaUploadFailure(
        'Choose a file smaller than ${maxBytes ~/ (1024 * 1024)} MB.',
        statusCode: 413,
      );
    }
    final contentType = _validatedContentType(file, kind);
    final uploadFileName = _normalizedFileName(file.name, contentType);
    onProgress?.call(0.05);
    onTransferProgress?.call(
      MediaTransferProgress(transferredBytes: 0, totalBytes: length),
    );
    Response<Object?> signature;
    try {
      signature = await _api.post<Object?>(
        '/media/upload-signature',
        cancelToken: cancelToken,
        data: {
          'kind': kind.apiValue,
          'file_name': uploadFileName,
          'file_size': length,
          'content_type': contentType,
        },
      );
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) {
        throw const MediaUploadFailure('Upload cancelled.');
      }
      final status = error.response?.statusCode;
      if (status == 404 || status == 501) {
        throw const MediaUploadFailure(
          'This upload service does not support secure media finalization yet.',
          statusCode: 503,
        );
      }
      if (status == 413) {
        throw const MediaUploadFailure(
          'This file exceeds the maximum allowed size.',
          statusCode: 413,
        );
      }
      if (status == 415) {
        throw const MediaUploadFailure(
          'This file format is not supported.',
          statusCode: 415,
        );
      }
      final data = error.response?.data;
      final apiMsg = data is Map ? data['message']?.toString().trim() : null;
      if (apiMsg != null && apiMsg.isNotEmpty && apiMsg.length < 180) {
        throw MediaUploadFailure(apiMsg, statusCode: status);
      }
      throw MediaUploadFailure(
        'Could not start the upload. Check your connection and try again.',
        statusCode: status,
      );
    }
    try {
      final data = _payload(signature.data);
      final uploadURL = data?['upload_url'];
      final publicURL = data?['public_url'];
      final uploadId = data?['upload_id'];
      final objectKey = data?['object_key'];
      final rawHeaders = data?['headers'];
      if (uploadURL is! String || publicURL is! String) {
        throw const MediaUploadFailure(
          'The upload service returned an invalid response.',
        );
      }
      final uploadUri = Uri.tryParse(uploadURL);
      if (uploadUri == null ||
          uploadUri.scheme != 'https' ||
          uploadUri.userInfo.isNotEmpty) {
        throw const MediaUploadFailure('The upload destination is invalid.');
      }
      final headers = rawHeaders is Map
          ? rawHeaders.map(
              (key, value) => MapEntry(key.toString(), value.toString()),
            )
          : <String, String>{'Content-Type': contentType};
      final useBytesPayload = kIsWeb || length <= 25 * 1024 * 1024;
      final Object? payloadBytes = useBytesPayload
          ? await file.readAsBytes()
          : null;
      final effectiveLength = payloadBytes is List<int>
          ? payloadBytes.length
          : length;
      final uploadHeaders = <String, dynamic>{
        ...headers,
        if (!kIsWeb) Headers.contentLengthHeader: effectiveLength,
      };
      // Retry/resume direct upload on transient network interruptions (up to 3 attempts).
      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          await _direct.putUri<Object?>(
            uploadUri,
            data: payloadBytes ?? file.openRead(),
            cancelToken: cancelToken,
            onSendProgress: (sent, total) {
              final denom = total > 0 ? total : effectiveLength;
              if (denom > 0) {
                onProgress?.call((0.1 + 0.8 * (sent / denom)).clamp(0.1, 0.9));
                onTransferProgress?.call(
                  MediaTransferProgress(
                    transferredBytes: sent.clamp(0, denom),
                    totalBytes: denom,
                  ),
                );
              }
            },
            options: Options(
              headers: uploadHeaders,
              contentType: contentType,
              responseType: ResponseType.plain,
              followRedirects: false,
              validateStatus: (status) =>
                  status != null && status >= 200 && status < 300,
            ),
          );
          break;
        } on DioException catch (error) {
          if (error.type == DioExceptionType.cancel) rethrow;
          final isTransient =
              error.type == DioExceptionType.connectionError ||
              error.type == DioExceptionType.connectionTimeout ||
              error.type == DioExceptionType.sendTimeout ||
              error.type == DioExceptionType.receiveTimeout ||
              error.type == DioExceptionType.unknown;
          if (!isTransient || attempt == 2) rethrow;
          await Future<void>.delayed(Duration(seconds: 1 << attempt));
        }
      }
      final hasUploadId = uploadId is String && uploadId.trim().isNotEmpty;
      final hasObjectKey = objectKey is String && objectKey.trim().isNotEmpty;
      if (!hasUploadId || !hasObjectKey) {
        throw const MediaUploadFailure(
          'The upload service did not register this file for finalization.',
        );
      }
      try {
        await _finalizeUpload(
          uploadId: uploadId.trim(),
          objectKey: objectKey.trim(),
          cancelToken: cancelToken,
        );
        _pendingFinalizations.remove(fingerprint);
      } on MediaUploadFailure {
        _pendingFinalizations[fingerprint] = _PendingFinalization(
          uploadId: uploadId.trim(),
          objectKey: objectKey.trim(),
          publicURL: publicURL,
        );
        rethrow;
      }
      if (UrlAllowlist.parse(publicURL) == null) {
        throw const MediaUploadFailure(
          'The media delivery URL is not trusted.',
        );
      }
      onProgress?.call(1.0);
      onTransferProgress?.call(
        MediaTransferProgress(transferredBytes: length, totalBytes: length),
      );
      return publicURL;
    } on MediaUploadFailure {
      rethrow;
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) {
        throw const MediaUploadFailure('Upload cancelled.');
      }
      // A failed direct PUT may have reached object storage. Do not blindly
      // repeat the upload through the fallback endpoint.
      throw const MediaUploadFailure(
        'The upload could not be confirmed. Check your media before retrying.',
      );
    }
  }

  Future<void> _finalizeUpload({
    String? uploadId,
    String? objectKey,
    CancelToken? cancelToken,
  }) async {
    try {
      await _api.post<Object?>(
        '/media/finalize',
        cancelToken: cancelToken,
        data: {
          if (uploadId != null && uploadId.isNotEmpty) 'upload_id': uploadId,
          if (objectKey != null && objectKey.isNotEmpty)
            'object_key': objectKey,
        },
      );
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) {
        throw const MediaUploadFailure('Upload cancelled.');
      }
      final status = error.response?.statusCode;
      if (status == 404 || status == 501) {
        throw const MediaUploadFailure(
          'The server could not finalize this upload.',
          statusCode: 503,
        );
      }
      final data = error.response?.data;
      final apiMessage = data is Map
          ? data['message']?.toString().trim()
          : null;
      if (apiMessage != null &&
          apiMessage.isNotEmpty &&
          apiMessage.length < 180) {
        throw MediaUploadFailure(apiMessage, statusCode: status);
      }
      throw MediaUploadFailure(
        'The uploaded file could not be verified. Please try a supported file.',
        statusCode: status,
      );
    }
  }

  String _validatedContentType(XFile file, MediaKind kind) {
    final supplied = file.mimeType?.split(';').first.trim().toLowerCase();
    final name = file.name.toLowerCase();
    final hardened = const {
      MediaKind.chat,
      MediaKind.stackAttachment,
      MediaKind.socialImage,
      MediaKind.socialVideo,
      MediaKind.mallImage,
      MediaKind.mallVideo,
      MediaKind.mallLogo,
    }.contains(kind);
    final inferred = switch (name) {
      String value when value.endsWith('.jpg') || value.endsWith('.jpeg') =>
        'image/jpeg',
      String value when value.endsWith('.png') => 'image/png',
      String value when value.endsWith('.webp') => 'image/webp',
      String value when value.endsWith('.mp4') => 'video/mp4',
      String value when value.endsWith('.mov') => 'video/quicktime',
      String value when value.endsWith('.heic') => 'image/heic',
      String value when value.endsWith('.heif') => 'image/heif',
      String value when value.endsWith('.webm') => 'video/webm',
      String value when value.endsWith('.m4a') => 'audio/mp4',
      String value when value.endsWith('.aac') => 'audio/aac',
      String value when value.endsWith('.mp3') => 'audio/mpeg',
      String value when value.endsWith('.ogg') => 'audio/ogg',
      String value when value.endsWith('.wav') => 'audio/wav',
      String value when value.endsWith('.pdf') => 'application/pdf',
      _ => null,
    };
    final normalizedSupplied = supplied == 'image/jpg'
        ? 'image/jpeg'
        : supplied;
    final resolved = inferred ?? normalizedSupplied;
    if (resolved == null || resolved.isEmpty) {
      throw const MediaUploadFailure('This file format is not supported.');
    }
    if (!hardened &&
        inferred == null &&
        !(resolved.startsWith('image/') ||
            resolved.startsWith('video/') ||
            resolved.startsWith('audio/'))) {
      throw const MediaUploadFailure('This file format is not supported.');
    }
    if (hardened) {
      final allowed = switch (kind) {
        MediaKind.socialImage ||
        MediaKind.stackAttachment ||
        MediaKind.mallImage ||
        MediaKind.mallLogo =>
          resolved.startsWith('image/') &&
              const {
                'image/jpeg',
                'image/png',
                'image/webp',
              }.contains(resolved),
        MediaKind.socialVideo || MediaKind.mallVideo => const {
          'video/mp4',
          'video/quicktime',
        }.contains(resolved),
        MediaKind.chat => const {
          'image/jpeg',
          'image/png',
          'image/webp',
          'video/mp4',
          'video/quicktime',
          'audio/mp4',
          'audio/aac',
          'audio/mpeg',
          'audio/ogg',
          'audio/wav',
          'video/webm',
          'application/pdf',
        }.contains(resolved),
        _ => true,
      };
      if (!allowed) {
        throw const MediaUploadFailure(
          'Use JPEG, PNG, WebP, MP4, MOV, audio, or PDF for chat attachments.',
        );
      }
      if (inferred != null &&
          normalizedSupplied != null &&
          normalizedSupplied != inferred) {
        throw const MediaUploadFailure(
          'The file extension and media type do not match.',
        );
      }
    }
    return resolved;
  }

  String _normalizedFileName(String rawName, String contentType) {
    final clean = rawName.trim();
    final lower = clean.toLowerCase();
    final ext = switch (contentType) {
      'image/jpeg' => '.jpg',
      'image/png' => '.png',
      'image/webp' => '.webp',
      'image/heic' => '.heic',
      'image/heif' => '.heif',
      'video/mp4' => '.mp4',
      'video/quicktime' => '.mov',
      'video/webm' => '.webm',
      'audio/mp4' => '.m4a',
      'audio/aac' => '.aac',
      'audio/mpeg' => '.mp3',
      'audio/ogg' => '.ogg',
      'audio/wav' => '.wav',
      'application/pdf' => '.pdf',
      _ => '',
    };
    if (ext.isEmpty) return clean.isEmpty ? 'upload.bin' : clean;
    if (lower.endsWith(ext) ||
        (ext == '.jpg' &&
            (lower.endsWith('.jpeg') || lower.endsWith('.jpg')))) {
      return clean;
    }
    final base = clean.isEmpty
        ? 'upload'
        : clean.replaceAll(RegExp(r'\.[^./\\]+$'), '');
    return '$base$ext';
  }

  Map<String, dynamic>? _payload(Object? raw) {
    if (raw is! Map || raw['data'] is! Map) return null;
    return Map<String, dynamic>.from(raw['data'] as Map);
  }
}

class _PendingFinalization {
  const _PendingFinalization({
    required this.uploadId,
    required this.objectKey,
    required this.publicURL,
  });

  final String uploadId;
  final String objectKey;
  final String publicURL;
}

final mediaRepositoryProvider = Provider<MediaRepository>(
  (ref) => MediaRepository(ref.watch(safeDioProvider)),
);

class MediaUploadAvatar extends ConsumerStatefulWidget {
  const MediaUploadAvatar({
    super.key,
    required this.url,
    required this.kind,
    required this.onUploaded,
    this.size = 72,
    this.fallbackIcon = Icons.person_outline_rounded,
    this.semanticLabel = 'Upload image',
  });

  final String? url;
  final MediaKind kind;
  final ValueChanged<String> onUploaded;
  final double size;
  final IconData fallbackIcon;
  final String semanticLabel;

  @override
  ConsumerState<MediaUploadAvatar> createState() => _MediaUploadAvatarState();
}

Future<ImageSource?> _chooseImageSource(BuildContext context) {
  return showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.camera_alt_outlined),
            title: const Text('Take photo with camera'),
            onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

class _MediaUploadAvatarState extends ConsumerState<MediaUploadAvatar> {
  bool _busy = false;

  Future<void> _pick() async {
    if (_busy) return;
    final source = await _chooseImageSource(context);
    if (source == null || !mounted) return;
    final file = await ImagePicker().pickImage(
      source: source,
      imageQuality: 88,
      maxWidth: 1800,
    );
    if (file == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final url = await ref
          .read(mediaRepositoryProvider)
          .upload(file, widget.kind);
      if (mounted) widget.onUploaded(url);
    } on MediaUploadFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final trusted = widget.url == null ? null : UrlAllowlist.parse(widget.url!);
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: _pick,
          customBorder: const CircleBorder(),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: widget.size,
                height: widget.size,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.primaryContainer,
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: trusted == null
                    ? Icon(
                        widget.fallbackIcon,
                        color: scheme.onPrimaryContainer,
                      )
                    : SecureMediaImage(
                        url: trusted.toString(),
                        width: widget.size,
                        height: widget.size,
                        fit: BoxFit.cover,
                        error: Icon(
                          widget.fallbackIcon,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
              ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scheme.primary,
                    border: Border.all(color: scheme.surface, width: 2),
                  ),
                  child: _busy
                      ? Padding(
                          padding: const EdgeInsets.all(6),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: scheme.onPrimary,
                          ),
                        )
                      : Icon(
                          Icons.camera_alt_outlined,
                          size: 15,
                          color: scheme.onPrimary,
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

class MediaUploadPlaceholder extends ConsumerStatefulWidget {
  const MediaUploadPlaceholder({
    super.key,
    required this.url,
    required this.kind,
    required this.label,
    required this.onUploaded,
  });

  final String? url;
  final MediaKind kind;
  final String label;
  final ValueChanged<String> onUploaded;

  @override
  ConsumerState<MediaUploadPlaceholder> createState() =>
      _MediaUploadPlaceholderState();
}

class _MediaUploadPlaceholderState
    extends ConsumerState<MediaUploadPlaceholder> {
  bool _busy = false;
  MediaTransferProgress? _progress;

  Future<void> _pick() async {
    if (_busy) return;
    final source = await _chooseImageSource(context);
    if (source == null || !mounted) return;
    final file = await ImagePicker().pickImage(
      source: source,
      imageQuality: 90,
      maxWidth: 2200,
    );
    if (file == null || !mounted) return;
    setState(() {
      _busy = true;
      _progress = null;
    });
    try {
      final url = await ref
          .read(mediaRepositoryProvider)
          .upload(
            file,
            widget.kind,
            onTransferProgress: (p) {
              if (mounted) setState(() => _progress = p);
            },
          );
      if (mounted) widget.onUploaded(url);
    } on MediaUploadFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final trusted = widget.url == null ? null : UrlAllowlist.parse(widget.url!);
    return Material(
      color: Colors.transparent,
      child: OutlinedButton(
        onPressed: _busy ? null : _pick,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, 150),
        ),
        child: SizedBox(
          height: 150,
          width: double.infinity,
          child: trusted == null
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _busy
                        ? CircularProgressIndicator(
                            value:
                                _progress != null && _progress!.totalBytes > 0
                                ? _progress!.fraction
                                : null,
                          )
                        : Icon(
                            Icons.upload_file_outlined,
                            size: 38,
                            color: scheme.primary,
                          ),
                    const SizedBox(height: 8),
                    Text(
                      _busy
                          ? (_progress?.formatLabel(isUpload: true) ??
                                'Uploading…')
                          : widget.label,
                    ),
                  ],
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(17),
                      child: SecureMediaImage(
                        url: trusted.toString(),
                        fit: BoxFit.cover,
                        error: const Icon(Icons.broken_image_outlined),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: ColoredBox(
                        color: scheme.scrim.withValues(alpha: .65),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            'Tap to replace',
                            style: TextStyle(color: scheme.onInverseSurface),
                          ),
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
