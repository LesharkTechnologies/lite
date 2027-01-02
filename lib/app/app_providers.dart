import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/network/auth_api.dart';
import '../core/network/safe_dio.dart';
import '../core/network/session_token_refresher.dart';
import '../core/network/media_ticket_manager.dart';
import '../core/preferences/app_preferences.dart';
import '../core/diagnostics/diagnostic_queue.dart';
import '../core/security/secure_token_store.dart';
import '../core/security/auth_session_coordinator.dart';
import '../features/social/social_video_pool.dart';

/// Overridden in `main()` after preferences are restored before the first frame.
final appPreferencesProvider = Provider<AppPreferences>((ref) {
  throw UnimplementedError('appPreferencesProvider must be overridden');
});

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ref.read(appPreferencesProvider).themeMode;

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    await ref.read(appPreferencesProvider).setThemeMode(mode);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

/// Resolves [ThemeMode.system] using the browser/OS mode on first launch and
/// then deploys the automatic morning-light (06:00–18:59) / evening-dark
/// (19:00–05:59) schedule.
class EffectiveThemeModeController extends Notifier<ThemeMode> {
  Timer? _boundaryTimer;
  Timer? _startupDeployTimer;
  bool _scheduleDeployed = false;

  static ThemeMode scheduledModeFor(DateTime now) {
    final hour = now.hour;
    return (hour >= 6 && hour < 19) ? ThemeMode.light : ThemeMode.dark;
  }

  @override
  ThemeMode build() {
    ref.onDispose(() {
      _boundaryTimer?.cancel();
      _startupDeployTimer?.cancel();
    });
    final selected = ref.watch(themeModeProvider);
    if (selected != ThemeMode.system) {
      _boundaryTimer?.cancel();
      _startupDeployTimer?.cancel();
      return selected;
    }
    _scheduleNextBoundary();
    if (!_scheduleDeployed) {
      _startupDeployTimer?.cancel();
      _startupDeployTimer = Timer(const Duration(milliseconds: 1200), () {
        _scheduleDeployed = true;
        if (ref.read(themeModeProvider) == ThemeMode.system) {
          state = scheduledModeFor(DateTime.now());
        }
      });
      // Start with the browser/device system mode before deploying the schedule.
      return ThemeMode.system;
    }
    return scheduledModeFor(DateTime.now());
  }

  void _scheduleNextBoundary() {
    _boundaryTimer?.cancel();
    final now = DateTime.now();
    final nextBoundary = now.hour < 6
        ? DateTime(now.year, now.month, now.day, 6)
        : now.hour < 19
        ? DateTime(now.year, now.month, now.day, 19)
        : DateTime(now.year, now.month, now.day + 1, 6);
    final delay = nextBoundary.difference(now) + const Duration(seconds: 1);
    _boundaryTimer = Timer(delay, () {
      _scheduleDeployed = true;
      if (ref.read(themeModeProvider) == ThemeMode.system) {
        state = scheduledModeFor(DateTime.now());
      }
      _scheduleNextBoundary();
    });
  }
}

final effectiveThemeModeProvider =
    NotifierProvider<EffectiveThemeModeController, ThemeMode>(
      EffectiveThemeModeController.new,
    );

class TextSizeController extends Notifier<TextSizeOption> {
  @override
  TextSizeOption build() => ref.read(appPreferencesProvider).textSize;

  Future<void> setSize(TextSizeOption option) async {
    state = option;
    await ref.read(appPreferencesProvider).setTextSize(option);
  }
}

final textSizeProvider = NotifierProvider<TextSizeController, TextSizeOption>(
  TextSizeController.new,
);

class AppLockController extends Notifier<bool> {
  @override
  bool build() => ref.read(appPreferencesProvider).appLockEnabled;

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    await ref.read(appPreferencesProvider).setAppLockEnabled(enabled);
  }
}

final appLockProvider = NotifierProvider<AppLockController, bool>(
  AppLockController.new,
);

class PrivacyShieldController extends Notifier<bool> {
  @override
  bool build() => ref.read(appPreferencesProvider).privacyShieldEnabled;

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    await ref.read(appPreferencesProvider).setPrivacyShieldEnabled(enabled);
  }
}

final privacyShieldProvider = NotifierProvider<PrivacyShieldController, bool>(
  PrivacyShieldController.new,
);

