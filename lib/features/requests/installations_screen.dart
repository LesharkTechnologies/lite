import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/county_picker_sheet.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import 'data/installations_repository.dart';
import 'providers.dart';
import 'widgets/installation_progress_tracker.dart';

class MyInstallationsScreen extends ConsumerStatefulWidget {
  const MyInstallationsScreen({super.key});

  @override
  ConsumerState<MyInstallationsScreen> createState() =>
      _MyInstallationsScreenState();
}

class _MyInstallationsScreenState extends ConsumerState<MyInstallationsScreen> {
  String _statusFilter = 'all'; // 'all' | 'active' | 'cancelled'

  Future<void> _cancelInstallation(
    BuildContext context,
    WidgetRef ref,
    CustomerInstallation installation,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel installation?'),
        content: Text(
          'This will withdraw your installation request for ${installation.serviceType}. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep installation'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cancel installation'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await ref
          .read(installationsRepositoryProvider)
          .cancelInstallation(installation.id);
      ref.invalidate(myInstallationsProvider);
      ref.invalidate(customerRequestsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Installation request cancelled.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not cancel installation. Try again.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final installations = ref.watch(myInstallationsProvider);
    final selectedCounty = ref.watch(selectedCountyProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final horizontal = wide ? AppSpacing.screenTablet : AppSpacing.screen;

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/?tab=requests'),
        title: const Text('My installations'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: installations.when(
            loading: () => const _InstallationSkeletons(),
            error: (_, _) => SystemStateView(
              variant: SystemStateVariant.offline,
              statusLabel: 'Temporarily unavailable',
              title: 'We can’t load your installations',
              body: 'Check your connection and try again.',
              primaryLabel: 'Try again',
              onPrimary: () => ref.invalidate(myInstallationsProvider),
            ),
            data: (items) {
              if (items.isEmpty) {
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(myInstallationsProvider.future),
                  child: _EmptyInstallations(),
                );
              }

              // Sort with selected county first, then newest first
              final sorted = [...items]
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

              final cancelledCount = sorted.where((e) => e.isCancelled).length;
              final activeCount = sorted.length - cancelledCount;
              final filtered = switch (_statusFilter) {
                'cancelled' => sorted.where((e) => e.isCancelled).toList(),
                'active' => sorted.where((e) => !e.isCancelled).toList(),
                _ => sorted,
              };

              return RefreshIndicator(
                onRefresh: () => ref.refresh(myInstallationsProvider.future),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    horizontal,
                    AppSpacing.md,
                    horizontal,
                    AppSpacing.xxl,
                  ),
                  children: [
                    // Status filter bar (All / Active / Cancellations)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xs,
                        children: [
                          ChoiceChip(
                            selected: _statusFilter == 'all',
                            label: Text('All (${sorted.length})'),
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
                    // County sort and filter bar
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: Row(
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
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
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
                              tooltip: 'Clear county filter',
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
                    ),
                    if (filtered.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.xl,
                        ),
                        child: Center(
                          child: Text(
                            _statusFilter == 'cancelled'
                                ? 'No cancelled installation requests.'
                                : 'No active installation requests.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    for (int i = 0; i < filtered.length; i++) ...[
                      if (i > 0) const SizedBox(height: AppSpacing.md),
                      _InstallationCard(
                        installation: filtered[i],
                        onTap: () => context.push(
                          '/requests/${Uri.encodeComponent(filtered[i].id)}',
                        ),
                        onCancel:
                            !{
                              'completed',
                              'cancelled',
                              'canceled',
                              'deleted',
                            }.contains(filtered[i].status)
                            ? () =>
                                  _cancelInstallation(context, ref, filtered[i])
                            : null,
                        onRerequest:
                            {
                              'accepted',
                              'assigned',
                              'scheduled',
                              'in_progress',
                            }.contains(filtered[i].status)
                            ? () => context.push('/installations/new')
                            : null,
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _InstallationCard extends StatelessWidget {
  const _InstallationCard({
    required this.installation,
    this.onTap,
    this.onCancel,
    this.onRerequest,
  });

  final CustomerInstallation installation;
  final VoidCallback? onTap;
  final VoidCallback? onCancel;
  final VoidCallback? onRerequest;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final tone = switch (installation.status) {
      'completed' => AppStatusColors.of(context).success,
      'open' => AppStatusColors.of(context).info,
      'cancelled' || 'canceled' => scheme.error,
      'unavailable' || 'lost' => scheme.onSurfaceVariant,
      _ => AppStatusColors.of(context).warning,
    };
    final preferred = installation.preferredDate == null
        ? null
        : DateFormat('d MMM yyyy')
              .format(installation.preferredDate!.toLocal());
    final budget = installation.budget > 0
        ? NumberFormat.currency(
            locale: 'en',
            symbol: 'KES ',
            decimalDigits:
                installation.budget.roundToDouble() == installation.budget
                ? 0
                : 2,
          ).format(installation.budget)
        : null;

    final where = [
      if (installation.town.isNotEmpty) installation.town,
      if (installation.county.isNotEmpty) installation.county,
    ].join(', ');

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
                children: [
                  Container(
                    width: 46,
                    height: 46,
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
                          installation.serviceType,
                          style: theme.textTheme.titleSmall,
                        ),
                        if (where.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            where,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  _StatusLabel(label: installation.statusLabel, color: tone),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              InstallationProgressTracker(
                requestId: installation.id,
                status: installation.status,
                compact: true,
                live: false,
              ),
              if (installation.description.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  installation.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (preferred != null || budget != null) ...[
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.lg,
                  runSpacing: AppSpacing.sm,
                  children: [
                    if (preferred != null)
                      _InfoLabel(
                        icon: Icons.calendar_month_outlined,
                        text: preferred,
                      ),
                    if (budget != null)
                      _InfoLabel(
                        icon: Icons.payments_outlined,
                        text: 'Budget guide · $budget',
                      ),
                  ],
                ),
              ],
              if (onCancel != null || onRerequest != null) ...[
                const SizedBox(height: AppSpacing.md),
                Divider(height: 1, color: scheme.outlineVariant),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (onRerequest != null)
                      OutlinedButton.icon(
                        onPressed: onRerequest,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Request again'),
                      ),
                    if (onCancel != null)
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
                        label: const Text('Cancel installation'),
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

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}

class _InfoLabel extends StatelessWidget {
  const _InfoLabel({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: scheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.xs),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _InstallationSkeletons extends StatelessWidget {
  const _InstallationSkeletons();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(AppSpacing.screen),
    children: const [
      SkeletonBox(height: 150, radius: AppRadius.lg),
      SizedBox(height: AppSpacing.md),
      SkeletonBox(height: 150, radius: AppRadius.lg),
    ],
  );
}

class _EmptyInstallations extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.router_outlined, size: 42, color: scheme.primary),
            const SizedBox(height: AppSpacing.md),
            Text(
              'No installations to show yet',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'New internet installation requests will appear here.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: () => context.push('/installations/new'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Request installation'),
            ),
          ],
        ),
      ),
    );
  }
}
