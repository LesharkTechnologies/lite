import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../features/auth/providers.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/county_picker_sheet.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import 'data/customer_requests_repository.dart';
import 'providers.dart';
import 'widgets/installation_progress_tracker.dart';

class RequestsTab extends ConsumerWidget {
  const RequestsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(hasSessionProvider);
    return session.when(
      loading: () => const _RequestsLoading(),
      error: (_, _) => const _RequestsGuest(),
      data: (signedIn) => !signedIn
          ? const _RequestsGuest()
          : ref
                .watch(sessionRoleProvider)
                .when(
                  loading: () => const _RequestsLoading(),
                  error: (_, _) => const _RequestsRoleGate(role: null),
                  data: (role) => (role == 'customer' || role == 'isp')
                      ? const _SignedInRequests()
                      : _RequestsRoleGate(role: role),
                ),
    );
  }
}

class _RequestsRoleGate extends StatelessWidget {
  const _RequestsRoleGate({required this.role});

  final String? role;

  @override
  Widget build(BuildContext context) => SystemStateView(
    variant: SystemStateVariant.noAccess,
    icon: Icons.manage_accounts_outlined,
    statusLabel: 'Customer requests',
    title: role == null
        ? 'We couldn’t verify this account'
        : 'This area is for customer accounts',
    body: role == null
        ? 'Try again after your account finishes loading.'
        : 'Your $role account has its own work area and cannot create customer requests.',
    primaryLabel: role == 'technician'
        ? 'Open technician workspace'
        : 'Back to home',
    onPrimary: () => context.go(role == 'technician' ? '/technician' : '/'),
  );
}

class _RequestsGuest extends ConsumerWidget {
  const _RequestsGuest();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SystemStateView(
      variant: SystemStateVariant.launch,
      icon: Icons.receipt_long_outlined,
      statusLabel: 'Your requests',
      title: 'Keep every step in one place',
      body: 'Sign in to follow provider replies, appointments, and handover.',
      primaryLabel: 'Sign in to view requests',
      onPrimary: () {
        ref.read(authContinuationProvider.notifier).viewRequestsAfterSignIn();
        context.push('/sign-in');
      },
      secondaryLabel: 'Start a request',
      onSecondary: () => context.push('/requests/new'),
    );
  }
}

class _SignedInRequests extends ConsumerStatefulWidget {
  const _SignedInRequests();

  @override
  ConsumerState<_SignedInRequests> createState() => _SignedInRequestsState();
}

class _SignedInRequestsState extends ConsumerState<_SignedInRequests> {
  String _statusFilter = 'all'; // 'all' | 'active' | 'cancelled'

