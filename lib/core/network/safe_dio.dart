import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../config/api_config.dart';
import '../diagnostics/diagnostic_queue.dart';
import '../security/device_fingerprint.dart';
import '../security/secure_token_store.dart';
import '../security/auth_session_coordinator.dart';
import '../security/log_redactor.dart';
import '../system/app_runtime_status.dart';
import 'auth_interceptor.dart';
import 'connectivity_service.dart';
import 'offline_outbox.dart';
import 'session_token_refresher.dart';

/// Builds the only HTTP client the app should use.
abstract final class SafeDio {
  static Dio create({
    required TokenStore tokens,
    required AuthSessionCoordinator sessions,
    required TokenRefresher refresh,
    SessionTokenRefresher? refresher,
    required DiagnosticQueue diagnostics,
    SessionExpiredCallback? onSessionExpired,
  }) {
    final dio = Dio(
      BaseOptions(
        baseUrl: ApiConfig.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
        sendTimeout: const Duration(seconds: 20),
        responseType: ResponseType.json,
        followRedirects: false,
        headers: const {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Cache-Control': 'no-cache, no-store',
          'Pragma': 'no-cache',
        },
      ),
    );

    dio.interceptors.addAll([
      const _RequestIdInterceptor(),
      const _DeviceFingerprintInterceptor(),
      const _IdempotencyInterceptor(),
      const _OfflineConnectivityInterceptor(),
      _DiagnosticInterceptor(diagnostics),
      AuthInterceptor(
        dio: dio,
        tokens: tokens,
        sessions: sessions,
        refresh: refresh,
        refresher: refresher,
        apiOrigin: Uri.parse(ApiConfig.baseUrl),
        onSessionExpired: onSessionExpired,
      ),
      _RetryInterceptor(dio),
      if (kDebugMode) const _DetailedTerminalLogInterceptor(),
    ]);
    return dio;
  }
}

class _DeviceFingerprintInterceptor extends Interceptor {
  const _DeviceFingerprintInterceptor();

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      final fp = await DeviceFingerprintService.getFingerprint();
      if (fp.isNotEmpty) {
        options.headers['X-Device-Fingerprint'] = fp;
      }
    } catch (_) {}
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final res = err.response;
    final status = res?.statusCode;
    final data = res?.data;
    if ((status == 401 || status == 403) && data is Map) {
      final code = data['code']?.toString().trim().toLowerCase() ?? '';
      final msg = data['message']?.toString().trim() ?? '';
      final lowerMsg = msg.toLowerCase();
      if (code == 'device_blocked') {
        final reason =
            data['block_reason']?.toString() ?? (msg.isNotEmpty ? msg : '');
        AppRuntimeGuard.markDeviceBlocked(reason);
      } else if (code == 'account_suspended' ||
          lowerMsg.contains('account is suspended') ||
          lowerMsg.contains('account is not active') ||
          lowerMsg.contains('suspended')) {
        AppRuntimeGuard.markAccountSuspended(msg);
      }
    } else if (status == 503 && data is Map) {
      if (data['error']?.toString().trim().toLowerCase() ==
          'maintenance_mode') {
        final message = data['message']?.toString() ?? '';
        final retryAfter =
            (data['retry_after'] as num?)?.toInt() ??
            int.tryParse(res?.headers.value('retry-after') ?? '') ??
            120;
        AppRuntimeGuard.markMaintenance(message, retryAfterSeconds: retryAfter);
      }
    }
    handler.next(err);
  }
}

class _OfflineConnectivityInterceptor extends Interceptor {
  const _OfflineConnectivityInterceptor();

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    ConnectivityBridge.reportNetworkSuccess();
    handler.next(response);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final isOfflineErr =
        err.type == DioExceptionType.connectionError ||
        err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.sendTimeout ||
        err.type == DioExceptionType.receiveTimeout;

