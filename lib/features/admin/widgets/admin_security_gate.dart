import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_providers.dart';
import '../../../core/security/admin_pin_lock.dart';
import '../../../theme/app_tokens.dart';
import '../../../widgets/brand_mark.dart';
import '../../../widgets/soft_surface.dart';
import '../../auth/providers.dart';
import '../../profile/providers.dart';

/// Wraps Admin routes with:
/// - 10-minute inactivity timer
/// - 30-second countdown warning dialog ("Logging out in 29s…" -> Continue / Logout)
/// - Soft-logout into an app-only (`!kIsWeb`) PIN + Fingerprint lock screen that
///   unlocks directly back into the Admin account without re-entering password.
class AdminSecurityGate extends ConsumerStatefulWidget {
  const AdminSecurityGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AdminSecurityGate> createState() => _AdminSecurityGateState();
}

class _AdminSecurityGateState extends ConsumerState<AdminSecurityGate>
    with WidgetsBindingObserver {
  static const _totalInactivity = Duration(minutes: 10);
  static const _warningWindow = Duration(seconds: 30);

  final _pinLock = AdminPinLock();
  Timer? _idleTimer;
  Timer? _countdownTimer;
  DateTime? _pausedAt;
  bool _softLocked = false;
  bool _warningOpen = false;
  bool _hasPin = false;
  bool _biometricAvailable = false;
  int _secondsLeft = 30;
  String _adminUserId = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initSecurityState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _idleTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _initSecurityState() async {
    final profile = await ref.read(currentProfileProvider.future).catchError(
      (_) => throw StateError('no profile'),
    );
    if (!mounted) return;
    _adminUserId = profile.userId;

    if (!kIsWeb) {
      final locked = await _pinLock.isSoftLocked();
      final hasPin = await _pinLock.hasPin(_adminUserId);
      final bio = await _pinLock.isBiometricAvailable();
      if (!mounted) return;
      setState(() {
        _softLocked = locked;
        _hasPin = hasPin;
        _biometricAvailable = bio;
      });
      if (!locked) {
        _resetInactivityTimer();
      }
    } else {
      _resetInactivityTimer();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _pausedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final paused = _pausedAt;
      _pausedAt = null;
      if (paused != null &&
          DateTime.now().difference(paused) >= _totalInactivity) {
        _triggerSoftLogout();
      }
    }
  }

  void _resetInactivityTimer() {
    if (_softLocked || _warningOpen) return;
    _idleTimer?.cancel();
    _idleTimer = Timer(_totalInactivity - _warningWindow, _showCountdownDialog);
  }

  void _showCountdownDialog() {
    if (!mounted || _softLocked || _warningOpen) return;
    _warningOpen = true;
    _secondsLeft = _warningWindow.inSeconds;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            _countdownTimer ??= Timer.periodic(const Duration(seconds: 1), (
              t,
            ) {
              if (!mounted) {
                t.cancel();
                return;
              }
              if (_secondsLeft <= 1) {
                t.cancel();
                _countdownTimer = null;
                if (Navigator.of(dialogCtx).canPop()) {
                  Navigator.of(dialogCtx).pop();
                }
                _warningOpen = false;
                _triggerSoftLogout();
              } else {
                setDialogState(() => _secondsLeft -= 1);
              }
            });

            return AlertDialog(
              icon: const Icon(Icons.timer_outlined, size: 32),
              title: const Text('Admin session expiring'),
              content: Text(
                'No activity detected for 10 minutes.\n'
                'Logging out in ${_secondsLeft}s…',
                textAlign: TextAlign.center,
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    _countdownTimer?.cancel();
                    _countdownTimer = null;
                    _warningOpen = false;
                    Navigator.of(dialogCtx).pop();
                    _triggerSoftLogout();
                  },
                  child: const Text('Logout'),
                ),
                FilledButton(
                  onPressed: () {
                    _countdownTimer?.cancel();
                    _countdownTimer = null;
                    _warningOpen = false;
                    Navigator.of(dialogCtx).pop();
                    _resetInactivityTimer();
                  },
                  child: const Text('Continue'),
                ),
              ],
            );
          },
        );
      },
    ).then((_) {
      _countdownTimer?.cancel();
      _countdownTimer = null;
      _warningOpen = false;
    });
  }

  Future<void> _triggerSoftLogout() async {
    _idleTimer?.cancel();
    _countdownTimer?.cancel();
    if (!kIsWeb) {
      await _pinLock.setSoftLocked(true);
      final hasPin = await _pinLock.hasPin(_adminUserId);
      final bio = await _pinLock.isBiometricAvailable();
      if (!mounted) return;
      setState(() {
        _softLocked = true;
        _hasPin = hasPin;
        _biometricAvailable = bio;
      });
    } else {
      if (!mounted) return;
      setState(() => _softLocked = true);
    }
  }

  Future<void> _unlock() async {
    await _pinLock.setSoftLocked(false);
    if (!mounted) return;
    setState(() => _softLocked = false);
    _resetInactivityTimer();
  }

  Future<void> _fullSignOut() async {
    await _pinLock.setSoftLocked(false);
    await ref.read(authRepositoryProvider).signOut();
    await ref.read(appLockProvider.notifier).setEnabled(false);
    ref.read(sessionRevisionProvider.notifier).changed();
    ref.invalidate(hasSessionProvider);
    ref.invalidate(sessionRoleProvider);
    ref.invalidate(currentProfileProvider);
    ref.invalidate(safeDioProvider);
    if (mounted) context.go('/sign-in');
  }

  @override
  Widget build(BuildContext context) {
    if (_softLocked) {
      return _AdminPinLockScreen(
        userId: _adminUserId,
        isApp: !kIsWeb,
        hasPin: _hasPin,
        biometricAvailable: _biometricAvailable,
        pinLock: _pinLock,
        onPinCreated: () => setState(() => _hasPin = true),
        onUnlocked: _unlock,
        onFullSignOut: _fullSignOut,
      );
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _resetInactivityTimer(),
      onPointerMove: (_) => _resetInactivityTimer(),
      onPointerSignal: (_) => _resetInactivityTimer(),
      child: Focus(
        onKeyEvent: (_, _) {
          _resetInactivityTimer();
          return KeyEventResult.ignored;
        },
        child: widget.child,
      ),
    );
  }
}

