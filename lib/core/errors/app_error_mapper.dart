import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';

/// Maps raw exceptions (DioException, timeouts, HTTP status codes) into calm,
/// plain-English messages for snackbars and error states across the app.
abstract final class AppErrorMapper {
  static String message(Object? error, {String fallback = 'Something went wrong. Please try again.'}) {
    if (error == null) return fallback;

    if (error is DioException) {
      final res = error.response;
      final code = res?.statusCode ?? 0;
      final data = res?.data;

      // Handle 429 rate limits with Retry-After / retry_after hint.
      if (code == 429) {
        final retryAfter = _extractRetryAfter(res);
        if (retryAfter != null && retryAfter > 0) {
          return 'Too many requests. Please wait ${_formatWait(retryAfter)} and try again.';
        }
        return 'Too many requests. Please wait a moment and retry.';
      }

      // Handle 503 maintenance_mode / feature_disabled responses cleanly.
      if (code == 503 && data is Map) {
        final errCode = data['error']?.toString().trim().toLowerCase();
        final apiMsg = data['message']?.toString().trim();
        if (errCode == 'maintenance_mode') {
          return (apiMsg != null && apiMsg.isNotEmpty && apiMsg.length < 180)
              ? apiMsg
              : 'ISPilo is temporarily undergoing maintenance. Please try again shortly.';
        }
        if (errCode == 'feature_disabled') {
          return (apiMsg != null && apiMsg.isNotEmpty && apiMsg.length < 180)
              ? apiMsg
              : 'This feature is temporarily unavailable. Please try again later.';
        }
      }

      // Prefer explicit API error message when safe and readable.
      if (data is Map) {
        final apiMsg = (data['message'] ?? data['error'])?.toString().trim();
        if (apiMsg != null && apiMsg.isNotEmpty && apiMsg.length < 180) {
          return apiMsg;
        }
      }

      switch (error.type) {
        case DioExceptionType.connectionError:
        case DioExceptionType.connectionTimeout:
          return 'No internet connection. Check your network and try again.';
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return 'The request took too long. Your connection may be slow — please retry.';
        case DioExceptionType.cancel:
          return 'Request was cancelled.';
        case DioExceptionType.badCertificate:
          return 'Secure connection could not be verified.';
        case DioExceptionType.badResponse:
          if (code == 401) return 'Your session expired. Please sign in again.';
          if (code == 403) return 'You do not have permission for this action.';
          if (code == 404) return 'The requested item was not found.';
          if (code == 409) return 'This change conflicts with newer data. Please refresh.';
          if (code == 413) return 'The uploaded file is too large. Please choose a smaller file.';
          if (code == 415) return 'Unsupported file format. Please use a supported image or video.';
          if (code == 422) return 'Please check the entered details and try again.';
          if (code == 429) return 'Too many requests. Please wait a moment and retry.';
          if (code == 503) return 'Service temporarily unavailable. Please try again shortly.';
          if (code >= 500) return 'Ispilo servers are temporarily busy. Please try again shortly.';
          return fallback;
        case DioExceptionType.unknown:
        default:
          return 'Connection interrupted. Please check your network and retry.';
      }
    }

    final raw = error.toString().trim();
    if (raw.isEmpty ||
        raw.startsWith('Instance of') ||
        raw.contains('DioException') ||
        raw.contains('SocketException')) {
      return fallback;
    }
    return raw.length > 180 ? fallback : raw;
  }

  static int? _extractRetryAfter(Response<dynamic>? res) {
    if (res == null) return null;
    final data = res.data;
    if (data is Map && data['retry_after'] is num) {
      return (data['retry_after'] as num).toInt();
    }
    final header = res.headers.value('retry-after');
    if (header != null) {
      return int.tryParse(header.trim());
    }
    return null;
  }

  static String _formatWait(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final mins = (seconds / 60).ceil();
    return mins == 1 ? '1 minute' : '$mins minutes';
  }
}

/// Reusable tactile error state card with plain-English copy and Retry action.
class AppErrorView extends StatelessWidget {
  const AppErrorView({
    super.key,
    required this.error,
    this.title = 'Unable to load',
    this.onRetry,
  });

  final Object? error;
  final String title;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final msg = AppErrorMapper.message(error);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SoftSurface(
            radius: 22,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  label: title,
                  child: Icon(
                    Icons.cloud_off_rounded,
                    size: 40,
                    color: scheme.error,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  msg,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try Again'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
