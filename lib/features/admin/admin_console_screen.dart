import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/security/admin_pin_lock.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/soft_surface.dart';
import '../briefings/data/briefing_repository.dart';
import '../mall/providers.dart';
import '../media/widgets/secure_media_image.dart';
import '../support_issues/data/support_chat_repository.dart';
import 'admin_system_security_tab.dart';
import 'data/admin_repository.dart';
import 'utils/admin_export_helper.dart';

class AdminConsoleScreen extends ConsumerStatefulWidget {
  const AdminConsoleScreen({super.key});

  @override
  ConsumerState<AdminConsoleScreen> createState() => _AdminConsoleScreenState();
}

class _AdminConsoleScreenState extends ConsumerState<AdminConsoleScreen> {
  final _userSearchCtrl = TextEditingController();
  String _userSearch = '';

  @override
  void dispose() {
    _userSearchCtrl.dispose();
    super.dispose();
  }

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
              title: Text('Change Role Ã‚Â· $label'),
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

  Future<void> _showUserDetailsSheet(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> user,
  ) async {
    final userId = (user['id'] ?? user['user_id'] ?? '').toString();
    if (userId.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 760),
      builder: (ctx) => _AdminUserDetailsSheet(
        userId: userId,
        initialUser: user,
      ),
    );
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
                        ? 'Ã¢â‚¬Â¦'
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
                                      '${reviewsAsync.asData?.value.length ?? 0} reviews Ã‚Â· ${monitoringAsync.asData?.value.length ?? 0} watched',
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
                                      '${stackHiddenAsync.asData?.value.length ?? 0} hidden Ã‚Â· ${stackReportsAsync.asData?.value.length ?? 0} reports',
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
                                      '${briefingsAsync.asData?.value.length ?? 0} total Ã‚Â· post or approve',
                                  onTap: () => _openBriefingsManager(context, ref),
                                ),
                                _AdminBlockCard(
                                  icon: Icons.sms_outlined,
                                  title: 'SMS & Settlements',
                                  value: smsLabel,
                                  subtitle:
                                      '${settlementsAsync.asData?.value.length ?? 0} outbox Ã‚Â· ${taxAsync.asData?.value.length ?? 0} tax rates',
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
                              '${l['actor_id'] ?? ''} Ã‚Â· ${l['created_at'] ?? ''}',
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
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        final list = usersAsync.asData?.value ?? const [];
                        final filtered = _userSearch.isEmpty
                            ? list
                            : list.where((u) {
                                final name = (u['name'] ?? '').toString().toLowerCase();
                                final uname = (u['username'] ?? '').toString().toLowerCase();
                                final phone = (u['phone'] ?? '').toString().toLowerCase();
                                final role = (u['role'] ?? '').toString().toLowerCase();
                                return name.contains(_userSearch) ||
                                    uname.contains(_userSearch) ||
                                    phone.contains(_userSearch) ||
                                    role.contains(_userSearch);
                              }).toList();
                        AdminExportHelper.exportCsv(
                          context,
                          filename: 'ispilo_users.csv',
                          headers: const [
                            'ID',
                            'Name',
                            'Username',
                            'Phone',
                            'Role',
                            'Status',
                            'Verified',
                          ],
                          rows: [
                            for (final u in filtered)
                              [
                                (u['id'] ?? '').toString(),
                                (u['name'] ?? '').toString(),
                                (u['username'] ?? '').toString(),
                                (u['phone'] ?? '').toString(),
                                (u['role'] ?? '').toString(),
                                (u['status'] ?? '').toString(),
                                u['is_verified'] == true ? 'Yes' : 'No',
                              ],
                          ],
                        );
                      },
                      icon: const Icon(Icons.table_view_outlined, size: 18),
                      label: const Text('Export Users CSV'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        final list = usersAsync.asData?.value ?? const [];
                        AdminExportHelper.exportPdf(
                          context,
                          title: 'Ispilo Users Report',
                          headers: const [
                            'Name',
                            'Username',
                            'Phone',
                            'Role',
                            'Status',
                            'Verified',
                          ],
                          rows: [
                            for (final u in list)
                              [
                                (u['name'] ?? '').toString(),
                                (u['username'] ?? '').toString(),
                                (u['phone'] ?? '').toString(),
                                (u['role'] ?? '').toString(),
                                (u['status'] ?? '').toString(),
                                u['is_verified'] == true ? 'Yes' : 'No',
                              ],
                          ],
                        );
                      },
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: const Text('Export Users PDF'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        try {
                          final orders = await ref
                              .read(mallRepositoryProvider)
                              .adminListOrders();
                          if (!context.mounted) return;
                          await AdminExportHelper.exportCsv(
                            context,
                            filename: 'ispilo_mall_orders.csv',
                            headers: const [
                              'Order ID',
                              'Shop',
                              'Status',
                              'Total',
                              'Promo Code',
                              'Delivery PIN',
                              'Created At',
                            ],
                            rows: [
                              for (final o in orders)
                                [
                                  o.id,
                                  o.shopName,
                                  o.state,
                                  o.formattedTotal,
                                  o.promoCode,
                                  o.deliveryPin,
                                  o.createdAt?.toIso8601String() ?? '',
                                ],
                            ],
                          );
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Could not export orders: $e'),
                              ),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                      label: const Text('Export Mall Orders CSV'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        try {
                          final orders = await ref
                              .read(mallRepositoryProvider)
                              .adminListOrders();
                          if (!context.mounted) return;
                          await AdminExportHelper.exportPdf(
                            context,
                            title: 'Ispilo Mall Orders Report',
                            headers: const [
                              'Order ID',
                              'Shop',
                              'Status',
                              'Total',
                              'Promo',
                              'PIN',
                            ],
                            rows: [
                              for (final o in orders)
                                [
                                  o.id.substring(0, o.id.length.clamp(0, 8)),
                                  o.shopName,
                                  o.state,
                                  o.formattedTotal,
                                  o.promoCode,
                                  o.deliveryPin,
                                ],
                            ],
                          );
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Could not export orders PDF: $e'),
                              ),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: const Text('Export Mall Orders PDF'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _userSearchCtrl,
                  onChanged: (v) => setState(() => _userSearch = v.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Search users by name, username, or phone...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _userSearch.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _userSearchCtrl.clear();
                              setState(() => _userSearch = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                usersAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Text('Error: $e'),
                  data: (users) {
                    final filtered = _userSearch.isEmpty
                        ? users
                        : users.where((u) {
                            final name = (u['name'] ?? '').toString().toLowerCase();
                            final uname = (u['username'] ?? '').toString().toLowerCase();
                            final phone = (u['phone'] ?? '').toString().toLowerCase();
                            final role = (u['role'] ?? '').toString().toLowerCase();
                            return name.contains(_userSearch) ||
                                uname.contains(_userSearch) ||
                                phone.contains(_userSearch) ||
                                role.contains(_userSearch);
                          }).toList();
                    if (filtered.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                        child: Center(child: Text('No matching users found.')),
                      );
                    }
                    return Column(
                      children: [
                        for (final u in filtered)
                          _AdminUserCard(
                            user: u,
                            onTap: () => _showUserDetailsSheet(context, ref, u),
                            onAction: (action) =>
                                _userAction(context, ref, u, action),
                          ),
                      ],
                    );
                  },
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
                            '${v['document_type'] ?? ''} Ã‚Â· ${v['status'] ?? ''}',
                            if (shownIdNum.isNotEmpty) 'ID: $shownIdNum',
                            if (shownPhone.isNotEmpty) 'Phone: $shownPhone',
                            if (isApproved) 'Masked & verified',
                          ].join(' Ã‚Â· '),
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
                              '${d['reason'] ?? 'Dispute'} Ã‚Â· ${d['status'] ?? ''}',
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
                              '${f['category'] ?? 'Flag'} Ã‚Â· ${f['status'] ?? ''}',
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
                              '${p['placement'] ?? 'Promo'} Ã‚Â· ${p['status'] ?? ''}',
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
                              '${s['isp_name'] ?? 'ISP'} Ã‚Â· ${s['download_mbps'] ?? 0} Mbps',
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
                            .join(' Ã‚Â· '),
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
                        ? '${t.userName} Ã‚Â· ${t.userPhone}'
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
                                '${r.intent.toUpperCase()} Ã‚Â· ${r.triggerKeywords.join(', ')}',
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
                      label: Text(_opening ? 'OpeningÃ¢â‚¬Â¦' : 'Open chat'),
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
                            ? '${item.peerName} Ã‚Â· ${item.peerPhone}'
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
                              'Status: ${b['status']} Ã‚Â· By: ${b['submitter_name'] ?? 'Admin'} (${b['submitter_phone'] ?? 'Ã¢â‚¬â€'})',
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

class _AdminUserCard extends StatelessWidget {
  const _AdminUserCard({
    required this.user,
    required this.onTap,
    required this.onAction,
  });

  final Map<String, dynamic> user;
  final VoidCallback onTap;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = (user['name'] ?? '').toString().trim();
    final username = (user['username'] ?? '').toString().trim();
    final phone = (user['phone'] ?? '').toString().trim();
    final role = (user['role'] ?? 'customer').toString();
    final status = (user['status'] ?? 'active').toString();
    final isVerified = user['is_verified'] == true;
    final title = name.isNotEmpty
        ? name
        : (username.isNotEmpty ? '@$username' : (phone.isNotEmpty ? phone : 'User'));

    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (username.isNotEmpty && name.isNotEmpty)
                          Text(
                            '@$username',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        if (isVerified)
                          Icon(
                            Icons.verified_rounded,
                            size: 16,
                            color: scheme.primary,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (phone.isNotEmpty)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.phone_outlined,
                                size: 14,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                phone,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        Text(
                          '$role Ã‚Â· $status',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: status == 'suspended'
                                ? scheme.error
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'View uploaded details',
                onPressed: onTap,
                icon: const Icon(Icons.visibility_outlined, size: 20),
              ),
              PopupMenuButton<String>(
                onSelected: onAction,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'active', child: Text('Activate')),
                  PopupMenuItem(value: 'suspended', child: Text('Suspend')),
                  PopupMenuItem(value: 'role', child: Text('Change role')),
                  PopupMenuItem(value: 'flag', child: Text('Flag account')),
                  PopupMenuItem(value: 'delete', child: Text('Delete User')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminUserDetailsSheet extends ConsumerStatefulWidget {
  const _AdminUserDetailsSheet({
    required this.userId,
    required this.initialUser,
  });

  final String userId;
  final Map<String, dynamic> initialUser;

  @override
  ConsumerState<_AdminUserDetailsSheet> createState() =>
      _AdminUserDetailsSheetState();
}

class _AdminUserDetailsSheetState
    extends ConsumerState<_AdminUserDetailsSheet> {
  bool _togglingBlock = false;

  Future<void> _togglePhoneBlock(String phone, bool currentlyBlocked) async {
    if (phone.isEmpty || _togglingBlock) return;
    setState(() => _togglingBlock = true);
    try {
      final repo = ref.read(adminRepositoryProvider);
      if (currentlyBlocked) {
        await repo.unblockPhone(phone);
      } else {
        await repo.blockPhone(
          phone: phone,
          reason: 'Blocked from Admin User Details',
        );
      }
      ref.invalidate(adminUserDetailsProvider(widget.userId));
      ref.invalidate(adminBlockedPhonesProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              currentlyBlocked
                  ? 'Unblocked $phone'
                  : 'Blocked $phone from logging in',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Action failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _togglingBlock = false);
    }
  }

  void _previewPhoto(BuildContext context, String url, String title) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640, maxHeight: 680),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: InteractiveViewer(
                    child: SecureMediaImage(
                      url: url,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final detailsAsync = ref.watch(adminUserDetailsProvider(widget.userId));

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      builder: (ctx, scrollCtrl) {
        return detailsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Could not load user details: $e'),
                  const SizedBox(height: AppSpacing.sm),
                  FilledButton.tonal(
                    onPressed: () =>
                        ref.invalidate(adminUserDetailsProvider(widget.userId)),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
          data: (data) {
            final user = data['user'] is Map
                ? Map<String, dynamic>.from(data['user'] as Map)
                : widget.initialUser;
            final isPhoneBlocked = data['is_phone_blocked'] == true;
            final blockReason = (data['phone_block_reason'] ?? '').toString();
            final verifications = (data['identity_verifications'] is List)
                ? (data['identity_verifications'] as List)
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList()
                : <Map<String, dynamic>>[];
            final biz = data['business_profile'] is Map
                ? Map<String, dynamic>.from(data['business_profile'] as Map)
                : null;
            final tech = data['technician_profile'] is Map
                ? Map<String, dynamic>.from(data['technician_profile'] as Map)
                : null;
            final devices = (data['devices'] is List)
                ? (data['devices'] as List)
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList()
                : <Map<String, dynamic>>[];

            final name = (user['name'] ?? '').toString().trim();
            final username = (user['username'] ?? '').toString().trim();
            final phone = (user['phone'] ?? '').toString().trim();
            final avatarUrl = (user['avatar_url'] ?? '').toString().trim();

            return ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.xl,
              ),
              children: [
                // Header
                SoftSurface(
                  radius: 18,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(28),
                        child: SizedBox(
                          width: 56,
                          height: 56,
                          child: avatarUrl.isNotEmpty
                              ? SecureMediaImage(
                                  url: avatarUrl,
                                  fit: BoxFit.cover,
                                )
                              : CircleAvatar(
                                  child: Text(
                                    (name.isNotEmpty ? name[0] : 'U')
                                        .toUpperCase(),
                                  ),
                                ),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 180),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name.isNotEmpty ? name : 'Unnamed User',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (username.isNotEmpty)
                              Text(
                                '@$username',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            const SizedBox(height: 4),
                            SelectableText(
                              phone.isNotEmpty ? phone : 'No phone number',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: isPhoneBlocked
                                    ? scheme.error
                                    : scheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (phone.isNotEmpty)
                        isPhoneBlocked
                            ? OutlinedButton.icon(
                                onPressed: _togglingBlock
                                    ? null
                                    : () => _togglePhoneBlock(phone, true),
                                icon: const Icon(Icons.check_circle_outline),
                                label: const Text('Unblock Phone'),
                              )
                            : FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: scheme.error,
                                  foregroundColor: scheme.onError,
                                ),
                                onPressed: _togglingBlock
                                    ? null
                                    : () => _togglePhoneBlock(phone, false),
                                icon: const Icon(Icons.block_rounded),
                                label: const Text('Block Phone'),
                              ),
                    ],
                  ),
                ),

                if (isPhoneBlocked) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: scheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Phone blocked from login${blockReason.isNotEmpty ? ': $blockReason' : ''}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onErrorContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: AppSpacing.md),
                _DetailSectionCard(
                  title: 'Account & Profile Details',
                  rows: {
                    'User ID': (user['id'] ?? '').toString(),
                    'Role': (user['role'] ?? '').toString(),
                    'Status': (user['status'] ?? '').toString(),
                    'Verified Phone': user['is_verified'] == true ? 'Yes' : 'No',
                    'Identity Status': (user['identity_status'] ?? 'unverified').toString(),
                    if ((user['verified_name'] ?? '').toString().isNotEmpty)
                      'Verified Name': user['verified_name'].toString(),
                    if ((user['email'] ?? '').toString().isNotEmpty)
                      'Email': user['email'].toString(),
                    if ((user['county'] ?? '').toString().isNotEmpty)
                      'County': user['county'].toString(),
                    if ((user['town'] ?? '').toString().isNotEmpty)
                      'Town': user['town'].toString(),
                    'Rating': '${user['rating'] ?? 0} (${user['total_ratings'] ?? 0} reviews)',
                    'Credit Balance': '${user['credit_balance'] ?? 0}',
                    if ((user['referral_code'] ?? '').toString().isNotEmpty)
                      'Referral Code': user['referral_code'].toString(),
                    if ((user['joined'] ?? '').toString().isNotEmpty)
                      'Joined': user['joined'].toString().split('T').first,
                  },
                ),

                const SizedBox(height: AppSpacing.md),
                Text(
                  'Uploaded Identity Documents (${verifications.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                if (verifications.isEmpty)
                  SoftSurface(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: const Text('No identity documents uploaded yet.'),
                  )
                else
                  for (final v in verifications) ...[
                    SoftSurface(
                      radius: 16,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                '${v['document_type'] ?? 'document'} Ã‚Â· ${v['status'] ?? ''}',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if ((v['verification_badge'] ?? '').toString().isNotEmpty)
                                Chip(
                                  label: Text(v['verification_badge'].toString()),
                                  visualDensity: VisualDensity.compact,
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if ((v['id_number'] ?? '').toString().isNotEmpty)
                            Text('ID Number: ${v['id_number']}'),
                          if ((v['verified_name'] ?? '').toString().isNotEmpty)
                            Text('Verified Name: ${v['verified_name']}'),
                          if ((v['phone'] ?? '').toString().isNotEmpty)
                            Text('Submitted Phone: ${v['phone']}'),
                          if ((v['rejection_reason'] ?? '').toString().isNotEmpty)
                            Text(
                              'Rejection Reason: ${v['rejection_reason']}',
                              style: TextStyle(color: scheme.error),
                            ),
                          if ((v['notes'] ?? '').toString().isNotEmpty)
                            Text('Notes: ${v['notes']}'),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              if ((v['id_photo_url'] ?? '').toString().isNotEmpty)
                                InkWell(
                                  onTap: () => _previewPhoto(
                                    context,
                                    v['id_photo_url'].toString(),
                                    'ID Front Photo',
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: SizedBox(
                                          width: 140,
                                          height: 96,
                                          child: SecureMediaImage(
                                            url: v['id_photo_url'].toString(),
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Front (tap to zoom)',
                                        style: theme.textTheme.labelSmall,
                                      ),
                                    ],
                                  ),
                                ),
                              if ((v['id_photo_back_url'] ?? '').toString().isNotEmpty)
                                InkWell(
                                  onTap: () => _previewPhoto(
                                    context,
                                    v['id_photo_back_url'].toString(),
                                    'ID Back Photo',
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: SizedBox(
                                          width: 140,
                                          height: 96,
                                          child: SecureMediaImage(
                                            url: v['id_photo_back_url'].toString(),
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Back (tap to zoom)',
                                        style: theme.textTheme.labelSmall,
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],

                if (biz != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _DetailSectionCard(
                    title: 'Business Profile',
                    rows: {
                      'Legal Name': (biz['legal_name'] ?? '').toString(),
                      if ((biz['registration_number'] ?? '').toString().isNotEmpty)
                        'Registration No.': biz['registration_number'].toString(),
                      if ((biz['tax_number'] ?? '').toString().isNotEmpty)
                        'Tax No.': biz['tax_number'].toString(),
                      if ((biz['address'] ?? '').toString().isNotEmpty)
                        'Address': biz['address'].toString(),
                      if ((biz['phone'] ?? '').toString().isNotEmpty)
                        'Business Phone': biz['phone'].toString(),
                      if ((biz['email'] ?? '').toString().isNotEmpty)
                        'Business Email': biz['email'].toString(),
                      'Status': (biz['status'] ?? '').toString(),
                    },
                  ),
                ],

                if (tech != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _DetailSectionCard(
                    title: 'Technician Profile',
                    rows: {
                      if ((tech['name'] ?? '').toString().isNotEmpty)
                        'Display Name': tech['name'].toString(),
                      if ((tech['isp_name'] ?? '').toString().isNotEmpty)
                        'ISP': tech['isp_name'].toString(),
                      'Available': tech['is_available'] == true ? 'Yes' : 'No',
                      'Experience': '${tech['experience_years'] ?? 0} years',
                      'Rate': 'KES ${tech['price_per_hour'] ?? 0}',
                      'Jobs Done': '${tech['jobs_done'] ?? 0}',
                      'Location': [
                        tech['county'],
                        tech['sub_county'],
                        tech['village'],
                      ]
                          .where((e) => (e ?? '').toString().trim().isNotEmpty)
                          .join(', '),
                      if ((tech['bio'] ?? '').toString().isNotEmpty)
                        'Bio': tech['bio'].toString(),
                    },
                  ),
                ],

                if (devices.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Linked Devices (${devices.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  for (final d in devices)
                    Card(
                      child: ListTile(
                        leading: Icon(
                          d['is_blocked'] == true
                              ? Icons.block_rounded
                              : Icons.smartphone_rounded,
                          color: d['is_blocked'] == true ? scheme.error : null,
                        ),
                        title: Text(
                          (d['device_label'] ?? '').toString().isNotEmpty
                              ? d['device_label'].toString()
                              : (d['platform'] ?? 'Device').toString(),
                        ),
                        subtitle: Text(
                          '${d['platform'] ?? ''} Ã‚Â· ${(d['fingerprint_hash'] ?? '').toString()}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

class _DetailSectionCard extends StatelessWidget {
  const _DetailSectionCard({
    required this.title,
    required this.rows,
  });

  final String title;
  final Map<String, String> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SoftSurface(
      radius: 16,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final entry in rows.entries)
            if (entry.value.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: LayoutBuilder(
                  builder: (ctx, c) {
                    if (c.maxWidth < 360) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.key,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          SelectableText(
                            entry.value,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 130,
                          child: Text(
                            entry.key,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Expanded(
                          child: SelectableText(
                            entry.value,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
        ],
      ),
    );
  }
}