  Future<void> _cancelRequest(
    BuildContext context,
    WidgetRef ref,
    CustomerJobRequest request,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel request?'),
        content: Text(
          'This will withdraw your request for ${request.serviceType} in ${request.town.isNotEmpty ? request.town : request.county}. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep request'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cancel request'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(customerRequestsRepositoryProvider).cancelJob(request.id);
      ref.invalidate(customerRequestsProvider);
      ref.invalidate(myInstallationsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Request cancelled successfully.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not cancel request. Try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(customerRequestsProvider);
    final selectedCounty = ref.watch(selectedCountyProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 760;

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            wide ? AppSpacing.screenTablet : AppSpacing.screen,
            AppSpacing.lg,
            wide ? AppSpacing.screenTablet : AppSpacing.screen,
            AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your requests', style: theme.textTheme.headlineSmall),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Every reply and next step, together.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: () => context.push('/requests/new'),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('New request'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/quotations'),
                    icon: const Icon(Icons.request_quote_outlined, size: 18),
                    label: const Text('Quotations'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/my/installations'),
                    icon: const Icon(Icons.router_outlined, size: 18),
                    label: const Text('Installations'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              // County Sort & Filter Bar
              Row(
                children: [
                  FilterChip(
                    selected: selectedCounty != null,
                    showCheckmark: false,
                    avatar: Icon(
                      Icons.location_on_outlined,
                      size: 16,
                      color: selectedCounty != null
                          ? scheme.onPrimaryContainer
                          : scheme.primary,
                    ),
                    label: Text(
                      selectedCounty != null
                          ? 'County: $selectedCounty'
                          : 'Sort by County (All Kenya)',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    onSelected: (_) async {
                      final chosen = await CountyPickerSheet.show(
                        context,
                        selectedCounty: selectedCounty,
                        allowNationwide: true,
                      );
                      if (chosen != null) {
                        final clean = chosen.isEmpty ? null : chosen;
                        await ref
                            .read(selectedCountyProvider.notifier)
                            .setCounty(clean);
                      }
                    },
                  ),
                  if (selectedCounty != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    IconButton(
                      tooltip: 'Clear county sort',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      visualDensity: VisualDensity.compact,
                      onPressed: () async {
                        await ref
                            .read(selectedCountyProvider.notifier)
                            .setCounty(null);
                      },
                    ),
                  ],
                  const Spacer(),
                  Text(
                    selectedCounty != null
                        ? '$selectedCounty first'
                        : 'Newest first',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: result.when(
            loading: () => const _RequestsLoading(),
            error: (_, _) => SystemStateView(
              variant: SystemStateVariant.offline,
              statusLabel: 'Temporarily unavailable',
              title: 'We can’t load your requests',
              body: 'Check your connection and try again.',
              primaryLabel: 'Try again',
              onPrimary: () => ref.invalidate(customerRequestsProvider),
            ),
            data: (requests) {
              if (requests.isEmpty) {
                return _EmptyRequests(
                  onCreate: () => context.push('/requests/new'),
                );
              }

              // Sort with selected county first, then newest first
              final sortedRequests = [...requests]
                ..sort((a, b) {
                  if (selectedCounty != null && selectedCounty.isNotEmpty) {
                    final aMatches =
                        a.county.trim().toLowerCase() ==
                        selectedCounty.trim().toLowerCase();
                    final bMatches =
                        b.county.trim().toLowerCase() ==
                        selectedCounty.trim().toLowerCase();
                    if (aMatches && !bMatches) return -1;
                    if (!aMatches && bMatches) return 1;
                  }
                  final aDate =
                      a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
                  final bDate =
                      b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
                  return bDate.compareTo(aDate);
                });

              final cancelledCount = sortedRequests
                  .where((r) => r.isCancelled)
                  .length;
              final activeCount = sortedRequests.length - cancelledCount;
              final filteredRequests = switch (_statusFilter) {
                'cancelled' =>
                  sortedRequests.where((r) => r.isCancelled).toList(),
                'active' =>
                  sortedRequests.where((r) => !r.isCancelled).toList(),
                _ => sortedRequests,
              };

              return RefreshIndicator(
                onRefresh: () => ref.refresh(customerRequestsProvider.future),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        wide ? AppSpacing.screenTablet : AppSpacing.screen,
                        AppSpacing.sm,
                        wide ? AppSpacing.screenTablet : AppSpacing.screen,
                        AppSpacing.xxl,
                      ),
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              ChoiceChip(
                                selected: _statusFilter == 'all',
                                label: Text('All (${sortedRequests.length})'),
                                onSelected: (_) =>
                                    setState(() => _statusFilter = 'all'),
                              ),
                              ChoiceChip(
                                selected: _statusFilter == 'active',
                                label: Text('Active ($activeCount)'),
                                onSelected: (_) =>
                                    setState(() => _statusFilter = 'active'),
                              ),
                              ChoiceChip(
                                selected: _statusFilter == 'cancelled',
                                label: Text('Cancellations ($cancelledCount)'),
                                onSelected: (_) =>
                                    setState(() => _statusFilter = 'cancelled'),
                              ),
                            ],
                          ),
                        ),
                        if (filteredRequests.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.xl,
                            ),
                            child: Center(
                              child: Text(
                                _statusFilter == 'cancelled'
                                    ? 'No cancelled requests.'
                                    : 'No active requests.',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        for (int i = 0; i < filteredRequests.length; i++) ...[
                          if (i > 0) const SizedBox(height: AppSpacing.sm),
                          _RequestCard(
                            request: filteredRequests[i],
                            onTap: () => context.push(
                              '/requests/${Uri.encodeComponent(filteredRequests[i].id)}',
                              extra: filteredRequests[i],
                            ),
                            onCancel: filteredRequests[i].status == 'open'
                                ? () => _cancelRequest(
                                    context,
                                    ref,
                                    filteredRequests[i],
                                  )
                                : null,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.onTap,
    this.onCancel,
  });

  final CustomerJobRequest request;
  final VoidCallback onTap;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final status = AppStatusColors.of(context);
    final date = request.createdAt == null
        ? null
        : DateFormat('d MMM yyyy').format(request.createdAt!.toLocal());
    final statusColor = switch (request.status) {
      'completed' => status.success,
      'cancelled' || 'canceled' => scheme.error,
      'lost' || 'unavailable' => scheme.onSurfaceVariant,
      'open' => status.info,
      _ => status.warning,
    };
    final where = <String>{
      if (request.town.isNotEmpty) request.town,
      if (request.county.isNotEmpty) request.county,
    }.join(', ');

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: SoftSurface.cardDecoration(
            context,
            radius: AppRadius.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(
                      Icons.router_outlined,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          request.serviceType,
                          style: theme.textTheme.titleSmall,
                        ),
                        if (where.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            where,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (request.budget > 0) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Budget guide · ${NumberFormat.currency(locale: 'en', symbol: 'KES ', decimalDigits: 0).format(request.budget)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Icon(Icons.circle, size: 8, color: statusColor),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                request.statusLabel,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: statusColor,
                                ),
                              ),
                            ),
                            if (date != null)
                              Text(
                                date,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        InstallationProgressTracker(
                          requestId: request.id,
                          status: request.status,
                          compact: true,
                          live: false,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (request.status == 'open' && onCancel != null) ...[
                const SizedBox(height: AppSpacing.md),
                Divider(height: 1, color: scheme.outlineVariant),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.error,
                        side: BorderSide(
                          color: scheme.error.withValues(alpha: 0.5),
                        ),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                      ),
                      onPressed: onCancel,
                      icon: const Icon(Icons.cancel_outlined, size: 16),
                      label: const Text('Cancel request'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyRequests extends StatelessWidget {
  const _EmptyRequests({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Icon(
                  Icons.assignment_outlined,
                  color: scheme.onPrimaryContainer,
                  size: 32,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text('Nothing to track yet', style: theme.textTheme.titleLarge),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Create a request and compare provider replies right here.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create a request'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestsLoading extends StatelessWidget {
  const _RequestsLoading();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(AppSpacing.screen),
    children: const [
      SkeletonBox(height: 98, radius: AppRadius.lg),
      SizedBox(height: AppSpacing.md),
      SkeletonBox(height: 98, radius: AppRadius.lg),
    ],
  );
}
