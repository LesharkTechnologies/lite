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
    expect(find.text('Phone number or username'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);

    // Action buttons
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Keep browsing as a guest'), findsOneWidget);
    expect(find.text('Forgot password ?'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);

    // Illustration badge tagline
    expect(find.text('Fast internet, verified experts'), findsOneWidget);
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
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Phone number or username'),
      '0712345678',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'WrongPassword1',
    );
    await tester.pump();

    // Trigger 8 failed attempts
    for (int i = 0; i < 8; i++) {
      await tester.ensureVisible(find.text('Log in'));
      await tester.tap(find.text('Log in'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(fakeRepo.callCount, 8);

    // Lockout alert banner must now be visible with timer
    expect(find.text('Login attempts exceeded'), findsOneWidget);
    expect(find.textContaining('wait 05:00'), findsOneWidget);

    // Form inputs and button disabled
    final loginButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Locked (05:00)'),
    );
    expect(loginButton.onPressed, isNull);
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

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Phone number or username'),
      '0712345678',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'WrongPassword1',
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Log in'));
    await tester.tap(find.text('Log in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Immediately locked out on 429
    expect(find.text('Login attempts exceeded'), findsOneWidget);
    expect(find.textContaining('wait 05:00'), findsOneWidget);
  });

  testWidgets(
    'registration screen provides log in fallback when user already exists',
    (tester) async {
      tester.view.physicalSize = const Size(420, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeRepo = _FakeFailingAuthRepo();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(fakeRepo),
            appRuntimeStatusProvider.overrideWith(_StaticRuntimeStatus.new),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const RegisterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter registration details
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full Name'),
        'Jane Kamau',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Mobile number (receives SMS code)'),
        '712345678',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'SecurePassword123',
      );
      await tester.pump();

      await tester.ensureVisible(find.text('Create Account & Verify Phone'));
      await tester.tap(find.text('Create Account & Verify Phone'));
      await tester.pumpAndSettle();

      // Verify Account already exists banner and Log in button appear
      expect(find.text('Account already exists'), findsOneWidget);
      expect(find.text('Log in with your password'), findsOneWidget);
    },
  );
}
