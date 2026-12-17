import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../auth/data/auth_repository.dart';
import '../auth/providers.dart';
import '../profile/providers.dart';

/// Modal bottom sheet showing active authenticated sessions across devices,
/// allowing the user to revoke individual sessions, revoke all other devices,
/// or perform an account-wide sign-out (`security_version` bump).
class ActiveSessionsController extends AsyncNotifier<List<ActiveSessionModel>> {
  @override
  Future<List<ActiveSessionModel>> build() =>
      ref.watch(authRepositoryProvider).listSessions();

  Future<void> revokeSession(String sessionId) async {
    await ref.read(authRepositoryProvider).revokeSession(sessionId);
    final current = state.asData?.value;
    if (current != null) {
      state = AsyncData(current.where((s) => s.id != sessionId).toList());
    }
  }
}

final activeSessionsProvider =
    AsyncNotifierProvider.autoDispose<
      ActiveSessionsController,
      List<ActiveSessionModel>
    >(ActiveSessionsController.new);

class ActiveSessionsSheet extends ConsumerStatefulWidget {
  const ActiveSessionsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const ActiveSessionsSheet(),
    );
  }

  @override
  ConsumerState<ActiveSessionsSheet> createState() =>
      _ActiveSessionsSheetState();
}

class _ActiveSessionsSheetState extends ConsumerState<ActiveSessionsSheet> {
  bool _acting = false;
  String? _revokingId;

  Future<void> _revokeOne(ActiveSessionModel session) async {
    if (_acting || _revokingId != null) return;
    setState(() => _revokingId = session.id);
    try {
      await ref.read(activeSessionsProvider.notifier).revokeSession(session.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Session revoked.')),
      );
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failure.safeMessage)),
      );
    } finally {
      if (mounted) setState(() => _revokingId = null);
    }
  }

  Future<void> _revokeOthers() async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      final count = await ref.read(authRepositoryProvider).revokeOtherSessions();
      if (!mounted) return;
      ref.invalidate(activeSessionsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count == 1
                ? 'Signed out 1 other device.'
                : 'Signed out other devices.',
          ),
        ),
      );
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failure.safeMessage)),
      );
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _logoutAllDevices() async {
    if (_acting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out of all devices?'),
        content: const Text(
          'This immediately invalidates your session on every phone, tablet, and browser — including this device. You will need to sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Log out all'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _acting = true);
    try {
      await ref.read(authRepositoryProvider).logoutAllDevices();
      await ref.read(appLockProvider.notifier).setEnabled(false);
      ref.read(sessionRevisionProvider.notifier).changed();
      ref.invalidate(hasSessionProvider);
      ref.invalidate(sessionRoleProvider);
      ref.invalidate(currentProfileProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      context.go('/sign-in');
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  IconData _platformIcon(String platform, String name) {
    final lower = '${platform.toLowerCase()} ${name.toLowerCase()}';
    if (lower.contains('android')) return Icons.android_rounded;
    if (lower.contains('ios') || lower.contains('iphone') || lower.contains('ipad')) {
      return Icons.phone_iphone_rounded;
    }
    if (lower.contains('web') || lower.contains('chrome') || lower.contains('safari')) {
      return Icons.language_rounded;
    }
    return Icons.devices_rounded;
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return 'Unknown';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 2) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sessionsAsync = ref.watch(activeSessionsProvider);
    final sessions = sessionsAsync.asData?.value ?? const <ActiveSessionModel>[];
    final hasOtherSessions = sessions.any((s) => !s.isCurrent);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.82,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Active sessions & devices',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Manage where your Ispilo account is signed in.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: sessionsAsync.isLoading || _acting
                      ? null
                      : () => ref.invalidate(activeSessionsProvider),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            sessionsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: [
                    Text(
                      err is AuthFailure
                          ? err.safeMessage
                          : 'Could not load active sessions right now.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.error),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    OutlinedButton.icon(
                      onPressed: () => ref.invalidate(activeSessionsProvider),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try again'),
                    ),
                  ],
                ),
              ),
              data: (list) => list.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Text(
                        'No active sessions reported.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: list.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          final s = list[index];
                    final title = s.deviceName.isNotEmpty
                        ? s.deviceName
                        : (s.devicePlatform.isNotEmpty
                            ? s.devicePlatform
                            : 'Signed-in device');
                    final details = [
                      if (s.devicePlatform.isNotEmpty) s.devicePlatform,
                      if (s.ipAddress.isNotEmpty) s.ipAddress,
                      'Active ${_formatDate(s.lastUsedAt ?? s.createdAt)}',
                    ].join(' · ');
                    final revokingThis = _revokingId == s.id;

                    return Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        border: Border.all(
                          color: s.isCurrent
                              ? AppStatusColors.of(context)
                                  .success
                                  .withValues(alpha: 0.45)
                              : scheme.outlineVariant,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer
                                  .withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              _platformIcon(s.devicePlatform, s.deviceName),
                              color: scheme.primary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        title,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    if (s.isCurrent) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppStatusColors.of(context)
                                              .success
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          'This device',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: AppStatusColors.of(context)
                                                .success,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  details,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!s.isCurrent)
                            TextButton(
                              onPressed:
                                  _acting || revokingThis ? null : () => _revokeOne(s),
                              child: revokingThis
                                  ? const SizedBox.square(
                                      dimension: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      'Revoke',
                                      style: TextStyle(color: scheme.error),
                                    ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (hasOtherSessions) ...[
              OutlinedButton.icon(
                onPressed: _acting ? null : _revokeOthers,
                icon: const Icon(Icons.devices_other_rounded, size: 18),
                label: const Text('Sign out other devices'),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.errorContainer,
                foregroundColor: scheme.onErrorContainer,
              ),
              onPressed: _acting ? null : _logoutAllDevices,
              icon: _acting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout_rounded, size: 18),
              label: Text(
                _acting ? 'Signing out all devices...' : 'Log out of all devices',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
