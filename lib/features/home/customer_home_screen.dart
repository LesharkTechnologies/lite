import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/utils/live_refresh_timer.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/county_picker_sheet.dart';
import '../discovery/data/isp_card.dart';
import '../discovery/data/technician_card.dart';
import '../discovery/marketplace_screen.dart';
import '../discovery/providers.dart';
import '../notifications/providers.dart';
import '../profile/profile_screen.dart';
import '../profile/providers.dart';
import '../quotations/providers.dart';
import '../requests/providers.dart';
import '../requests/requests_tab.dart';
import '../briefings/widgets/isp_briefing_card.dart';
import 'widgets/home_feed.dart';
import 'widgets/home_kit.dart';

class CustomerHomeScreen extends ConsumerStatefulWidget {
  const CustomerHomeScreen({super.key, this.initialDestination = 0});
  final int initialDestination;

  @override
  ConsumerState<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends ConsumerState<CustomerHomeScreen>
    with WidgetsBindingObserver {
  late int _tab = widget.initialDestination.clamp(0, 3);
  String _exploreKind = 'isp';
  Timer? _homeRefreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _homeRefreshTimer = startLiveRefreshTimer(const Duration(minutes: 1), () {
      if (!mounted) return;
      _refreshTab(_tab);
    });
  }

