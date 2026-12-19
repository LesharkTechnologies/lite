import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';
import 'data/mall_models.dart';
import 'providers.dart';
import 'widgets/mall_responsive_frame.dart';

/// Admin Mall Console wired to the Go `/api/v1/admin/*` endpoints:
/// - **Moderation**: flag/unflag shops & listings with audit reason.
/// - **Plans & Expiry**: create/update stall licence prices & override expiry dates.
/// - **Disputes**: resolve buyer-seller disputes.
/// - **Maintenance**: trigger sweeps (expiries, price rollups, review prompts, 24h story purge).
class MallAdminConsoleScreen extends ConsumerStatefulWidget {
  const MallAdminConsoleScreen({super.key});

  @override
  ConsumerState<MallAdminConsoleScreen> createState() =>
      _MallAdminConsoleScreenState();
}

class _MallAdminConsoleScreenState extends ConsumerState<MallAdminConsoleScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mall Admin Console'),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: const [
            Tab(icon: Icon(Icons.flag_outlined), text: 'Moderation'),
            Tab(icon: Icon(Icons.payments_outlined), text: 'Plans & Expiry'),
            Tab(icon: Icon(Icons.gavel_outlined), text: 'Disputes'),
            Tab(icon: Icon(Icons.build_outlined), text: 'Maintenance'),
          ],
        ),
      ),
      body: MallResponsiveFrame(
        maxWidth: 960,
        child: TabBarView(
        controller: _tabs,
        children: const [
          _ModerationTab(),
          _PlansExpiryTab(),
          _DisputesTab(),
          _MaintenanceTab(),
        ],
        ),
      ),
    );
  }
}

class _ModerationTab extends ConsumerStatefulWidget {
  const _ModerationTab();

  @override
  ConsumerState<_ModerationTab> createState() => _ModerationTabState();
}

