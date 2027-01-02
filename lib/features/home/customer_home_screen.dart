import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/utils/live_refresh_timer.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/county_picker_sheet.dart';
import '../auth/providers.dart';
import '../briefings/widgets/isp_briefing_card.dart';
import '../discovery/data/isp_card.dart';
import '../discovery/data/technician_card.dart';
import '../discovery/marketplace_screen.dart';
import '../discovery/providers.dart';
import '../mall/providers.dart';
import '../notifications/providers.dart';
import '../profile/profile_screen.dart';
import '../profile/providers.dart';
import '../quotations/providers.dart';
import '../requests/providers.dart';
import '../requests/requests_tab.dart';
import '../settings/providers.dart';
import '../social/providers.dart';
import 'widgets/home_discovery_sections.dart';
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
    final signedIn = ref.read(hasSessionProvider).asData?.value ?? false;
    if (signedIn) ref.invalidate(unreadNotificationCountProvider);
    if (tab == 0) {
      ref.invalidate(allIspsProvider(county));
      ref.invalidate(allTechniciansProvider(county));
      if (signedIn) {
        ref.invalidate(customerRequestsProvider);
        ref.invalidate(quotationsProvider(null));
        ref.invalidate(currentProfileProvider);
      }
    } else if (tab == 1) {
      ref.invalidate(allIspsProvider(county));
      ref.invalidate(allTechniciansProvider(county));
    } else if (tab == 2) {
      if (signedIn) ref.invalidate(currentProfileProvider);
    } else if (tab == 3) {
      if (signedIn) ref.invalidate(customerRequestsProvider);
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
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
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
        bottomNavigationBar: wide || keyboardOpen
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
    ref.read(homeRefreshSeedProvider.notifier).bump();
    ref.invalidate(allIspsProvider);
    ref.invalidate(featuredIspsProvider);
    ref.invalidate(allTechniciansProvider);
    ref.invalidate(technicianDirectoryProvider);
    ref.invalidate(searchIspsProvider);
    ref.invalidate(technicianSearchProvider);
    ref.invalidate(mallDiscoveryProvider);
    ref.invalidate(socialFeedProvider('for_you'));
    ref.invalidate(homeStackQuestionsProvider);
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
    final seed = ref.watch(homeRefreshSeedProvider);
    final county = ref.watch(selectedCountyProvider);
    final signedIn = ref.watch(hasSessionProvider).asData?.value ?? false;
    final profile = signedIn
        ? ref.watch(currentProfileProvider).asData?.value
        : null;
    final name = profile?.name.trim() ?? '';
    final ispsAsync = ref.watch(allIspsProvider(county));
    final techniciansAsync = ref.watch(allTechniciansProvider(county));
    final mallEnabled = ref.watch(mallEnabledProvider);
    final unreadCount = signedIn
        ? ref.watch(unreadNotificationCountProvider).asData?.value ?? 0
        : 0;
    final requestsCount = signedIn
        ? ref.watch(customerRequestsProvider).asData?.value.length ?? 0
        : 0;
    final quotesCount = signedIn
        ? ref.watch(quotationsProvider(null)).asData?.value.length ?? 0
        : 0;
    final areaLabel = county == null || county.isEmpty ? 'Kenya' : county;

    final stats = signedIn
        ? <HomeStat>[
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
          ]
        : <HomeStat>[
            HomeStat(
              value: 'ISPs',
              label: 'Find providers',
              icon: Icons.router_outlined,
              highlighted: true,
              onTap: () => onOpenDirectory('isp'),
            ),
            HomeStat(
              value: 'Techs',
              label: 'Find technicians',
              icon: Icons.handyman_outlined,
              onTap: () => onOpenDirectory('technician'),
            ),
            HomeStat(
              value: 'Q&A',
              label: 'ISPilo Stack',
              icon: Icons.forum_outlined,
              onTap: () => context.push('/stack'),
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
      if (signedIn) ...[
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
      ],
      HomeQuickItem(
        icon: Icons.newspaper_rounded,
        label: 'ISP briefing',
        tone: HomeTone.primary,
        onTap: () => context.push('/briefings'),
      ),
      HomeQuickItem(
        icon: Icons.storefront_outlined,
        label: 'Mall',
        tone: HomeTone.primary,
        onTap: () => context.push('/mall'),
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
          if (signedIn)
            ref
                .refresh(customerRequestsProvider.future)
                .then((_) {}, onError: (_, _) {}),
          if (signedIn)
            ref
                .refresh(quotationsProvider(null).future)
                .then((_) {}, onError: (_, _) {}),
          if (mallEnabled)
            ref
                .refresh(mallDiscoveryProvider.future)
                .then((_) {}, onError: (_, _) {}),
          ref
              .refresh(socialFeedProvider('for_you').future)
              .then((_) {}, onError: (_, _) {}),
          ref
              .refresh(homeStackQuestionsProvider.future)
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
            subtitle: signedIn
                ? (profile?.displayHandle.isNotEmpty == true || name.isNotEmpty)
                      ? '${ref.strings.isSw ? 'Habari' : 'Hello'}, ${profile != null && profile.username.trim().isNotEmpty ? profile.displayHandle : name.split(' ').first} · ${ref.strings.isSw ? 'Mteja' : 'Customer'}'
                      : ref.strings.customerSubtitle
                : ref.strings.keepBrowsingGuest,
            unreadCount: unreadCount,
            avatarUrl: profile?.avatarUrl,
            showSettings: false,
            isGuest: !signedIn,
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

          if (!signedIn) ...[
            const SizedBox(height: AppSpacing.sm),
            const _GuestBrowseBanner(),
          ],

          const _AndroidUpdateBanner(),

          const SizedBox(height: AppSpacing.md),

          // ── 1. Universal Search ───────────────────────────────────────
          const HomeUniversalSearchBar(),

          const SizedBox(height: AppSpacing.sm + 2),

          HomeStatStrip(stats: stats),

          const SizedBox(height: AppSpacing.md),

          // ── 2. Compact Quick Actions ──────────────────────────────────
          HomeSectionHeader(title: ref.strings.servicesAndTools),
          const SizedBox(height: AppSpacing.xs + 2),
          HomeQuickGrid(items: quickItems),

          // ── 3. Sponsored Strip (skipped if empty) ─────────────────────
          HomeSponsoredStrip(seed: seed),

          const SizedBox(height: AppSpacing.lg),

          // ── 4. ISP Briefings Noticeboard (NOT randomized) ─────────────
          const IspBriefingCard(),

          // ── 5. Mall Products Horizontal Rail (skipped if empty) ───────
          HomeMallProductsRail(seed: seed),

          // ── 6. Internet providers (randomized; skipped if empty) ──────
          ispsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.only(top: AppSpacing.xl),
              child: HomeFeedSkeleton(count: 3),
            ),
            error: (_, _) => const SizedBox.shrink(),
            data: (snapshot) {
              final selfId = signedIn
                  ? ref.watch(currentProfileProvider).asData?.value.userId ?? ''
                  : '';
              var pool = snapshot.cards
                  .where((c) => c.id != selfId)
                  .toList(growable: true);
              if (county != null && county.isNotEmpty && pool.length < 20) {
                final allKenya = ref
                    .watch(allIspsProvider(null))
                    .asData
                    ?.value
                    .cards ?? const <IspCard>[];
                final seen = pool.map((c) => c.id).toSet();
                for (final item in allKenya) {
                  if (item.id != selfId && seen.add(item.id)) {
                    pool.add(item);
                  }
                }
              }
              final others = shuffleHomeItems(pool, seed ^ 17);
              if (others.isEmpty) return const SizedBox.shrink();
              final summaryIsps = ref
                  .watch(platformSummaryProvider(county))
                  .asData
                  ?.value
                  .totalIsps ?? 0;
              final ispCount = summaryIsps > 0 ? summaryIsps : others.length;
              final screenWidth = MediaQuery.sizeOf(context).width;
              final ispCardWidth =
                  ((screenWidth - (AppSpacing.screen * 2) - (AppSpacing.sm * 3)) /
                          4)
                      .clamp(86.0, 132.0);
              return Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xl),
                child: HomeHorizontalSection<IspCard>(
                  title: 'Internet providers ($ispCount)',
                  subtitle: areaLabel,
                  items: others,
                  maxItems: 20,
                  height: 152,
                  cardWidth: ispCardWidth,
                  onSeeAll: () => context.push('/marketplace?kind=isp'),
                  seeAllLabel: 'See all',
                  emptyMessage: '',
                  itemBuilder: (context, card, _) => IspHomeCard(
                    card: card,
                    compact: true,
                    onTap: () => _openIsp(context, card),
                  ),
                ),
              );
            },
          ),

          // ── 7. Technicians (horizontal 4-up rail; skipped if empty) ────
          techniciansAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.only(top: AppSpacing.xl),
              child: HomeFeedSkeleton(count: 3),
            ),
            error: (_, _) => const SizedBox.shrink(),
            data: (technicians) {
              final pool = List<TechnicianDirectoryCard>.from(technicians);
              if (county != null && county.isNotEmpty && pool.length < 20) {
                final allKenya = ref
                    .watch(allTechniciansProvider(null))
                    .asData
                    ?.value ?? const <TechnicianDirectoryCard>[];
                final seen = pool.map((t) => t.id).toSet();
                for (final item in allKenya) {
                  if (seen.add(item.id)) pool.add(item);
                }
              }
              final randomized = shuffleHomeItems(pool, seed ^ 31);
              if (randomized.isEmpty) return const SizedBox.shrink();
              final summaryTechs = ref
                  .watch(platformSummaryProvider(county))
                  .asData
                  ?.value
                  .totalTechnicians ?? 0;
              final techCount = summaryTechs > 0
                  ? summaryTechs
                  : randomized.length;
              final screenWidth = MediaQuery.sizeOf(context).width;
              final techCardWidth =
                  ((screenWidth - (AppSpacing.screen * 2) - (AppSpacing.sm * 3)) /
                          4)
                      .clamp(86.0, 132.0);
              return Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xl),
                child: HomeHorizontalSection<TechnicianDirectoryCard>(
                  title: 'Available technicians ($techCount)',
                  subtitle: areaLabel,
                  items: randomized,
                  maxItems: 20,
                  height: 152,
                  cardWidth: techCardWidth,
                  onSeeAll: () => context.push('/marketplace?kind=technician'),
                  seeAllLabel: 'See all',
                  emptyMessage: '',
                  itemBuilder: (context, technician, _) => TechnicianHomeCard(
                    technician: technician,
                    compact: true,
                    onTap: () => _openTechnician(context, technician),
                  ),
                ),
              );
            },
          ),

          // ── 8. Mixed 5 Social Posts + 5 Stack Questions ───────────────
          HomeCommunityMixSection(seed: seed),
        ],
      ),
    );
  }
}

