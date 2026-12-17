import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../features/auth/providers.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';
import '../network/connectivity_service.dart';
import '../security/device_fingerprint.dart';
import 'app_runtime_status.dart';

/// Enforces real-time device flagging, Admin-triggered Maintenance Mode, and
/// displays the floating red alert pill on first app opening.
class AppRuntimeGate extends ConsumerStatefulWidget {
  const AppRuntimeGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppRuntimeGate> createState() => _AppRuntimeGateState();
}

class _AppRuntimeGateState extends ConsumerState<AppRuntimeGate>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  bool _startupAlertDismissed = false;
  late final AnimationController _floatCtrl;
  late final Animation<double> _floatOffset;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _floatOffset = Tween<double>(begin: 0, end: 7).animate(
      CurvedAnimation(parent: _floatCtrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _floatCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(appRuntimeStatusProvider.notifier).refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(appRuntimeStatusProvider);
    final connectivity = ref.watch(connectivityStateProvider);
    final role = ref.watch(sessionRoleProvider).asData?.value ?? '';
    final isAdmin = role.toLowerCase() == 'admin';

    // 1. Flagged / Blocked Device: full hard lockout (cannot open app again).
    if (status.deviceBlocked && !isAdmin) {
      return _DeviceFlaggedScreen(
        reason: status.deviceBlockReason,
        onRecheck: () =>
            ref.read(appRuntimeStatusProvider.notifier).refresh(force: true),
      );
    }

    // 2. Account Suspended: calm restriction screen with sign-out option.
    if (status.accountSuspended && !isAdmin) {
      return _AccountSuspendedScreen(
        reason: status.accountSuspendedReason,
        onSignOut: () async {
          await ref.read(authRepositoryProvider).signOut();
          ref.read(sessionRevisionProvider.notifier).changed();
          ref.invalidate(hasSessionProvider);
          ref.invalidate(sessionRoleProvider);
          ref.read(appRuntimeStatusProvider.notifier).clearAccountSuspended();
        },
      );
    }

    // 3. Maintenance Mode: full-screen Under Maintenance page for non-admins.
    if (status.maintenanceEnabled && !isAdmin) {
      return _MaintenanceScreen(
        title: status.maintenanceTitle,
        message: status.maintenanceMessage,
        eta: status.maintenanceEta,
        onRefresh: () =>
            ref.read(appRuntimeStatusProvider.notifier).refresh(force: true),
      );
    }

    final showStartupRedFloat =
        !_startupAlertDismissed &&
        status.startupAlertEnabled &&
        status.startupAlertMessage.isNotEmpty;

    if (showStartupRedFloat && !_floatCtrl.isAnimating) {
      _floatCtrl.repeat(reverse: true);
    } else if (!showStartupRedFloat && _floatCtrl.isAnimating) {
      _floatCtrl.stop();
    }

    return Stack(
      children: [
        widget.child,

        // Admin indicator when Maintenance Mode is active so admins know it's live.
        if (status.maintenanceEnabled && isAdmin)
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 16,
            right: 16,
            child: IgnorePointer(
              child: Center(
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.error,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'MAINTENANCE MODE ACTIVE (ADMIN ACCESS)',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onError,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

        // 3. Floating Red Startup Monitoring Pill (togglable from Admin Console).
        if (showStartupRedFloat)
          Positioned(
            top: MediaQuery.of(context).padding.top +
                (status.maintenanceEnabled && isAdmin ? 44 : 12),
            left: 16,
            right: 16,
            child: AnimatedBuilder(
              animation: _floatOffset,
              builder: (context, child) => Transform.translate(
                offset: Offset(0, _floatOffset.value),
                child: child,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: _FloatingRedStartupPill(
                    message: status.startupAlertMessage,
                    onDismiss: () {
                      setState(() => _startupAlertDismissed = true);
                    },
                  ),
                ),
              ),
            ),
          ),

        // 4. Persistent Global Offline / Reconnected Banner.
        if (connectivity.isOffline || connectivity.justReconnected)
          Positioned(
            left: 12,
            right: 12,
            bottom: MediaQuery.of(context).padding.bottom + 14,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: _GlobalConnectivityBanner(
                  isOffline: connectivity.isOffline,
                  pendingOutboxCount: connectivity.pendingOutboxCount,
                  onSyncTap: () => ref
                      .read(connectivityStateProvider.notifier)
                      .flushOutbox(),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _FloatingRedStartupPill extends StatelessWidget {
  const _FloatingRedStartupPill({
    required this.message,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      label: 'System notice: $message',
      child: Material(
        color: Colors.transparent,
        child: Dismissible(
          key: const ValueKey('startup_floating_red_pill'),
          direction: DismissDirection.up,
          onDismissed: (_) => onDismiss(),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.error,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: scheme.onError.withValues(alpha: 0.25),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: scheme.error.withValues(alpha: 0.36),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: scheme.onError,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: scheme.onError,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: onDismiss,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: scheme.onError,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DeviceFlaggedScreen extends StatefulWidget {
  const _DeviceFlaggedScreen({required this.reason, required this.onRecheck});

  final String reason;
  final Future<void> Function() onRecheck;

  @override
  State<_DeviceFlaggedScreen> createState() => _DeviceFlaggedScreenState();
}

class _DeviceFlaggedScreenState extends State<_DeviceFlaggedScreen> {
  bool _checking = false;
  String _deviceShort = '';

  @override
  void initState() {
    super.initState();
    unawaited(_loadId());
  }

  Future<void> _loadId() async {
    final fp = await DeviceFingerprintService.getFingerprint();
    if (mounted && fp.isNotEmpty) {
      setState(() => _deviceShort = fp.length > 10 ? fp.substring(0, 10) : fp);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: scheme.surface,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: SoftSurface(
                  radius: 28,
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          color: scheme.errorContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.gpp_bad_rounded,
                          size: 40,
                          color: scheme.onErrorContainer,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Device Access Restricted',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        widget.reason.isNotEmpty
                            ? widget.reason
                            : 'This device has been flagged by Ispilo Security and cannot open the app.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (_deviceShort.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Device Ref: $_deviceShort',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _checking
                              ? null
                              : () async {
                                  setState(() => _checking = true);
                                  await widget.onRecheck();
                                  if (mounted) {
                                    setState(() => _checking = false);
                                  }
                                },
                          icon: _checking
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded),
                          label: Text(
                            _checking ? 'Checking...' : 'Check Device Status',
                          ),
                        ),
                      ),
                    ],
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

class _AccountSuspendedScreen extends StatefulWidget {
  const _AccountSuspendedScreen({
    required this.reason,
    required this.onSignOut,
  });

  final String reason;
  final Future<void> Function() onSignOut;

  @override
  State<_AccountSuspendedScreen> createState() =>
      _AccountSuspendedScreenState();
}

class _AccountSuspendedScreenState extends State<_AccountSuspendedScreen> {
  bool _signingOut = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: scheme.surface,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: SoftSurface(
                  radius: 28,
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          color: scheme.errorContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.gpp_bad_outlined,
                          size: 40,
                          color: scheme.onErrorContainer,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Account Restricted',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        widget.reason.isNotEmpty
                            ? widget.reason
                            : 'Your account is currently suspended or restricted. Contact Ispilo Support if you believe this is an error.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _signingOut
                              ? null
                              : () async {
                                  setState(() => _signingOut = true);
                                  await widget.onSignOut();
                                  if (mounted) {
                                    setState(() => _signingOut = false);
                                  }
                                },
                          icon: _signingOut
                              ? const SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.logout_rounded),
                          label: Text(
                            _signingOut ? 'Signing out...' : 'Sign Out',
                          ),
                        ),
                      ),
                    ],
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

class _MaintenanceScreen extends StatefulWidget {
  const _MaintenanceScreen({
    required this.title,
    required this.message,
    required this.eta,
    required this.onRefresh,
  });

  final String title;
  final String message;
  final String eta;
  final Future<void> Function() onRefresh;

  @override
  State<_MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<_MaintenanceScreen> {
  bool _checking = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: scheme.surface,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: SoftSurface(
                  radius: 28,
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.engineering_rounded,
                          size: 40,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        widget.title,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        widget.message,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (widget.eta.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Estimated return: ${widget.eta}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.onSecondaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _checking
                              ? null
                              : () async {
                                  setState(() => _checking = true);
                                  await widget.onRefresh();
                                  if (mounted) {
                                    setState(() => _checking = false);
                                  }
                                },
                          icon: _checking
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded),
                          label: Text(
                            _checking ? 'Checking...' : 'Refresh Status',
                          ),
                        ),
                      ),
                    ],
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

class _GlobalConnectivityBanner extends StatelessWidget {
  const _GlobalConnectivityBanner({
    required this.isOffline,
    required this.pendingOutboxCount,
    required this.onSyncTap,
  });

  final bool isOffline;
  final int pendingOutboxCount;
  final VoidCallback onSyncTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bg = isOffline ? scheme.error : scheme.primary;
    final fg = isOffline ? scheme.onError : scheme.onPrimary;

    final label = isOffline
        ? pendingOutboxCount > 0
              ? 'No internet connection · $pendingOutboxCount queued (will auto-send)'
              : 'No internet connection · Showing cached data'
        : pendingOutboxCount > 0
        ? 'Back online · Sending $pendingOutboxCount queued item(s)...'
        : 'Back online · Refreshing live data';

    return Semantics(
      liveRegion: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: bg.withValues(alpha: 0.35),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(
              isOffline ? Icons.wifi_off_rounded : Icons.wifi_rounded,
              size: 18,
              color: fg,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (!isOffline && pendingOutboxCount > 0)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: fg,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
                onPressed: onSyncTap,
                child: const Text('Sync'),
              ),
          ],
        ),
      ),
    ),
    );
  }
}
