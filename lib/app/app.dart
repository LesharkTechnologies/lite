import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/preferences/app_preferences.dart';
import '../core/push/push_notification_service.dart';
import '../core/security/privacy_shield.dart';
import '../core/system/app_runtime_gate.dart';
import '../features/auth/providers.dart';
import '../theme/app_theme.dart';
import 'app_lock_gate.dart';
import 'app_providers.dart';
import 'router.dart';
import '../features/notifications/notification_heads_up.dart';

class IspiloApp extends ConsumerWidget {
  const IspiloApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(effectiveThemeModeProvider);
    final textSize = ref.watch(textSizeProvider);
    final router = ref.watch(routerProvider);
    final sessionState = ref.watch(hasSessionProvider);
    final hasSession = sessionState.asData?.value ?? false;
    final privacyShieldPref = ref.watch(privacyShieldProvider);
    final privacyShieldEnabled = hasSession && privacyShieldPref;

    if (hasSession) {
      unawaited(
        PushNotificationService.initialize(
          onNavigateRoute: (route) => router.push(route),
        ).then((_) {
          return PushNotificationService.registerForAuthenticatedUser(
            ref.read(safeDioProvider),
          );
        }),
      );
    }

    return MaterialApp.router(
      restorationScopeId: 'ispilo_app',
      title: 'Ispilo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final scale = (media.textScaler.scale(1) * textSize.scale)
            .clamp(0.80, 1.50)
            .toDouble();
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: PrivacyShield(
            enabled: privacyShieldEnabled,
            child: MediaQuery(
              data: media.copyWith(textScaler: TextScaler.linear(scale)),
              child: AppLockGate(
                child: AppRuntimeGate(
                  child: NotificationHeadsUp(
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
