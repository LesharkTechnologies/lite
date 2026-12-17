import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/i18n/app_strings.dart';
import '../../core/security/input_validators.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/theme_mode_toggle_button.dart';
import '../../widgets/soft_surface.dart';
import '../profile/providers.dart';
import 'data/auth_repository.dart';
import 'providers.dart';
import 'widgets/auth_submit_button.dart';

/// Single unified sign-in screen matching `sample/login.jpg`.
///
/// Features:
/// - Exact visual layout from `sample/login.jpg` (pill inputs with icon badges,
///   headline typography, central hero illustration with carousel indicator dots,
///   right-aligned forgot password, full-width forward-arrow primary button,
///   "Or" divider, and guest browsing fallback).
/// - Zero role selection: The backend response and session role determine
///   the workspace automatically (`/technician`, `/isp`, or `/`).
/// - 8-attempt limit and 5-minute security lockout with a live countdown timer.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.prefilledIdentifier});

  final String? prefilledIdentifier;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static const _maxAttempts = 8;
  static const _lockoutSeconds = 300; // 5 minutes
  static const _prefsLockoutUntilKey = 'auth.login_lockout_until';
  static const _prefsAttemptsKey = 'auth.login_failed_attempts';

  final _form = GlobalKey<FormState>();
  late final TextEditingController _identifier;
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  int _failedAttempts = 0;
  int _lockoutRemainingSeconds = 0;
  Timer? _lockoutTimer;

  bool get _isLockedOut => _lockoutRemainingSeconds > 0;

  @override
  void initState() {
    super.initState();
    final handoff = ref.read(authCredentialsHandoffProvider);
    final initialId = (widget.prefilledIdentifier != null &&
            widget.prefilledIdentifier!.trim().isNotEmpty)
        ? widget.prefilledIdentifier!.trim()
        : (handoff?.identifier ?? '');
    _identifier = TextEditingController(text: initialId);
    if (handoff != null && handoff.password.isNotEmpty) {
      _password.text = handoff.password;
    }
    _restoreLockoutState();
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _restoreLockoutState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lockoutUntilMs = prefs.getInt(_prefsLockoutUntilKey) ?? 0;
      final attempts = prefs.getInt(_prefsAttemptsKey) ?? 0;
      _failedAttempts = attempts;

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (lockoutUntilMs > nowMs) {
        final remaining = ((lockoutUntilMs - nowMs) / 1000).ceil();
        _startLockout(remaining);
      } else if (lockoutUntilMs > 0) {
        // Expired lockout
        await prefs.remove(_prefsLockoutUntilKey);
        await prefs.remove(_prefsAttemptsKey);
        _failedAttempts = 0;
      }
    } catch (_) {
      // Graceful fallback if SharedPreferences is unavailable
    }
  }

  void _startLockout(int seconds) {
    _lockoutTimer?.cancel();
    setState(() {
      _lockoutRemainingSeconds = seconds;
      _error = null;
    });

    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_lockoutRemainingSeconds <= 1) {
        timer.cancel();
        setState(() {
          _lockoutRemainingSeconds = 0;
          _failedAttempts = 0;
        });
        _clearPersistedLockout();
      } else {
        setState(() {
          _lockoutRemainingSeconds--;
        });
      }
    });
  }

  Future<void> _persistLockout(int seconds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final untilMs =
          DateTime.now().millisecondsSinceEpoch + (seconds * 1000);
      await prefs.setInt(_prefsLockoutUntilKey, untilMs);
      await prefs.setInt(_prefsAttemptsKey, _failedAttempts);
    } catch (_) {}
  }

  Future<void> _clearPersistedLockout() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsLockoutUntilKey);
      await prefs.remove(_prefsAttemptsKey);
    } catch (_) {}
  }

  String _formatTimer(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _signIn() async {
    if (_isLockedOut || _busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final input = _identifier.text.trim();
      final session = await ref
          .read(authRepositoryProvider)
          .signIn(
            identifier: AppValidators.normalizeKenyanPhone(input) ?? input,
            password: _password.text,
          );

      // Reset lockout and failed attempts upon successful login
      _failedAttempts = 0;
      await _clearPersistedLockout();
      ref.read(authCredentialsHandoffProvider.notifier).clear();
      ref.read(registerDraftProvider.notifier).clear();

      if (!mounted) return;
      ref.invalidate(hasSessionProvider);
      await ref.read(hasSessionProvider.future);
      if (!mounted) return;
      ref.invalidate(sessionRoleProvider);
      ref.invalidate(currentProfileProvider);
      final next = ref.read(authContinuationProvider.notifier).take();

      // System determines screen navigation from authenticated role
      context.go(switch (session.role.toLowerCase()) {
        'technician' => '/technician',
        'isp' => '/isp',
        _ => next,
      });
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      if (failure.kind == AuthFailureKind.rateLimited) {
        final wait = failure.retryAfterSeconds ?? _lockoutSeconds;
        await _persistLockout(wait);
        _startLockout(wait);
      } else {
        _failedAttempts++;
        if (_failedAttempts >= _maxAttempts) {
          await _persistLockout(_lockoutSeconds);
          _startLockout(_lockoutSeconds);
        } else {
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setInt(_prefsAttemptsKey, _failedAttempts);
          } catch (_) {}
          final remaining = _maxAttempts - _failedAttempts;
          setState(() {
            _error = remaining <= 3
                ? '${failure.safeMessage} ($remaining attempts remaining before 5-minute lockout)'
                : failure.safeMessage;
          });
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brandGreen = scheme.primary;
    final strings = ref.strings;

    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SoftSurface(
                radius: 36,
                padding: EdgeInsets.symmetric(
                  horizontal: MediaQuery.sizeOf(context).width < 380 ? 20 : 28,
                  vertical: 28,
                ),
                child: AutofillGroup(
                  child: Form(
                    key: _form,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // BRAND HEADER (Matches BiteBox style in sample/login.jpg)
                        Row(
                          children: [
                            const BrandMark(size: 40),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Ispilo',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  color: brandGreen,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            const LanguageToggleButton(),
                            const SizedBox(width: 4),
                            const ThemeModeToggleButton(),
                          ],
                        ),
                        const SizedBox(height: 24),

                        // HEADLINE WITH ACCENT (Let's get you better connected)
                        RichText(
                          text: TextSpan(
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: 27,
                              height: 1.2,
                              color: scheme.onSurface,
                            ),
                            children: [
                              const TextSpan(text: "Let's get you\n"),
                              TextSpan(
                                text: 'better connected',
                                style: TextStyle(color: brandGreen),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),

                        // GREEN ACCENT LINE
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            width: 38,
                            height: 4,
                            decoration: BoxDecoration(
                              color: brandGreen,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // SUBTITLE
                        Text(
                          strings.signInTitle,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 20),

                        // HERO ILLUSTRATION WITH 3 CAROUSEL DOTS (sample/login.jpg)
                        const _SampleHeroBadge(),
                        const SizedBox(height: 20),

                        // LOCKOUT ALERT BANNER (Active after 8 attempts or 429)
                        if (_isLockedOut) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.errorContainer.withValues(alpha: 0.8),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: scheme.error.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.lock_clock_outlined,
                                  color: scheme.onErrorContainer,
                                  size: 24,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Login attempts exceeded',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: scheme.onErrorContainer,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'For account security, please wait ${_formatTimer(_lockoutRemainingSeconds)} before trying again.',
                                        style: TextStyle(
                                          color: scheme.onErrorContainer,
                                          fontSize: 13,
                                          height: 1.3,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                        ] else if (_error != null) ...[
                          Semantics(
                            liveRegion: true,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.errorContainer,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                _error!,
                                style: TextStyle(
                                  color: scheme.onErrorContainer,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                        ],

                        // FIELD 1: PHONE OR USERNAME (Pill card with rounded icon badge)
                        Container(
                          decoration: BoxDecoration(
                            color: scheme.surface,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: scheme.outlineVariant.withValues(alpha: 0.6),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: TextFormField(
                            controller: _identifier,
                            enabled: !_busy && !_isLockedOut,
                            autofillHints: const [AutofillHints.username],
                            textInputAction: TextInputAction.next,
                            autocorrect: false,
                            style: const TextStyle(fontSize: 15),
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                    ? 'Enter your phone number or username'
                                    : null,
                            decoration: InputDecoration(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 15,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              errorBorder: InputBorder.none,
                              focusedErrorBorder: InputBorder.none,
                              hintText: 'Phone number or username',
                              hintStyle: TextStyle(
                                color: scheme.onSurfaceVariant.withValues(
                                  alpha: 0.8,
                                ),
                                fontSize: 14,
                              ),
                              prefixIcon: Padding(
                                padding: const EdgeInsets.only(
                                  left: 8,
                                  right: 12,
                                  top: 4,
                                  bottom: 4,
                                ),
                                child: Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: brandGreen.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    Icons.phone_outlined,
                                    color: brandGreen,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // FIELD 2: PASSWORD (Pill card with lock badge and eye toggle)
                        Container(
                          decoration: BoxDecoration(
                            color: scheme.surface,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: scheme.outlineVariant.withValues(alpha: 0.6),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: TextFormField(
                            controller: _password,
                            enabled: !_busy && !_isLockedOut,
                            obscureText: _obscure,
                            autofillHints: const [AutofillHints.password],
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _signIn(),
                            style: const TextStyle(fontSize: 15),
                            validator: (value) =>
                                value == null || value.isEmpty
                                    ? 'Enter your password'
                                    : null,
                            decoration: InputDecoration(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 15,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              errorBorder: InputBorder.none,
                              focusedErrorBorder: InputBorder.none,
                              hintText: 'Password',
                              hintStyle: TextStyle(
                                color: scheme.onSurfaceVariant.withValues(
                                  alpha: 0.8,
                                ),
                                fontSize: 14,
                              ),
                              prefixIcon: Padding(
                                padding: const EdgeInsets.only(
                                  left: 8,
                                  right: 12,
                                  top: 4,
                                  bottom: 4,
                                ),
                                child: Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: brandGreen.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    Icons.lock_outline_rounded,
                                    color: brandGreen,
                                    size: 20,
                                  ),
                                ),
                              ),
                              suffixIcon: IconButton(
                                tooltip: _obscure
                                    ? 'Show password'
                                    : 'Hide password',
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: brandGreen,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),

                        // FORGOT PASSWORD LINK (Right aligned)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                            ),
                            onPressed: _busy || _isLockedOut
                                ? null
                                : () => context.push('/forgot-password'),
                            child: Text(
                              strings.forgotPassword,
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // PRIMARY BUTTON: "Log in  →" (fades & spins while submitting)
                        AuthSubmitButton(
                          height: 52,
                          borderRadius: 26,
                          backgroundColor: brandGreen,
                          foregroundColor: scheme.onPrimary,
                          label: _isLockedOut
                              ? 'Locked (${_formatTimer(_lockoutRemainingSeconds)})'
                              : strings.loginButton,
                          loadingLabel: strings.signingIn,
                          isLoading: _busy,
                          disabled: _isLockedOut,
                          trailingIcon: _isLockedOut
                              ? null
                              : Icons.arrow_forward_rounded,
                          onPressed: _signIn,
                        ),
                        const SizedBox(height: 20),

                        // "Or" DIVIDER
                        Row(
                          children: [
                            Expanded(
                              child: Divider(
                                color: scheme.outlineVariant.withValues(
                                  alpha: 0.7,
                                ),
                                thickness: 1,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Text(
                                'Or',
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Divider(
                                color: scheme.outlineVariant.withValues(
                                  alpha: 0.7,
                                ),
                                thickness: 1,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // SECONDARY GUEST ACTION (Explore / Keep browsing as guest)
                        SizedBox(
                          height: 50,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: scheme.surface,
                              foregroundColor: scheme.onSurface,
                              side: BorderSide(
                                color: scheme.outlineVariant.withValues(
                                  alpha: 0.7,
                                ),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(25),
                              ),
                            ),
                            onPressed: _busy ? null : () => context.go('/'),
                            icon: Icon(
                              Icons.explore_outlined,
                              color: brandGreen,
                              size: 20,
                            ),
                            label: const Text(
                              'Keep browsing as a guest',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),

                        // BOTTOM ACCOUNT SWITCH LINK
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              "Don't have an account? ",
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 14,
                              ),
                            ),
                            GestureDetector(
                              onTap: _busy
                                  ? null
                                  : () {
                                      ref
                                          .read(
                                            authCredentialsHandoffProvider
                                                .notifier,
                                          )
                                          .save(
                                            identifier: _identifier.text.trim(),
                                            password: _password.text,
                                          );
                                      context.push('/register');
                                    },
                              child: Text(
                                'Create account',
                                style: TextStyle(
                                  color: brandGreen,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Central hero badge matching the illustration & 3-dot carousel in `sample/login.jpg`.
class _SampleHeroBadge extends StatelessWidget {
  const _SampleHeroBadge();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final brandGreen = scheme.primary;

    return Column(
      children: [
        // Illustrative connectivity badge with soft shadow
        Container(
          height: 94,
          width: 130,
          decoration: BoxDecoration(
            color: brandGreen.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: brandGreen.withValues(alpha: 0.15),
              width: 1.2,
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                top: 14,
                right: 18,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: brandGreen.withValues(alpha: 0.4),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Positioned(
                bottom: 14,
                left: 18,
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: brandGreen.withValues(alpha: 0.3),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Transform.rotate(
                angle: -0.06,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.brightness == Brightness.dark
                        ? scheme.surfaceContainerHigh
                        : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: theme.brightness == Brightness.dark
                            ? Colors.black.withValues(alpha: 0.28)
                            : scheme.shadow.withValues(alpha: 0.08),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.router_rounded,
                    size: 38,
                    color: brandGreen,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Tagline & Subtitle (from sample/login.jpg)
        Text(
          'Fast internet, verified experts',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleSmall?.copyWith(
            color: brandGreen,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          'ISPs, technicians & internet in one tap',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 10),

        // 3 CAROUSEL INDICATOR DOTS (● ○ ○)
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 14,
              height: 6,
              decoration: BoxDecoration(
                color: brandGreen,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 5),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: brandGreen.withValues(alpha: 0.25),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: brandGreen.withValues(alpha: 0.25),
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
