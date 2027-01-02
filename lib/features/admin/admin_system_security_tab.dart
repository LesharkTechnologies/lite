import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_error_mapper.dart';
import '../../core/system/app_runtime_status.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';
import 'data/admin_repository.dart';
import 'utils/admin_export_helper.dart';

class AdminSystemSecurityTab extends ConsumerStatefulWidget {
  const AdminSystemSecurityTab({super.key});

  @override
  ConsumerState<AdminSystemSecurityTab> createState() =>
      _AdminSystemSecurityTabState();
}

class _AdminSystemSecurityTabState
    extends ConsumerState<AdminSystemSecurityTab> {
  final _maintTitleCtrl = TextEditingController();
  final _maintMsgCtrl = TextEditingController();
  final _maintEtaCtrl = TextEditingController();
  final _alertMsgCtrl = TextEditingController();
  final _blockPhoneCtrl = TextEditingController();
  final _blockPhoneReasonCtrl = TextEditingController();

  bool _maintEnabled = false;
  bool _alertEnabled = true;
  bool _hydrated = false;
  bool _saving = false;
  bool _blockingPhone = false;

  @override
  void dispose() {
    _maintTitleCtrl.dispose();
    _maintMsgCtrl.dispose();
    _maintEtaCtrl.dispose();
    _alertMsgCtrl.dispose();
    _blockPhoneCtrl.dispose();
    _blockPhoneReasonCtrl.dispose();
    super.dispose();
  }

  void _hydrateFrom(Map<String, dynamic> data) {
    if (_hydrated) return;
    _hydrated = true;
    _maintEnabled = data['maintenance_enabled'] == true;
    _maintTitleCtrl.text =
        data['maintenance_title']?.toString() ?? 'Under Maintenance';
    _maintMsgCtrl.text =
        data['maintenance_message']?.toString() ??
        'We are upgrading Ispilo to serve you better. Please check back shortly.';
    _maintEtaCtrl.text = data['maintenance_eta']?.toString() ?? '';
    _alertEnabled = data['startup_alert_enabled'] == true;
    _alertMsgCtrl.text =
        data['startup_alert_message']?.toString() ??
        'Ispilo Security & Network Monitoring Active';
  }

  Future<void> _saveSystemStatus() async {
    setState(() => _saving = true);
    try {
      await ref
          .read(adminRepositoryProvider)
          .updateSystemStatus(
            maintenanceEnabled: _maintEnabled,
            maintenanceTitle: _maintTitleCtrl.text,
            maintenanceMessage: _maintMsgCtrl.text,
            maintenanceEta: _maintEtaCtrl.text,
            startupAlertEnabled: _alertEnabled,
            startupAlertMessage: _alertMsgCtrl.text,
          );
      ref.invalidate(adminSystemStatusProvider);
      await ref.read(appRuntimeStatusProvider.notifier).refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('System status updated in real time for all apps.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppErrorMapper.message(e, fallback: 'Could not save system status.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _blockPhoneNumber() async {
    final phone = _blockPhoneCtrl.text.trim();
    if (phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a phone number to block.')),
      );
      return;
    }
    setState(() => _blockingPhone = true);
    try {
      await ref.read(adminRepositoryProvider).blockPhone(
            phone: phone,
            reason: _blockPhoneReasonCtrl.text.trim(),
          );
      _blockPhoneCtrl.clear();
      _blockPhoneReasonCtrl.clear();
      ref.invalidate(adminBlockedPhonesProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Phone number blocked from logging in or registering.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppErrorMapper.message(e, fallback: 'Could not block phone number.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _blockingPhone = false);
    }
  }

  Future<void> _unblockPhoneNumber(Map<String, dynamic> entry) async {
    final id = (entry['id'] ?? entry['phone'] ?? '').toString();
    final phone = (entry['phone'] ?? '').toString();
    if (id.isEmpty) return;
    try {
      await ref.read(adminRepositoryProvider).unblockPhone(id);
      ref.invalidate(adminBlockedPhonesProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unblocked $phone')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppErrorMapper.message(e, fallback: 'Could not unblock phone number.'),
            ),
          ),
        );
      }
    }
  }

  Future<void> _toggleDeviceBlock(Map<String, dynamic> device) async {
    final hash = device['fingerprint_hash']?.toString() ?? '';
    if (hash.isEmpty) return;
    final currentlyBlocked = device['is_blocked'] == true;
    String reason = '';

    if (!currentlyBlocked) {
      final reasonCtrl = TextEditingController(
        text: 'Suspicious multi-account / policy violation',
      );
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Flag & Lock Device?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This device will be blocked immediately in real time and will not be able to open the app again until unblocked.',
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: reasonCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Reason shown to user',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Flag & Lock'),
            ),
          ],
        ),
      );
      reason = reasonCtrl.text.trim();
      reasonCtrl.dispose();
      if (confirmed != true) return;
    }

    try {
      await ref
          .read(adminRepositoryProvider)
          .setDeviceBlock(hash, block: !currentlyBlocked, reason: reason);
      ref.invalidate(adminTrackedDevicesProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              currentlyBlocked
                  ? 'Device unblocked in real time.'
                  : 'Device flagged & locked in real time.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppErrorMapper.message(e, fallback: 'Device update failed.'),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusAsync = ref.watch(adminSystemStatusProvider);
    final devicesAsync = ref.watch(adminTrackedDevicesProvider);
    final blockedPhonesAsync = ref.watch(adminBlockedPhonesProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (statusAsync.hasValue && !_hydrated) {
      _hydrateFrom(statusAsync.value!);
    }

    return RefreshIndicator(
      onRefresh: () async {
        _hydrated = false;
        ref.invalidate(adminSystemStatusProvider);
        ref.invalidate(adminTrackedDevicesProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          // 1. Maintenance Mode & Floating Red Startup Alert Card
          SoftSurface(
            radius: 22,
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.engineering_rounded, color: scheme.primary),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Maintenance Mode & First-Open Red Alert',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Changes broadcast instantly to all open apps. Admins retain access while Maintenance Mode is active.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable Under Maintenance Screen'),
                  subtitle: const Text(
                    'Shows full-screen Under Maintenance page to all non-admin users.',
                  ),
                  value: _maintEnabled,
                  onChanged: (v) => setState(() => _maintEnabled = v),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _maintTitleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Maintenance Title',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _maintMsgCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Maintenance Message',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _maintEtaCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Estimated Return (optional, e.g. 30 mins)',
                  ),
                ),
                const Divider(height: AppSpacing.lg),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Show Floating Red Pill on First Opening'),
                  subtitle: const Text(
                    'Floats at the top when users first open the app.',
                  ),
                  value: _alertEnabled,
                  onChanged: (v) => setState(() => _alertEnabled = v),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _alertMsgCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Floating Red Pill Message',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _saveSystemStatus,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.bolt_rounded),
                    label: Text(
                      _saving ? 'Broadcasting...' : 'Save & Broadcast Live',
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.lg),

          // 2. Blocked Phone Numbers (Permanent Login/Register Blocklist)
          Row(
            children: [
              Icon(Icons.phonelink_erase_rounded, color: scheme.error),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Blocked Phone Numbers (Never Allow Login)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Export Blocked Phones CSV',
                onPressed: () {
                  final list = blockedPhonesAsync.asData?.value ?? const [];
                  AdminExportHelper.exportCsv(
                    context,
                    filename: 'ispilo_blocked_phones.csv',
                    headers: const ['Phone', 'Reason', 'Blocked Date'],
                    rows: [
                      for (final p in list)
                        [
                          (p['phone'] ?? '').toString(),
                          (p['reason'] ?? '').toString(),
                          (p['created_at'] ?? '').toString(),
                        ],
                    ],
                  );
                },
                icon: const Icon(Icons.table_view_outlined),
              ),
              IconButton(
                tooltip: 'Export Blocked Phones PDF',
                onPressed: () {
                  final list = blockedPhonesAsync.asData?.value ?? const [];
                  AdminExportHelper.exportPdf(
                    context,
                    title: 'Ispilo Blocked Phone Numbers',
                    headers: const ['Phone', 'Reason', 'Blocked Date'],
                    rows: [
                      for (final p in list)
                        [
                          (p['phone'] ?? '').toString(),
                          (p['reason'] ?? '').toString(),
                          (p['created_at'] ?? '').toString().split('T').first,
                        ],
                    ],
                  );
                },
                icon: const Icon(Icons.picture_as_pdf_outlined),
              ),
              IconButton(
                tooltip: 'Refresh Blocked Phones',
                onPressed: () => ref.invalidate(adminBlockedPhonesProvider),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          SoftSurface(
            radius: 20,
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Type a phone number manually to permanently block it from logging in, registering, or resetting passwords.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                LayoutBuilder(
                  builder: (ctx, constraints) {
                    final isWide = constraints.maxWidth >= 600;
                    final phoneField = TextField(
                      controller: _blockPhoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Phone Number (e.g. 0712345678 or +254712345678)',
                        prefixIcon: Icon(Icons.phone_disabled_rounded),
                      ),
                    );
                    final reasonField = TextField(
                      controller: _blockPhoneReasonCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Reason (optional)',
                        prefixIcon: Icon(Icons.notes_rounded),
                      ),
                    );
                    if (isWide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 2, child: phoneField),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(flex: 2, child: reasonField),
                          const SizedBox(width: AppSpacing.sm),
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: scheme.error,
                                foregroundColor: scheme.onError,
                                minimumSize: const Size(140, 50),
                              ),
                              onPressed: _blockingPhone ? null : _blockPhoneNumber,
                              icon: _blockingPhone
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.block_rounded),
                              label: Text(_blockingPhone ? 'Blocking...' : 'Block'),
                            ),
                          ),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        phoneField,
                        const SizedBox(height: AppSpacing.sm),
                        reasonField,
                        const SizedBox(height: AppSpacing.sm),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: scheme.error,
                              foregroundColor: scheme.onError,
                            ),
                            onPressed: _blockingPhone ? null : _blockPhoneNumber,
                            icon: _blockingPhone
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.block_rounded),
                            label: Text(
                              _blockingPhone ? 'Blocking...' : 'Block Phone Number',
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          blockedPhonesAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => AppErrorView(
              title: 'Could not load blocked phones',
              error: e,
              onRetry: () => ref.invalidate(adminBlockedPhonesProvider),
            ),
            data: (phones) {
              if (phones.isEmpty) {
                return SoftSurface(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: const Text('No phone numbers are currently blocked.'),
                );
              }
              return Column(
                children: [
                  for (final p in phones) ...[
                    _BlockedPhoneTile(
                      entry: p,
                      onUnblock: () => _unblockPhoneNumber(p),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                ],
              );
            },
          ),

          const SizedBox(height: AppSpacing.lg),

          // 3. Tracked Devices & Real-Time Flagging
          Row(
            children: [
              Icon(Icons.devices_other_rounded, color: scheme.error),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Tracked Devices (Anti-Fraud & Real-Time Flagging)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh Devices',
                onPressed: () => ref.invalidate(adminTrackedDevicesProvider),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          devicesAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => AppErrorView(
              title: 'Could not load tracked devices',
              error: e,
              onRetry: () => ref.invalidate(adminTrackedDevicesProvider),
            ),
            data: (devices) {
              if (devices.isEmpty) {
                return SoftSurface(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: const Text('No tracked devices yet.'),
                );
              }
              return Column(
                children: [
                  for (final d in devices) ...[
                    _DeviceTile(
                      device: d,
                      onToggleBlock: () => _toggleDeviceBlock(d),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.device, required this.onToggleBlock});

  final Map<String, dynamic> device;
  final VoidCallback onToggleBlock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hash = device['fingerprint_hash']?.toString() ?? '';
    final shortHash = hash.length > 14 ? '${hash.substring(0, 14)}...' : hash;
    final platform = device['platform']?.toString() ?? 'unknown';
    final label = device['device_label']?.toString() ?? '';
    final blocked = device['is_blocked'] == true;
    final reason = device['block_reason']?.toString() ?? '';
    final linked = device['linked_accounts'] ?? 0;
    final seenCount = device['seen_count'] ?? 0;

    return SoftSurface(
      radius: 18,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: blocked
                  ? scheme.errorContainer
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              blocked ? Icons.block_rounded : Icons.smartphone_rounded,
              color: blocked ? scheme.onErrorContainer : scheme.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.isNotEmpty ? label : '$platform · $shortHash',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'ID: $shortHash · Platform: $platform · Linked accounts: $linked · Seen: $seenCount',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (blocked && reason.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Blocked: $reason',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          blocked
              ? OutlinedButton(
                  onPressed: onToggleBlock,
                  child: const Text('Unblock'),
                )
              : FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  ),
                  onPressed: onToggleBlock,
                  child: const Text('Flag'),
                ),
        ],
      ),
    );
  }
}

class _BlockedPhoneTile extends StatelessWidget {
  const _BlockedPhoneTile({required this.entry, required this.onUnblock});

  final Map<String, dynamic> entry;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final phone = entry['phone']?.toString() ?? '';
    final reason = entry['reason']?.toString() ?? '';
    final created = entry['created_at']?.toString() ?? '';

    return SoftSurface(
      radius: 18,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: scheme.errorContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.phone_disabled_rounded,
              color: scheme.onErrorContainer,
              size: 20,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  phone,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (reason.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    reason,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (created.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Blocked: ${created.split('T').first}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          OutlinedButton(
            onPressed: onUnblock,
            child: const Text('Unblock'),
          ),
        ],
      ),
    );
  }
}
