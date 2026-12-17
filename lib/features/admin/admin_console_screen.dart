import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/security/admin_pin_lock.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/soft_surface.dart';
import '../briefings/data/briefing_repository.dart';
import '../support_issues/data/support_chat_repository.dart';
import 'admin_system_security_tab.dart';
import 'data/admin_repository.dart';

class AdminConsoleScreen extends ConsumerStatefulWidget {
  const AdminConsoleScreen({super.key});

  @override
  ConsumerState<AdminConsoleScreen> createState() => _AdminConsoleScreenState();
}

class _AdminConsoleScreenState extends ConsumerState<AdminConsoleScreen> {
  Future<void> _sendSmsDialog() async {
    final toCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send Admin SMS'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: toCtrl,
              decoration: const InputDecoration(labelText: 'Phone (+254...)'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: msgCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Message'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (ok == true && toCtrl.text.trim().isNotEmpty) {
      await ref
          .read(adminRepositoryProvider)
          .sendAdminSms(to: toCtrl.text.trim(), message: msgCtrl.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('SMS sent.')));
      }
    }
    toCtrl.dispose();
    msgCtrl.dispose();
  }

  Future<void> _sendCriticalAlertDialog() async {
    final titleCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Broadcast Critical Alert'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: msgCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Alert Message'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send Alert'),
          ),
        ],
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      await ref
          .read(adminRepositoryProvider)
          .sendCriticalAlert(
            title: titleCtrl.text.trim(),
            message: msgCtrl.text.trim(),
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Critical alert dispatched.')),
        );
      }
    }
    titleCtrl.dispose();
    msgCtrl.dispose();
  }

  Future<void> _userAction(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> user,
    String action,
  ) async {
    final id = (user['id'] ?? user['user_id'] ?? '').toString();
    if (id.isEmpty) return;
    final label = (user['name'] ?? user['username'] ?? user['phone'] ?? 'User')
        .toString();
    final repo = ref.read(adminRepositoryProvider);
    try {
      switch (action) {
        case 'flag':
          await _flagUserDialog(context, ref, id, label);
          return;
        case 'role':
          final roleCtrl = TextEditingController(
            text: (user['role'] ?? 'customer').toString(),
          );
          final ok = await showDialog<bool>(
            context: context,
            builder: (dCtx) => AlertDialog(
              title: Text('Change Role · $label'),
              content: TextField(
                controller: roleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Role (customer, technician, isp, admin)',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dCtx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dCtx, true),
                  child: const Text('Save'),
                ),
              ],
            ),
          );
          if (ok == true && roleCtrl.text.trim().isNotEmpty) {
            await repo.changeUserRole(id, roleCtrl.text.trim());
          }
          roleCtrl.dispose();
          break;
        case 'active':
          await repo.setUserStatus(id, 'active');
          break;
        case 'suspended':
          if (!await _confirm(
            context,
            title: 'Suspend $label?',
            message: 'The account will be signed out immediately and cannot use Ispilo until reactivated.',
            confirmLabel: 'Suspend',
          )) {
            return;
          }
          await repo.setUserStatus(id, 'suspended');
          break;
        case 'delete':
          if (!await _confirm(
            context,
            title: 'Delete $label?',
            message: 'This revokes access now and schedules the data for retention review. This cannot be undone from the app.',
            confirmLabel: 'Delete',
            destructive: true,
          )) {
            return;
          }
          await repo.deleteUser(id);
          break;
      }
      ref.invalidate(adminUsersProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Account $action applied.')));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Action failed: ${_errorText(error)}')),
        );
      }
    }
  }

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(ctx).colorScheme.error,
                  )
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _flagUserDialog(
    BuildContext context,
    WidgetRef ref,
    String userId,
    String label,
  ) async {
    const categories = [
      'fraud',
      'payment_scam',
      'impersonation',
      'harassment',
      'spam',
      'fake_listing',
      'abusive_content',
      'other',
    ];
    var category = 'fraud';
    var action = 'monitor';
    final reason = TextEditingController();
    final password = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Flag $label'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    for (final item in categories)
                      DropdownMenuItem(
                        value: item,
                        child: Text(item.replaceAll('_', ' ')),
                      ),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => category = value ?? 'other'),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: action,
                  decoration: const InputDecoration(labelText: 'Action'),
                  items: const [
                    DropdownMenuItem(value: 'none', child: Text('Record only')),
                    DropdownMenuItem(
                      value: 'monitor',
                      child: Text('Monitor account'),
                    ),
                    DropdownMenuItem(
                      value: 'suspend',
                      child: Text('Suspend account'),
                    ),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => action = value ?? 'none'),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: reason,
                  maxLines: 3,
                  maxLength: 4000,
                  decoration: const InputDecoration(
                    labelText: 'Reason (visible to the safety team)',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (action == 'suspend') ...[
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: password,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Your admin password (step-up)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Flag account'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      if (reason.text.trim().length < 10) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Add at least 10 characters explaining the flag.'),
            ),
          );
        }
      } else if (action == 'suspend' && password.text.trim().isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Re-enter your admin password to suspend.'),
            ),
          );
        }
      } else {
        try {
          await ref
              .read(adminRepositoryProvider)
              .flagUser(
                userId,
                category: category,
                reason: reason.text,
                action: action,
                password: password.text,
              );
          ref.invalidate(adminUsersProvider);
          if (context.mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Account flagged.')));
          }
        } catch (error) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Could not flag account: ${_errorText(error)}'),
              ),
            );
          }
        }
      }
    }
    reason.dispose();
    password.dispose();
  }

  Future<void> _openBriefingsManager(
    BuildContext context,
    WidgetRef ref,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 720),
      builder: (ctx) => _AdminBriefingsSheet(parentRef: ref),
    );
    ref.invalidate(adminBriefingsProvider);
  }

  String _errorText(Object error) {
    final raw = error is DioException ? error.response?.data : null;
    if (raw is Map && raw['message'] != null) {
      return raw['message'].toString();
    }
    return 'please try again.';
  }

  @override
  Widget build(BuildContext context) {
    final dbAsync = ref.watch(adminDbOverviewProvider);
    final usersAsync = ref.watch(adminUsersProvider);
    final deletionsAsync = ref.watch(adminDeletionsProvider);
    final verifAsync = ref.watch(adminVerificationsProvider);
    final disputesAsync = ref.watch(adminDisputesProvider);
    final flagsAsync = ref.watch(adminFlagsProvider);
    final reviewsAsync = ref.watch(adminReviewsProvider);
    final promosAsync = ref.watch(adminPromotionsProvider);
    final speedAsync = ref.watch(adminSpeedTestsProvider);
    final settlementsAsync = ref.watch(adminSettlementsProvider);
    final taxAsync = ref.watch(adminTaxRatesProvider);
    final auditAsync = ref.watch(adminAuditLogsProvider);
    final monitoringAsync = ref.watch(adminMonitoringProvider);
    final smsBalanceAsync = ref.watch(adminSmsBalanceProvider);
    final supportReportsAsync = ref.watch(adminSupportReportsProvider);
    final billingFlagsAsync = ref.watch(adminBillingFlagsProvider);
    final appReleasesAsync = ref.watch(adminAppReleasesProvider);
    final contentPagesAsync = ref.watch(adminContentPagesProvider);
    final stackHiddenAsync = ref.watch(adminStackHiddenProvider);
    final stackReportsAsync = ref.watch(adminStackReportsProvider);
    final briefingsAsync = ref.watch(adminBriefingsProvider);
    final supportThreadsAsync = ref.watch(adminSupportThreadsProvider);
    final directChatsAsync = ref.watch(adminDirectChatsProvider);

    return DefaultTabController(
      length: 9,
      child: Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('IspiloTeam Admin Console'),
          actions: [
            IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => context.push('/settings'),
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabs: [
              const Tab(text: 'Overview & Audit'),
              Tab(text: 'Users (${usersAsync.asData?.value.length ?? 0})'),
              Tab(
                text: 'Verifications (${verifAsync.asData?.value.length ?? 0})',
              ),
              Tab(
                text:
                    'Safety (${(disputesAsync.asData?.value.length ?? 0) + (flagsAsync.asData?.value.length ?? 0)})',
              ),
              Tab(text: 'Promos (${promosAsync.asData?.value.length ?? 0})'),
              const Tab(text: 'SMS, Tax & Outbox'),
              Tab(
                text:
                    'Support (${supportThreadsAsync.asData?.value.length ?? 0})',
              ),
              Tab(
                text: 'Chats (${directChatsAsync.asData?.value.length ?? 0})',
              ),
              const Tab(text: 'System & Devices'),
            ],
          ),
        ),
        body: ResponsivePageFrame(
          maxWidth: 1080,
          child: TabBarView(
          children: [
            // 1. Overview & Audit
            ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => context.push('/stack'),
                      icon: const Icon(Icons.forum_outlined),
                      label: const Text('ISPilo Stack'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => context.push('/social'),
                      icon: const Icon(Icons.dynamic_feed_outlined),
                      label: const Text('ISPilo Social'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => context.push('/stack/admin/moderation'),
                      icon: const Icon(Icons.gavel_outlined),
                      label: const Text('Stack Moderation'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => context.push('/social/admin/reports'),
                      icon: const Icon(Icons.public_outlined),
                      label: const Text('Social Moderation'),
                    ),
                    FilledButton.icon(
                      onPressed: () => context.push('/admin/billing'),
                      icon: const Icon(Icons.receipt_long_outlined),
                      label: const Text('Billing Admin'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => context.push('/admin/content'),
                      icon: const Icon(Icons.upload_file_rounded),
                      label: const Text('App Releases & Content'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => context.push('/admin/support-reports'),
                      icon: const Icon(Icons.support_agent_outlined),
                      label: const Text('Reports & Feature Requests'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _sendCriticalAlertDialog,
                      icon: const Icon(Icons.warning_amber_rounded),
                      label: const Text('Critical Alert'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await ref.read(adminRepositoryProvider).exportAudit();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Audit export triggered.'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Export Audit'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await ref
                            .read(adminRepositoryProvider)
                            .purgeExpiredRetention();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Expired retention records purged.',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.cleaning_services_outlined),
                      label: const Text('Purge Retention'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final pkgCtrl = TextEditingController();
                        var status = 'approved';
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (dCtx) => StatefulBuilder(
                            builder: (dCtx, setModalState) => AlertDialog(
                              title: const Text('Moderate ISP Package'),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextField(
                                    controller: pkgCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Package ID',
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  DropdownButtonFormField<String>(
                                    initialValue: status,
                                    items: const [
                                      DropdownMenuItem(
                                        value: 'approved',
                                        child: Text('Approve'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'rejected',
                                        child: Text('Reject'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'suspended',
                                        child: Text('Suspend'),
                                      ),
                                    ],
                                    onChanged: (v) => setModalState(
                                      () => status = v ?? status,
                                    ),
                                  ),
                                ],
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dCtx, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(dCtx, true),
                                  child: const Text('Apply'),
                                ),
                              ],
                            ),
                          ),
                        );
                        if (ok == true && pkgCtrl.text.trim().isNotEmpty) {
                          await ref
                              .read(adminRepositoryProvider)
                              .moderatePackage(pkgCtrl.text.trim(), status);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Package $status.')),
                            );
                          }
                        }
                        pkgCtrl.dispose();
                      },
                      icon: const Icon(Icons.inventory_2_outlined),
                      label: const Text('Moderate Package'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Builder(
                  builder: (tabCtx) {
                    void jumpTab(int index) {
                      DefaultTabController.of(tabCtx).animateTo(index);
                    }

                    final smsBal = smsBalanceAsync.asData?.value;
                    final smsLabel = smsBal == null
                        ? '…'
                        : (smsBal['balance'] ??
                                  smsBal['credits'] ??
                                  smsBal['amount'] ??
                                  'Ready')
                              .toString();

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Admin Operations & Queues',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: [
                                _AdminBlockCard(
                                  icon: Icons.people_outline_rounded,
                                  title: 'Users & Deletions',
                                  value:
                                      '${usersAsync.asData?.value.length ?? 0}',
                                  subtitle:
                                      '${deletionsAsync.asData?.value.length ?? 0} deletion reqs',
                                  onTap: () => jumpTab(1),
                                ),
                                _AdminBlockCard(
                                  icon: Icons.verified_user_outlined,
                                  title: 'Verifications',
                                  value:
                                      '${verifAsync.asData?.value.length ?? 0}',
                                  subtitle: 'Identity queue',
                                  onTap: () => jumpTab(2),
                                ),
                                _AdminBlockCard(
                                  icon: Icons.shield_outlined,
                                  title: 'Safety & Reviews',
                                  value:
                                      '${(disputesAsync.asData?.value.length ?? 0) + (flagsAsync.asData?.value.length ?? 0)}',
                                  subtitle:
                                      '${reviewsAsync.asData?.value.length ?? 0} reviews · ${monitoringAsync.asData?.value.length ?? 0} watched',
                                  onTap: () => jumpTab(3),
                                ),
                                _AdminBlockCard(
                                  icon: Icons.campaign_outlined,
                                  title: 'Promos & Speed',
                                  value:
                                      '${promosAsync.asData?.value.length ?? 0}',
                                  subtitle:
                                      '${speedAsync.asData?.value.length ?? 0} speed tests',
                                  onTap: () => jumpTab(4),
                                ),
                                _AdminBlockCard(
                                  icon: Icons.support_agent_outlined,
                                  title: 'Support Reports',
                                  value:
                                      '${supportReportsAsync.asData?.value.length ?? 0}',
                                  subtitle: 'Issues & requests',
                                  onTap: () =>
                                      context.push('/admin/support-reports'),
                                ),
                                _AdminBlockCard(
                                  icon: Icons.receipt_long_outlined,
                                  title: 'Billing Flags',
                                  value:
                                      '${billingFlagsAsync.asData?.value.length ?? 0}',
                                  subtitle: 'Open billing flags',
                                  onTap: () => context.push('/admin/billing'),
                                ),
                                _AdminBlockCard(
                                  icon: Icons.gavel_outlined,
                                  title: 'Stack Moderation',
                                  value:
                                      '${(stackHiddenAsync.asData?.value.length ?? 0) + (stackReportsAsync.asData?.value.length ?? 0)}',
                                  subtitle:
                                      '${stackHiddenAsync.asData?.value.length ?? 0} hidden · ${stackReportsAsync.asData?.value.length ?? 0} reports',
                                  onTap: () =>
                                      context.push('/stack/admin/moderation'),
                                ),
                                _AdminBlockCard(
                                  icon: Icons.upload_file_rounded,
                                  title: 'Releases & Content',
                                  value:
                                      '${appReleasesAsync.asData?.value.length ?? 0}',
                                  subtitle:
                                      '${contentPagesAsync.asData?.value.length ?? 0} content pages',
                                  onTap: () => context.push('/admin/content'),
                                ),
                                _AdminBlockCard(
                                  icon: Icons.newspaper_rounded,
                                  title: 'ISP Briefings',
                                  value:
                                      '${briefingsAsync.asData?.value.where((b) => b['status'] == 'pending').length ?? 0}',
                                  subtitle:
                                      '${briefingsAsync.asData?.value.length ?? 0} total · post or approve',
                                  onTap: () => _openBriefingsManager(context, ref),
                                ),
                                _AdminBlockCard(
                                  icon: Icons.sms_outlined,
                                  title: 'SMS & Settlements',
                                  value: smsLabel,
                                  subtitle:
                                      '${settlementsAsync.asData?.value.length ?? 0} outbox · ${taxAsync.asData?.value.length ?? 0} tax rates',
                                  onTap: () => jumpTab(5),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: dbAsync.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (e, _) => Text('DB Overview unavailable: $e'),
                      data: (data) => _DatabaseOverviewBlocks(data: data),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Recent Audit Logs',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: AppSpacing.xs),
                auditAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Text('Audit unavailable: $e'),
                  data: (logs) => Column(
                    children: [
                      for (final l in logs.take(20))
                        Card(
                          child: ListTile(
                            title: Text(
                              '${l['event'] ?? l['action'] ?? 'Event'}',
                            ),
                            subtitle: Text(
                              '${l['actor_id'] ?? ''} · ${l['created_at'] ?? ''}',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),

            // 2. Users & Deletions
            ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                Text(
                  'Account Deletion Requests',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                deletionsAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Error: $e'),
                  data: (list) => Column(
                    children: [
                      if (list.isEmpty)
                        const ListTile(title: Text('No pending deletions.')),
                      for (final d in list)
                        Card(
                          child: ListTile(
                            title: Text(
                              '${d['username'] ?? d['user_id'] ?? 'User'}',
                            ),
                            subtitle: Text('${d['reason'] ?? ''}'),
                            trailing: FilledButton.tonal(
                              onPressed: () async {
                                await ref
                                    .read(adminRepositoryProvider)
                                    .approveDeletion(
                                      (d['id'] ?? '').toString(),
                                    );
                                ref.invalidate(adminDeletionsProvider);
                              },
                              child: const Text('Approve'),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Users',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        final nameCtrl = TextEditingController();
                        final phoneCtrl = TextEditingController();
                        final passCtrl = TextEditingController();
                        var role = 'customer';
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (dCtx) => StatefulBuilder(
                            builder: (dCtx, setModalState) => AlertDialog(
                              title: const Text('Create User'),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextField(
                                    controller: nameCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Full Name',
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  TextField(
                                    controller: phoneCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Phone (+254...)',
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  TextField(
                                    controller: passCtrl,
                                    obscureText: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Password',
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  DropdownButtonFormField<String>(
                                    initialValue: role,
                                    decoration: const InputDecoration(
                                      labelText: 'Role',
                                    ),
                                    items: const [
                                      DropdownMenuItem(
                                        value: 'customer',
                                        child: Text('Customer'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'technician',
                                        child: Text('Technician'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'isp',
                                        child: Text('ISP'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'admin',
                                        child: Text('Admin'),
                                      ),
                                    ],
                                    onChanged: (v) => setModalState(
                                      () => role = v ?? 'customer',
                                    ),
                                  ),
                                ],
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dCtx, false),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(dCtx, true),
                                  child: const Text('Create'),
                                ),
                              ],
                            ),
                          ),
                        );
                        if (ok == true && nameCtrl.text.trim().isNotEmpty) {
                          await ref
                              .read(adminRepositoryProvider)
                              .createUser(
                                name: nameCtrl.text.trim(),
                                phone: phoneCtrl.text.trim(),
                                role: role,
                                password: passCtrl.text.trim(),
                              );
                          ref.invalidate(adminUsersProvider);
                        }
                        nameCtrl.dispose();
                        phoneCtrl.dispose();
                        passCtrl.dispose();
                      },
                      icon: const Icon(
                        Icons.person_add_alt_1_outlined,
                        size: 18,
                      ),
                      label: const Text('Create User'),
                    ),
                  ],
                ),
                usersAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Text('Error: $e'),
                  data: (users) => Column(
                    children: [
                      for (final u in users)
                        Card(
                          child: ListTile(
                            title: Text(
                              '${u['name'] ?? u['username'] ?? u['phone'] ?? 'User'}',
                            ),
                            subtitle: Text(
                              '${u['role'] ?? ''} · ${u['status'] ?? 'active'}',
                            ),
                            trailing: PopupMenuButton<String>(
                              onSelected: (action) =>
                                  _userAction(context, ref, u, action),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'active',
                                  child: Text('Activate'),
                                ),
                                PopupMenuItem(
                                  value: 'suspended',
                                  child: Text('Suspend'),
                                ),
                                PopupMenuItem(
                                  value: 'role',
                                  child: Text('Change role'),
                                ),
                                PopupMenuItem(
                                  value: 'flag',
                                  child: Text('Flag account'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete User'),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),

            // 3. Identity Verifications
            verifAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(
                child: TextButton.icon(
                  onPressed: () => ref.invalidate(adminVerificationsProvider),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Could not load verifications. Retry'),
                ),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return const Center(
                    child: Text('No pending identity verifications.'),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  itemCount: items.length,
                  itemBuilder: (ctx, i) {
                    final v = items[i];
                    final id = (v['id'] ?? '').toString();
                    final status = (v['status'] ?? '').toString().toLowerCase();
                    final isApproved =
                        status == 'approved' || status == 'verified';
                    final rawIdNum = (v['id_number'] ?? '').toString();
                    final rawPhone = (v['phone'] ?? '').toString();
                    final shownIdNum = isApproved && rawIdNum.isNotEmpty
                        ? maskPrivateRecord(rawIdNum)
                        : rawIdNum;
                    final shownPhone = isApproved && rawPhone.isNotEmpty
                        ? maskPrivateRecord(rawPhone)
                        : rawPhone;
                    return Card(
                      child: ListTile(
                        title: Text(
                          '${v['full_name'] ?? v['verified_name'] ?? v['user_id'] ?? 'Applicant'}',
                        ),
                        subtitle: Text(
                          [
                            '${v['document_type'] ?? ''} · ${v['status'] ?? ''}',
                            if (shownIdNum.isNotEmpty) 'ID: $shownIdNum',
                            if (shownPhone.isNotEmpty) 'Phone: $shownPhone',
                            if (isApproved) 'Masked & verified',
                          ].join(' · '),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Reject',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () async {
                                await ref
                                    .read(adminRepositoryProvider)
                                    .rejectIdentity(id);
                                ref.invalidate(adminVerificationsProvider);
                              },
                            ),
                            FilledButton.tonal(
                              onPressed: () async {
                                await ref
                                    .read(adminRepositoryProvider)
                                    .approveIdentity(id);
                                ref.invalidate(adminVerificationsProvider);
                              },
                              child: const Text('Approve'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),

            // 4. Trust & Safety (Disputes, Flags, Reviews)
            ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                Text(
                  'Disputes',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                disputesAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Error: $e'),
                  data: (list) => Column(
                    children: [
                      if (list.isEmpty)
                        const ListTile(title: Text('No open disputes.')),
                      for (final d in list)
                        Card(
                          child: ListTile(
                            title: Text(
                              '${d['reason'] ?? 'Dispute'} · ${d['status'] ?? ''}',
                            ),
                            subtitle: Text('${d['description'] ?? ''}'),
                            trailing: FilledButton.tonal(
                              onPressed: () async {
                                await ref
                                    .read(adminRepositoryProvider)
                                    .resolveDispute(
                                      (d['id'] ?? '').toString(),
                                      'resolved',
                                    );
                                ref.invalidate(adminDisputesProvider);
                              },
                              child: const Text('Resolve'),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Customer Flags',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                flagsAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Error: $e'),
                  data: (list) => Column(
                    children: [
                      if (list.isEmpty)
                        const ListTile(title: Text('No flags.')),
                      for (final f in list)
                        Card(
                          child: ListTile(
                            title: Text(
                              '${f['category'] ?? 'Flag'} · ${f['status'] ?? ''}',
                            ),
                            subtitle: Text('${f['description'] ?? ''}'),
                            trailing: FilledButton.tonal(
                              onPressed: () async {
                                await ref
                                    .read(adminRepositoryProvider)
                                    .reviewFlag(
                                      (f['id'] ?? '').toString(),
                                      'reviewed',
                                      'Reviewed by admin',
                                    );
                                ref.invalidate(adminFlagsProvider);
                              },
                              child: const Text('Mark Reviewed'),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Pending Reviews Moderation',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                reviewsAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Error: $e'),
                  data: (list) => Column(
                    children: [
                      if (list.isEmpty)
                        const ListTile(title: Text('No pending reviews.')),
                      for (final r in list)
                        Card(
                          child: ListTile(
                            title: Text('${r['comment'] ?? 'Review'}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  onPressed: () async {
                                    await ref
                                        .read(adminRepositoryProvider)
                                        .moderateReview(
                                          (r['id'] ?? '').toString(),
                                          'approved',
                                        );
                                    ref.invalidate(adminReviewsProvider);
                                  },
                                  child: const Text('Approve'),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () async {
                                    await ref
                                        .read(adminRepositoryProvider)
                                        .deleteReview(
                                          (r['id'] ?? '').toString(),
                                        );
                                    ref.invalidate(adminReviewsProvider);
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Monitored Accounts',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                monitoringAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Error: $e'),
                  data: (list) => Column(
                    children: [
                      if (list.isEmpty)
                        const ListTile(
                          title: Text('No accounts under monitoring.'),
                        ),
                      for (final m in list)
                        Card(
                          child: ListTile(
                            title: Text(
                              '${m['username'] ?? m['user_id'] ?? 'User'}',
                            ),
                            subtitle: Text(
                              '${m['reason'] ?? m['status'] ?? ''}',
                            ),
                            trailing: TextButton(
                              onPressed: () async {
                                await ref
                                    .read(adminRepositoryProvider)
                                    .releaseMonitoring(
                                      (m['user_id'] ?? m['id'] ?? '')
                                          .toString(),
                                    );
                                ref.invalidate(adminMonitoringProvider);
                              },
                              child: const Text('Release'),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),

            // 5. Promotions & Speed Tests
            ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                Text(
                  'Promotions',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                promosAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Error: $e'),
                  data: (list) => Column(
                    children: [
                      if (list.isEmpty)
                        const ListTile(title: Text('No promotions.')),
                      for (final p in list)
                        Card(
                          child: ListTile(
                            title: Text(
                              '${p['placement'] ?? 'Promo'} · ${p['status'] ?? ''}',
                            ),
                            subtitle: Text(
                              '${p['currency'] ?? 'KES'} ${p['amount'] ?? 0}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () async {
                                    await ref
                                        .read(adminRepositoryProvider)
                                        .rejectPromotion(
                                          (p['id'] ?? '').toString(),
                                        );
                                    ref.invalidate(adminPromotionsProvider);
                                  },
                                ),
                                FilledButton.tonal(
                                  onPressed: () async {
                                    await ref
                                        .read(adminRepositoryProvider)
                                        .approvePromotion(
                                          (p['id'] ?? '').toString(),
                                        );
                                    ref.invalidate(adminPromotionsProvider);
                                  },
                                  child: const Text('Approve'),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Speed Tests Queue',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final now = DateTime.now();
                        await ref
                            .read(adminRepositoryProvider)
                            .aggregateSpeedTests(now.year, now.month);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Speed tests aggregated.'),
                            ),
                          );
                        }
                      },
                      child: const Text('Aggregate Month'),
                    ),
                  ],
                ),
                speedAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Error: $e'),
                  data: (list) => Column(
                    children: [
                      if (list.isEmpty)
                        const ListTile(title: Text('Queue is empty.')),
                      for (final s in list)
                        Card(
                          child: ListTile(
                            title: Text(
                              '${s['isp_name'] ?? 'ISP'} · ${s['download_mbps'] ?? 0} Mbps',
                            ),
                            subtitle: Text('Status: ${s['status'] ?? ''}'),
                            trailing: FilledButton.tonal(
                              onPressed: () async {
                                await ref
                                    .read(adminRepositoryProvider)
                                    .moderateSpeedTest(
                                      (s['id'] ?? '').toString(),
                                      'approved',
                                    );
                                ref.invalidate(adminSpeedTestsProvider);
                              },
                              child: const Text('Approve'),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),

            // 6. SMS, Tax Rates & Settlements Outbox
            ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                FilledButton.icon(
                  onPressed: _sendSmsDialog,
                  icon: const Icon(Icons.sms_outlined),
                  label: const Text('Send Admin SMS'),
                ),
                const SizedBox(height: AppSpacing.sm),
                smsBalanceAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (bal) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.account_balance_wallet_outlined),
                      title: Text(
                        'SMS Gateway Balance: ${bal['balance'] ?? bal['credits'] ?? bal['amount'] ?? 'N/A'}',
                      ),
                      subtitle: Text(
                        bal.entries
                            .map((e) => '${e.key}: ${e.value}')
                            .join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Settlements Outbox',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                settlementsAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Error: $e'),
                  data: (list) => Column(
                    children: [
                      if (list.isEmpty)
                        const ListTile(title: Text('Outbox is empty.')),
                      for (final s in list)
                        Card(
                          child: ListTile(
                            title: Text(
                              '${s['reference'] ?? s['id'] ?? 'Settlement'}',
                            ),
                            subtitle: Text('${s['status'] ?? ''}'),
                            trailing: TextButton(
                              onPressed: () async {
                                await ref
                                    .read(adminRepositoryProvider)
                                    .retrySettlement(
                                      (s['id'] ?? '').toString(),
                                    );
                                ref.invalidate(adminSettlementsProvider);
                              },
                              child: const Text('Retry'),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'System Tax Rates & Units',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        final nameCtrl = TextEditingController();
                        final symCtrl = TextEditingController();
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (dCtx) => AlertDialog(
                            title: const Text('Add System Unit'),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextField(
                                  controller: nameCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Unit Name',
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                TextField(
                                  controller: symCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Symbol (e.g. Mbps)',
                                  ),
                                ),
                              ],
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dCtx, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(dCtx, true),
                                child: const Text('Add'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true && nameCtrl.text.trim().isNotEmpty) {
                          await ref
                              .read(adminRepositoryProvider)
                              .createSystemUnit(
                                nameCtrl.text.trim(),
                                symCtrl.text.trim(),
                              );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('System unit added.'),
                              ),
                            );
                          }
                        }
                        nameCtrl.dispose();
                        symCtrl.dispose();
                      },
                      child: const Text('+ Unit'),
                    ),
                    TextButton(
                      onPressed: () async {
                        final nameCtrl = TextEditingController();
                        final rateCtrl = TextEditingController();
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (dCtx) => AlertDialog(
                            title: const Text('Add System Tax Rate'),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextField(
                                  controller: nameCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Tax Name',
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                TextField(
                                  controller: rateCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Rate (%)',
                                  ),
                                ),
                              ],
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dCtx, false),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(dCtx, true),
                                child: const Text('Add'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true && nameCtrl.text.trim().isNotEmpty) {
                          await ref
                              .read(adminRepositoryProvider)
                              .createAdminTaxRate(
                                nameCtrl.text.trim(),
                                double.tryParse(rateCtrl.text.trim()) ?? 0,
                              );
                          ref.invalidate(adminTaxRatesProvider);
                        }
                        nameCtrl.dispose();
                        rateCtrl.dispose();
                      },
                      child: const Text('+ Tax'),
                    ),
                  ],
                ),
                taxAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Error: $e'),
                  data: (list) => Column(
                    children: [
                      for (final t in list)
                        Card(
                          child: ListTile(
                            title: Text(
                              '${t['name'] ?? 'Tax'} (${t['rate'] ?? 0}%)',
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                await ref
                                    .read(adminRepositoryProvider)
                                    .deleteAdminTaxRate(
                                      (t['id'] ?? '').toString(),
                                    );
                                ref.invalidate(adminTaxRatesProvider);
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),

            // 7. Support Live Chat Threads (separated from real direct chats)
            const _AdminSupportTab(),

            // 8. Admin Direct Chats (by phone number)
            const _AdminDirectChatsTab(),

            // 9. Maintenance Mode, Startup Red Alert & Device Flagging
            const AdminSystemSecurityTab(),
          ],
        ),
        ),
      ),
    );
  }
}

class _AdminSupportTab extends ConsumerWidget {
  const _AdminSupportTab();

  Future<void> _addAutoResponseDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final kwCtrl = TextEditingController();
    final replyCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Add Support Auto-Response'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: kwCtrl,
              decoration: const InputDecoration(
                labelText: 'Trigger keywords (comma-separated)',
                hintText: 'e.g. price, mpesa, install',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: replyCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Agent reply message',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true &&
        kwCtrl.text.trim().isNotEmpty &&
        replyCtrl.text.trim().isNotEmpty) {
      final kws = kwCtrl.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
      await ref
          .read(supportChatRepositoryProvider)
          .adminCreateAutoResponse(
            keywords: kws,
            responseTemplate: replyCtrl.text.trim(),
          );
      ref.invalidate(adminAutoResponsesProvider);
    }
    kwCtrl.dispose();
    replyCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final threadsAsync = ref.watch(adminSupportThreadsProvider);
    final autoAsync = ref.watch(adminAutoResponsesProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(adminSupportThreadsProvider);
        ref.invalidate(adminAutoResponsesProvider);
      },
      child: threadsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            RaisedPanel(
              child: Column(
                children: [
                  const Text('Could not load support threads.'),
                  const SizedBox(height: AppSpacing.sm),
                  FilledButton.tonal(
                    onPressed: () =>
                        ref.invalidate(adminSupportThreadsProvider),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ],
        ),
        data: (threads) => ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            RaisedPanel(
              color: scheme.surfaceContainerLow,
              child: Row(
                children: [
                  Icon(Icons.support_agent_rounded, color: scheme.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Support Live Chats (Agent)',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Auto-greets customers & routes questions here. Replies appear in the customer chat box as Agent.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (threads.isEmpty)
              const RaisedPanel(
                child: Text('No support chat threads yet.'),
              )
            else
              for (final t in threads) ...[
                RaisedPanel(
                  padding: EdgeInsets.zero,
                  child: TactileActionTile(
                    icon: Icons.forum_outlined,
                    title: t.userPhone.isNotEmpty
                        ? '${t.userName} · ${t.userPhone}'
                        : t.userName,
                    subtitle: t.lastMessage.isEmpty
                        ? 'No messages yet'
                        : t.lastMessage,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (t.adminUnreadCount > 0) ...[
                          Badge(label: Text('${t.adminUnreadCount}')),
                          const SizedBox(width: 6),
                        ],
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    onTap: () => context.push(
                      '/admin/support/chat/${Uri.encodeComponent(t.id)}',
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            const SizedBox(height: AppSpacing.lg),
            RaisedPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Auto-Responses & FAQ Rules',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => _addAutoResponseDialog(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Add FAQ'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  autoAsync.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, _) => const Text('Could not load FAQ rules.'),
                    data: (rules) {
                      if (rules.isEmpty) {
                        return const Text('No FAQ auto-responses configured.');
                      }
                      return Column(
                        children: [
                          for (final r in rules)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                '${r.intent.toUpperCase()} · ${r.triggerKeywords.join(', ')}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(r.responseTemplate),
                              trailing: r.intent == 'greeting' ||
                                      r.intent == 'closing'
                                  ? null
                                  : IconButton(
                                      tooltip: 'Delete rule',
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () async {
                                        await ref
                                            .read(supportChatRepositoryProvider)
                                            .adminDeleteAutoResponse(r.id);
                                        ref.invalidate(
                                          adminAutoResponsesProvider,
                                        );
                                      },
                                    ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminDirectChatsTab extends ConsumerStatefulWidget {
  const _AdminDirectChatsTab();

  @override
  ConsumerState<_AdminDirectChatsTab> createState() =>
      _AdminDirectChatsTabState();
}

class _AdminDirectChatsTabState extends ConsumerState<_AdminDirectChatsTab> {
  final _phoneCtrl = TextEditingController();
  bool _opening = false;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _openByPhone() async {
    final phone = _phoneCtrl.text.trim();
    if (phone.isEmpty || _opening) return;
    setState(() => _opening = true);
    try {
      final result = await ref
          .read(supportChatRepositoryProvider)
          .adminOpenDirectChatByPhone(phone);
      ref.invalidate(adminDirectChatsProvider);
      _phoneCtrl.clear();
      if (mounted) {
        context.push(
          '/social/chat/${Uri.encodeComponent(result.userId)}?name=${Uri.encodeQueryComponent(result.name)}',
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No active user found with that phone number.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chatsAsync = ref.watch(adminDirectChatsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return RefreshIndicator(
      onRefresh: () => ref.refresh(adminDirectChatsProvider.future),
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          RaisedPanel(
            color: scheme.surfaceContainerLow,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chat Any User Direct via Phone Number',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Direct 1-on-1 conversations (separate from Support quick-action threads).',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          hintText: 'Enter phone (+2547... or 07...)',
                          prefixIcon: Icon(Icons.phone_outlined),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton.icon(
                      onPressed: _opening ? null : _openByPhone,
                      icon: const Icon(Icons.chat_outlined, size: 18),
                      label: Text(_opening ? 'Opening…' : 'Open chat'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          chatsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => const RaisedPanel(
              child: Text('Could not load direct admin chats.'),
            ),
            data: (items) {
              if (items.isEmpty) {
                return const RaisedPanel(
                  child: Text('No direct admin chats started yet.'),
                );
              }
              return Column(
                children: [
                  for (final item in items) ...[
                    RaisedPanel(
                      padding: EdgeInsets.zero,
                      child: TactileActionTile(
                        icon: Icons.person_outline_rounded,
                        title: item.peerPhone.isNotEmpty
                            ? '${item.peerName} · ${item.peerPhone}'
                            : item.peerName,
                        subtitle: item.lastMessage.isEmpty
                            ? 'Role: ${item.peerRole}'
                            : item.lastMessage,
                        onTap: () => context.push(
                          '/social/chat/${Uri.encodeComponent(item.peerId)}?name=${Uri.encodeQueryComponent(item.peerName)}',
                        ),
                      ),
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

class _AdminBlockCard extends StatelessWidget {
  const _AdminBlockCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Container(
        width: 175,
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: scheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DatabaseOverviewBlocks extends StatelessWidget {
  const _DatabaseOverviewBlocks({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scalarEntries = <MapEntry<String, dynamic>>[];
    final mapEntries = <MapEntry<String, Map<String, dynamic>>>[];

    for (final entry in data.entries) {
      if (entry.value is Map) {
        mapEntries.add(
          MapEntry(entry.key, Map<String, dynamic>.from(entry.value as Map)),
        );
      } else if (entry.value is! List) {
        scalarEntries.add(entry);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Platform & Database Metrics',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (scalarEntries.isNotEmpty)
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final entry in scalarEntries)
                Container(
                  width: 165,
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${entry.value}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        entry.key.replaceAll('_', ' '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        for (final section in mapEntries) ...[
          const SizedBox(height: AppSpacing.md),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  section.key.replaceAll('_', ' ').toUpperCase(),
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final sub in section.value.entries)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Text(
                          '${sub.key.replaceAll('_', ' ')}: ${sub.value}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _AdminBriefingsSheet extends ConsumerStatefulWidget {
  const _AdminBriefingsSheet({required this.parentRef});

  final WidgetRef parentRef;

  @override
  ConsumerState<_AdminBriefingsSheet> createState() =>
      _AdminBriefingsSheetState();
}

class _AdminBriefingsSheetState extends ConsumerState<_AdminBriefingsSheet> {
  final _titleCtrl = TextEditingController();
  final _subjectCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  bool _posting = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subjectCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _publishDirect() async {
    var title = _titleCtrl.text.trim();
    var body = _bodyCtrl.text.trim();
    if (title.isEmpty && body.isNotEmpty) {
      final normalized = body.replaceAll('\r\n', '\n');
      final idx = normalized.indexOf('\n');
      if (idx > 0) {
        title = normalized.substring(0, idx).trim();
        body = normalized.substring(idx + 1).trim();
      }
    }
    if (title.isEmpty || body.isEmpty) return;
    setState(() => _posting = true);
    try {
      await ref
          .read(adminRepositoryProvider)
          .createBriefing(
            title: title,
            subject: _subjectCtrl.text,
            body: body,
          );
      _titleCtrl.clear();
      _subjectCtrl.clear();
      _bodyCtrl.clear();
      ref.invalidate(adminBriefingsProvider);
      ref.invalidate(publicBriefingsProvider(''));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ISP briefing published! Client home updated to latest.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  Future<void> _moderate(String id, String status) async {
    await ref
        .read(adminRepositoryProvider)
        .moderateBriefing(id, status: status);
    ref.invalidate(adminBriefingsProvider);
    ref.invalidate(publicBriefingsProvider(''));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Briefing marked as ${status.replaceAll('_', ' ')}.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminBriefingsProvider);
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
      ),
      child: SizedBox(
        height: 560,
        child: ListView(
          children: [
            Text(
              'Kenya ISP Briefings',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Title (optional if pasted on first line below)',
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _subjectCtrl,
              decoration: const InputDecoration(
                labelText: 'Subject (optional, e.g. Regulation, MikroTik)',
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextField(
              controller: _bodyCtrl,
              minLines: 6,
              maxLines: 14,
              decoration: const InputDecoration(
                labelText: 'Paste full briefing at once (first line becomes title if Title is blank)',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              onPressed: _posting ? null : _publishDirect,
              icon: const Icon(Icons.publish_rounded),
              label: const Text('Publish ISP Briefing'),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Submissions & History',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            async.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text('Error: $e'),
              data: (items) => Column(
                children: [
                  if (items.isEmpty)
                    const ListTile(title: Text('No briefings yet.')),
                  for (final b in items)
                    Card(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (b['title'] ?? '').toString(),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Status: ${b['status']} · By: ${b['submitter_name'] ?? 'Admin'} (${b['submitter_phone'] ?? '—'})',
                              style: theme.textTheme.labelSmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              (b['body'] ?? '').toString(),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: AppSpacing.xs,
                              children: [
                                FilledButton.tonal(
                                  onPressed: () => _moderate(
                                    (b['id'] ?? '').toString(),
                                    'approved',
                                  ),
                                  child: const Text('Approve'),
                                ),
                                OutlinedButton(
                                  onPressed: () => _moderate(
                                    (b['id'] ?? '').toString(),
                                    'approved_for_summary',
                                  ),
                                  child: const Text('Approve for Summary'),
                                ),
                                TextButton(
                                  onPressed: () => _moderate(
                                    (b['id'] ?? '').toString(),
                                    'rejected',
                                  ),
                                  child: const Text('Reject'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
