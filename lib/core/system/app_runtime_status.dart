import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/app_providers.dart';
import '../config/api_config.dart';
import '../security/device_fingerprint.dart';

const _kCachedBlockedKey = 'ispilo_device_blocked_v1';
const _kCachedBlockReasonKey = 'ispilo_device_block_reason_v1';

/// Canonical backend feature keys returned by `GET /api/v1/app/capabilities`.
abstract final class AppCapability {
  static const socialFeed = 'social_feed';
  static const marketplace = 'marketplace';
  static const stack = 'stack';
  static const speedTest = 'speed_test';
  static const serviceRequests = 'service_requests';
  static const mediaUploads = 'media_uploads';
  static const videoUploads = 'video_uploads';
  static const realtimeChat = 'realtime_chat';
  static const newRegistration = 'new_registration';
  static const maintenanceMode = 'maintenance_mode';
}

@immutable
class AppRuntimeStatus {
  const AppRuntimeStatus({
    this.maintenanceEnabled = false,
    this.maintenanceTitle = 'Under Maintenance',
    this.maintenanceMessage =
        'We are upgrading Ispilo to serve you better. Please check back shortly.',
    this.maintenanceEta = '',
    this.maintenanceRetryAfterSeconds = 0,
    this.startupAlertEnabled = false,
    this.startupAlertMessage = '',
    this.deviceBlocked = false,
    this.deviceBlockReason = '',
    this.accountSuspended = false,
    this.accountSuspendedReason = '',
    this.features = const <String, bool>{},
    this.apiVersion = '',
    this.loaded = false,
  });

  final bool maintenanceEnabled;
  final String maintenanceTitle;
  final String maintenanceMessage;
  final String maintenanceEta;
  final int maintenanceRetryAfterSeconds;
  final bool startupAlertEnabled;
  final String startupAlertMessage;
  final bool deviceBlocked;
  final String deviceBlockReason;
  final bool accountSuspended;
  final String accountSuspendedReason;
  final Map<String, bool> features;
  final String apiVersion;
  final bool loaded;

  /// Returns whether a backend feature flag is enabled. Defaults to `true` when
  /// the flag is not reported (backward compatible with older backends).
  bool isFeatureEnabled(String featureKey) {
    if (features.isEmpty) return true;
    return features[featureKey] ?? true;
  }

  AppRuntimeStatus copyWith({
    bool? maintenanceEnabled,
    String? maintenanceTitle,
    String? maintenanceMessage,
    String? maintenanceEta,
    int? maintenanceRetryAfterSeconds,
    bool? startupAlertEnabled,
    String? startupAlertMessage,
    bool? deviceBlocked,
    String? deviceBlockReason,
    bool? accountSuspended,
    String? accountSuspendedReason,
    Map<String, bool>? features,
    String? apiVersion,
    bool? loaded,
  }) {
    return AppRuntimeStatus(
      maintenanceEnabled: maintenanceEnabled ?? this.maintenanceEnabled,
      maintenanceTitle: maintenanceTitle ?? this.maintenanceTitle,
      maintenanceMessage: maintenanceMessage ?? this.maintenanceMessage,
      maintenanceEta: maintenanceEta ?? this.maintenanceEta,
      maintenanceRetryAfterSeconds:
          maintenanceRetryAfterSeconds ?? this.maintenanceRetryAfterSeconds,
      startupAlertEnabled: startupAlertEnabled ?? this.startupAlertEnabled,
      startupAlertMessage: startupAlertMessage ?? this.startupAlertMessage,
      deviceBlocked: deviceBlocked ?? this.deviceBlocked,
      deviceBlockReason: deviceBlockReason ?? this.deviceBlockReason,
      accountSuspended: accountSuspended ?? this.accountSuspended,
      accountSuspendedReason:
          accountSuspendedReason ?? this.accountSuspendedReason,
      features: features ?? this.features,
      apiVersion: apiVersion ?? this.apiVersion,
      loaded: loaded ?? this.loaded,
    );
  }

