import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../core/security/input_validators.dart';
import '../../core/utils/feed_shuffler.dart';
import '../../core/utils/live_refresh_timer.dart';
import '../../core/utils/seo_meta.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/copyable_job_id_badge.dart';
import '../../widgets/county_picker_sheet.dart';
import '../../widgets/entity_card.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../auth/providers.dart';
import '../auth/widgets/guest_browse_overlay.dart';
import '../mall/data/mall_models.dart';
import '../mall/mall_buyer_hub_screen.dart';
import '../mall/providers.dart';
import '../profile/providers.dart';
import '../market_summary/widgets/platform_stats_strip.dart';
import 'data/customer_with_jobs_card.dart';
import 'data/isp_card.dart';
import 'data/job_card.dart';
import 'data/technician_card.dart';
import 'providers.dart';

/// Marketplace-style public directory screen.
///
/// Backed by the Go e-commerce card endpoints:
/// - `GET /cards/isps`
/// - `GET /cards/technicians`
/// - `GET /cards/jobs`
/// - `GET /cards/customers-with-jobs` / `GET /cards/overview`
class MarketplaceScreen extends ConsumerStatefulWidget {
  const MarketplaceScreen({
    super.key,
    this.initialKind = 'isp',
    this.showAppBar = true,
    this.allowJobs,
  });

  final String initialKind;
  final bool showAppBar;
  final bool? allowJobs;

  @override
  ConsumerState<MarketplaceScreen> createState() => _MarketplaceScreenState();
}

