import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';
import 'data/mall_models.dart';
import 'providers.dart';
import 'widgets/mall_responsive_frame.dart';

/// Admin Mall Console wired to the Go `/api/v1/admin/*` endpoints:
/// - **Moderation**: flag/unflag shops & listings with audit reason.
/// - **Plans & Expiry**: create/update stall licence prices & override expiry dates.
/// - **Sponsorships**: admin sponsorship plans, prices, expiry, destination and review.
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
  late final TabController _tabs = TabController(length: 5, vsync: this);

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
            Tab(icon: Icon(Icons.campaign_outlined), text: 'Sponsorships'),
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
            _SponsorshipTab(),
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
          await ref
              .read(mallRepositoryProvider)
              .adminUpdatePlan(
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

class _SponsorshipTab extends ConsumerStatefulWidget {
  const _SponsorshipTab();

  @override
  ConsumerState<_SponsorshipTab> createState() => _SponsorshipTabState();
}

class _SponsorshipTabState extends ConsumerState<_SponsorshipTab> {
  String _stateFilter = '';
  String _slotFilter = '';
  bool _busy = false;

  static const _slots = <String, String>{
    '': 'All placements',
    'home_hero': 'Mall Flash Deals',
    'flash_deals': 'Home Flash Deals',
    'category_top': 'Category Top',
    'search_boost': 'Search Boost',
    'social_feed': 'Social Feed',
    'stack_feed': 'Stack Feed',
  };

  static const _states = <String, String>{
    '': 'All states',
    'pending_review': 'Pending review',
    'pending_payment': 'Pending payment',
    'active': 'Active',
    'paused': 'Paused',
    'rejected': 'Rejected',
    'expired': 'Expired',
    'cancelled': 'Cancelled',
  };

  String get _queueKey => '$_stateFilter|$_slotFilter|';

  void _invalidateAll() {
    ref.invalidate(mallAdminSponsorshipPlansProvider);
    ref.invalidate(mallAdminSponsorshipsProvider);
    ref.invalidate(mallSponsorshipPlansProvider);
    ref.invalidate(mallDiscoveryProvider);
  }

  Future<void> _run(Future<void> Function() action, String okMessage) async {
    setState(() => _busy = true);
    try {
      await action();
      _invalidateAll();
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

  Future<void> _editPlan([MallSponsorshipPlan? plan]) async {
    final nameCtrl = TextEditingController(text: plan?.displayName ?? '');
    final priceCtrl = TextEditingController(
      text: plan == null ? '' : (plan.priceMinor / 100).toStringAsFixed(0),
    );
    var days = plan?.durationDays ?? 7;
    var active = plan?.active ?? true;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(plan == null ? 'New sponsorship plan' : 'Edit plan'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Plan name',
                      hintText: 'e.g. 1 Week Boost',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<int>(
                    initialValue: days,
                    decoration: const InputDecoration(labelText: 'Duration'),
                    items: const [
                      DropdownMenuItem(
                        value: 7,
                        child: Text('1 week · 7 days'),
                      ),
                      DropdownMenuItem(
                        value: 14,
                        child: Text('2 weeks · 14 days'),
                      ),
                      DropdownMenuItem(
                        value: 21,
                        child: Text('3 weeks · 21 days'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => days = value);
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: priceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Price (KES)',
                      helperText: 'Price charged via Palpluss M-Pesa',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Active for sellers'),
                    value: active,
                    onChanged: (value) => setDialogState(() => active = value),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final name = nameCtrl.text.trim();
                  final price = double.tryParse(priceCtrl.text.trim());
                  if (name.length < 2 ||
                      price == null ||
                      price < 0 ||
                      price > 1000000) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Enter a plan name and a price from KES 0 to 1,000,000.',
                        ),
                      ),
                    );
                    return;
                  }
                  Navigator.of(dialogContext).pop(true);
                },
                child: const Text('Save plan'),
              ),
            ],
          );
        },
      ),
    );
    if (saved == true) {
      final name = nameCtrl.text.trim();
      final priceMinor = ((double.tryParse(priceCtrl.text.trim()) ?? 0) * 100)
          .round();
      await _run(
        () async {
          final repo = ref.read(mallRepositoryProvider);
          if (plan == null) {
            await repo.adminCreateSponsorshipPlan(
              displayName: name,
              durationDays: days,
              priceMinor: priceMinor,
              active: active,
            );
          } else {
            await repo.adminUpdateSponsorshipPlan(
              planId: plan.id,
              displayName: name,
              durationDays: days,
              priceMinor: priceMinor,
              active: active,
            );
          }
        },
        plan == null
            ? 'Sponsorship plan created.'
            : 'Sponsorship plan updated.',
      );
    }
    nameCtrl.dispose();
    priceCtrl.dispose();
  }

  Future<void> _editCampaign(MallSponsoredItem sp) async {
    final headlineCtrl = TextEditingController(text: sp.headline);
    final urlCtrl = TextEditingController(text: sp.targetUrl);
    final noteCtrl = TextEditingController(text: sp.adminNote);
    var slot = _slots.containsKey(sp.slot) && sp.slot.isNotEmpty
        ? sp.slot
        : 'home_hero';
    var state = _states.containsKey(sp.state) ? sp.state : 'pending_review';
    var durationDays = sp.durationDays == 14 || sp.durationDays == 21
        ? sp.durationDays
        : 7;
    var endsAt = sp.endsAt;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> pickExpiry() async {
            final now = DateTime.now();
            final date = await showDatePicker(
              context: dialogContext,
              initialDate: endsAt != null && endsAt!.isAfter(now)
                  ? endsAt!
                  : now.add(const Duration(days: 7)),
              firstDate: now.subtract(const Duration(days: 1)),
              lastDate: now.add(const Duration(days: 365)),
            );
            if (date == null || !dialogContext.mounted) return;
            final time = await showTimePicker(
              context: dialogContext,
              initialTime: TimeOfDay.fromDateTime(
                endsAt ?? now.add(const Duration(days: 7)),
              ),
            );
            if (time == null || !dialogContext.mounted) return;
            setDialogState(() {
              endsAt = DateTime(
                date.year,
                date.month,
                date.day,
                time.hour,
                time.minute,
              );
            });
          }

          return AlertDialog(
            title: const Text('Edit sponsorship'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: headlineCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Headline (4–100 chars)',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: urlCtrl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Destination URL (optional https://)',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String>(
                    initialValue: slot,
                    decoration: const InputDecoration(labelText: 'Placement'),
                    items: [
                      for (final entry in _slots.entries)
                        if (entry.key.isNotEmpty)
                          DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => slot = value);
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String>(
                    initialValue: state,
                    decoration: const InputDecoration(labelText: 'State'),
                    items: [
                      for (final entry in _states.entries)
                        if (entry.key.isNotEmpty)
                          DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => state = value);
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<int>(
                    initialValue: durationDays,
                    decoration: const InputDecoration(
                      labelText: 'Plan duration',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 7,
                        child: Text('1 week · 7 days'),
                      ),
                      DropdownMenuItem(
                        value: 14,
                        child: Text('2 weeks · 14 days'),
                      ),
                      DropdownMenuItem(
                        value: 21,
                        child: Text('3 weeks · 21 days'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => durationDays = value);
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_outlined),
                    title: const Text('Campaign expiry'),
                    subtitle: Text(
                      endsAt == null
                          ? 'Calculated from duration when activated'
                          : DateFormat('dd MMM yyyy · HH:mm').format(endsAt!),
                    ),
                    trailing: TextButton(
                      onPressed: pickExpiry,
                      child: const Text('Change'),
                    ),
                  ),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      labelText: 'Admin note (optional)',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final headline = headlineCtrl.text.trim();
                  final url = urlCtrl.text.trim();
                  if (headline.length < 4 || headline.length > 100) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                        content: Text('Headline must be 4–100 characters.'),
                      ),
                    );
                    return;
                  }
                  if (url.isNotEmpty) {
                    final parsed = Uri.tryParse(url);
                    if (parsed == null ||
                        parsed.scheme.toLowerCase() != 'https' ||
                        parsed.host.isEmpty) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Destination URL must be a valid https:// link.',
                          ),
                        ),
                      );
                      return;
                    }
                  }
                  Navigator.of(dialogContext).pop(true);
                },
                child: const Text('Save changes'),
              ),
            ],
          );
        },
      ),
    );
    if (saved == true) {
      await _run(() async {
        await ref
            .read(mallRepositoryProvider)
            .adminUpdateSponsorship(
              sponsorshipId: sp.id,
              headline: headlineCtrl.text.trim(),
              targetUrl: urlCtrl.text.trim(),
              slot: slot,
              state: state,
              durationDays: durationDays,
              endsAt: endsAt,
              adminNote: noteCtrl.text.trim(),
            );
      }, 'Sponsorship updated.');
    }
    headlineCtrl.dispose();
    urlCtrl.dispose();
    noteCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final plansAsync = ref.watch(mallAdminSponsorshipPlansProvider);
    final queueAsync = ref.watch(mallAdminSponsorshipsProvider(_queueKey));

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Sponsorship Plans & Prices',
                style: textTheme.titleMedium,
              ),
            ),
            FilledButton.icon(
              onPressed: _busy ? null : () => _editPlan(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New plan'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Sellers choose one of these 1, 2 or 3 week plans. Update prices, durations, or pause a plan at any time.',
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        plansAsync.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => const Text('Could not load sponsorship plans.'),
          data: (plans) => Column(
            children: [
              for (final plan in plans)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: SoftSurface(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: ListTile(
                      title: Text(plan.displayName),
                      subtitle: Text(
                        '${plan.formattedPrice} · ${plan.durationLabel} · ${plan.code}${plan.active ? '' : ' · INACTIVE'}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Edit sponsorship plan',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: _busy ? null : () => _editPlan(plan),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(
              child: Text(
                'Campaign Queue & Expiry',
                style: textTheme.titleMedium,
              ),
            ),
            IconButton(
              tooltip: 'Refresh sponsorship queue',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () {
                ref.invalidate(mallAdminSponsorshipsProvider);
                ref.invalidate(mallAdminSponsorshipPlansProvider);
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _stateFilter,
                decoration: const InputDecoration(labelText: 'State filter'),
                items: [
                  for (final entry in _states.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => _stateFilter = value ?? ''),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _slotFilter,
                decoration: const InputDecoration(
                  labelText: 'Placement filter',
                ),
                items: [
                  for (final entry in _slots.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (value) => setState(() => _slotFilter = value ?? ''),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        queueAsync.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => const Text('Could not load sponsorships.'),
          data: (items) {
            if (items.isEmpty) {
              return const SoftSurface(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Text('No sponsorship campaigns match this filter.'),
              );
            }
            return Column(
              children: [
                for (final sp in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: SoftSurface(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  sp.headline,
                                  style: textTheme.titleSmall,
                                ),
                              ),
                              Chip(label: Text(sp.state)),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            '${_slots[sp.slot] ?? sp.slot} · promotes ${sp.targetType} ${sp.targetId}',
                            style: textTheme.bodySmall,
                          ),
                          if (sp.targetUrl.isNotEmpty)
                            SelectableText(
                              'Target: ${sp.targetUrl}',
                              style: textTheme.bodySmall,
                            ),
                          const SizedBox(height: 4),
                          Text(
                            'Payment: ${sp.paymentState.isEmpty ? 'none' : sp.paymentState}${sp.paymentReference.isEmpty ? '' : ' · ref ${sp.paymentReference}'}${sp.payerPhone.isEmpty ? '' : ' · ${sp.payerPhone}'}',
                            style: textTheme.bodySmall,
                          ),
                          Text(
                            'Budget ${formatMinorMoney(sp.bidMinor, sp.currency)} · ${sp.durationDays} days · ${sp.impressions} impressions · ${sp.clicks} clicks',
                            style: textTheme.bodySmall,
                          ),
                          Text(
                            'Starts ${sp.startsAt == null ? '—' : DateFormat('dd MMM yyyy HH:mm').format(sp.startsAt!)} · Ends ${sp.endsAt == null ? '—' : DateFormat('dd MMM yyyy HH:mm').format(sp.endsAt!)}',
                            style: textTheme.bodySmall,
                          ),
                          if (sp.adminNote.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Note: ${sp.adminNote}',
                              style: textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.xs,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _editCampaign(sp),
                                icon: const Icon(Icons.edit_outlined, size: 16),
                                label: const Text('Edit / expiry'),
                              ),
                              if (!sp.isActive)
                                FilledButton.tonalIcon(
                                  onPressed: _busy
                                      ? null
                                      : () => _run(() async {
                                          await ref
                                              .read(mallRepositoryProvider)
                                              .adminApproveSponsorship(sp.id);
                                        }, 'Sponsorship activated.'),
                                  icon: const Icon(
                                    Icons.check_circle_outline,
                                    size: 16,
                                  ),
                                  label: const Text('Approve / activate'),
                                ),
                              if (sp.isActive)
                                OutlinedButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _run(() async {
                                          await ref
                                              .read(mallRepositoryProvider)
                                              .adminUpdateSponsorship(
                                                sponsorshipId: sp.id,
                                                state: 'paused',
                                              );
                                        }, 'Sponsorship paused.'),
                                  icon: const Icon(
                                    Icons.pause_circle_outline,
                                    size: 16,
                                  ),
                                  label: const Text('Pause'),
                                ),
                              if (sp.state == 'paused')
                                FilledButton.tonalIcon(
                                  onPressed: _busy
                                      ? null
                                      : () => _run(() async {
                                          await ref
                                              .read(mallRepositoryProvider)
                                              .adminUpdateSponsorship(
                                                sponsorshipId: sp.id,
                                                state: 'active',
                                              );
                                        }, 'Sponsorship resumed.'),
                                  icon: const Icon(
                                    Icons.play_circle_outline,
                                    size: 16,
                                  ),
                                  label: const Text('Resume'),
                                ),
                              if (sp.state != 'rejected' &&
                                  sp.state != 'cancelled')
                                TextButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _run(() async {
                                          await ref
                                              .read(mallRepositoryProvider)
                                              .adminUpdateSponsorship(
                                                sponsorshipId: sp.id,
                                                state: 'rejected',
                                              );
                                        }, 'Sponsorship rejected.'),
                                  icon: const Icon(
                                    Icons.block_outlined,
                                    size: 16,
                                  ),
                                  label: const Text('Reject'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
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
      await ref
          .read(mallRepositoryProvider)
          .adminResolveDispute(
            disputeId: id,
            state: _state,
            resolutionNote: _noteCtrl.text.trim(),
          );
      _disputeIdCtrl.clear();
      _noteCtrl.clear();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Dispute resolved!')));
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
                decoration: const InputDecoration(labelText: 'Resolution Note'),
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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$label completed!')));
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