  factory AppRuntimeStatus.fromJson(Map<String, dynamic> map) {
    return AppRuntimeStatus(
      maintenanceEnabled: map['maintenance_enabled'] == true,
      maintenanceTitle:
          (map['maintenance_title']?.toString().trim().isNotEmpty ?? false)
              ? map['maintenance_title'].toString().trim()
              : 'Under Maintenance',
      maintenanceMessage:
          (map['maintenance_message']?.toString().trim().isNotEmpty ?? false)
              ? map['maintenance_message'].toString().trim()
              : 'We are upgrading Ispilo to serve you better. Please check back shortly.',
      maintenanceEta: map['maintenance_eta']?.toString().trim() ?? '',
      startupAlertEnabled: map['startup_alert_enabled'] == true,
      startupAlertMessage: map['startup_alert_message']?.toString().trim() ?? '',
      deviceBlocked: map['device_blocked'] == true,
      deviceBlockReason: map['device_block_reason']?.toString().trim() ?? '',
      loaded: true,
    );
  }
}

/// Global bridge so non-Riverpod interceptors (SafeDio, PushNotificationService)
/// can immediately trigger a real-time device lock.
abstract final class AppRuntimeGuard {
  static void Function(String reason)? _onDeviceBlocked;
  static void Function(String message, {int retryAfterSeconds})?
      _onMaintenanceDetected;
  static void Function(String reason)? _onAccountSuspended;

  static void attach({
    required void Function(String reason) onDeviceBlocked,
    void Function(String message, {int retryAfterSeconds})?
        onMaintenanceDetected,
    void Function(String reason)? onAccountSuspended,
  }) {
    _onDeviceBlocked = onDeviceBlocked;
    _onMaintenanceDetected = onMaintenanceDetected;
    _onAccountSuspended = onAccountSuspended;
  }

  static void markDeviceBlocked(String reason) {
    _onDeviceBlocked?.call(reason);
  }

  static void markMaintenance(String message, {int retryAfterSeconds = 0}) {
    _onMaintenanceDetected?.call(
      message,
      retryAfterSeconds: retryAfterSeconds,
    );
  }

  static void markAccountSuspended(String reason) {
    _onAccountSuspended?.call(reason);
  }
}

class AppRuntimeStatusController extends Notifier<AppRuntimeStatus> {
  StreamSubscription<String>? _sseSub;
  Timer? _reconnectTimer;
  CancelToken? _sseCancel;
  DateTime? _cooldownUntil;
  bool _disposed = false;

  @override
  AppRuntimeStatus build() {
    _disposed = false;
    AppRuntimeGuard.attach(
      onDeviceBlocked: markDeviceBlocked,
      onMaintenanceDetected: markMaintenance,
      onAccountSuspended: markAccountSuspended,
    );
    ref.onDispose(() {
      _disposed = true;
      _reconnectTimer?.cancel();
      _sseSub?.cancel();
      _sseCancel?.cancel();
    });

    unawaited(_bootstrap());
    return const AppRuntimeStatus();
  }

  Future<void> _bootstrap() async {
    await _loadCachedBlock();
    await refresh();
    _connectStream();
  }