    if (isOfflineErr) {
      ConnectivityBridge.reportNetworkError();
      if (OfflineOutboxService.isQueueable(err.requestOptions)) {
        final item = await OfflineOutboxService.enqueue(err.requestOptions);
        handler.resolve(
          Response<Map<String, dynamic>>(
            requestOptions: err.requestOptions,
            statusCode: 202,
            data: {
              'success': true,
              'queued': true,
              'outbox_id': item.id,
              'message': 'No internet connection — saved to outbox and will send automatically when back online.',
            },
          ),
        );
        return;
      }
    }
    handler.next(err);
  }
}

class _DiagnosticInterceptor extends Interceptor {
  const _DiagnosticInterceptor(this._queue);

  final DiagnosticQueue _queue;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    await _queue.recordNetworkFailure(err);
    handler.next(err);
  }
}

class _RequestIdInterceptor extends Interceptor {
  const _RequestIdInterceptor();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers.putIfAbsent('X-Request-Id', () => const Uuid().v4());
    handler.next(options);
  }
}

class _IdempotencyInterceptor extends Interceptor {
  const _IdempotencyInterceptor();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.method == 'POST') {
      options.headers.putIfAbsent('Idempotency-Key', () => const Uuid().v4());
    }
    handler.next(options);
  }
}

class _RetryInterceptor extends Interceptor {
  _RetryInterceptor(this._dio);

  final Dio _dio;
  static const int _maxRetries = 2;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final request = err.requestOptions;
    final method = request.method.toUpperCase();
    if (method != 'GET' && method != 'HEAD') {
      handler.next(err);
      return;
    }

    final attempt = (request.extra['retry_attempt'] as int?) ?? 0;
    if (attempt >= _maxRetries || !_isRetryable(err)) {
      handler.next(err);
      return;
    }

    request.extra['retry_attempt'] = attempt + 1;
    final delay = Duration(
      milliseconds: 300 * (1 << attempt) + Random().nextInt(120),
    );
    await Future<void>.delayed(delay);

    try {
      handler.resolve(await _dio.fetch<Object?>(request));
    } on DioException {
      handler.next(err);
    }
  }

  bool _isRetryable(DioException err) {
    if (err.type == DioExceptionType.connectionError ||
        err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout ||
        err.type == DioExceptionType.sendTimeout) {
      return true;
    }
    final status = err.response?.statusCode ?? 0;
    return status == 502 || status == 503 || status == 504;
  }
}

/// Debug logger. It deliberately omits bodies and query strings and redacts all
/// header values that may contain credentials.
class _DetailedTerminalLogInterceptor extends Interceptor {
  const _DetailedTerminalLogInterceptor();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final method = options.method.toUpperCase();
    final route = LogRedactor.path(options.uri);
    debugPrint('--> [HTTP $method] $route');
    handler.next(options);
  }

  @override
  void onResponse(
    Response<Object?> response,
    ResponseInterceptorHandler handler,
  ) {
    final method = response.requestOptions.method.toUpperCase();
    final url = LogRedactor.path(response.requestOptions.uri);
    final status = response.statusCode ?? 200;
    debugPrint('<-- [HTTP $status] $method $url');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final options = err.requestOptions;
    final method = options.method.toUpperCase();
    final url = LogRedactor.path(options.uri);
    final status = err.response?.statusCode;
    final isAuth = url.contains('/auth');
    final tag = isAuth ? '=== [API AUTH ERROR] ===' : '=== [API ERROR] ===';

    debugPrint('\n$tag');
    debugPrint('Target: $method $url');
    debugPrint('Status Code: ${status ?? 'NO RESPONSE (${err.type.name})'}');
    debugPrint('Request Headers: ${LogRedactor.headers(options.headers)}');
    if (err.response != null) {
      debugPrint(
        'Response Status: ${err.response?.statusCode} ${err.response?.statusMessage ?? ''}',
      );
      debugPrint(
        'Response Headers: ${LogRedactor.value(err.response?.headers.map)}',
      );
    }
    debugPrint('Dio Error: ${LogRedactor.text(err.message ?? '')}');
    if (err.error != null) {
      debugPrint('Underlying Cause: ${LogRedactor.text('${err.error}')}');
    }
    debugPrint('=====================================================\n');

    handler.next(err);
  }
}