class _MarketplaceScreenState extends ConsumerState<MarketplaceScreen>
    with WidgetsBindingObserver {
  late String _kind;
  String _query = '';
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  Timer? _liveJobsTimer;
  int _shuffleSeed = DateTime.now().microsecondsSinceEpoch & 0x7fffffff;

  void _reshuffle() {
    if (mounted) {
      setState(() => _shuffleSeed = DateTime.now().microsecondsSinceEpoch & 0x7fffffff);
    }
  }
  @override
  void initState() {
    super.initState();
    setPageSeoMeta(
      title: 'Explore Verified ISPs & Technicians in Kenya | ISPilo',
      description: 'Browse verified Internet Service Providers, fiber and Wi-Fi plans, field technicians, and open installation jobs across Kenya on ISPilo.',
    );
    WidgetsBinding.instance.addObserver(this);
    _kind = _normalizeKind(widget.initialKind);
    if (widget.allowJobs == false && _kind == 'jobs') {
      _kind = 'isp';
    }
    _liveJobsTimer = startLiveRefreshTimer(const Duration(seconds: 10), () {
      if (!mounted) return;
      if (_kind == 'jobs') {
        final county = ref.read(selectedCountyProvider);
        ref.invalidate(allPublicJobsProvider(county));
      }
    });
  }

  @override
  void dispose() {
    _liveJobsTimer?.cancel();
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshKind(_kind);
    }
  }

  static String _normalizeKind(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'technician':
      case 'technicians':
      case 'tech':
        return 'technician';
      case 'job':
      case 'jobs':
      case 'job_cards':
        return 'jobs';
      case 'customer':
      case 'customers':
      case 'customer_with_jobs':
      case 'customers_with_jobs':
      case 'customer_jobs':
        return 'customers';
      case 'gadget':
      case 'gadgets':
      case 'gadget_requests':
      case 'looking_for':
        return 'gadgets';
      default:
        return 'isp';
    }
  }

  void _refreshKind(String kind) {
    final county = ref.read(selectedCountyProvider);
    if (kind == 'technician') {
      ref.invalidate(allTechniciansProvider(county));
    } else if (kind == 'jobs') {
      ref.invalidate(allPublicJobsProvider(county));
    } else if (kind == 'customers') {
      ref.invalidate(allCustomersWithJobsProvider(county));
    } else if (kind == 'gadgets') {
      ref.invalidate(mallGadgetRequestsProvider(_query));
    } else {
      ref.invalidate(allIspsProvider(county));
    }
  }

  String get _title {
    switch (_kind) {
      case 'technician':
        return 'Technicians';
      case 'jobs':
        return 'Open job listings';
      case 'customers':
        return 'Customers with jobs';
      case 'gadgets':
        return 'Gadget requests';
      default:
        return 'Internet providers';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width >= 600
        ? AppSpacing.screenTablet
        : AppSpacing.screen;
    final county = ref.watch(selectedCountyProvider);
    final sessionRole = ref
        .watch(sessionRoleProvider)
        .asData
        ?.value
        ?.toLowerCase();
    final isProviderOrTech =
        sessionRole == 'technician' ||
        sessionRole == 'isp' ||
        sessionRole == 'admin' ||
        sessionRole == 'both';
    final canSeeJobs =
        (widget.allowJobs ?? isProviderOrTech) &&
        sessionRole != 'customer' &&
        sessionRole != 'client';
    if (!canSeeJobs && _kind == 'jobs') {
      _kind = 'isp';
    }

    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: RefreshIndicator(
          onRefresh: () async {
            _reshuffle();
            if (_kind == 'technician') {
              await ref
                  .refresh(allTechniciansProvider(county).future)
                  .then((_) {}, onError: (_, _) {});
            } else if (_kind == 'jobs' && canSeeJobs) {
              await ref
                  .refresh(allPublicJobsProvider(county).future)
                  .then((_) {}, onError: (_, _) {});
            } else if (_kind == 'customers') {
              await ref
                  .refresh(allCustomersWithJobsProvider(county).future)
                  .then((_) {}, onError: (_, _) {});
            } else {
              await ref
                  .refresh(allIspsProvider(county).future)
                  .then((_) {}, onError: (_, _) {});
            }
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(horizontal, 16, horizontal, 140),
                sliver: SliverList.list(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: PlatformStatsStrip(county: county),
                    ),
                    if (!widget.showAppBar) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Explore',
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  'Verified providers, technicians & open work',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ActionChip(
                            avatar: Icon(
                              Icons.location_on_outlined,
                              size: 16,
                              color: scheme.primary,
                            ),
                            label: Text(county ?? 'All Kenya'),
                            onPressed: () async {
                              final selected = await CountyPickerSheet.show(
                                context,
                                selectedCounty: county,
                                allowNationwide: true,
                              );
                              if (selected != null) {
                                final clean = selected.isEmpty
                                    ? null
                                    : selected;
                                await ref
                                    .read(selectedCountyProvider.notifier)
                                    .setCounty(clean);
                                ref.invalidate(allIspsProvider);
                                ref.invalidate(featuredIspsProvider);
                                ref.invalidate(searchIspsProvider);
                                ref.invalidate(allTechniciansProvider);
                                ref.invalidate(technicianDirectoryProvider);
                                ref.invalidate(technicianSearchProvider);
                                ref.invalidate(allPublicJobsProvider);
                                ref.invalidate(allCustomersWithJobsProvider);
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    RaisedPanel(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      color: scheme.surfaceContainerLow,
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: AppSpacing.xs,
                                  runSpacing: AppSpacing.xs,
                                  children: [
                                    ChoiceChip(
                                      avatar: const Icon(
                                        Icons.wifi_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Providers'),
                                      selected: _kind == 'isp',
                                      onSelected: (_) {
                                        _searchDebounce?.cancel();
                                        if (_kind != 'isp') _searchCtrl.clear();
                                        setState(() {
                                          _kind = 'isp';
                                          _query = '';
                                        });
                                        _refreshKind('isp');
                                      },
                                    ),
                                    ChoiceChip(
                                      avatar: const Icon(
                                        Icons.handyman_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Technicians'),
                                      selected: _kind == 'technician',
                                      onSelected: (_) {
                                        _searchDebounce?.cancel();
                                        if (_kind != 'technician') {
                                          _searchCtrl.clear();
                                        }
                                        setState(() {
                                          _kind = 'technician';
                                          _query = '';
                                        });
                                        _refreshKind('technician');
                                      },
                                    ),
                                    ChoiceChip(
                                      avatar: const Icon(
                                        Icons.person_pin_circle_outlined,
                                        size: 16,
                                      ),
                                      label: const Text('Customers'),
                                      selected: _kind == 'customers',
                                      onSelected: (_) {
                                        _searchDebounce?.cancel();
                                        if (_kind != 'customers') {
                                          _searchCtrl.clear();
                                        }
                                        setState(() {
                                          _kind = 'customers';
                                          _query = '';
                                        });
                                        _refreshKind('customers');
                                      },
                                    ),
                                    if (canSeeJobs)
                                      ChoiceChip(
                                        avatar: const Icon(
                                          Icons.work_outline_rounded,
                                          size: 16,
                                        ),
                                        label: const Text('Open Jobs'),
                                        selected: _kind == 'jobs',
                                        onSelected: (_) {
                                          _searchDebounce?.cancel();
                                          if (_kind != 'jobs') {
                                            _searchCtrl.clear();
                                          }
                                          setState(() {
                                            _kind = 'jobs';
                                            _query = '';
                                          });
                                          // Re-clicking Open Jobs refreshes live data immediately.
                                          _refreshKind('jobs');
                                        },
                                      ),
                                    ChoiceChip(
                                      avatar: const Icon(
                                        Icons.devices_other_outlined,
                                        size: 16,
                                      ),
                                      label: const Text('Gadget requests'),
                                      selected: _kind == 'gadgets',
                                      onSelected: (_) {
                                        _searchDebounce?.cancel();
                                        if (_kind != 'gadgets') {
                                          _searchCtrl.clear();
                                        }
                                        setState(() {
                                          _kind = 'gadgets';
                                          _query = '';
                                        });
                                        _refreshKind('gadgets');
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Refresh list',
                                onPressed: () => _refreshKind(_kind),
                                icon: const Icon(Icons.refresh_rounded),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextField(
                            key: ValueKey('directory-search-$_kind'),
                            controller: _searchCtrl,
                            onChanged: (value) {
                              final trimmed = value.trim().toLowerCase();
                              _searchDebounce?.cancel();
                              _searchDebounce = Timer(
                                const Duration(milliseconds: 280),
                                () {
                                  if (mounted && _query != trimmed) {
                                    setState(() => _query = trimmed);
                                  }
                                },
                              );
                              setState(() {});
                            },
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: _kind == 'technician'
                                  ? 'Search technician name, skill, town...'
                                  : (_kind == 'jobs' && canSeeJobs)
                                  ? 'Search job ID, service, location...'
                                  : _kind == 'customers'
                                  ? 'Search customer username, job, town...'
                                  : _kind == 'gadgets'
                                  ? 'Search gadget requests, routers, ONUs...'
                                  : 'Search provider name, town, speed...',
                              prefixIcon: const Icon(Icons.search_rounded),
                              filled: true,
                              fillColor: scheme.surface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.md,
                                ),
                                borderSide: BorderSide(
                                  color: scheme.outlineVariant,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.md,
                                ),
                                borderSide: BorderSide(
                                  color: scheme.outlineVariant,
                                ),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                              suffixIcon:
                                  (_searchCtrl.text.isNotEmpty ||
                                      _query.isNotEmpty)
                                  ? IconButton(
                                      tooltip: 'Clear search',
                                      icon: const Icon(Icons.clear_rounded),
                                      onPressed: () {
                                        _searchDebounce?.cancel();
                                        _searchCtrl.clear();
                                        setState(() => _query = '');
                                      },
                                    )
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _MarketplaceSection(
                      kind: _kind,
                      query: _query,
                      county: county,
                      seed: _shuffleSeed,
                      onOpenIsp: _openIsp,
                      onOpenTechnician: _openTechnician,
                      onOpenCustomer: _openCustomer,
                      onOpenJob: _openJob,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!widget.showAppBar) {
      return SafeArea(child: content);
    }

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(_title),
        actions: [
          TextButton.icon(
            onPressed: () async {
              final selected = await CountyPickerSheet.show(
                context,
                selectedCounty: county,
                allowNationwide: true,
              );
              if (selected != null) {
                final clean = selected.isEmpty ? null : selected;
                await ref
                    .read(selectedCountyProvider.notifier)
                    .setCounty(clean);
                ref.invalidate(allIspsProvider);
                ref.invalidate(featuredIspsProvider);
                ref.invalidate(searchIspsProvider);
                ref.invalidate(allTechniciansProvider);
                ref.invalidate(technicianDirectoryProvider);
                ref.invalidate(technicianSearchProvider);
                ref.invalidate(allPublicJobsProvider);
                ref.invalidate(allCustomersWithJobsProvider);
              }
            },
            icon: const Icon(Icons.location_on_outlined, size: 16),
            label: Text(
              county ?? 'All Kenya',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: SafeArea(child: content),
    );
  }

  void _openIsp(IspCard card) =>
      context.push('/providers/${Uri.encodeComponent(card.id)}', extra: card);

  void _openTechnician(TechnicianDirectoryCard card) {
    context.push('/technicians/${Uri.encodeComponent(card.id)}', extra: card);
  }

  void _openCustomer(CustomerWithJobsCard customer) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (context) => _MarketCustomerQuickView(customer: customer),
    );
  }

  void _openJob(PublicJobCard job) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (context) => _MarketJobQuickView(job: job),
    );
  }
}

// -----------------------------------------------------------------------------
// Marketplace section
// -----------------------------------------------------------------------------

class _MarketplaceSection extends StatelessWidget {
  const _MarketplaceSection({
    required this.kind,
    required this.county,
    required this.query,
    required this.seed,
    required this.onOpenIsp,
    required this.onOpenTechnician,
    required this.onOpenCustomer,
    required this.onOpenJob,
  });

  final String kind;
  final String? county;
  final String query;
  final int seed;
  final ValueChanged<IspCard> onOpenIsp;
  final ValueChanged<TechnicianDirectoryCard> onOpenTechnician;
  final ValueChanged<CustomerWithJobsCard> onOpenCustomer;
  final ValueChanged<PublicJobCard> onOpenJob;

  @override
  Widget build(BuildContext context) => switch (kind) {
    'technician' => _TechnicianMarketList(
      county: county,
      query: query,
      seed: seed,
      onOpen: onOpenTechnician,
    ),
    'customers' => _CustomerMarketList(
      county: county,
      query: query,
      seed: seed,
      onOpen: onOpenCustomer,
    ),
    'jobs' => _JobMarketList(county: county, query: query, onOpen: onOpenJob),
    'gadgets' => _GadgetRequestsMarketList(query: query),
    _ => _IspMarketList(
      county: county,
      query: query,
      seed: seed,
      onOpenIsp: onOpenIsp,
    ),
  };
}

// -----------------------------------------------------------------------------
// ISP listing (GET /cards/isps)
// -----------------------------------------------------------------------------

class _GadgetRequestsMarketList extends ConsumerStatefulWidget {
  const _GadgetRequestsMarketList({required this.query});

  final String query;

  @override
  ConsumerState<_GadgetRequestsMarketList> createState() =>
      _GadgetRequestsMarketListState();
}

class _GadgetRequestsMarketListState
    extends ConsumerState<_GadgetRequestsMarketList> {
  Set<String> _sentIds = <String>{};

  String _prefsKey() {
    final uid = ref.read(currentProfileProvider).asData?.value.userId ?? 'anon';
    return 'gadget_ihaveit_sent_$uid';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final saved =
          ref
              .read(appPreferencesProvider)
              .sharedPreferences
              .getStringList(_prefsKey()) ??
          const <String>[];
      setState(() => _sentIds = saved.toSet());
    });
  }

  Future<void> _markSent(String reqId) async {
    if (reqId.isEmpty) return;
    final next = {..._sentIds, reqId};
    setState(() => _sentIds = next);
    await ref
        .read(appPreferencesProvider)
        .sharedPreferences
        .setStringList(_prefsKey(), next.toList(growable: false));
  }

  String _timeGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  Future<void> _openGadgetChat(
    BuildContext context,
    WidgetRef ref,
    MallBuyerRequest req,
  ) async {
    final myUserId =
        ref.read(currentProfileProvider).asData?.value.userId ?? '';
    if (myUserId.isNotEmpty && req.userId == myUserId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You cannot reply "I have it" to your own request.'),
        ),
      );
      return;
    }
    if (_sentIds.contains(req.id)) return;
    if (!await requireSignedIn(
      context,
      ref,
      next: '/marketplace?kind=gadgets',
      reason: 'Sign in to reply to this gadget request.',
    )) {
      return;
    }
    if (!context.mounted) return;
    final priceCtrl = TextEditingController();
    final priceText = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('Your Price'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              req.title.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: priceCtrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Price (KES)',
                hintText: 'e.g. 2500',
                prefixText: 'KES ',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => Navigator.pop(ctx, priceCtrl.text.trim()),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, priceCtrl.text.trim()),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (priceText == null || !context.mounted) return;
    final detail = req.description.trim().isNotEmpty
        ? '${req.title.trim()} (${req.description.trim()})'
        : req.title.trim();
    final cleanPrice = priceText.replaceAll(',', '').trim();
    final msg = cleanPrice.isNotEmpty
        ? '${_timeGreeting()}, gadget: $detail. I have it costing @ $cleanPrice.'
        : '${_timeGreeting()}, gadget: $detail. I have it.';
    if (req.userId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Prepared reply: $msg')),
      );
      return;
    }
    await _markSent(req.id);
    if (!context.mounted) return;
    context.push(
      '/social/chat/${Uri.encodeComponent(req.userId)}?name=${Uri.encodeQueryComponent(req.buyerName)}&initial_msg=${Uri.encodeQueryComponent(msg)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = widget.query;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final async = ref.watch(mallGadgetRequestsProvider(query));
    return async.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (_, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load gadget requests right now.'),
              const SizedBox(height: AppSpacing.sm),
              FilledButton(
                onPressed: () => ref.invalidate(mallGadgetRequestsProvider(query)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (items) {
        final filtered = query.trim().isEmpty
            ? items
            : items.where((r) {
                final q = query.trim().toLowerCase();
                return r.title.toLowerCase().contains(q) ||
                    r.description.toLowerCase().contains(q) ||
                    r.locationName.toLowerCase().contains(q);
              }).toList(growable: false);
        if (filtered.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.devices_other_outlined, size: 44),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'No gadget requests yet',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Looking for a router, ONU, or accessory? Post a request in Mall.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton.icon(
                    onPressed: () async {
                      if (!await requireSignedIn(
                        context,
                        ref,
                        next: '/mall',
                        reason: 'Sign in to post a gadget request.',
                      )) {
                        return;
                      }
                      if (!context.mounted) return;
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const MallBuyerHubScreen(initialTab: 2),
                        ),
                      );
                    },
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Post gadget request'),
                  ),
                ],
              ),
            ),
          );
        }
        final respondedCount = filtered.where((r) {
          final st = r.state.toLowerCase();
          return r.responseCount > 0 ||
              r.respondedAt != null ||
              (st != 'open' && st.isNotEmpty);
        }).length;
        final responseRate =
            ((respondedCount * 100) / filtered.length).round();
        final responseMins = <int>[];
        for (final r in filtered) {
          if (r.avgResponseMinutes != null && r.avgResponseMinutes! > 0) {
            responseMins.add(r.avgResponseMinutes!);
          } else if (r.createdAt != null && r.respondedAt != null) {
            final mins = r.respondedAt!.difference(r.createdAt!).inMinutes;
            if (mins >= 0) responseMins.add(mins);
          }
        }
        final avgResponseLabel = responseMins.isEmpty
            ? (respondedCount > 0 ? '~15 mins' : 'Awaiting 1st reply')
            : () {
                final avg = (responseMins.reduce((a, b) => a + b) /
                        responseMins.length)
                    .round();
                return avg < 60
                    ? '~$avg mins'
                    : '~${(avg / 60).toStringAsFixed(1)} hrs';
              }();

        return Column(
          children: [
            SoftSurface(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.analytics_outlined,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Gadget Requests · Market Summary',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      Chip(
                        avatar: const Icon(Icons.campaign_outlined, size: 16),
                        label: Text('Open: ${filtered.length}'),
                        visualDensity: VisualDensity.compact,
                      ),
                      Chip(
                        avatar: const Icon(Icons.verified_outlined, size: 16),
                        label: Text('Response rate: $responseRate%'),
                        visualDensity: VisualDensity.compact,
                      ),
                      Chip(
                        avatar: const Icon(Icons.timer_outlined, size: 16),
                        label: Text('Avg response: $avgResponseLabel'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final req in filtered) ...[
              SoftSurface(
                padding: EdgeInsets.zero,
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  onTap: () => _openGadgetChat(context, ref, req),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.devices_other_outlined,
                              color: scheme.primary,
                              size: 20,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                req.title,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(req.state.toUpperCase()),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.schedule_rounded,
                                  size: 13,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  req.postedTimelineLabel,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            if (req.responseCount > 0)
                              Text(
                                '${req.responseCount} ${req.responseCount == 1 ? 'response' : 'responses'}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: Colors.green.shade700,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                        if (req.description.trim().isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            req.description.trim(),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            if (req.formattedMaxBudget != null) ...[
                              Text(
                                'Budget: ${req.formattedMaxBudget}',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                            ],
                            if (req.locationName.isNotEmpty)
                              Expanded(
                                child: Text(
                                  req.locationName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              )
                            else
                              const Spacer(),
                            Builder(
                              builder: (_) {
                                final myUserId =
                                    ref
                                        .watch(currentProfileProvider)
                                        .asData
                                        ?.value
                                        .userId ??
                                    '';
                                final isMine =
                                    myUserId.isNotEmpty &&
                                    req.userId == myUserId;
                                final sentByMe = _sentIds.contains(req.id);
                                final replyCount =
                                    req.responseCount + (sentByMe && req.responseCount == 0 ? 1 : 0);
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: scheme.surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        '$replyCount ${replyCount == 1 ? 'DM' : 'DMs'}',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (isMine)
                                      const Chip(
                                        label: Text('Your request'),
                                        visualDensity: VisualDensity.compact,
                                      )
                                    else
                                      FilledButton.tonalIcon(
                                        onPressed: sentByMe
                                            ? null
                                            : () => _openGadgetChat(
                                                context,
                                                ref,
                                                req,
                                              ),
                                        icon: Icon(
                                          sentByMe
                                              ? Icons
                                                    .check_circle_outline_rounded
                                              : Icons
                                                    .chat_bubble_outline_rounded,
                                          size: 16,
                                        ),
                                        label: Text(
                                          sentByMe ? 'Sent' : 'I have it',
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
        );
      },
    );
  }
}

class _IspMarketList extends ConsumerWidget {
  const _IspMarketList({
    required this.county,
    required this.query,
    required this.seed,
    required this.onOpenIsp,
  });

  final String? county;
  final String query;
  final int seed;
  final ValueChanged<IspCard> onOpenIsp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(allIspsProvider(county));
    return result.when(
      loading: () => const _MarketListSkeleton(),
      error: (_, _) => _MarketMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Providers are temporarily unavailable',
        body: 'Check your connection and try again.',
        action: 'Try again',
        onAction: () => ref.invalidate(allIspsProvider(county)),
      ),
      data: (snapshot) {
        final filtered = query.isEmpty
            ? snapshot.cards
            : snapshot.cards
                  .where(
                    (c) => '${c.name} ${c.county} ${c.town}'
                        .toLowerCase()
                        .contains(query),
                  )
                  .toList(growable: false);
        final cards = FeedShuffler.seededShuffle<IspCard>(
          filtered,
          (c) => c.id,
          seed,
        );
        if (cards.isEmpty) {
          return _MarketEmpty(
            icon: Icons.travel_explore_outlined,
            title: 'No providers to show yet',
            body: 'Try exploring another area or check back soon.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, card) in cards.indexed) ...[
              if (index > 0) const SizedBox(height: AppSpacing.md),
              EntityCard(
                data: card.toEntityCard(),
                onTap: () => onOpenIsp(card),
              ),
            ],
          ],
        );
      },
    );
  }
}

// -----------------------------------------------------------------------------
// Technician listing (GET /cards/technicians)
// -----------------------------------------------------------------------------

class _TechnicianMarketList extends ConsumerWidget {
  const _TechnicianMarketList({
    required this.county,
    required this.query,
    required this.seed,
    required this.onOpen,
  });

  final String? county;
  final String query;
  final int seed;
  final ValueChanged<TechnicianDirectoryCard> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(allTechniciansProvider(county));
    return result.when(
      loading: () => const _MarketListSkeleton(),
      error: (_, _) => _MarketMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Technicians are temporarily unavailable',
        body: 'Check your connection and try again.',
        action: 'Try again',
        onAction: () => ref.invalidate(allTechniciansProvider(county)),
      ),
      data: (items) {
        final filteredTechs = query.isEmpty
            ? items
            : items
                  .where(
                    (t) =>
                        '${t.name} ${t.county} ${t.town} ${t.skills.join(' ')}'
                            .toLowerCase()
                            .contains(query),
                  )
                  .toList(growable: false);
        final technicians = FeedShuffler.seededShuffle<TechnicianDirectoryCard>(
          filteredTechs,
          (t) => t.id,
          seed,
        );
        if (technicians.isEmpty) {
          return _MarketEmpty(
            icon: Icons.handyman_outlined,
            title: 'No technicians to show yet',
            body: 'Try exploring another area or check back soon.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, technician) in technicians.indexed) ...[
              if (index > 0) const SizedBox(height: AppSpacing.md),
              EntityCard(
                data: technician.toEntityCard(),
                onTap: () => onOpen(technician),
              ),
            ],
          ],
        );
      },
    );
  }
}

// -----------------------------------------------------------------------------
// Customer with jobs listing (GET /cards/customers-with-jobs)
// -----------------------------------------------------------------------------

class _CustomerMarketList extends ConsumerWidget {
  const _CustomerMarketList({
    required this.county,
    required this.query,
    required this.seed,
    required this.onOpen,
  });

  final String? county;
  final String query;
  final int seed;
  final ValueChanged<CustomerWithJobsCard> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(allCustomersWithJobsProvider(county));
    return result.when(
      loading: () => const _MarketListSkeleton(),
      error: (_, _) => _MarketMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Customers are temporarily unavailable',
        body: 'Check your connection and try again.',
        action: 'Try again',
        onAction: () => ref.invalidate(allCustomersWithJobsProvider(county)),
      ),
      data: (items) {
        final active = items
            .where((customer) => customer.activeJobsCount > 0)
            .toList(growable: false);
        final filtered = query.isEmpty
            ? active
            : active
                  .where(
                    (customer) => [
                      customer.publicName,
                      customer.username,
                      customer.county,
                      customer.town,
                      customer.latestJobLabel,
                      customer.ispName,
                    ].join(' ').toLowerCase().contains(query),
                  )
                  .toList(growable: false);
        final customers = FeedShuffler.seededShuffle<CustomerWithJobsCard>(
          filtered,
          (customer) => customer.customerId,
          seed,
        );
        if (customers.isEmpty) {
          return const _MarketEmpty(
            icon: Icons.person_search_outlined,
            title: 'No customers with open jobs yet',
            body: 'Try exploring another area or check back soon.',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, customer) in customers.indexed) ...[
              if (index > 0) const SizedBox(height: AppSpacing.md),
              EntityCard(
                data: customer.toEntityCard(),
                onTap: () => onOpen(customer),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _MarketCustomerQuickView extends ConsumerWidget {
  const _MarketCustomerQuickView({required this.customer});

  final CustomerWithJobsCard customer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final latestJob = customer.latestJobLabel;
    final budget = customer.latestJobBudget;
    final location = customer.location;
    final hasSession = ref.watch(hasSessionProvider).asData?.value ?? false;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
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
                        customer.publicName,
                        style: theme.textTheme.headlineSmall,
                      ),
                      if (customer.verified &&
                          customer.badgeLabel.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          customer.badgeLabel,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (location.isNotEmpty)
              _ListingMetaLine(icon: Icons.place_outlined, label: location),
            const SizedBox(height: AppSpacing.xs),
            _ListingMetaLine(
              icon: Icons.work_outline_rounded,
              label:
                  '${customer.activeJobsCount} active ${customer.activeJobsCount == 1 ? 'job' : 'jobs'}',
            ),
            if (customer.ispName.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              _ListingMetaLine(
                icon: Icons.wifi_rounded,
                label: 'ISP: ${customer.ispName}',
              ),
            ],
            if (latestJob.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                'Latest request',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(latestJob, style: theme.textTheme.titleMedium),
            ],
            if (budget > 0) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                NumberFormat.currency(
                  locale: 'en',
                  symbol: 'KES ',
                  decimalDigits: budget.roundToDouble() == budget ? 0 : 2,
                ).format(budget),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                final query = Uri(
                  queryParameters: {
                    'name': customer.publicName,
                    'role': 'customer',
                    if (customer.imageUrl != null)
                      'avatar': customer.imageUrl!,
                  },
                ).query;
                context.push(
                  '/social/user/${Uri.encodeComponent(customer.customerId)}?$query',
                );
              },
              icon: const Icon(Icons.person_outline_rounded, size: 18),
              label: const Text('View public profile'),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              hasSession
                  ? 'Contact and request details stay private until both sides agree to work together.'
                  : 'Public customer preview only. Sign in to contact or apply for open jobs.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Job listing (GET /cards/jobs)
// -----------------------------------------------------------------------------

enum JobSortOption { newest, leastRequests, mostRequests }

enum JobCountFilter { all, zeroOnly, oneToTwo, threePlus }

class _JobMarketList extends ConsumerStatefulWidget {
  const _JobMarketList({
    required this.county,
    required this.query,
    required this.onOpen,
  });

  final String? county;
  final String query;
  final ValueChanged<PublicJobCard> onOpen;

  @override
  ConsumerState<_JobMarketList> createState() => _JobMarketListState();
}

class _JobMarketListState extends ConsumerState<_JobMarketList> {
  JobSortOption _sort = JobSortOption.newest;
  JobCountFilter _countFilter = JobCountFilter.all;

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(allPublicJobsProvider(widget.county));
    final scheme = Theme.of(context).colorScheme;

    return result.when(
      loading: () => const _MarketListSkeleton(),
      error: (_, _) => _MarketMessage(
        icon: Icons.work_off_outlined,
        title: 'Job listings are temporarily unavailable',
        body: 'Check your connection and try again.',
        action: 'Try again',
        onAction: () => ref.invalidate(allPublicJobsProvider(widget.county)),
      ),
      data: (items) {
        final openItems = items.where(
          (j) => j.status == 'open' && j.status.toLowerCase() != 'completed',
        );
        final cleanQuery = widget.query
            .replaceAll('#', '')
            .trim()
            .toLowerCase();
        var jobs = cleanQuery.isEmpty
            ? List<PublicJobCard>.from(openItems)
            : openItems.where((j) {
                final idMatches = j.id.toLowerCase().contains(cleanQuery);
                final textMatches =
                    '${j.id} ${j.title} ${j.county} ${j.town} ${j.description}'
                        .toLowerCase()
                        .contains(cleanQuery);
                return idMatches || textMatches;
              }).toList();

        // Apply request count filter
        if (_countFilter == JobCountFilter.zeroOnly) {
          jobs = jobs.where((j) => j.applicationsCount == 0).toList();
        } else if (_countFilter == JobCountFilter.oneToTwo) {
          jobs = jobs
              .where(
                (j) => j.applicationsCount >= 1 && j.applicationsCount <= 2,
              )
              .toList();
        } else if (_countFilter == JobCountFilter.threePlus) {
          jobs = jobs.where((j) => j.applicationsCount >= 3).toList();
        }

        // Apply sort option
        if (_sort == JobSortOption.leastRequests) {
          jobs.sort(
            (a, b) => a.applicationsCount.compareTo(b.applicationsCount),
          );
        } else if (_sort == JobSortOption.mostRequests) {
          jobs.sort(
            (a, b) => b.applicationsCount.compareTo(a.applicationsCount),
          );
        } else {
          jobs.sort((a, b) {
            if (a.createdAt == null && b.createdAt == null) return 0;
            if (a.createdAt == null) return 1;
            if (b.createdAt == null) return -1;
            return b.createdAt!.compareTo(a.createdAt!);
          });
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                children: [
                  PopupMenuButton<JobSortOption>(
                    initialValue: _sort,
                    tooltip: 'Sort jobs',
                    onSelected: (val) => setState(() => _sort = val),
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: JobSortOption.newest,
                        child: Text('Sort: Newest'),
                      ),
                      PopupMenuItem(
                        value: JobSortOption.leastRequests,
                        child: Text('Sort: Least Requests (Low Competition)'),
                      ),
                      PopupMenuItem(
                        value: JobSortOption.mostRequests,
                        child: Text('Sort: Most Requests (Popular)'),
                      ),
                    ],
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _sort != JobSortOption.newest
                            ? scheme.primaryContainer
                            : scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(
                          color: _sort != JobSortOption.newest
                              ? scheme.primary
                              : scheme.outlineVariant,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.sort_rounded,
                            size: 15,
                            color: _sort != JobSortOption.newest
                                ? scheme.onPrimaryContainer
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            switch (_sort) {
                              JobSortOption.leastRequests => 'Least Requests',
                              JobSortOption.mostRequests => 'Most Requests',
                              _ => 'Newest',
                            },
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _sort != JobSortOption.newest
                                  ? scheme.onPrimaryContainer
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  _countFilterChip(
                    label: 'All (${items.length})',
                    selected: _countFilter == JobCountFilter.all,
                    onTap: () =>
                        setState(() => _countFilter = JobCountFilter.all),
                    scheme: scheme,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  _countFilterChip(
                    label: '0 Requests (Be First)',
                    selected: _countFilter == JobCountFilter.zeroOnly,
                    onTap: () =>
                        setState(() => _countFilter = JobCountFilter.zeroOnly),
                    scheme: scheme,
                    highlight: true,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  _countFilterChip(
                    label: '1-2 Requests',
                    selected: _countFilter == JobCountFilter.oneToTwo,
                    onTap: () =>
                        setState(() => _countFilter = JobCountFilter.oneToTwo),
                    scheme: scheme,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  _countFilterChip(
                    label: '3+ Requests',
                    selected: _countFilter == JobCountFilter.threePlus,
                    onTap: () =>
                        setState(() => _countFilter = JobCountFilter.threePlus),
                    scheme: scheme,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            if (jobs.isEmpty)
              _MarketEmpty(
                icon: Icons.work_outline_rounded,
                title: 'No jobs match your filter',
                body: 'Try changing your search query or switching your filter options.',
              )
            else
              for (final (index, job) in jobs.indexed) ...[
                if (index > 0) const SizedBox(height: AppSpacing.md),
                _MarketJobCard(job: job, onTap: () => widget.onOpen(job)),
              ],
          ],
        );
      },
    );
  }

  Widget _countFilterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required ColorScheme scheme,
    bool highlight = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary
              : (highlight ? scheme.primaryContainer : scheme.surface),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: selected
                ? scheme.primary
                : (highlight ? scheme.primary : scheme.outlineVariant),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            color: selected
                ? scheme.onPrimary
                : (highlight ? scheme.onPrimaryContainer : scheme.onSurface),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Shared marketplace bits
// -----------------------------------------------------------------------------

class _MarketListSkeleton extends StatelessWidget {
  const _MarketListSkeleton();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: const EntityCardSkeleton(),
          ),
        ],
      ],
    );
  }
}

class _MarketMessage extends StatelessWidget {
  const _MarketMessage({
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(icon, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  body,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: action,
            onPressed: onAction,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
    );
  }
}

class _MarketEmpty extends StatelessWidget {
  const _MarketEmpty({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(icon, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            body,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Job card + quick view
// -----------------------------------------------------------------------------

class _MarketJobCard extends StatelessWidget {
  const _MarketJobCard({required this.job, required this.onTap});

  final PublicJobCard job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final location = <String>{
      if (job.town.isNotEmpty) job.town,
      if (job.county.isNotEmpty) job.county,
    }.where((value) => value.isNotEmpty).join(', ');
    final amount = job.budget > 0
        ? NumberFormat.currency(
            locale: 'en',
            symbol: '${job.currency} ',
            decimalDigits: job.budget.roundToDouble() == job.budget ? 0 : 2,
          ).format(job.budget)
        : 'Budget not specified';

    return SharpBlock(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.lg),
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
                  _jobIcon(job.iconType),
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(job.title, style: theme.textTheme.titleSmall),
                    if (job.customerName.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Customer: ${job.customerName}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    CopyableJobIdBadge(jobId: job.id, fontSize: 11),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Share Job',
                icon: const Icon(Icons.share_rounded, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    shareJobLink(context, job.id, serviceType: job.title),
              ),
              Icon(
                Icons.north_east_rounded,
                size: 17,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
          if (location.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            _ListingMetaLine(icon: Icons.place_outlined, label: location),
          ],
          const SizedBox(height: AppSpacing.xs),
          _ListingMetaLine(
            icon: Icons.lock_outline_rounded,
            label: '${job.displayContact} · Locked',
          ),
          const SizedBox(height: AppSpacing.xs),
          _ListingMetaLine(
            icon: Icons.calendar_today_outlined,
            label: job.postedDay,
          ),
          if (job.description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              job.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  'Open request',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: job.applicationsCount > 0
                      ? Colors.orange.shade50
                      : Colors.green.shade50,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: Border.all(
                    color: job.applicationsCount > 0
                        ? Colors.orange.shade200
                        : Colors.green.shade200,
                  ),
                ),
                child: Text(
                  job.applicationsCount == 0
                      ? '0 offers · Be first!'
                      : '${job.applicationsCount} offers sent',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: job.applicationsCount > 0
                        ? Colors.orange.shade900
                        : Colors.green.shade900,
                  ),
                ),
              ),
              const Spacer(),
              Text(amount, style: theme.textTheme.titleSmall),
            ],
          ),
        ],
      ),
    );
  }

  IconData _jobIcon(String value) => switch (value.toLowerCase()) {
    'fiber' => Icons.cable_rounded,
    'wifi' => Icons.wifi_rounded,
    'cctv' => Icons.videocam_outlined,
    'network' => Icons.hub_outlined,
    'maintenance' => Icons.build_outlined,
    _ => Icons.router_outlined,
  };
}

class _MarketJobQuickView extends ConsumerWidget {
  const _MarketJobQuickView({required this.job});

  final PublicJobCard job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final sessionRole = ref.watch(sessionRoleProvider).asData?.value;
    final hasSession = ref.watch(hasSessionProvider).asData?.value ?? false;
    final amount = job.budget > 0
        ? NumberFormat.currency(
            locale: 'en',
            symbol: '${job.currency} ',
            decimalDigits: job.budget.roundToDouble() == job.budget ? 0 : 2,
          ).format(job.budget)
        : 'Budget not specified';
    final location = <String>{
      if (job.town.isNotEmpty) job.town,
      if (job.county.isNotEmpty) job.county,
    }.where((value) => value.isNotEmpty).join(', ');

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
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
                      Text(job.title, style: theme.textTheme.headlineSmall),
                      if (job.customerName.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Customer: ${job.customerName}',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      CopyableJobIdBadge(jobId: job.id, fontSize: 12),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Share Job',
                  icon: const Icon(Icons.share_rounded),
                  onPressed: () =>
                      shareJobLink(context, job.id, serviceType: job.title),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (location.isNotEmpty)
              _ListingMetaLine(icon: Icons.place_outlined, label: location),
            const SizedBox(height: AppSpacing.xs),
            _ListingMetaLine(
              icon: Icons.lock_outline_rounded,
              label:
                  'Client contact: ${job.displayContact} (Masked until quotation accepted)',
            ),
            const SizedBox(height: AppSpacing.xs),
            _ListingMetaLine(
              icon: Icons.calendar_today_outlined,
              label: 'Posted on ${job.postedDay}',
            ),
            const SizedBox(height: AppSpacing.xs),
            _ListingMetaLine(
              icon: Icons.local_offer_outlined,
              label: 'Requests / Offers: ${job.applicationsCount} received',
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Customer budget',
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(amount, style: theme.textTheme.titleLarge),
            if (job.description.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text(job.description, style: theme.textTheme.bodyMedium),
            ],
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Only invited ISP and technician accounts can send an offer. Sending an offer does not assign the job.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (!hasSession)
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  context.push('/sign-in');
                },
                icon: const Icon(Icons.lock_open_rounded),
                label: const Text('Provider sign in to send offer'),
              )
            else if (sessionRole == 'isp' || sessionRole == 'technician')
              FilledButton.icon(
                onPressed: () async {
                  Navigator.of(context).pop();
                  final sent = await showModalBottomSheet<bool>(
                    context: context,
                    useSafeArea: true,
                    isScrollControlled: true,
                    showDragHandle: true,
                    constraints: const BoxConstraints(maxWidth: 560),
                    builder: (_) => JobOfferSheet(job: job),
                  );
                  if (sent == true && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Offer sent! The client has been notified to review your proposal.',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text('Send offer to secure job'),
              )
            else
              FilledButton.tonal(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: () =>
                  shareJobLink(context, job.id, serviceType: job.title),
              icon: const Icon(Icons.share_rounded, size: 18),
              label: const Text('Share job link (WhatsApp / SMS)'),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                context.push('/jobs/${job.id}');
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Open full job page'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ListingMetaLine extends StatelessWidget {
  const _ListingMetaLine({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, size: 16, color: scheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class JobOfferSheet extends ConsumerStatefulWidget {
  const JobOfferSheet({super.key, required this.job});

  final PublicJobCard job;

  @override
  ConsumerState<JobOfferSheet> createState() => _JobOfferSheetState();
}

class _JobOfferSheetState extends ConsumerState<JobOfferSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _message;
  late final TextEditingController _price;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _message = TextEditingController();
    _price = TextEditingController(
      text: widget.job.budget > 0 ? widget.job.budget.toStringAsFixed(0) : '',
    );
  }

  @override
  void dispose() {
    _message.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final priceVal = double.parse(_price.text.trim().replaceAll(',', ''));
      await ref
          .read(safeDioProvider)
          .post<Object?>(
            '/jobs/${Uri.encodeComponent(widget.job.id)}/apply',
            data: {'message': _message.text.trim(), 'proposed_price': priceVal},
          );
      ref.invalidate(allPublicJobsProvider);
      if (mounted) Navigator.of(context).pop(true);
    } on DioException catch (e) {
      if (mounted) {
        final data = e.response?.data;
        final msg = data is Map && data['message'] is String
            ? data['message'] as String
            : (data is Map && data['error'] is String
                  ? data['error'] as String
                  : 'Could not send offer. Please try again.');
        setState(() => _error = msg);
      }
    } on FormatException {
      if (mounted) setState(() => _error = 'Please enter a valid amount.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.xl,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.send_rounded,
                      color: scheme.onPrimaryContainer,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Send Offer to Secure Job',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Job #${widget.job.id} · ${widget.job.title}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Client contact: ${widget.job.displayContact} · Posted ${widget.job.postedDay}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              if (widget.job.budget > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.payments_outlined,
                        size: 16,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Customer Budget: KES ${NumberFormat('#,###').format(widget.job.budget)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                validator: (val) => AppValidators.money(val, max: 10000000),
                decoration: const InputDecoration(
                  labelText: 'Your proposed amount',
                  prefixText: 'KES  ',
                  prefixIcon: Icon(Icons.price_change_outlined),
                  helperText: 'Your estimate to secure and complete this job',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _message,
                minLines: 2,
                maxLines: 4,
                maxLength: 1000,
                validator: (val) => AppValidators.requiredText(val, max: 1000),
                decoration: const InputDecoration(
                  labelText: 'Message to the client',
                  hintText: 'Describe your offer, available equipment, and turnaround time.',
                  prefixIcon: Icon(Icons.chat_bubble_outline_rounded),
                  alignLabelWithHint: true,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                height: AppSizes.primaryButton,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _send,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded, size: 18),
                  label: Text(
                    _busy ? 'Submitting offer…' : 'Send Offer to Client',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