  Future<void> _loadCachedBlock() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final blocked = prefs.getBool(_kCachedBlockedKey) ?? false;
      final reason = prefs.getString(_kCachedBlockReasonKey) ?? '';
      if (blocked && !_disposed) {
        state = state.copyWith(
          deviceBlocked: true,
          deviceBlockReason: reason,
        );
      }
    } catch (_) {}
  }

  Future<void> _persistBlock(bool blocked, String reason) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kCachedBlockedKey, blocked);
      await prefs.setString(_kCachedBlockReasonKey, blocked ? reason : '');
    } catch (_) {}
  }

  void markDeviceBlocked(String reason) {
    if (_disposed) return;
    final clean = reason.trim();
    state = state.copyWith(
      deviceBlocked: true,
      deviceBlockReason: clean,
      loaded: true,
    );
    unawaited(_persistBlock(true, clean));
  }

  void markMaintenance(String message, {int retryAfterSeconds = 0}) {
    if (_disposed) return;
    final clean = message.trim();
    if (retryAfterSeconds > 0) {
      _cooldownUntil = DateTime.now().add(
        Duration(seconds: retryAfterSeconds.clamp(10, 600)),
      );
    }
    state = state.copyWith(
      maintenanceEnabled: true,
      maintenanceMessage: clean.isNotEmpty ? clean : state.maintenanceMessage,
      maintenanceRetryAfterSeconds: retryAfterSeconds,
      loaded: true,
    );
  }

  void markAccountSuspended(String reason) {
    if (_disposed) return;
    state = state.copyWith(
      accountSuspended: true,
      accountSuspendedReason: reason.trim(),
      loaded: true,
    );
  }

  void clearAccountSuspended() {
    if (_disposed) return;
    state = state.copyWith(
      accountSuspended: false,
      accountSuspendedReason: '',
    );
  }

  Future<void> refresh({bool force = false}) async {
    if (!force &&
        _cooldownUntil != null &&
        DateTime.now().isBefore(_cooldownUntil!)) {
      return;
    }
    final dio = ref.read(safeDioProvider);
    final fp = await DeviceFingerprintService.getFingerprint();
    AppRuntimeStatus next = state;

    try {
      final res = await dio.get<Object?>(
        '/app/status',
        options: Options(headers: {'X-Device-Fingerprint': fp}),
      );
      final raw = res.data;
      if (raw is Map && raw['data'] is Map) {
        final parsed = AppRuntimeStatus.fromJson(
          Map<String, dynamic>.from(raw['data'] as Map),
        );
        next = parsed.copyWith(
          features: next.features,
          apiVersion: next.apiVersion,
          accountSuspended: next.accountSuspended,
          accountSuspendedReason: next.accountSuspendedReason,
        );
      }
    } catch (_) {}

    try {
      final capRes = await dio.get<Object?>('/app/capabilities');
      final raw = capRes.data;
      if (raw is Map && raw['data'] is Map) {
        final data = Map<String, dynamic>.from(raw['data'] as Map);
        final rawFeatures = data['features'];
        final features = <String, bool>{};
        if (rawFeatures is Map) {
          for (final entry in rawFeatures.entries) {
            if (entry.value is bool) {
              features[entry.key.toString()] = entry.value as bool;
            }
          }
        }
        final capMaint = features['maintenance_mode'] == true;
        final version = data['version']?.toString().trim() ?? '';
        next = next.copyWith(
          features: features,
          apiVersion: version.isNotEmpty ? version : next.apiVersion,
          maintenanceEnabled: next.maintenanceEnabled || capMaint,
          loaded: true,
        );
      }
    } catch (_) {}

    // Fallback compatibility check against root GET /version if /app/capabilities
    // did not provide a version (e.g., older staging/production deployments).
    if (next.apiVersion.isEmpty) {
      try {
        final rootOrigin = Uri.parse(ApiConfig.baseUrl).replace(path: '/version');
        final verRes = await dio.getUri<Object?>(rootOrigin);
        final raw = verRes.data;
        if (raw is Map) {
          final data = raw['data'] is Map ? raw['data'] as Map : raw;
          final v = data['version']?.toString().trim() ?? '';
          if (v.isNotEmpty) {
            next = next.copyWith(apiVersion: v);
          }
        }
      } catch (_) {}
    }

    if (!_disposed) {
      state = next;
      unawaited(_persistBlock(next.deviceBlocked, next.deviceBlockReason));
    }
  }

  void _connectStream() {
    if (_disposed) return;
    _reconnectTimer?.cancel();
    _sseSub?.cancel();
    _sseCancel?.cancel();

    unawaited(_openSse());
  }

  Future<void> _openSse() async {
    if (_disposed) return;
    final cancel = CancelToken();
    _sseCancel = cancel;
    try {
      final fp = await DeviceFingerprintService.getFingerprint();
      final streamDio = Dio(
        BaseOptions(
          baseUrl: ApiConfig.baseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(minutes: 10),
          headers: {
            'Accept': 'text/event-stream',
            if (fp.isNotEmpty) 'X-Device-Fingerprint': fp,
          },
        ),
      );
      final response = await streamDio.get<ResponseBody>(
        '/app/status/stream',
        queryParameters: {if (fp.isNotEmpty) 'fp': fp},
        cancelToken: cancel,
        options: Options(responseType: ResponseType.stream),
      );
      final body = response.data;
      if (body == null || _disposed) {
        _scheduleReconnect();
        return;
      }

      _sseSub = body.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (_disposed) return;
              if (!line.startsWith('data:')) return;
              final payload = line.substring(5).trim();
              if (payload.isEmpty) return;
              try {
                final decoded = jsonDecode(payload);
                if (decoded is Map<String, dynamic>) {
                  final next = AppRuntimeStatus.fromJson(decoded);
                  state = next;
                  unawaited(
                    _persistBlock(next.deviceBlocked, next.deviceBlockReason),
                  );
                }
              } catch (_) {}
            },
            onError: (_) => _scheduleReconnect(),
            onDone: _scheduleReconnect,
            cancelOnError: true,
          );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 8), _connectStream);
  }
}

final appRuntimeStatusProvider =
    NotifierProvider<AppRuntimeStatusController, AppRuntimeStatus>(
      AppRuntimeStatusController.new,
    );
