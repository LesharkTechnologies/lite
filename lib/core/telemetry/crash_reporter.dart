import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/api_config.dart';
import '../security/log_redactor.dart';

/// Captures unhandled Flutter & platform errors and reports redacted payloads
/// to `/telemetry/client-errors` with rate throttling so loops cannot flood the API.
class CrashReporter {
  CrashReporter._();

  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: ApiConfig.baseUrl,
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 6),
    ),
  );

  static DateTime? _lastSentAt;
  static String? _lastFingerprint;

  static void install() {
    final prevFlutterError = FlutterError.onError;
    FlutterError.onError = (details) {
      prevFlutterError?.call(details);
      unawaited(
        report(
          error: details.exception,
          stackTrace: details.stack,
          errorType: 'FlutterError',
        ),
      );
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      unawaited(
        report(
          error: error,
          stackTrace: stack,
          errorType: 'PlatformError',
        ),
      );
      return false;
    };
  }

  static Future<void> report({
    required Object error,
    StackTrace? stackTrace,
    String errorType = 'UnhandledException',
    String route = '',
  }) async {
    if (kDebugMode) return;

    final rawMsg = LogRedactor.text('$error');
    final rawStack = LogRedactor.text('${stackTrace ?? ''}');
    final fingerprint = '$errorType|${rawMsg.length > 120 ? rawMsg.substring(0, 120) : rawMsg}';
    final now = DateTime.now();
    if (_lastFingerprint == fingerprint &&
        _lastSentAt != null &&
        now.difference(_lastSentAt!) < const Duration(seconds: 30)) {
      return;
    }
    _lastFingerprint = fingerprint;
    _lastSentAt = now;

    try {
      await _dio.post<Object?>(
        '/telemetry/client-errors',
        data: {
          'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
          'app_version': '0.1.0+2',
          'error_type': errorType,
          'message': rawMsg.length > 1800 ? rawMsg.substring(0, 1800) : rawMsg,
          'stack_trace':
              rawStack.length > 7500 ? rawStack.substring(0, 7500) : rawStack,
          'route': route,
        },
      );
    } catch (_) {
      // Telemetry failures must never crash the app.
    }
  }
}