class InAppNotificationsController extends Notifier<bool> {
  @override
  bool build() => ref.read(appPreferencesProvider).inAppNotificationsEnabled;

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    await ref
        .read(appPreferencesProvider)
        .setInAppNotificationsEnabled(enabled);
  }
}

final inAppNotificationsProvider =
    NotifierProvider<InAppNotificationsController, bool>(
      InAppNotificationsController.new,
    );

class NotificationCategoriesController extends Notifier<Set<String>> {
  @override
  Set<String> build() =>
      ref.read(appPreferencesProvider).enabledNotificationCategories;

  Future<void> toggle(String category, bool enabled) async {
    await ref
        .read(appPreferencesProvider)
        .setNotificationCategory(category, enabled);
    state = ref.read(appPreferencesProvider).enabledNotificationCategories;
  }
}

final notificationCategoriesProvider =
    NotifierProvider<NotificationCategoriesController, Set<String>>(
      NotificationCategoriesController.new,
    );

class SelectedCountyController extends Notifier<String?> {
  @override
  String? build() => ref.read(appPreferencesProvider).selectedCounty;

  Future<void> setCounty(String? county) async {
    final clean = (county == null || county.trim().isEmpty)
        ? null
        : county.trim();
    state = clean;
    await ref.read(appPreferencesProvider).setSelectedCounty(clean);
  }
}

final selectedCountyProvider =
    NotifierProvider<SelectedCountyController, String?>(
      SelectedCountyController.new,
    );

final secureTokenStoreProvider = Provider<SecureTokenStore>(
  (ref) => SecureTokenStore(),
);

final authApiProvider = Provider<AuthApi>((ref) => AuthApi());

class SessionRevision extends Notifier<int> {
  @override
  int build() => 0;

  void changed() => state++;
}

final sessionRevisionProvider = NotifierProvider<SessionRevision, int>(
  SessionRevision.new,
);

class AppLocaleController extends Notifier<AppLocaleOption> {
  @override
  AppLocaleOption build() {
    try {
      return ref.watch(appPreferencesProvider).locale;
    } catch (_) {
      return AppLocaleOption.enKe;
    }
  }

  Future<void> setLocale(AppLocaleOption option) async {
    state = option;
    try {
      await ref.read(appPreferencesProvider).setLocale(option);
    } catch (_) {}
  }

  Future<void> toggle() => setLocale(
    state == AppLocaleOption.swKe ? AppLocaleOption.enKe : AppLocaleOption.swKe,
  );
}

final appLocaleProvider =
    NotifierProvider<AppLocaleController, AppLocaleOption>(
      AppLocaleController.new,
    );

final authSessionCoordinatorProvider = Provider<AuthSessionCoordinator>((ref) {
  return AuthSessionCoordinator(
    ref.watch(secureTokenStoreProvider),
    onSessionChanged: () {
      unawaited(SocialVideoPool.instance.clearSession());
      ref.read(sessionRevisionProvider.notifier).changed();
    },
  );
});

final sessionTokenRefresherProvider = Provider<SessionTokenRefresher>((ref) {
  return SessionTokenRefresher(
    sessions: ref.watch(authSessionCoordinatorProvider),
    refresh: ref.watch(authApiProvider).refresh,
  );
});

final safeDioProvider = Provider<Dio>((ref) {
  final tokens = ref.watch(secureTokenStoreProvider);
  final sessions = ref.watch(authSessionCoordinatorProvider);
  final refresher = ref.watch(sessionTokenRefresherProvider);
  final preferences = ref.watch(appPreferencesProvider).sharedPreferences;
  return SafeDio.create(
    tokens: tokens,
    sessions: sessions,
    refresh: ref.watch(authApiProvider).refresh,
    refresher: refresher,
    diagnostics: DiagnosticQueue(preferences),
    onSessionExpired: () async {
      // The coordinator already invalidated and published the transition.
    },
  );
});

final mediaTicketManagerProvider = Provider<MediaTicketManager>((ref) {
  final manager = MediaTicketManager(
    api: ref.watch(safeDioProvider),
    sessions: ref.watch(authSessionCoordinatorProvider),
  );
  ref.listen<int>(sessionRevisionProvider, (_, _) => manager.clear());
  ref.onDispose(manager.dispose);
  return manager;
});
