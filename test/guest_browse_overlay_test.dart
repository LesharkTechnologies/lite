import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ispilo_lite/app/app_providers.dart';
import 'package:ispilo_lite/core/preferences/app_preferences.dart';
import 'package:ispilo_lite/features/auth/login_screen.dart';
import 'package:ispilo_lite/features/auth/providers.dart';
import 'package:ispilo_lite/features/auth/widgets/guest_browse_overlay.dart';
import 'package:ispilo_lite/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('native guest button shows our overlay and continues in app', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await AppPreferences.load();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: '/sign-in',
      routes: [
        GoRoute(path: '/sign-in', builder: (_, _) => const LoginScreen()),
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Guest home ready')),
        ),
        GoRoute(
          path: '/register',
          builder: (_, _) => const Scaffold(body: Text('Register screen')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(preferences),
          hasSessionProvider.overrideWith((ref) async => false),
          sessionRoleProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Keep browsing as guest'));
    await tester.tap(find.text('Keep browsing as guest'));
    await tester.pumpAndSettle();

    expect(find.text('Browse as a guest'), findsOneWidget);
    expect(find.text('Continue in app'), findsOneWidget);
    expect(find.textContaining('Open in '), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);

    await tester.tap(find.text('Continue in app'));
    await tester.pumpAndSettle();

    expect(find.text('Guest home ready'), findsOneWidget);
    expect(find.text('Browse as a guest'), findsNothing);
  });

  testWidgets('overlay create account routes to registration', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await AppPreferences.load();
    final router = GoRouter(
      initialLocation: '/sign-in',
      routes: [
        GoRoute(path: '/sign-in', builder: (_, _) => const LoginScreen()),
        GoRoute(
          path: '/register',
          builder: (_, _) => const Scaffold(body: Text('Register screen')),
        ),
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Guest home ready')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(preferences),
          hasSessionProvider.overrideWith((ref) async => false),
          sessionRoleProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Keep browsing as guest'));
    await tester.tap(find.text('Keep browsing as guest'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('Register screen'), findsOneWidget);
  });

  test('browser link keeps the public destination on the public site', () {
    final root = guestBrowserUri('/');
    expect(root.scheme, 'https');
    expect(root.host, 'ispilo.co.ke');
    expect(root.path, '/');

    final post = guestBrowserUri('/social/posts/p-1?ref=share');
    expect(post.host, 'ispilo.co.ke');
    expect(post.path, '/social/posts/p-1');
    expect(post.query, 'ref=share');
  });

  testWidgets('guest write gate shows our overlay and keeps the item target', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await AppPreferences.load();
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const _PromptHarness()),
        GoRoute(
          path: '/sign-in',
          builder: (_, state) => Scaffold(
            body: Text(
              'Sign in page ${state.uri.queryParameters['next'] ?? ''}',
            ),
          ),
        ),
        GoRoute(
          path: '/register',
          builder: (_, _) => const Scaffold(body: Text('Register page')),
        ),
        GoRoute(
          path: '/allowed',
          builder: (_, _) =>
              const Scaffold(body: Text('Signed-in action page')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(preferences),
          hasSessionProvider.overrideWith((ref) async => false),
          sessionRoleProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Like post'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to continue'), findsOneWidget);
    expect(
      find.text('Sign in to like this post and return to it.'),
      findsOneWidget,
    );
    expect(find.text('Phone verified'), findsOneWidget);

    await tester.tap(find.text('Keep browsing'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to continue'), findsNothing);
    expect(find.text('Like post'), findsOneWidget);

    await tester.tap(find.text('Like post'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in page /social/posts/p1'), findsOneWidget);
  });

  testWidgets('signed-in writes continue without the guest overlay', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await AppPreferences.load();
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const _PromptHarness()),
        GoRoute(
          path: '/allowed',
          builder: (_, _) =>
              const Scaffold(body: Text('Signed-in action page')),
        ),
        GoRoute(
          path: '/sign-in',
          builder: (_, _) => const Scaffold(body: Text('Sign in page')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(preferences),
          hasSessionProvider.overrideWith((ref) async => true),
          sessionRoleProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Like post'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to continue'), findsNothing);
    expect(find.text('Signed-in action page'), findsOneWidget);
  });
}

class _PromptHarness extends ConsumerWidget {
  const _PromptHarness();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () async {
            final allowed = await requireSignedIn(
              context,
              ref,
              next: '/social/posts/p1',
              reason: 'Sign in to like this post and return to it.',
            );
            if (allowed && context.mounted) context.go('/allowed');
          },
          child: const Text('Like post'),
        ),
      ),
    );
  }
}