class _ModerationTabState extends ConsumerState<_ModerationTab> {
  final _shopIdCtrl = TextEditingController();
  final _listingIdCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _shopIdCtrl.dispose();
    _listingIdCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String okMessage) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(mallDiscoveryProvider);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(okMessage)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Action failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(mallRepositoryProvider);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        SoftSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Audit Reason',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                controller: _reasonCtrl,
                decoration: const InputDecoration(
                  hintText: 'e.g. Suspected scam / counterfeit listing',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SoftSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Flag / Unflag Shop',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                controller: _shopIdCtrl,
                decoration: const InputDecoration(labelText: 'Shop UUID'),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _busy
                          ? null
                          : () => _run(
                                () => repo.adminFlagShop(
                                  shopId: _shopIdCtrl.text.trim(),
                                  reason: _reasonCtrl.text.trim().isEmpty
                                      ? 'Flagged by admin'
                                      : _reasonCtrl.text.trim(),
                                ),
                                'Shop flagged and hidden from buyers.',
                              ),
                      icon: const Icon(Icons.flag_outlined, size: 18),
                      label: const Text('Flag Shop'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _run(
                                () => repo.adminUnflagShop(
                                  shopId: _shopIdCtrl.text.trim(),
                                  reason: _reasonCtrl.text.trim(),
                                ),
                                'Shop unflagged.',
                              ),
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: const Text('Unflag'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SoftSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Flag / Unflag Product Listing',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                controller: _listingIdCtrl,
                decoration: const InputDecoration(labelText: 'Listing UUID'),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _busy
                          ? null
                          : () => _run(
                                () => repo.adminFlagListing(
                                  listingId: _listingIdCtrl.text.trim(),
                                  reason: _reasonCtrl.text.trim().isEmpty
                                      ? 'Flagged by admin'
                                      : _reasonCtrl.text.trim(),
                                ),
                                'Listing flagged and hidden.',
                              ),
                      icon: const Icon(Icons.flag_outlined, size: 18),
                      label: const Text('Flag Listing'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _run(
                                () => repo.adminUnflagListing(
                                  listingId: _listingIdCtrl.text.trim(),
                                  reason: _reasonCtrl.text.trim(),
                                ),
                                'Listing unflagged.',
                              ),
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: const Text('Unflag'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PlansExpiryTab extends ConsumerStatefulWidget {
  const _PlansExpiryTab();

  @override
  ConsumerState<_PlansExpiryTab> createState() => _PlansExpiryTabState();
}

class _PlansExpiryTabState extends ConsumerState<_PlansExpiryTab> {
  final _targetIdCtrl = TextEditingController();
  final _daysCtrl = TextEditingController(text: '30');
  bool _isShelf = false;
  bool _busy = false;

  @override
  void dispose() {
    _targetIdCtrl.dispose();
    _daysCtrl.dispose();
    super.dispose();
  }

  Future<void> _overrideExpiry() async {
    final id = _targetIdCtrl.text.trim();
    final days = int.tryParse(_daysCtrl.text.trim()) ?? 30;
    if (id.isEmpty) return;
    final targetDate = DateTime.now().toUtc().add(Duration(days: days));
    final graceDate = targetDate.add(const Duration(days: 7));
    setState(() => _busy = true);
    try {
      final repo = ref.read(mallRepositoryProvider);
      if (_isShelf) {
        await repo.adminUpdateShelfExpiry(
          shelfId: id,
          expiresAt: targetDate,
          graceEndsAt: graceDate,
        );
      } else {
        await repo.adminUpdateShopExpiry(
          shopId: id,
          endsAt: targetDate,
          graceEndsAt: graceDate,
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Expiry extended by $days days (+7 day grace period).',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editPlanPrice(MallPlan plan) async {
    final ctrl = TextEditingController(
      text: (plan.priceMinor / 100).toStringAsFixed(0),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Update ${plan.displayName}'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Price (KES)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final kes = double.tryParse(ctrl.text.trim());
      if (kes != null && kes >= 0) {
        try {
          await ref.read(mallRepositoryProvider).adminUpdatePlan(
                planId: plan.id,
                priceMinor: (kes * 100).round(),
              );
          ref.invalidate(mallPlansProvider);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Plan price updated!')),
            );
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text('Failed: $e')));
          }
        }
      }
    }
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(mallPlansProvider);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        SoftSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Override Shop / Shelf Expiry',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.xs),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Shop')),
                  ButtonSegment(value: true, label: Text('Shelf')),
                ],
                selected: {_isShelf},
                onSelectionChanged: (s) => setState(() => _isShelf = s.first),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _targetIdCtrl,
                decoration: InputDecoration(
                  labelText: _isShelf ? 'Shelf UUID' : 'Shop UUID',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _daysCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Days from today (+7d grace)',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: _busy ? null : _overrideExpiry,
                child: const Text('Update Expiry Date'),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Active Stall Licence Plans',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        plans.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => const Text('Could not load plans.'),
          data: (items) => Column(
            children: [
              for (final plan in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: SoftSurface(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: ListTile(
                      title: Text(plan.displayName),
                      subtitle: Text(
                        '${plan.formattedPrice} / ${plan.durationCount} ${plan.durationUnit}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Edit price',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _editPlanPrice(plan),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DisputesTab extends ConsumerStatefulWidget {
  const _DisputesTab();

  @override
  ConsumerState<_DisputesTab> createState() => _DisputesTabState();
}

class _DisputesTabState extends ConsumerState<_DisputesTab> {
  final _disputeIdCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  String _state = 'resolved_refund';
  bool _busy = false;

  @override
  void dispose() {
    _disputeIdCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _resolve() async {
    final id = _disputeIdCtrl.text.trim();
    if (id.isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref.read(mallRepositoryProvider).adminResolveDispute(
            disputeId: id,
            state: _state,
            resolutionNote: _noteCtrl.text.trim(),
          );
      _disputeIdCtrl.clear();
      _noteCtrl.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dispute resolved!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        SoftSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Resolve Order Dispute',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _disputeIdCtrl,
                decoration: const InputDecoration(labelText: 'Dispute UUID'),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _state,
                decoration: const InputDecoration(labelText: 'Resolution'),
                items: const [
                  DropdownMenuItem(
                    value: 'under_review',
                    child: Text('Under Review'),
                  ),
                  DropdownMenuItem(
                    value: 'resolved_refund',
                    child: Text('Resolved — Refund Buyer'),
                  ),
                  DropdownMenuItem(
                    value: 'resolved_replacement',
                    child: Text('Resolved — Replacement'),
                  ),
                  DropdownMenuItem(
                    value: 'resolved_seller',
                    child: Text('Resolved — In Favor of Seller'),
                  ),
                  DropdownMenuItem(value: 'closed', child: Text('Closed')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _state = v);
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _noteCtrl,
                maxLines: 3,
                decoration:
                    const InputDecoration(labelText: 'Resolution Note'),
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: _busy ? null : _resolve,
                child: const Text('Submit Resolution'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MaintenanceTab extends ConsumerStatefulWidget {
  const _MaintenanceTab();

  @override
  ConsumerState<_MaintenanceTab> createState() => _MaintenanceTabState();
}

class _MaintenanceTabState extends ConsumerState<_MaintenanceTab> {
  String? _runningAction;

  Future<void> _trigger(String action, String label) async {
    setState(() => _runningAction = action);
    try {
      await ref.read(mallRepositoryProvider).adminRunMaintenance(action);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$label completed!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$label failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _runningAction = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tasks = const <(String, String, String, IconData)>[
      (
        'sweep-expiries',
        'Sweep Shop & Shelf Expiries',
        'Move expired shops/shelves to grace or expired state',
        Icons.schedule_outlined,
      ),
      (
        'rollup-prices',
        'Rebuild Monthly Price Rollups',
        'Recompute lowest, mean, and highest monthly market prices',
        Icons.show_chart_rounded,
      ),
      (
        'sweep-review-prompts',
        'Sweep 24h Review Prompts',
        'Notify buyers 24h after delivery to rate their order',
        Icons.rate_review_outlined,
      ),
      (
        'purge-expired-stories',
        'Purge Expired 24h Stories',
        'Hard-delete expired stories and enqueue R2 cleanup',
        Icons.delete_sweep_outlined,
      ),
    ];

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        for (final t in tasks)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: SoftSurface(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: ListTile(
                leading: Icon(t.$4),
                title: Text(t.$2),
                subtitle: Text(t.$3),
                trailing: FilledButton.tonal(
                  onPressed: _runningAction != null
                      ? null
                      : () => _trigger(t.$1, t.$2),
                  child: _runningAction == t.$1
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Run'),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
