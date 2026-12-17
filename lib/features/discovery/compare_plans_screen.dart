import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/skeletons.dart';
import 'data/isp_card.dart';
import 'data/isp_details.dart';
import 'data/plan_comparison.dart';
import 'providers.dart';

class ComparePlansScreen extends ConsumerStatefulWidget {
  const ComparePlansScreen({
    super.key,
    this.county,
    this.ispId,
    this.seedPackageId,
  });

  final String? county;
  final String? ispId;
  final String? seedPackageId;

  @override
  ConsumerState<ComparePlansScreen> createState() => _ComparePlansScreenState();
}

class _ComparePlansScreenState extends ConsumerState<ComparePlansScreen> {
  final List<IspPackage> _selected = [];
  int _filter = 0;
  bool _seedApplied = false;

  void _toggle(IspPackage package) {
    final next = PlanComparison.toggle(_selected, package);
    if (next.length == _selected.length &&
        next.length >= PlanComparison.maxSelection) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You can compare up to 3 plans at a time.'),
        ),
      );
      return;
    }
    setState(() {
      _selected
        ..clear()
        ..addAll(next);
    });
  }

  @override
  Widget build(BuildContext context) {
    final county = (widget.county?.trim().isNotEmpty ?? false)
        ? widget.county!.trim()
        : ref.watch(selectedCountyProvider);
    final packagesAsync = ref.watch(comparisonPackagesProvider(county));
    final ispsAsync = ref.watch(allIspsProvider(county));
    final cards = ispsAsync.asData?.value.cards ?? const <IspCard>[];
    final byId = {for (final card in cards) card.id: card};
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/'),
        title: const Text('Compare ISP plans'),
        actions: [
          if (_selected.isNotEmpty)
            TextButton(
              onPressed: () => setState(_selected.clear),
              child: const Text('Clear'),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1050),
          child: packagesAsync.when(
            loading: () => ListView(
              padding: const EdgeInsets.all(AppSpacing.screen),
              children: const [
                SkeletonBox(height: 72, radius: AppRadius.lg),
                SizedBox(height: AppSpacing.md),
                SkeletonBox(height: 140, radius: AppRadius.lg),
                SizedBox(height: AppSpacing.md),
                SkeletonBox(height: 140, radius: AppRadius.lg),
              ],
            ),
            error: (_, _) => _ErrorState(
              onRetry: () => ref.invalidate(comparisonPackagesProvider(county)),
            ),
            data: (allPackages) {
              final packages = allPackages
                  .where((package) {
                    if (_filter == 1) return package.isHomePackage;
                    if (_filter == 2) return package.isBusinessPackage;
                    return true;
                  })
                  .toList(growable: false);

              _applySeed(packages);

              final selectedPlans = _selected
                  .map(
                    (package) => ComparablePlan(
                      package: package,
                      providerName:
                          byId[package.ispId]?.name ??
                          (package.ispId.isEmpty
                              ? 'Internet provider'
                              : 'Provider ${package.ispId.length > 6 ? package.ispId.substring(0, 6) : package.ispId}'),
                      providerRating: byId[package.ispId]?.rating ?? 0,
                      providerRatingCount:
                          byId[package.ispId]?.reviewCount ?? 0,
                    ),
                  )
                  .toList(growable: false);

              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.sm,
                  AppSpacing.screen,
                  AppSpacing.xxl,
                ),
                children: [
                  Text(
                    county == null || county.isEmpty
                        ? 'All listed plans in Kenya'
                        : 'Plans available in $county',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Pick 2–3 home or business packages and compare price, speed, billing, installation fee and provider rating side by side.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      ChoiceChip(
                        selected: _filter == 0,
                        label: const Text('All plans'),
                        onSelected: (_) => setState(() => _filter = 0),
                      ),
                      ChoiceChip(
                        selected: _filter == 1,
                        label: const Text('Home'),
                        onSelected: (_) => setState(() => _filter = 1),
                      ),
                      ChoiceChip(
                        selected: _filter == 2,
                        label: const Text('Business'),
                        onSelected: (_) => setState(() => _filter = 2),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (_selected.length >= 2) ...[
                    _ComparisonTable(
                      plans: selectedPlans,
                      onRemove: _toggle,
                      onOpenProvider: (plan) => context.push(
                        '/providers/${Uri.encodeComponent(plan.package.ispId)}',
                      ),
                      onRequestInstallation: (plan) => context.push(
                        '/installations/new?isp_id=${Uri.encodeQueryComponent(plan.package.ispId)}',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ] else if (_selected.length == 1) ...[
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer.withValues(alpha: .35),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: const Text(
                        'Select one more plan to open the side-by-side comparison table.',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${packages.length} plan${packages.length == 1 ? '' : 's'}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${_selected.length}/${PlanComparison.maxSelection} selected',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (packages.isEmpty)
                    const _EmptyState()
                  else
                    for (final package in packages) ...[
                      _SelectablePlanCard(
                        package: package,
                        provider: byId[package.ispId],
                        selected: PlanComparison.isSelected(
                          _selected,
                          package.id,
                        ),
                        onTap: () => _toggle(package),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _applySeed(List<IspPackage> packages) {
    if (_seedApplied || widget.ispId == null) return;
    final ispId = widget.ispId!;
    final matching = packages
        .where((package) => package.ispId == ispId)
        .toList(growable: false);
    if (matching.isEmpty) return;
    _seedApplied = true;
    final seed = <IspPackage>[];
    final seedId = widget.seedPackageId;
    if (seedId != null) {
      final exact = matching.where((package) => package.id == seedId);
      if (exact.isNotEmpty) seed.add(exact.first);
    }
    for (final package in matching) {
      if (seed.length >= 2) break;
      if (!seed.any((item) => item.id == package.id)) seed.add(package);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _selected
          ..clear()
          ..addAll(seed);
      });
    });
  }
}

class _SelectablePlanCard extends StatelessWidget {
  const _SelectablePlanCard({
    required this.package,
    required this.provider,
    required this.selected,
    required this.onTap,
  });

  final IspPackage package;
  final IspCard? provider;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final providerName = provider?.name ?? 'Internet provider';
    final rating = provider?.rating ?? 0;
    return Material(
      color: selected
          ? scheme.primaryContainer.withValues(alpha: .35)
          : scheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(value: selected, onChanged: (_) => onTap()),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            package.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _TypePill(
                          label: PlanComparison.categoryLabel(package),
                          business: package.isBusinessPackage,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      providerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: AppSpacing.md,
                      runSpacing: 4,
                      children: [
                        _Meta(
                          icon: Icons.speed_rounded,
                          text: PlanComparison.speedLabel(package),
                        ),
                        _Meta(
                          icon: Icons.payments_outlined,
                          text:
                              '${PlanComparison.priceLabel(package)} / ${PlanComparison.billingLabel(package)}',
                        ),
                        if (rating > 0)
                          _Meta(
                            icon: Icons.star_rounded,
                            text: rating.toStringAsFixed(1),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ComparisonTable extends StatelessWidget {
  const _ComparisonTable({
    required this.plans,
    required this.onRemove,
    required this.onOpenProvider,
    required this.onRequestInstallation,
  });

  final List<ComparablePlan> plans;
  final ValueChanged<IspPackage> onRemove;
  final ValueChanged<ComparablePlan> onOpenProvider;
  final ValueChanged<ComparablePlan> onRequestInstallation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Icon(Icons.compare_arrows_rounded, color: scheme.primary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Side-by-side comparison',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 76,
              dataRowMinHeight: 46,
              dataRowMaxHeight: 64,
              columnSpacing: AppSpacing.lg,
              columns: [
                const DataColumn(label: Text('')),
                for (final plan in plans)
                  DataColumn(
                    label: SizedBox(
                      width: 150,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            plan.package.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            plan.providerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              rows: [
                _row('Provider', plans, (plan) => plan.providerName),
                _row('Rating', plans, PlanComparison.ratingLabel),
                _row(
                  'Plan type',
                  plans,
                  (plan) => PlanComparison.categoryLabel(plan.package),
                ),
                _row(
                  'Speed',
                  plans,
                  (plan) => PlanComparison.speedLabel(plan.package),
                ),
                _row(
                  'Monthly price',
                  plans,
                  (plan) => PlanComparison.priceLabel(plan.package),
                ),
                _row(
                  'Billing cycle',
                  plans,
                  (plan) => PlanComparison.billingLabel(plan.package),
                ),
                _row(
                  'Installation fee',
                  plans,
                  (plan) => PlanComparison.installationFeeLabel(plan.package),
                ),
                _row(
                  'Data capacity',
                  plans,
                  (plan) => PlanComparison.capacityLabel(plan.package),
                ),
                DataRow(
                  cells: [
                    const DataCell(Text('Actions')),
                    for (final plan in plans)
                      DataCell(
                        Wrap(
                          spacing: 4,
                          children: [
                            IconButton(
                              tooltip: 'View provider',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => onOpenProvider(plan),
                              icon: const Icon(
                                Icons.storefront_outlined,
                                size: 18,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Request installation',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => onRequestInstallation(plan),
                              icon: const Icon(
                                Icons.arrow_forward_rounded,
                                size: 18,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove from comparison',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => onRemove(plan.package),
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(
              'Installation fees and billing cycles are shown as published by each provider. “Not listed” means the provider has not supplied that value.',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  DataRow _row(
    String label,
    List<ComparablePlan> plans,
    String Function(ComparablePlan) value,
  ) {
    return DataRow(
      cells: [
        DataCell(Text(label)),
        for (final plan in plans) DataCell(Text(value(plan))),
      ],
    );
  }
}

class _TypePill extends StatelessWidget {
  const _TypePill({required this.label, required this.business});

  final String label;
  final bool business;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: business ? scheme.tertiaryContainer : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: business
              ? scheme.onTertiaryContainer
              : scheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: scheme.onSurfaceVariant),
        const SizedBox(width: 3),
        Text(
          text,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: const Column(
        children: [
          Icon(Icons.wifi_off_rounded, size: 32),
          SizedBox(height: AppSpacing.sm),
          Text('No active plans are listed for this area yet.'),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 36,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'Plans could not load. Check your connection and retry.',
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
