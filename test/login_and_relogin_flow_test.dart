import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/core/system/app_runtime_status.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ispilo_lite/features/auth/auth_screens.dart';
import 'package:ispilo_lite/features/auth/data/auth_repository.dart';
import 'package:ispilo_lite/features/auth/login_screen.dart';
import 'package:ispilo_lite/features/auth/providers.dart';
import 'package:ispilo_lite/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StaticRuntimeStatus extends AppRuntimeStatusController {
  @override
  AppRuntimeStatus build() => const AppRuntimeStatus(loaded: true);
}

class _FakeFailingAuthRepo extends Fake implements AuthRepository {
  int callCount = 0;
  AuthFailure failureToThrow = const AuthFailure(
    AuthFailureKind.denied,
    serverMessage: 'invalid credentials',
  );

  @override
  Future<AuthSession> signIn({
    required String identifier,
    required String password,
  }) async {
    callCount++;
    throw failureToThrow;
  }

  @override
  Future<PendingOtp> register({
    required String name,
    required String phone,
    String? email,
    String? username,
    String? password,
    String targetRole = 'customer',
    String? county,
    String? town,
    String locale = 'en-KE',
    String? referralCode,
  }) async {
    throw const AuthFailure(
      AuthFailureKind.alreadyExists,
      serverMessage: 'user already exists',
      statusCode: 409,
    );
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('unified login screen renders sample layout with no role tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: LoginScreen())),
    );
    await tester.pumpAndSettle();

    // Zero role selectors/tabs
    expect(find.byType(TabBar), findsNothing);

    // 2 form fields for credentials
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Phone or Username'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);

    // Action buttons
    expect(find.text('Login'), findsOneWidget);
    expect(find.text('Keep browsing as guest'), findsOneWidget);
    expect(
      find.textContaining(RegExp(r'forgot password', caseSensitive: false)),
      findsOneWidget,
    );
    expect(find.text('Register'), findsOneWidget);

    // Remember-me control
    expect(find.text('Remember Me'), findsOneWidget);
  });

  testWidgets('prefilled identifier is placed into the login text field', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: LoginScreen(prefilledIdentifier: '+254712345678'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextFormField, '+254712345678'), findsOneWidget);
  });

  testWidgets('8 failed login attempts trigger 5-minute lockout countdown', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeRepo = _FakeFailingAuthRepo();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(fakeRepo)],
        child: MaterialApp(theme: AppTheme.light, home: const LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Fill credentials
    await tester.enterText(find.byType(TextFormField).at(0), '0712345678');
    await tester.enterText(find.byType(TextFormField).at(1), 'WrongPassword1');
    await tester.pump();

    // Trigger 8 failed attempts
    for (int i = 0; i < 8; i++) {
      await tester.ensureVisible(find.text('Login'));
      await tester.tap(find.text('Login'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(fakeRepo.callCount, 8);

    // Lockout alert banner must now be visible with timer
    expect(find.textContaining('Too many attempts.'), findsOneWidget);
    expect(find.textContaining('Wait 05:00'), findsOneWidget);

    // Form inputs and button disabled
    expect(find.text('Locked (05:00)'), findsOneWidget);

    for (final field in tester.widgetList<TextFormField>(
      find.byType(TextFormField),
    )) {
      expect(field.enabled, isFalse);
    }

    expect(fakeRepo.callCount, 8);
  });

  testWidgets('server 429 rate limit triggers immediate lockout countdown', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeRepo = _FakeFailingAuthRepo()
      ..failureToThrow = const AuthFailure(
        AuthFailureKind.rateLimited,
        retryAfterSeconds: 300,
        serverMessage: 'too many login attempts. Please wait 5 minutes before trying again.',
      );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(fakeRepo)],
        child: MaterialApp(theme: AppTheme.light, home: const LoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), '0712345678');
    await tester.enterText(find.byType(TextFormField).at(1), 'WrongPassword1');
    await tester.pump();

    await tester.ensureVisible(find.text('Login'));
    await tester.tap(find.text('Login'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Immediately locked out on 429
    expect(find.textContaining('Too many attempts.'), findsOneWidget);
    expect(find.textContaining('Wait 05:00'), findsOneWidget);
  });

  testWidgets(
    'registration screen provides log in fallback when user already exists',
    (tester) async {
      tester.view.physicalSize = const Size(420, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeRepo = _FakeFailingAuthRepo();

      final router = GoRouter(
        initialLocation: '/register',
        routes: [
          GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
          GoRoute(path: '/sign-in', builder: (_, _) => const LoginScreen()),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(fakeRepo),
            appRuntimeStatusProvider.overrideWith(_StaticRuntimeStatus.new),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter registration details
      await tester.enterText(find.byType(TextFormField).at(0), 'Jane Kamau');
      await tester.enterText(find.byType(TextFormField).at(1), '712345678');
      await tester.enterText(
        find.byType(TextFormField).at(4),
        'SecurePassword123',
      );
      await tester.pump();

      await tester.ensureVisible(find.textContaining('Create Account'));
      await tester.tap(find.textContaining('Create Account'));
      await tester.pumpAndSettle();

      // Verify Account already exists banner and Log in button appear
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.textContaining('already registered'), findsOneWidget);
    },
  );
}