class _AndroidUpdateBanner extends ConsumerWidget {
  const _AndroidUpdateBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const SizedBox.shrink();
    }
    final status = ref.watch(appReleaseStatusProvider).asData?.value;
    if (status == null || !status.updateAvailable || status.release == null) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final release = status.release!;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: scheme.primaryContainer.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.primary.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(
              Icons.system_update_alt_rounded,
              size: 18,
              color: scheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Update v${release.versionName} available · Your chats & data stay safe',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(
              onPressed: () => context.push('/app-updates'),
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuestBrowseBanner extends ConsumerWidget {
  const _GuestBrowseBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final strings = ref.strings;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.85),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.explore_outlined,
              size: 19,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.isSw
                      ? 'Unatafuta kama mgeni'
                      : 'You are browsing as a guest',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  strings.isSw
                      ? 'Kurasa za umma, bidhaa za Mall na maoni ziko wazi. Ingia ili kuchapisha, kuomba, kuhifadhi au kuzungumza.'
                      : 'Browse ISPs, technicians, Mall products, social, and Stack read-only. Sign in to post, request, save, or chat.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onPrimaryContainer.withValues(alpha: 0.82),
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          TextButton(
            onPressed: () => context.push('/sign-in'),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            child: Text(
              strings.signIn,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}