  @override
  void dispose() {
    _homeRefreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshTab(_tab);
    }
  }

  void _refreshTab(int tab) {
    final county = ref.read(selectedCountyProvider);
    ref.invalidate(unreadNotificationCountProvider);
    if (tab == 0) {
      ref.invalidate(allIspsProvider(county));
      ref.invalidate(allTechniciansProvider(county));
      ref.invalidate(customerRequestsProvider);
      ref.invalidate(quotationsProvider(null));
      ref.invalidate(currentProfileProvider);
    } else if (tab == 1) {
      ref.invalidate(allIspsProvider(county));
      ref.invalidate(allTechniciansProvider(county));
    } else if (tab == 2) {
      ref.invalidate(currentProfileProvider);
    } else if (tab == 3) {
      ref.invalidate(customerRequestsProvider);
    }
  }

  void _selectTab(int value) {
    setState(() => _tab = value);
    _refreshTab(value);
  }

  @override
  void didUpdateWidget(CustomerHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialDestination != oldWidget.initialDestination) {
      _tab = widget.initialDestination.clamp(0, 3);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    const destinations = [
      NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home_rounded),
        label: 'Home',
      ),
      NavigationDestination(
        icon: Icon(Icons.explore_outlined),
        selectedIcon: Icon(Icons.explore_rounded),
        label: 'Explore',
      ),
      NavigationDestination(
        icon: Icon(Icons.person_outline_rounded),
        selectedIcon: Icon(Icons.person_rounded),
        label: 'Profile',
      ),
    ];

    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _tab != 0) {
          setState(() => _tab = 0);
        }
      },
      child: Scaffold(
        appBar: _tab == 3
            ? AppBar(
                automaticallyImplyLeading: false,
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => setState(() => _tab = 0),
                ),
                title: const Text('My Requests'),
              )
            : null,
        body: SafeArea(
          child: Row(
            children: [
              if (wide)
                NavigationRail(
                  selectedIndex: _tab > 2 ? 0 : _tab,
                  onDestinationSelected: _selectTab,
                  labelType: NavigationRailLabelType.all,
                  leading: const Padding(
                    padding: EdgeInsets.all(20),
                    child: BrandMark(),
                  ),
                  destinations: [
                    for (final destination in destinations)
                      NavigationRailDestination(
                        icon: destination.icon,
                        selectedIcon: destination.selectedIcon,
                        label: Text(destination.label),
                      ),
                  ],
                ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: IndexedStack(
                      index: _tab.clamp(0, 3),
                      children: [
                        _CustomerOverview(
                          onOpenDirectory: (kind) {
                            setState(() {
                              _exploreKind = kind == 'jobs' ? 'isp' : kind;
                              _tab = 1;
                            });
                            _refreshTab(1);
                          },
                          onOpenRequests: () {
                            setState(() => _tab = 3);
                            _refreshTab(3);
                          },
                        ),
                        MarketplaceScreen(
                          key: ValueKey('explore-$_exploreKind'),
                          initialKind: _exploreKind == 'jobs'
                              ? 'isp'
                              : _exploreKind,
                          showAppBar: false,
                          allowJobs: false,
                        ),
                        ProfileScreen(
                          onSettings: () => context.push('/settings'),
                        ),
                        const RequestsTab(),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: _tab > 2 ? 0 : _tab,
                onDestinationSelected: _selectTab,
                destinations: destinations,
              ),
      ),
    );
  }
}

class _CustomerOverview extends ConsumerWidget {
  const _CustomerOverview({
    required this.onOpenDirectory,
    required this.onOpenRequests,
  });

  final ValueChanged<String> onOpenDirectory;
  final VoidCallback onOpenRequests;

  Future<void> _chooseCounty(
    BuildContext context,
    WidgetRef ref,
    String? current,
  ) async {
    final selected = await CountyPickerSheet.show(
      context,
      selectedCounty: current,
      allowNationwide: true,
    );
    if (selected != null) {
      final value = selected.isEmpty ? null : selected;
      await ref.read(selectedCountyProvider.notifier).setCounty(value);
      _reload(ref);
    }
  }

  void _reload(WidgetRef ref) {
    ref.invalidate(allIspsProvider);
    ref.invalidate(featuredIspsProvider);
    ref.invalidate(allTechniciansProvider);
    ref.invalidate(technicianDirectoryProvider);
    ref.invalidate(searchIspsProvider);
    ref.invalidate(technicianSearchProvider);
  }

  void _openIsp(BuildContext context, IspCard card) {
    context.push('/providers/${Uri.encodeComponent(card.id)}', extra: card);
  }

  void _openTechnician(BuildContext context, TechnicianDirectoryCard card) {
    context.push('/technicians/${Uri.encodeComponent(card.id)}', extra: card);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final county = ref.watch(selectedCountyProvider);
    final profile = ref.watch(currentProfileProvider).asData?.value;
    final name = profile?.name.trim() ?? '';
    final ispsAsync = ref.watch(allIspsProvider(county));
    final techniciansAsync = ref.watch(allTechniciansProvider(county));
    final unreadCount =
        ref.watch(unreadNotificationCountProvider).asData?.value ?? 0;
    final requestsCount =
        ref.watch(customerRequestsProvider).asData?.value.length ?? 0;
    final quotesCount =
        ref.watch(quotationsProvider(null)).asData?.value.length ?? 0;
    final areaLabel = county == null || county.isEmpty ? 'Kenya' : county;

    final stats = <HomeStat>[
      HomeStat(
        value: '$requestsCount',
        label: 'My requests',
        icon: Icons.receipt_long_rounded,
        onTap: onOpenRequests,
      ),
      HomeStat(
        value: 'New',
        label: 'Request quote',
        icon: Icons.add_task_rounded,
        highlighted: true,
        onTap: () => context.push('/requests/new'),
      ),
      HomeStat(
        value: '$quotesCount',
        label: 'Quotations',
        icon: Icons.request_quote_outlined,
        onTap: () => context.push('/quotations'),
      ),
    ];

    final quickItems = <HomeQuickItem>[
      HomeQuickItem(
        icon: Icons.speed_rounded,
        label: 'Speed test',
        tone: HomeTone.primary,
        onTap: () => context.push('/speed-test'),
      ),
      HomeQuickItem(
        icon: Icons.travel_explore_rounded,
        label: 'Check estate',
        tone: HomeTone.secondary,
        onTap: () => context.push('/area-check'),
      ),
      HomeQuickItem(
        icon: Icons.compare_arrows_rounded,
        label: 'Compare plans',
        tone: HomeTone.tertiary,
        onTap: () => context.push('/compare-plans'),
      ),
      HomeQuickItem(
        icon: Icons.subscriptions_outlined,
        label: 'My plans',
        tone: HomeTone.tertiary,
        onTap: () => context.push('/my/subscriptions'),
      ),
      HomeQuickItem(
        icon: Icons.receipt_long_outlined,
        label: 'Billing',
        tone: HomeTone.neutral,
        onTap: () => context.push('/billing-systems'),
      ),
      HomeQuickItem(
        icon: Icons.newspaper_rounded,
        label: 'ISP briefing',
        tone: HomeTone.primary,
        onTap: () => context.push('/briefings'),
      ),
      HomeQuickItem(
        icon: Icons.forum_outlined,
        label: 'ISPilo Stack',
        tone: HomeTone.primary,
        onTap: () => context.push('/stack'),
      ),
      HomeQuickItem(
        icon: Icons.dynamic_feed_outlined,
        label: 'ISPilo Social',
        tone: HomeTone.secondary,
        onTap: () => context.push('/social'),
      ),
      HomeQuickItem(
        icon: Icons.query_stats_rounded,
        label: 'Market',
        tone: HomeTone.neutral,
        onTap: () => context.push('/market-summary'),
      ),
    ];

    return RefreshIndicator(
      onRefresh: () async {
        _reload(ref);
        await Future.wait([
          ref
              .refresh(allIspsProvider(county).future)
              .then((_) {}, onError: (_, _) {}),
          ref
              .refresh(allTechniciansProvider(county).future)
              .then((_) {}, onError: (_, _) {}),
          ref
              .refresh(customerRequestsProvider.future)
              .then((_) {}, onError: (_, _) {}),
          ref
              .refresh(quotationsProvider(null).future)
              .then((_) {}, onError: (_, _) {}),
        ]);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.lg,
          AppSpacing.screen,
          AppSpacing.xxl,
        ),
        children: [
          HomeTopBar(
            title: ref.strings.welcomeToIspilo,
            subtitle: name.isNotEmpty
                ? '${ref.strings.isSw ? 'Habari' : 'Hello'}, ${name.split(' ').first} · ${ref.strings.isSw ? 'Mteja' : 'Customer'}'
                : ref.strings.customerSubtitle,
            unreadCount: unreadCount,
            avatarUrl: profile?.avatarUrl,
            showSettings: false,
            trailing: ActionChip(
              avatar: Icon(
                Icons.location_on_outlined,
                size: 16,
                color: scheme.primary,
              ),
              label: Text(areaLabel),
              onPressed: () => _chooseCounty(context, ref, county),
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          // ── Search ────────────────────────────────────────────────────
          TextField(
            readOnly: true,
            onTap: () => context.push('/search'),
            decoration: InputDecoration(
              hintText: ref.strings.universalSearch,
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: scheme.surfaceContainerLow,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                borderSide: BorderSide(color: scheme.outlineVariant),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                borderSide: BorderSide(color: scheme.outlineVariant),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          HomeStatStrip(stats: stats),

          const SizedBox(height: AppSpacing.lg),

          HomeSectionHeader(title: ref.strings.servicesAndTools),
          const SizedBox(height: AppSpacing.md),
          HomeQuickGrid(items: quickItems),

          const SizedBox(height: AppSpacing.xl),

          const IspBriefingCard(),

          const SizedBox(height: AppSpacing.xl),

          // ── Internet providers ────────────────────────────────────────
          ispsAsync.when(
            loading: () => const HomeFeedSkeleton(count: 3),
            error: (_, _) => HomeFeedError(
              message: 'Providers could not load.',
              onRetry: () => ref.invalidate(allIspsProvider(county)),
            ),
            data: (snapshot) {
              final selfId =
                  ref.watch(currentProfileProvider).asData?.value.userId ?? '';
              final others = snapshot.cards
                  .where((c) => c.id != selfId)
                  .toList(growable: false);
              return HomeHorizontalSection<IspCard>(
                title: 'Internet providers (${others.length})',
                subtitle: areaLabel,
                items: others,
                maxItems: 20,
                height: 156,
                cardWidth: 148,
                onSeeAll: () => context.push('/marketplace?kind=isp'),
                seeAllLabel: 'See all ISPs',
                emptyMessage: county == null
                    ? 'No providers listed yet.'
                    : 'No providers in $county.',
                itemBuilder: (context, card, _) => IspHomeCard(
                  card: card,
                  compact: true,
                  onTap: () => _openIsp(context, card),
                ),
              );
            },
          ),

          const SizedBox(height: AppSpacing.xl),

          // ── Technicians ───────────────────────────────────────────────
          techniciansAsync.when(
            loading: () => const HomeFeedSkeleton(count: 3),
            error: (_, _) => HomeFeedError(
              message: 'Technicians could not load.',
              onRetry: () => ref.invalidate(allTechniciansProvider(county)),
            ),
            data: (technicians) => HomeFeedSection<TechnicianDirectoryCard>(
              title: 'Available technicians (${technicians.length})',
              subtitle: areaLabel,
              items: technicians,
              initialCount: 10,
              emptyMessage: county == null
                  ? 'No technicians listed yet.'
                  : 'No technicians in $county.',
              itemBuilder: (context, technician, _) => TechnicianHomeCard(
                technician: technician,
                onTap: () => _openTechnician(context, technician),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
