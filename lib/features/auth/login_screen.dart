import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/i18n/app_strings.dart';
import '../../core/security/input_validators.dart';
import '../profile/providers.dart';
import 'data/auth_repository.dart';
import 'providers.dart';
import 'widgets/auth_split_shell.dart';
import 'widgets/guest_browse_overlay.dart';

/// Unified sign-in screen using ISPilo's responsive TalkSasa-style split-screen
/// layout across desktop/web and mobile views.
///
/// Features:
/// - Shared [AuthSplitShell] preserving ISPilo's theme colors & dark hero panel.
/// - Automatic navigation to `/verify-phone` when signing in with an unverified
///   phone number (`AuthFailureKind.phoneUnverified`).
/// - Remember-me identifier persistence.
/// - 8-attempt limit and 5-minute security lockout with live countdown timer.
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
  static const _prefsRememberMeKey = 'auth.login_remember_me';
  static const _prefsSavedIdentifierKey = 'auth.login_saved_identifier';

  final _form = GlobalKey<FormState>();
  late final TextEditingController _identifier;
  final _password = TextEditingController();
  bool _obscure = true;
  bool _rememberMe = true;
  bool _busy = false;
  String? _error;
  bool _needsPhoneVerification = false;

  int _failedAttempts = 0;
  int _lockoutRemainingSeconds = 0;
  Timer? _lockoutTimer;

  bool get _isLockedOut => _lockoutRemainingSeconds > 0;

  @override
  void initState() {
    super.initState();
    final handoff = ref.read(authCredentialsHandoffProvider);
    final initialId =
        (widget.prefilledIdentifier != null &&
            widget.prefilledIdentifier!.trim().isNotEmpty)
        ? widget.prefilledIdentifier!.trim()
        : (handoff?.identifier ?? '');
    _identifier = TextEditingController(text: initialId);
    if (handoff != null && handoff.password.isNotEmpty) {
      _password.text = handoff.password;
    }
    _restoreState();
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _restoreState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final remember = prefs.getBool(_prefsRememberMeKey) ?? true;
      final savedId = prefs.getString(_prefsSavedIdentifierKey) ?? '';
      if (mounted) {
        setState(() {
          _rememberMe = remember;
          if (_identifier.text.trim().isEmpty &&
              remember &&
              savedId.isNotEmpty) {
            _identifier.text = savedId;
          }
        });
      }

      final lockoutUntilMs = prefs.getInt(_prefsLockoutUntilKey) ?? 0;
      final attempts = prefs.getInt(_prefsAttemptsKey) ?? 0;
      _failedAttempts = attempts;

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (lockoutUntilMs > nowMs) {
        final remaining = ((lockoutUntilMs - nowMs) / 1000).ceil();
        _startLockout(remaining);
      } else if (lockoutUntilMs > 0) {
        await prefs.remove(_prefsLockoutUntilKey);
        await prefs.remove(_prefsAttemptsKey);
        _failedAttempts = 0;
      }
    } catch (_) {
      // Graceful fallback if SharedPreferences is unavailable
    }
  }

  Future<void> _persistRememberMe(String identifier) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefsRememberMeKey, _rememberMe);
      if (_rememberMe && identifier.trim().isNotEmpty) {
        await prefs.setString(_prefsSavedIdentifierKey, identifier.trim());
      } else {
        await prefs.remove(_prefsSavedIdentifierKey);
      }
    } catch (_) {}
  }

  void _startLockout(int seconds) {
    _lockoutTimer?.cancel();
    setState(() {
      _lockoutRemainingSeconds = seconds;
      _error = null;
      _needsPhoneVerification = false;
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
        setState(() => _lockoutRemainingSeconds--);
      }
    });
  }

  Future<void> _persistLockout(int seconds) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final untilMs = DateTime.now().millisecondsSinceEpoch + (seconds * 1000);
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

  void _openVerifyPhone([String? rawIdentifier]) {
    final raw = (rawIdentifier ?? _identifier.text).trim();
    final normalized = AppValidators.normalizeKenyanPhone(raw);
    ref
        .read(authCredentialsHandoffProvider.notifier)
        .save(identifier: normalized ?? raw, password: _password.text);
    context.push('/verify-phone', extra: normalized ?? raw);
  }

  Future<void> _signIn() async {
    if (_isLockedOut || _busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _needsPhoneVerification = false;
    });

    final input = _identifier.text.trim();
    final normalizedId = AppValidators.normalizeKenyanPhone(input) ?? input;

    try {
      final session = await ref
          .read(authRepositoryProvider)
          .signIn(identifier: normalizedId, password: _password.text);

      if (!mounted) return;

      final hasSession = await ref.read(hasSessionProvider.future);

      if (!mounted) return;

      if (!hasSession) {
        setState(() {
          _error = 'Unable to establish your session. Please try again.';
        });
        return;
      }

      ref.invalidate(hasSessionProvider);
      ref.invalidate(sessionRoleProvider);
      await ref.read(hasSessionProvider.future);
      await ref.read(sessionRoleProvider.future);

      if (!mounted) return;

      ref.invalidate(currentProfileProvider);

      _failedAttempts = 0;
      await _clearPersistedLockout();
      await _persistRememberMe(input);

      if (!mounted) return;

      TextInput.finishAutofillContext(shouldSave: true);

      ref.read(authCredentialsHandoffProvider.notifier).clear();
      ref.read(registerDraftProvider.notifier).clear();

      final next = ref.read(authContinuationProvider.notifier).take();

      final destination = Uri.tryParse(next);
      final validNext =
          destination != null &&
          next.startsWith('/') &&
          !next.startsWith('//') &&
          !destination.hasAuthority &&
          !destination.hasScheme &&
          !const {
            '/register',
            '/sign-in',
            '/verify-phone',
            '/forgot-password',
            '/reset-password',
          }.contains(destination.path) &&
          !destination.path.startsWith('/sign-in/');

      context.go(
        validNext
            ? next
            : switch (session.role.toLowerCase()) {
                'admin' => '/admin',
                'technician' => '/technician',
                'isp' => '/isp',
                _ => '/',
              },
      );
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      if (failure.kind == AuthFailureKind.phoneUnverified) {
        // Immediately redirect to verify-phone screen without showing an error
        // message on the login page or counting as a failed password attempt.
        setState(() {
          _error = null;
          _needsPhoneVerification = false;
        });
        _openVerifyPhone(normalizedId);
        return;
      }
      if (failure.kind == AuthFailureKind.notFound) {
        // Account does not exist yet — jump straight to registration with the
        // entered identifier and password prefilled.
        ref
            .read(authCredentialsHandoffProvider.notifier)
            .save(identifier: normalizedId, password: _password.text);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No account found with those details. Please register.',
            ),
          ),
        );
        context.go('/register');
        return;
      }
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
    final strings = ref.strings;

    return AuthSplitShell(
      cardTitle: 'ISPILO',
      cardMaxWidth: 420,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'New on our platform? ',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 13.5,
                ),
              ),
              GestureDetector(
                onTap: _busy
                    ? null
                    : () {
                        ref
                            .read(authCredentialsHandoffProvider.notifier)
                            .save(
                              identifier: _identifier.text.trim(),
                              password: _password.text,
                            );
                        context.push('/register');
                      },
                child: Text(
                  'Register',
                  style: TextStyle(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: scheme.primary,
            ),
            onPressed: _busy
                ? null
                : () => continueBrowsingAsGuest(
                    context,
                    ref,
                    next: ref.read(authContinuationProvider.notifier).peek(),
                    alreadyOnSignIn: true,
                  ),
            icon: Icon(Icons.explore_outlined, size: 17, color: scheme.primary),
            label: Text(
              'Keep browsing as guest',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: scheme.primary,
                decoration: TextDecoration.underline,
                decorationColor: scheme.primary,
              ),
            ),
          ),
        ],
      ),
      child: AutofillGroup(
        key: const ValueKey('ispilo-login-autofill'),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_isLockedOut) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: scheme.error.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lock_clock_outlined,
                        color: scheme.onErrorContainer,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Too many attempts. Wait ${_formatTimer(_lockoutRemainingSeconds)} before trying again.',
                          style: TextStyle(
                            color: scheme.onErrorContainer,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ] else if (_error != null) ...[
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: _needsPhoneVerification
                          ? scheme.primaryContainer.withValues(alpha: 0.7)
                          : scheme.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _error!,
                          style: TextStyle(
                            color: _needsPhoneVerification
                                ? scheme.onPrimaryContainer
                                : scheme.onErrorContainer,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (_needsPhoneVerification) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                              ),
                              onPressed: () => _openVerifyPhone(),
                              icon: const Icon(
                                Icons.verified_user_outlined,
                                size: 16,
                              ),
                              label: const Text('Verify phone now'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // PHONE OR USERNAME
              const AuthFieldLabel(label: 'Phone or Username'),
              TextFormField(
                controller: _identifier,
                enabled: !_busy && !_isLockedOut,
                keyboardType: TextInputType.text,
                autofillHints: const [
                  AutofillHints.username,
                  AutofillHints.telephoneNumber,
                ],
                textInputAction: TextInputAction.next,
                autocorrect: false,
                enableSuggestions: false,
                style: const TextStyle(fontSize: 14.5),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter your phone number or username'
                    : null,
                onChanged: (_) {
                  if (_error != null || _needsPhoneVerification) {
                    setState(() {
                      _error = null;
                      _needsPhoneVerification = false;
                    });
                  }
                },
                decoration: authInputDecoration(
                  context,
                  hintText: '0712 345 678 or username',
                  prefixIcon: Icons.phone_outlined,
                ),
              ),
              const SizedBox(height: 16),

              // PASSWORD + RIGHT-ALIGNED FORGOT PASSWORD
              AuthFieldLabel(
                label: 'Password',
                trailing: GestureDetector(
                  onTap: _busy || _isLockedOut
                      ? null
                      : () {
                          final raw = _identifier.text.trim();
                          if (raw.isNotEmpty) {
                            ref
                                .read(forgotPasswordDraftProvider.notifier)
                                .save(raw);
                          }
                          context.push('/forgot-password');
                        },
                  child: Text(
                    strings.forgotPassword,
                    style: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
              TextFormField(
                controller: _password,
                enabled: !_busy && !_isLockedOut,
                obscureText: _obscure,
                keyboardType: TextInputType.visiblePassword,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onFieldSubmitted: (_) => _signIn(),
                style: const TextStyle(fontSize: 14.5),
                validator: (value) => value == null || value.isEmpty
                    ? 'Enter your password'
                    : null,
                decoration: authInputDecoration(
                  context,
                  hintText: '••••••••',
                  prefixIcon: Icons.lock_outline_rounded,
                  suffixIcon: IconButton(
                    tooltip: _obscure ? 'Show password' : 'Hide password',
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 19,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // REMEMBER ME ROW
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: _busy || _isLockedOut
                    ? null
                    : () => setState(() => _rememberMe = !_rememberMe),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: Checkbox(
                          value: _rememberMe,
                          onChanged: _busy || _isLockedOut
                              ? null
                              : (v) => setState(() => _rememberMe = v ?? true),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Remember Me',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // PRIMARY LOGIN BUTTON
              AuthGradientButton(
                label: _isLockedOut
                    ? 'Locked (${_formatTimer(_lockoutRemainingSeconds)})'
                    : 'Login',
                loadingLabel: strings.signingIn,
                isLoading: _busy,
                disabled: _isLockedOut,
                trailingIcon: _isLockedOut ? null : Icons.arrow_forward_rounded,
                onPressed: _signIn,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
