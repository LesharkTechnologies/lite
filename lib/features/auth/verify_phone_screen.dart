import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sms_autofill/sms_autofill.dart';

import '../../core/security/input_validators.dart';
import '../../theme/app_tokens.dart';
import '../profile/providers.dart';
import 'data/auth_repository.dart';
import 'providers.dart';
import 'widgets/auth_split_shell.dart';

/// Dedicated screen shown when a user tries to sign in with an unverified phone
/// number (`/verify-phone`).
///
/// Allows the user to:
/// - View or edit their phone number right in place.
/// - Send or resend a 6-digit SMS verification code (with cooldown timer).
/// - Enter the code to verify and sign straight into their workspace.
class VerifyPhoneScreen extends ConsumerStatefulWidget {
  const VerifyPhoneScreen({super.key, this.initialPhone});

  final String? initialPhone;

  @override
  ConsumerState<VerifyPhoneScreen> createState() => _VerifyPhoneScreenState();
}

class _VerifyPhoneScreenState extends ConsumerState<VerifyPhoneScreen>
    with CodeAutoFill {
  late final TextEditingController _phoneCtrl;
  final _codeCtrl = TextEditingController();
  Timer? _timer;

  String? _userId;
  bool _editingPhone = false;
  bool _codeSent = false;
  bool _sending = false;
  bool _verifying = false;
  bool _alreadyVerified = false;
  int _expiresLeft = 0;
  int _resendCooldown = 0;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialPhone?.trim() ?? '';
    _phoneCtrl = TextEditingController(text: initial);
    listenForCode();

    final normalized = AppValidators.normalizeKenyanPhone(initial);
    if (normalized == null) {
      _editingPhone = true;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _sendCode(autoTriggered: true);
      });
    }
  }

  @override
  void codeUpdated() {
    final digits = code?.replaceAll(RegExp(r'\D'), '') ?? '';
    if (digits.length < 6 || !mounted) return;
    final value = digits.substring(0, 6);
    _codeCtrl.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    if (_userId != null && _userId!.isNotEmpty) {
      _verifyCode();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    cancel();
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        _timer?.cancel();
        return;
      }
      if (_expiresLeft <= 0 && _resendCooldown <= 0) {
        _timer?.cancel();
        return;
      }
      setState(() {
        if (_expiresLeft > 0) _expiresLeft--;
        if (_resendCooldown > 0) _resendCooldown--;
      });
    });
  }

  Future<void> _sendCode({bool autoTriggered = false}) async {
    if (_sending || _verifying || _resendCooldown > 0) return;
    final normalized = AppValidators.normalizeKenyanPhone(_phoneCtrl.text);
    if (normalized == null) {
      setState(() {
        _editingPhone = true;
        _error = 'Enter a valid Kenyan mobile number (e.g. 0712345678).';
      });
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
      _notice = null;
      _alreadyVerified = false;
    });

    try {
      final pending = await ref.read(authRepositoryProvider).resendOtp(
            userId: '',
            phone: normalized,
            registration: true,
          );
      if (!mounted) return;
      setState(() {
        _userId = pending.userId;
        _phoneCtrl.text = normalized;
        _editingPhone = false;
        _codeSent = true;
        _expiresLeft = pending.expiresInSeconds.clamp(0, 600);
        _resendCooldown = 30;
        _notice =
            'OTP sent to ${_maskPhone(normalized)}. Enter the 6-digit code below.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('OTP sent to ${_maskPhone(normalized)}')),
      );
      _startTicker();
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      if (failure.statusCode == 409) {
        setState(() {
          _alreadyVerified = true;
          _notice =
              'This phone number is already verified. You can sign in now.';
        });
        return;
      }
      setState(() {
        _error = autoTriggered
            ? 'Tap "Send code" below to receive a 6-digit SMS code.'
            : failure.safeMessage;
        if (failure.kind == AuthFailureKind.rateLimited &&
            failure.retryAfterSeconds != null) {
          _resendCooldown = failure.retryAfterSeconds!.clamp(5, 300);
          _startTicker();
        }
      });
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _verifyCode() async {
    if (_verifying || _sending) return;
    if (_userId == null || _userId!.isEmpty) {
      setState(() => _error = 'Tap "Send code" first to get your SMS code.');
      return;
    }
    if (AppValidators.otp(_codeCtrl.text) != null) {
      setState(() => _error = 'Enter the 6-digit verification code.');
      return;
    }

    setState(() {
      _verifying = true;
      _error = null;
      _notice = null;
    });

    try {
      final session = await ref.read(authRepositoryProvider).verifyOtp(
            userId: _userId!,
            code: _codeCtrl.text.trim(),
          );
      ref.read(authCredentialsHandoffProvider.notifier).clear();
      ref.read(registerDraftProvider.notifier).clear();
      ref.invalidate(hasSessionProvider);
      await ref.read(hasSessionProvider.future);
      ref.invalidate(sessionRoleProvider);
      ref.invalidate(currentProfileProvider);
      if (!mounted) return;
      final next = ref.read(authContinuationProvider.notifier).take();
      context.go(switch (session.role.toLowerCase()) {
        'technician' => '/technician',
        'isp' => '/isp',
        _ => next,
      });
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.safeMessage);
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  String get _formattedExpiry {
    final m = (_expiresLeft ~/ 60).toString().padLeft(2, '0');
    final s = (_expiresLeft % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String _maskPhone(String phone) {
    if (phone.length < 7) return phone;
    return '${phone.substring(0, 6)} ••• ${phone.substring(phone.length - 2)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AuthSplitShell(
      cardTitle: 'VERIFY PHONE',
      cardSubtitle:
          'Verify your mobile number before signing in to your ISPilo account.',
      cardMaxWidth: 430,
      showBackButton: true,
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/sign-in');
        }
      },
      footer: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Already verified? ',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 13.5,
            ),
          ),
          GestureDetector(
            onTap: _verifying ? null : () => context.go('/sign-in'),
            child: Text(
              'Login',
              style: TextStyle(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_notice != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _notice!,
                style: TextStyle(
                  color: scheme.onPrimaryContainer,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(10),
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
            const SizedBox(height: 14),
          ],

          // PHONE NUMBER WITH EDIT & RESEND CONTROLS
          AuthFieldLabel(
            label: 'Mobile Number',
            trailing: GestureDetector(
              onTap: _sending || _verifying
                  ? null
                  : () => setState(() {
                        _editingPhone = !_editingPhone;
                        if (_editingPhone) {
                          _codeSent = false;
                          _error = null;
                        }
                      }),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _editingPhone ? Icons.check_rounded : Icons.edit_outlined,
                    size: 14,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _editingPhone ? 'Done' : 'Edit phone',
                    style: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
          TextFormField(
            controller: _phoneCtrl,
            enabled: _editingPhone && !_sending && !_verifying,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            style: const TextStyle(fontSize: 14.5),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            decoration: authInputDecoration(
              context,
              hintText: '0712 345 678',
              prefixIcon: Icons.phone_outlined,
              suffixIcon: IconButton(
                tooltip: _resendCooldown > 0
                    ? 'Resend available in ${_resendCooldown}s'
                    : 'Resend verification code',
                onPressed: _sending || _verifying || _resendCooldown > 0
                    ? null
                    : () => _sendCode(),
                icon: _sending
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 20),
              ),
            ),
          ),
          const SizedBox(height: 16),

          if (_alreadyVerified) ...[
            AuthGradientButton(
              label: 'Go to Login',
              onPressed: () => context.go('/sign-in', extra: _phoneCtrl.text.trim()),
            ),
          ] else if (_codeSent) ...[
            AuthFieldLabel(
              label: '6-Digit Verification Code',
              trailing: Text(
                _expiresLeft > 0 ? 'Expires $_formattedExpiry' : 'Expired',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _expiresLeft > 0
                      ? scheme.onSurfaceVariant
                      : scheme.error,
                ),
              ),
            ),
            TextField(
              controller: _codeCtrl,
              enabled: !_verifying,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 6,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                letterSpacing: 10,
                fontWeight: FontWeight.w700,
              ),
              onChanged: (value) {
                if (_error != null) setState(() => _error = null);
                if (value.length == 6 && _userId != null) _verifyCode();
              },
              decoration: authInputDecoration(
                context,
                hintText: '••••••',
              ).copyWith(counterText: ''),
            ),
            const SizedBox(height: 18),
            AuthGradientButton(
              label: 'Verify & Sign In',
              loadingLabel: 'Verifying...',
              isLoading: _verifying,
              disabled: _sending,
              onPressed: _verifyCode,
            ),
            const SizedBox(height: 12),
            Center(
              child: TextButton.icon(
                onPressed: _sending || _verifying || _resendCooldown > 0
                    ? null
                    : () => _sendCode(),
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: Text(
                  _resendCooldown > 0
                      ? 'Resend code (${_resendCooldown}s)'
                      : 'Resend code',
                ),
              ),
            ),
          ] else ...[
            const SizedBox(height: AppSpacing.xs),
            AuthGradientButton(
              label: 'Send Verification Code',
              loadingLabel: 'Sending code...',
              isLoading: _sending,
              trailingIcon: Icons.sms_outlined,
              onPressed: () => _sendCode(),
            ),
          ],
        ],
      ),
    );
  }
}
