import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../security/device_fingerprint.dart';
import '../system/app_runtime_status.dart';

/// Manages Firebase Cloud Messaging (FCM) initialization, permission request,
/// token registration with `/notifications/device-token`, foreground local
/// notifications, and clean token removal on sign-out.
class PushNotificationService {
  PushNotificationService._();

  static const _webVapidKey = String.fromEnvironment('FIREBASE_WEB_VAPID_KEY');

  // Web FirebaseOptions for project `ispilolite`.
  static const FirebaseOptions _webOptions = FirebaseOptions(
    apiKey: 'AIzaSyCHaKlagyR-8805HYw6ehsM2Lv469FGnoY',
    authDomain: 'ispilolite.firebaseapp.com',
    projectId: 'ispilolite',
    storageBucket: 'ispilolite.firebasestorage.app',
    messagingSenderId: '254317667863',
    appId: '1:254317667863:web:196ea7b71c9d45e7a2de52',
    measurementId: 'G-4GFFXNDX7W',
  );

  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;
  static bool _firebaseReady = false;
  static String? _lastRegisteredToken;
  static StreamSubscription<String>? _refreshSub;
  static StreamSubscription<RemoteMessage>? _foregroundSub;
  static StreamSubscription<RemoteMessage>? _openedSub;

  static Future<void> initialize({
    void Function(String route)? onNavigateRoute,
  }) async {
    if (_initialized) return;
    _initialized = true;

    try {
      if (Firebase.apps.isEmpty) {
        if (kIsWeb) {
          await Firebase.initializeApp(options: _webOptions);
        } else {
          await Firebase.initializeApp();
        }
      }
      _firebaseReady = true;
    } catch (_) {
      // Native google-services.json / GoogleService-Info.plist may not be
      // present in local dev builds yet; fail safely without crashing the app.
      _firebaseReady = false;
      return;
    }

    if (!kIsWeb) {
      try {
        const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
        const iosInit = DarwinInitializationSettings();
        await _localNotifications.initialize(
          settings: const InitializationSettings(
            android: androidInit,
            iOS: iosInit,
          ),
        );
      } catch (_) {}
    }

    _foregroundSub?.cancel();
    _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
      if (message.data['type']?.toString() == 'device_blocked') {
        AppRuntimeGuard.markDeviceBlocked(
          message.data['reason']?.toString() ?? '',
        );
        return;
      }
      final notification = message.notification;
      if (notification == null || kIsWeb) return;
      _localNotifications.show(
        id: notification.hashCode,
        title: notification.title ?? 'Ispilo',
        body: notification.body ?? '',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'ispilo_general',
            'Ispilo Notifications',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    });

    _openedSub?.cancel();
    _openedSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
      if (message.data['type']?.toString() == 'device_blocked') {
        AppRuntimeGuard.markDeviceBlocked(
          message.data['reason']?.toString() ?? '',
        );
        return;
      }
      final route = message.data['route']?.toString();
      if (route != null && route.startsWith('/')) {
        onNavigateRoute?.call(route);
      }
    });

    try {
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      final route = initial?.data['route']?.toString();
      if (route != null && route.startsWith('/')) {
        onNavigateRoute?.call(route);
      }
    } catch (_) {}
  }

  /// Requests push permission and registers the device token + fingerprint
  /// with the backend when the user has an active session.
  static Future<void> registerForAuthenticatedUser(Dio dio) async {
    if (!_firebaseReady) return;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return;
      }

      // FCM HTTP v1 `message.token` expects the FCM registration token.
      // ignore: deprecated_member_use
      final token = kIsWeb
          // ignore: deprecated_member_use
          ? await FirebaseMessaging.instance.getToken(
              vapidKey: _webVapidKey.isEmpty ? null : _webVapidKey,
            )
          // ignore: deprecated_member_use
          : await FirebaseMessaging.instance.getToken();

      if (token != null && token.isNotEmpty) {
        await _sendToken(dio, token);
      }

      _refreshSub?.cancel();
      // ignore: deprecated_member_use
      _refreshSub = FirebaseMessaging.instance.onTokenRefresh.listen((newTok) {
        if (newTok.isNotEmpty) {
          unawaited(_sendToken(dio, newTok));
        }
      });
    } catch (_) {}
  }

  static Future<void> _sendToken(Dio dio, String token) async {
    if (_lastRegisteredToken == token) return;
    try {
      final fp = await DeviceFingerprintService.getFingerprint();
      await dio.post<Object?>(
        '/notifications/device-token',
        data: {
          'token': token,
          'platform': DeviceFingerprintService.platformName,
          'device_fingerprint': fp,
          'device_label': DeviceFingerprintService.deviceLabel,
        },
      );
      _lastRegisteredToken = token;
    } catch (_) {}
  }

  static Future<void> unregisterOnLogout(Dio dio) async {
    final token = _lastRegisteredToken;
    _lastRegisteredToken = null;
    if (token == null || token.isEmpty) return;
    try {
      await dio
          .delete<Object?>(
            '/notifications/device-token',
            data: {'token': token},
            options: Options(
              sendTimeout: const Duration(seconds: 3),
              receiveTimeout: const Duration(seconds: 3),
            ),
          )
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
  }
}
