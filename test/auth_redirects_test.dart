import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ispilo_lite/core/system/app_runtime_status.dart';
import 'package:ispilo_lite/features/auth/auth_screens.dart';
import 'package:ispilo_lite/features/auth/data/auth_repository.dart';
import 'package:ispilo_lite/features/auth/login_screen.dart';
import 'package:ispilo_lite/features/auth/providers.dart';
import 'package:ispilo_lite/features/auth/verify_phone_screen.dart';
import 'package:ispilo_lite/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StaticRuntimeStatus extends AppRuntimeStatusController {
  @override
  AppRuntimeStatus build() => const AppRuntimeStatus(loaded: true);
}

class _FakeRedirectAuthRepo extends Fake implements AuthRepository {
  AuthFailure? signInFailure;
  String loginRole = 'customer';
  AuthFailure? registerFailure;
  AuthFailure? forgotFailure;
  AuthFailure? resendFailure;
  int resendCalls = 0;

  @override
  Future<AuthSession> signIn({
    required String identifier,
    required String password,
  }) async {
    if (signInFailure != null) throw signInFailure!;
    return AuthSession(role: loginRole);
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
    if (registerFailure != null) throw registerFailure!;
    return PendingOtp(
      userId: 'user-reg-1',
      phone: phone,
      expiresInSeconds: 600,
      registration: true,
      targetRole: targetRole,
      otpSent: true,
    );
  }

  @override
  Future<PendingOtp> resendOtp({
    required String userId,
    required String phone,
    required bool registration,
    String targetRole = 'customer',
  }) async {
    resendCalls++;
    if (resendFailure != null) throw resendFailure!;
    return PendingOtp(
      userId: 'user-verify-1',
      phone: phone,
      expiresInSeconds: 600,
      registration: registration,
      targetRole: targetRole,
      otpSent: true,
    );
  }

  @override
  Future<PendingOtp> forgotPassword(String phoneOrUsername) async {
    if (forgotFailure != null) throw forgotFailure!;
    return PendingOtp(
      userId: 'chal-1',
      phone: phoneOrUsername,
      expiresInSeconds: 600,
      registration: false,
      otpSent: true,
    );
  }
}

GoRouter _buildTestRouter({String initialLocation = '/sign-in'}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/sign-in',
        builder: (_, state) => LoginScreen(
          prefilledIdentifier: state.extra is String
              ? state.extra as String
              : null,
        ),
      ),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: '/verify-phone',
        builder: (_, state) => VerifyPhoneScreen(
          initialPhone: state.extra is String ? state.extra as String : null,
        ),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/sign-in/verify',
        builder: (_, state) =>
            OtpVerificationScreen(pending: state.extra as PendingOtp),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (_, state) =>
            ResetPasswordScreen(pending: state.extra as PendingOtp),
      ),
    ],
  );
}

void main() {
  for (final role in ['customer', 'isp', 'technician', 'admin']) {
    testWidgets('successful password login opens $role dashboard', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});

      tester.view.physicalSize = const Size(480, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakeRedirectAuthRepo()..loginRole = role;

      final destination = switch (role) {
        'admin' => '/admin',
        'isp' => '/isp',
        'technician' => '/technician',
        _ => '/',
      };

      final router = GoRouter(
        initialLocation: '/sign-in',
        routes: [
          GoRoute(path: '/sign-in', builder: (_, _) => const LoginScreen()),
          GoRoute(
            path: destination,
            builder: (_, _) => Scaffold(body: Text('$role dashboard')),
          ),
          GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
        ],
      );

      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(repo),
            hasSessionProvider.overrideWith((ref) async => true),
            sessionRoleProvider.overrideWith((ref) async => role),
            appRuntimeStatusProvider.overrideWith(_StaticRuntimeStatus.new),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), '0712345678');
      await tester.enterText(find.byType(TextFormField).at(1), 'Password123!');

      await tester.ensureVisible(find.text('Login'));
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();

      expect(find.text('$role dashboard'), findsOneWidget);
      expect(find.byType(RegisterScreen), findsNothing);
    });
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'login with unverified phone redirects to /verify-phone and displays OTP sent',
    (tester) async {
      tester.view.physicalSize = const Size(480, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakeRedirectAuthRepo()
        ..signInFailure = const AuthFailure(
          AuthFailureKind.phoneUnverified,
          statusCode: 403,
        );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(repo),
            appRuntimeStatusProvider.overrideWith(_StaticRuntimeStatus.new),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: _buildTestRouter(initialLocation: '/sign-in'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), '0712345678');
      await tester.enterText(find.byType(TextFormField).at(1), 'Password123!');
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();

      expect(find.byType(VerifyPhoneScreen), findsOneWidget);
      expect(repo.resendCalls, 1);
      expect(find.textContaining('OTP sent'), findsWidgets);
    },
  );

  testWidgets(
    'login with unregistered number redirects to /register with handoff',
    (tester) async {
      tester.view.physicalSize = const Size(480, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakeRedirectAuthRepo()
        ..signInFailure = const AuthFailure(
          AuthFailureKind.notFound,
          serverMessage: 'account not found; please register',
          statusCode: 404,
        );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(repo),
            appRuntimeStatusProvider.overrideWith(_StaticRuntimeStatus.new),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: _buildTestRouter(initialLocation: '/sign-in'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), '0799111222');
      await tester.enterText(find.byType(TextFormField).at(1), 'Password123!');
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();

      expect(find.byType(RegisterScreen), findsOneWidget);
      expect(find.textContaining('No account found'), findsOneWidget);
    },
  );

  testWidgets(
    'register with already-registered number jumps straight to /sign-in',
    (tester) async {
      tester.view.physicalSize = const Size(480, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakeRedirectAuthRepo()
        ..registerFailure = const AuthFailure(
          AuthFailureKind.alreadyExists,
          serverMessage: 'user already exists',
          statusCode: 409,
        );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(repo),
            appRuntimeStatusProvider.overrideWith(_StaticRuntimeStatus.new),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: _buildTestRouter(initialLocation: '/register'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Jane Kamau');
      await tester.enterText(find.byType(TextFormField).at(1), '712345678');
      await tester.enterText(find.byType(TextFormField).at(4), 'Password123!');
      await tester.ensureVisible(find.textContaining('Create Account'));
      await tester.tap(find.textContaining('Create Account'));
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.textContaining('already registered'), findsOneWidget);
    },
  );

  testWidgets(
    'forgot password shows error for unregistered number and OTP sent for registered number',
    (tester) async {
      tester.view.physicalSize = const Size(480, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakeRedirectAuthRepo()
        ..forgotFailure = const AuthFailure(
          AuthFailureKind.notFound,
          serverMessage:
              'This phone number or username is not registered in our system.',
          statusCode: 404,
        );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(repo),
            appRuntimeStatusProvider.overrideWith(_StaticRuntimeStatus.new),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: _buildTestRouter(initialLocation: '/forgot-password'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '0700000000');
      await tester.tap(find.text('Send Reset Code'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'This phone number or username is not registered in our system.',
        ),
        findsOneWidget,
      );

      // Now simulate registered number succeeding.
      repo.forgotFailure = null;
      await tester.tap(find.text('Send Reset Code'));
      await tester.pumpAndSettle();

      expect(find.byType(ResetPasswordScreen), findsOneWidget);
      expect(find.textContaining('OTP sent'), findsWidgets);
    },
  );
}