class _AdminPinLockScreen extends StatefulWidget {
  const _AdminPinLockScreen({
    required this.userId,
    required this.isApp,
    required this.hasPin,
    required this.biometricAvailable,
    required this.pinLock,
    required this.onPinCreated,
    required this.onUnlocked,
    required this.onFullSignOut,
  });

  final String userId;
  final bool isApp;
  final bool hasPin;
  final bool biometricAvailable;
  final AdminPinLock pinLock;
  final VoidCallback onPinCreated;
  final VoidCallback onUnlocked;
  final VoidCallback onFullSignOut;

  @override
  State<_AdminPinLockScreen> createState() => _AdminPinLockScreenState();
}

class _AdminPinLockScreenState extends State<_AdminPinLockScreen> {
  final _pinCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.isApp && widget.hasPin && widget.biometricAvailable) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
    }
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _tryBiometric() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await widget.pinLock.authenticateBiometric();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      widget.onUnlocked();
    } else {
      setState(() => _error = 'Fingerprint not recognized. Use your PIN.');
    }
  }

  Future<void> _submitPin() async {
    final pin = _pinCtrl.text.trim();
    if (pin.length < 4 || pin.length > 6 || int.tryParse(pin) == null) {
      setState(() => _error = 'Enter a 4 to 6 digit numeric PIN.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    if (!widget.hasPin) {
      if (_confirmCtrl.text.trim() != pin) {
        setState(() {
          _busy = false;
          _error = 'PINs do not match.';
        });
        return;
      }
      await widget.pinLock.setPin(widget.userId, pin);
      if (!mounted) return;
      widget.onPinCreated();
      setState(() => _busy = false);
      widget.onUnlocked();
      return;
    }

    final valid = await widget.pinLock.verifyPin(widget.userId, pin);
    if (!mounted) return;
    setState(() => _busy = false);
    if (valid) {
      widget.onUnlocked();
    } else {
      setState(() => _error = 'Incorrect Admin PIN.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: RaisedPanel(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandMark(size: 48),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      widget.isApp
                          ? (widget.hasPin
                              ? 'Admin Locked'
                              : 'Set Admin Quick PIN')
                          : 'Admin Session Locked',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      widget.isApp
                          ? (widget.hasPin
                              ? 'Soft-locked after inactivity. Unlock directly with your PIN or fingerprint.'
                              : 'Create a 4–6 digit device PIN for fast Admin unlock.')
                          : 'Your admin session was soft-locked after 10 minutes of inactivity.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    if (widget.isApp) ...[
                      TextField(
                        controller: _pinCtrl,
                        obscureText: true,
                        maxLength: 6,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        decoration: InputDecoration(
                          labelText: widget.hasPin ? 'Admin PIN' : 'New PIN',
                          counterText: '',
                          prefixIcon: const Icon(Icons.pin_outlined),
                        ),
                        onSubmitted: (_) => _submitPin(),
                      ),
                      if (!widget.hasPin) ...[
                        const SizedBox(height: AppSpacing.sm),
                        TextField(
                          controller: _confirmCtrl,
                          obscureText: true,
                          maxLength: 6,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          decoration: const InputDecoration(
                            labelText: 'Confirm PIN',
                            counterText: '',
                            prefixIcon: Icon(Icons.pin_outlined),
                          ),
                          onSubmitted: (_) => _submitPin(),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          _error!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _busy ? null : _submitPin,
                          child: Text(
                            widget.hasPin ? 'Unlock Admin' : 'Save PIN & Unlock',
                          ),
                        ),
                      ),
                      if (widget.hasPin && widget.biometricAvailable) ...[
                        const SizedBox(height: AppSpacing.sm),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.tonalIcon(
                            onPressed: _busy ? null : _tryBiometric,
                            icon: const Icon(Icons.fingerprint_rounded),
                            label: const Text('Unlock with Fingerprint'),
                          ),
                        ),
                      ],
                    ] else ...[
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: widget.onUnlocked,
                          child: const Text('Continue Admin Session'),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    TextButton(
                      onPressed: _busy ? null : widget.onFullSignOut,
                      child: const Text('Full Sign Out'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
