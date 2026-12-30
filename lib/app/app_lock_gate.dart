import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/security/app_lock.dart';
import '../core/utils/session_route_memory.dart';
import '../theme/app_tokens.dart';
import '../widgets/brand_mark.dart';
import '../features/auth/providers.dart';
import '../features/profile/providers.dart';
import 'app_providers.dart';
import 'router.dart';

/// Local privacy gate. It does not replace the server session; it keeps a
/// borrowed/unlocked phone from showing jobs, chats, or payment details.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  final AppLock _appLock = AppLock();

  bool _locked = false;
  bool _busy = false;
  DateTime? _backgroundedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Cover the first frame too: authentication is a local lock, not logout.
    _locked = ref.read(appLockProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(appLockProvider)) {
        _unlock();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _backgroundedAt ??= DateTime.now();
      return;
    }

    if (state == AppLifecycleState.resumed && _backgroundedAt != null) {
      final away = DateTime.now().difference(_backgroundedAt!);
      _backgroundedAt = null;
      if (ref.read(appLockProvider) &&
          away >= const Duration(minutes: 5) &&
          !_locked) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  Future<void> _unlock() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await _appLock.authenticate();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _locked = !ok;
    });
  }

  Future<void> _signOutAndContinue() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).signOut();
      try {
        await ref.read(appLockProvider.notifier).setEnabled(false);
      } catch (_) {}
      SessionRouteMemory.clear();
      ref.read(guestBrowseApprovedProvider.notifier).reset();
      ref.read(sessionRevisionProvider.notifier).changed();
      ref.invalidate(hasSessionProvider);
      await ref.read(hasSessionProvider.future);
      ref.invalidate(sessionRoleProvider);
      ref.invalidate(currentProfileProvider);
      ref.invalidate(safeDioProvider);
      if (!mounted) return;
      ref.read(routerProvider).go('/register');
      setState(() {
        _busy = false;
        _locked = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not sign out securely. Try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_locked)
          Positioned.fill(
            child: _LockOverlay(
              busy: _busy,
              onUnlock: _unlock,
              onSignOut: _signOutAndContinue,
            ),
          ),
      ],
    );
  }
}

class _LockOverlay extends StatefulWidget {
  const _LockOverlay({
    required this.busy,
    required this.onUnlock,
    required this.onSignOut,
  });

  final bool busy;
  final VoidCallback onUnlock;
  final VoidCallback onSignOut;

  @override
  State<_LockOverlay> createState() => _LockOverlayState();
}

class _LockOverlayState extends State<_LockOverlay> {
  bool _confirmLogout = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrandMark(size: 64),
                  const SizedBox(height: AppSpacing.xl),
                  Text(
                    'Ispilo is locked',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Unlock to see your requests, chats, and payment details.',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: widget.busy ? null : widget.onUnlock,
                      icon: widget.busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.lock_open_rounded),
                      label: Text(widget.busy ? 'Unlocking…' : 'Unlock'),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Use your device PIN, pattern, or biometrics.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (!_confirmLogout)
                    TextButton(
                      onPressed: widget.busy
                          ? null
                          : () => setState(() => _confirmLogout = true),
                      child: const Text('Log out instead'),
                    )
                  else ...[
                    const Text(
                      'Log out and remove the saved session from this phone?',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Wrap(
                      spacing: 12,
                      children: [
                        TextButton(
                          onPressed: widget.busy
                              ? null
                              : () => setState(() => _confirmLogout = false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: widget.busy ? null : widget.onSignOut,
                          child: const Text('Confirm log out'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
