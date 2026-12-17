import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ispilo_lite/app/app_providers.dart';
import 'package:ispilo_lite/core/preferences/app_preferences.dart';
import 'package:ispilo_lite/core/security/secure_token_store.dart';
import 'package:ispilo_lite/features/auth/data/auth_repository.dart';
import 'package:ispilo_lite/features/auth/providers.dart';
import 'package:ispilo_lite/features/settings/providers.dart';
import 'package:ispilo_lite/features/settings/settings_screen.dart';
import 'package:ispilo_lite/theme/app_theme.dart';

class MemorySecureStore extends SecureTokenStore {
  TokenPair? pair = const TokenPair(
    accessToken: 'saved-access',
    refreshToken: 'saved-refresh',
    role: 'customer',
  );
  @override
  Future<TokenPair?> read() async => pair;
  @override
  Future<void> write(TokenPair tokens) async {
    pair = tokens;
  }

  @override
  Future<void> clear() async {
    pair = null;
  }
}

class FakeSignOutRepository extends AuthRepository {
  FakeSignOutRepository(this.store) : super(Dio(), store);
  final MemorySecureStore store;
  int calls = 0;
  @override
  Future<void> signOut() async {
    calls++;
    await store.clear();
  }
}

void main() {
  test(
    'customer session is restored across provider-container restarts',
    () async {
      final store = MemorySecureStore();
      final first = ProviderContainer(
        overrides: [secureTokenStoreProvider.overrideWithValue(store)],
      );
      expect(await first.read(hasSessionProvider.future), isTrue);
      first.dispose();
      final second = ProviderContainer(
        overrides: [secureTokenStoreProvider.overrideWithValue(store)],
      );
      addTearDown(second.dispose);
      expect(await second.read(hasSessionProvider.future), isTrue);
      expect(await second.read(sessionRoleProvider.future), 'customer');
    },
  );

  testWidgets('clear cache requires confirmation and signs out to register', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'cache.discovery.test': 'cached',
      'settings.app_lock': true,
    });
    final preferences = await AppPreferences.load();
    final store = MemorySecureStore();
    final auth = FakeSignOutRepository(store);
    final router = GoRouter(
      initialLocation: '/settings',
      routes: [
        GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
        GoRoute(
          path: '/register',
          builder: (_, _) => const Scaffold(body: Text('Register destination')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(preferences),
          secureTokenStoreProvider.overrideWithValue(store),
          authRepositoryProvider.overrideWithValue(auth),
          contentPagesProvider.overrideWith((_) async => const []),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Clear cache'), 400);
    await tester.ensureVisible(find.text('Clear cache'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear cache'));
    await tester.pumpAndSettle();
    expect(
      preferences.sharedPreferences.getString('cache.discovery.test'),
      'cached',
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.pair, isNotNull);
    expect(auth.calls, 0);
    await tester.tap(find.text('Clear cache'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Clear'));
    await tester.pumpAndSettle();
    expect(
      preferences.sharedPreferences.getString('cache.discovery.test'),
      isNull,
    );
    expect(auth.calls, 1);
    expect(store.pair, isNull);
    expect(preferences.appLockEnabled, isFalse);
    expect(find.text('Register destination'), findsOneWidget);
    expect(router.canPop(), isFalse);
  });

  testWidgets(
    'logout is underneath cache and only executes after confirmation',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await AppPreferences.load();
      final store = MemorySecureStore();
      final auth = FakeSignOutRepository(store);
      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
          GoRoute(
            path: '/register',
            builder: (_, _) =>
                const Scaffold(body: Text('Register destination')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(preferences),
            secureTokenStoreProvider.overrideWithValue(store),
            authRepositoryProvider.overrideWithValue(auth),
            contentPagesProvider.overrideWith((_) async => const []),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Log out'), 400);
      await tester.ensureVisible(find.text('Log out'));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Log out')).dy,
        greaterThan(tester.getTopLeft(find.text('Clear cache')).dy),
      );
      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();
      expect(auth.calls, 0);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(store.pair, isNotNull);
      await tester.tap(find.text('Log out'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
      await tester.pumpAndSettle();
      expect(auth.calls, 1);
      expect(store.pair, isNull);
      expect(find.text('Register destination'), findsOneWidget);
      expect(router.canPop(), isFalse);
    },
  );
}
