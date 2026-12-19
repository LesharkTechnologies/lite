import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/preferences/app_preferences.dart';
import '../../core/security/input_validators.dart';
import '../../core/security/secure_screen.dart';
import '../../core/utils/live_refresh_timer.dart';
import '../../core/widgets/maps/full_screen_map.dart';
import '../../app/app_providers.dart';
import '../../core/i18n/app_strings.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/copyable_job_id_badge.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import 'technician_profile_tab.dart';
import 'data/technician_repository.dart';
import 'providers.dart';
import '../discovery/marketplace_screen.dart';
import '../discovery/data/isp_card.dart';
import '../discovery/data/job_card.dart';
import '../discovery/data/technician_card.dart';
import '../discovery/providers.dart';
import '../briefings/widgets/isp_briefing_card.dart';
import '../home/widgets/home_discovery_sections.dart';
import '../home/widgets/home_feed.dart';
import '../home/widgets/home_kit.dart';
import '../mall/providers.dart';
import '../notifications/providers.dart';
import '../profile/providers.dart';
import '../social/providers.dart';
import '../requests/providers.dart';
import '../requests/data/job_pairing_repository.dart';
import '../requests/data/installation_proof_repository.dart';
import '../profile/widgets/profile_completion_widgets.dart';
import '../media/media_repository.dart';
import '../billing/billing_repository.dart';

class TechnicianWorkspaceScreen extends ConsumerStatefulWidget {
  const TechnicianWorkspaceScreen({super.key});

  @override
  ConsumerState<TechnicianWorkspaceScreen> createState() =>
      _TechnicianWorkspaceScreenState();
}

class _TechnicianWorkspaceScreenState
    extends ConsumerState<TechnicianWorkspaceScreen>
    with WidgetsBindingObserver {
  // 0=Home 1=Explore 2=Profile 3=Available 4=My work 5=Earnings
  int _tab = 0;
  String _exploreKind = 'jobs';
  Timer? _homeTimer;
  Timer? _openJobsTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Home refreshes every 1 minute while visible.
    _homeTimer = startLiveRefreshTimer(const Duration(minutes: 1), () {
      if (!mounted) return;
      _refreshTabData(_tab);
    });
    // Open jobs refresh every 10 seconds when viewing Available / Open Jobs.
    _openJobsTimer = startLiveRefreshTimer(const Duration(seconds: 10), () {
      if (!mounted) return;
      if (_tab == 3 || (_tab == 1 && _exploreKind == 'jobs')) {
        final county = ref.read(selectedCountyProvider);
        ref.invalidate(technicianAvailableJobsProvider);
        ref.invalidate(allPublicJobsProvider(county));
      }
    });
  }

  @override
  void dispose() {
    _homeTimer?.cancel();
    _openJobsTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshTabData(_tab);
    }
  }

  void _refreshTabData(int tab) {
    final county = ref.read(selectedCountyProvider);
    ref.invalidate(unreadNotificationCountProvider);
    switch (tab) {
      case 0:
        ref.invalidate(currentProfileProvider);
        ref.invalidate(technicianMyJobsProvider(null));
        ref.invalidate(allPublicJobsProvider(county));
        ref.invalidate(allIspsProvider(county));
        ref.invalidate(allTechniciansProvider(county));
      case 1:
        ref.invalidate(allPublicJobsProvider(county));
        ref.invalidate(allIspsProvider(county));
        ref.invalidate(allTechniciansProvider(county));
      case 2:
        ref.invalidate(currentProfileProvider);
        ref.invalidate(technicianProfileProvider);
      case 3:
        ref.invalidate(technicianAvailableJobsProvider);
        ref.invalidate(allPublicJobsProvider(county));
      case 4:
        ref.invalidate(technicianMyJobsProvider(null));
      case 5:
        ref.invalidate(technicianEarningsProvider('week'));
    }
  }

  void _selectTab(int index, {String? exploreKind}) {
    setState(() {
      if (exploreKind != null) _exploreKind = exploreKind;
      _tab = index;
    });
    _refreshTabData(index);
  }

  static const _destinations = <NavigationDestination>[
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

  @override
  Widget build(BuildContext context) {
    // Live WebSocket notification changes trigger instant job/work refreshes.
    ref.listen<AsyncValue<int>>(unreadNotificationCountProvider, (prev, next) {
      final p = prev?.asData?.value;
      final n = next.asData?.value;
      if (p != null && n != null && n != p) {
        final county = ref.read(selectedCountyProvider);
        ref.invalidate(technicianAvailableJobsProvider);
        ref.invalidate(technicianMyJobsProvider(null));
        ref.invalidate(allPublicJobsProvider(county));
      }
    });

    final providerAccess = ref.watch(providerAccessProvider).asData?.value;
    final wide = MediaQuery.sizeOf(context).width >= 900;

    Widget body = switch (_tab) {
      0 => _TechHomeTab(onNavigate: _selectTab, providerAccess: providerAccess),
      1 => MarketplaceScreen(
        key: ValueKey('tech-explore-$_exploreKind'),
        initialKind: _exploreKind,
        showAppBar: false,
      ),
      2 => const TechnicianProfileTab(),
      3 => const _AvailableJobsView(),
      4 => const _MyTechnicianJobsView(),
      5 => const _EarningsView(),
      _ => const TechnicianProfileTab(),
    };

    // Show appbar for operational tabs only
    final showAppBar = _tab >= 3 && _tab <= 5;

    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _tab != 0) setState(() => _tab = 0);
      },
      child: Scaffold(
        appBar: showAppBar
            ? AppBar(
                automaticallyImplyLeading: false,
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => setState(() => _tab = 0),
                ),
                title: Text(switch (_tab) {
                  3 => 'Available jobs',
                  4 => 'My work',
                  5 => 'Earnings',
                  _ => 'Technician',
                }),
                actions: [
                  if (providerAccess?.hasAccess == true)
                    IconButton(
                      tooltip: 'Provider Portal',
                      onPressed: () => context.push('/provider-portal'),
                      icon: const Icon(Icons.admin_panel_settings_outlined),
                    ),
                  IconButton(
                    tooltip: 'Quotations',
                    onPressed: () => context.push('/quotations'),
                    icon: const Icon(Icons.request_quote_outlined),
                  ),
                  IconButton(
                    tooltip: 'Notifications',
                    onPressed: () => context.push('/notifications'),
                    icon: const Icon(Icons.notifications_outlined),
                  ),
                  IconButton(
                    tooltip: 'Settings',
                    onPressed: () => context.push('/settings'),
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ],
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
                    for (final d in _destinations)
                      NavigationRailDestination(
                        icon: d.icon,
                        selectedIcon: d.selectedIcon,
                        label: Text(d.label),
                      ),
                  ],
                ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1240),
                    child: Column(
                      children: [
                        if (_tab == 2) const TechnicianWorkspaceProfileAlert(),
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: KeyedSubtree(
                              key: ValueKey(_tab),
                              child: body,
                            ),
                          ),
                        ),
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
                destinations: _destinations,
              ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Technician Home Tab
// ---------------------------------------------------------------------------

typedef _TechNavigate = void Function(int tab, {String? exploreKind});

class _TechHomeTab extends ConsumerWidget {
  const _TechHomeTab({required this.onNavigate, required this.providerAccess});

  final _TechNavigate onNavigate;
  final dynamic providerAccess;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentProfile = ref.watch(currentProfileProvider).asData?.value;
    final unreadCount =
        ref.watch(unreadNotificationCountProvider).asData?.value ?? 0;
    final firstName = currentProfile?.name.trim().split(' ').first ?? '';
    final county = ref.watch(selectedCountyProvider);
    final jobsAsync = ref.watch(allPublicJobsProvider(county));
    final ispsAsync = ref.watch(allIspsProvider(county));
    final techniciansAsync = ref.watch(allTechniciansProvider(county));

    final quickItems = <HomeQuickItem>[
      HomeQuickItem(
        icon: Icons.travel_explore_outlined,
        label: 'Available',
        tone: HomeTone.primary,
        onTap: () => onNavigate(3),
      ),
      HomeQuickItem(
        icon: Icons.handyman_rounded,
        label: 'My Work',
        tone: HomeTone.secondary,
        onTap: () => onNavigate(4),
      ),
      HomeQuickItem(
        icon: Icons.account_balance_wallet_outlined,
        label: 'Earnings',
        tone: HomeTone.tertiary,
        onTap: () => onNavigate(5),
      ),
      HomeQuickItem(
        icon: Icons.calendar_month_outlined,
        label: 'Tech Ops',
        tone: HomeTone.secondary,
        onTap: () => context.push('/technician/operations'),
      ),
      HomeQuickItem(
        icon: Icons.request_quote_outlined,
        label: 'Quotations',
        tone: HomeTone.neutral,
        onTap: () => context.push('/quotations'),
      ),
      HomeQuickItem(
        icon: Icons.receipt_long_outlined,
        label: 'Billing',
        tone: HomeTone.neutral,
        onTap: () => context.push('/billing-systems'),
      ),
      HomeQuickItem(
        icon: Icons.auto_awesome_outlined,
        label: 'Matches',
        tone: HomeTone.tertiary,
        onTap: () => context.push('/support/issues?tab=matches'),
      ),
      HomeQuickItem(
        icon: Icons.business_center_outlined,
        label: 'Business',
        tone: HomeTone.neutral,
        onTap: () => context.push('/business-profile'),
      ),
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
        icon: Icons.speed_rounded,
        label: 'Speed test',
        tone: HomeTone.secondary,
        onTap: () => context.push('/speed-test'),
      ),
      HomeQuickItem(
        icon: Icons.query_stats_rounded,
        label: 'Market',
        tone: HomeTone.neutral,
        onTap: () => context.push('/market-summary'),
      ),
      if (providerAccess?.hasAccess == true)
        HomeQuickItem(
          icon: Icons.admin_panel_settings_outlined,
          label: 'Portal',
          tone: HomeTone.alert,
          onTap: () => context.push('/provider-portal'),
        ),
    ];

    final seed = ref.watch(homeRefreshSeedProvider);
    return RefreshIndicator(
      onRefresh: () async {
        ref.read(homeRefreshSeedProvider.notifier).bump();
        ref.invalidate(allPublicJobsProvider);
        ref.invalidate(allIspsProvider);
        ref.invalidate(allTechniciansProvider);
        ref.invalidate(technicianMyJobsProvider);
        ref.invalidate(mallDiscoveryProvider);
        ref.invalidate(socialFeedProvider('for_you'));
        ref.invalidate(homeStackQuestionsProvider);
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
            subtitle: firstName.isNotEmpty
                ? '${ref.strings.isSw ? 'Habari' : 'Hello'}, $firstName · ${ref.strings.isSw ? 'Fundi' : 'Technician'}'
                : ref.strings.techWorkspaceSubtitle,
            unreadCount: unreadCount,
            avatarUrl: currentProfile?.avatarUrl,
          ),

          const SizedBox(height: AppSpacing.md),
          const HomeUniversalSearchBar(),
          const SizedBox(height: AppSpacing.md),

          // ── Availability Toggle & Today's Schedule ───────────────────
          const _TechnicianAvailabilityAndScheduleCard(),

          const SizedBox(height: AppSpacing.lg),

          // ── Work Performance & Live Metrics (Top of Home) ────────────
          ref
              .watch(technicianMyJobsProvider(null))
              .when(
                data: (items) {
                  final completed = items
                      .where((j) => j.status == 'completed')
                      .length;
                  final active = items
                      .where(
                        (j) => const {
                          'assigned',
                          'accepted',
                          'scheduled',
                          'in_progress',
                        }.contains(j.status),
                      )
                      .length;
                  final cancelled = items
                      .where(
                        (j) => const {
                          'cancelled',
                          'rejected',
                          'terminated',
                        }.contains(j.status),
                      )
                      .length;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                    child: _WorkPerformanceCard(
                      completedCount: completed,
                      activeCount: active,
                      cancelledCount: cancelled,
                      onViewWork: () => onNavigate(4),
                    ),
                  );
                },
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
              ),

          HomeSectionHeader(
            title: ref.strings.workspaceAndTools,
            subtitle: ref.strings.techWorkspaceSubtitle,
          ),
          const SizedBox(height: AppSpacing.md),
          HomeQuickGrid(items: quickItems),
          HomeSponsoredStrip(seed: seed),

          const SizedBox(height: AppSpacing.lg),

          // ── Open jobs feed ───────────────────────────────────────────
          jobsAsync.when(
            loading: () => const HomeFeedSkeleton(count: 3),
            error: (_, _) => HomeFeedError(
              message: 'Open jobs could not load.',
              onRetry: () => ref.invalidate(allPublicJobsProvider(county)),
            ),
            data: (jobs) {
              final open = jobs
                  .where((job) => job.status == 'open')
                  .toList(growable: false);
              return HomeHorizontalSection<PublicJobCard>(
                title: 'Open jobs',
                subtitle: county == null
                    ? 'Latest & featured customer requests'
                    : 'Requests in $county',
                items: open,
                maxItems: 10,
                includeLatest: 4,
                height: 210,
                onSeeAll: () => context.push('/marketplace?kind=job'),
                seeAllLabel: 'See all',
                emptyMessage: county == null
                    ? 'No open customer jobs right now.'
                    : 'No open jobs in $county right now.',
                itemBuilder: (context, job, _) => JobHomeCard(
                  job: job,
                  onTap: () =>
                      context.push('/jobs/${Uri.encodeComponent(job.id)}'),
                ),
              );
            },
          ),

          const SizedBox(height: AppSpacing.xl),
          const IspBriefingCard(),
          HomeMallProductsRail(seed: seed),
          const SizedBox(height: AppSpacing.xl),

          // ── Providers feed ───────────────────────────────────────────
          ispsAsync.when(
            loading: () => const HomeFeedSkeleton(count: 3),
            error: (_, _) => const SizedBox.shrink(),
            data: (snapshot) {
              final selfId =
                  ref.watch(currentProfileProvider).asData?.value.userId ?? '';
              final others = shuffleHomeItems(
                snapshot.cards
                    .where((c) => c.id != selfId)
                    .toList(growable: false),
                seed ^ 17,
              );
              if (others.isEmpty) return const SizedBox.shrink();
              return HomeHorizontalSection<IspCard>(
                title: 'Internet providers',
                subtitle: county == null
                    ? 'Scroll to explore ISPs across Kenya'
                    : 'ISPs in $county',
                items: others,
                maxItems: 20,
                height: 156,
                cardWidth: 148,
                onSeeAll: () => context.push('/marketplace?kind=isp'),
                seeAllLabel: 'See all ISPs',
                emptyMessage: 'No providers listed for this area yet.',
                itemBuilder: (context, card, _) => IspHomeCard(
                  card: card,
                  compact: true,
                  onTap: () => context.push(
                    '/providers/${Uri.encodeComponent(card.id)}',
                    extra: card,
                  ),
                ),
              );
            },
          ),

          const SizedBox(height: AppSpacing.xl),

          // ── Technicians feed ─────────────────────────────────────────
          techniciansAsync.when(
            loading: () => const HomeFeedSkeleton(count: 3),
            error: (_, _) => const SizedBox.shrink(),
            data: (technicians) {
              final randomized = shuffleHomeItems(technicians, seed ^ 31);
              if (randomized.isEmpty) return const SizedBox.shrink();
              return HomeFeedSection<TechnicianDirectoryCard>(
                title: 'Technicians',
                subtitle: county == null
                    ? 'Verified field professionals'
                    : 'Verified technicians in $county',
                items: randomized,
                initialCount: 10,
                emptyMessage: '',
                itemBuilder: (context, technician, _) => TechnicianHomeCard(
                  technician: technician,
                  onTap: () => context.push(
                    '/technicians/${Uri.encodeComponent(technician.id)}',
                    extra: technician,
                  ),
                ),
              );
            },
          ),
          HomeCommunityMixSection(seed: seed),
        ],
      ),
    );
  }
}

class _AvailableJobsView extends ConsumerWidget {
  const _AvailableJobsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs = ref.watch(technicianAvailableJobsProvider);
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final horizontal = wide ? AppSpacing.screenTablet : AppSpacing.screen;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(technicianAvailableJobsProvider.future),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              horizontal,
              AppSpacing.lg,
              horizontal,
              AppSpacing.xxl,
            ),
            sliver: SliverList.list(
              children: [
                _WorkspaceIntro(
                  eyebrow: 'WORK NEAR YOU',
                  title: 'Available jobs',
                  body: 'Review the request before you send an offer.',
                  trailing: IconButton.filledTonal(
                    tooltip: 'Refresh open jobs',
                    onPressed: () {
                      final county = ref.read(selectedCountyProvider);
                      ref.invalidate(technicianAvailableJobsProvider);
                      ref.invalidate(allPublicJobsProvider(county));
                    },
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                jobs.when(
                  loading: () => const _JobCardSkeletons(),
                  error: (_, _) => _InlineLoadError(
                    message: 'Available jobs are temporarily unavailable.',
                    onRetry: () =>
                        ref.invalidate(technicianAvailableJobsProvider),
                  ),
                  data: (items) {
                    final availableItems = items
                        .where(
                          (j) =>
                              j.status == 'open' &&
                              j.status.toLowerCase() != 'completed',
                        )
                        .toList(growable: false);
                    if (availableItems.isEmpty) return const _NoAvailableJobs();
                    if (wide) {
                      return Wrap(
                        spacing: AppSpacing.md,
                        runSpacing: AppSpacing.md,
                        children: [
                          for (final job in availableItems)
                            SizedBox(
                              width: 440,
                              child: _AvailableJobCard(
                                job: job,
                                onRefresh: () => ref.invalidate(
                                  technicianAvailableJobsProvider,
                                ),
                              ),
                            ),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        for (final (index, job) in availableItems.indexed) ...[
                          if (index > 0) const SizedBox(height: AppSpacing.md),
                          _AvailableJobCard(
                            job: job,
                            onRefresh: () =>
                                ref.invalidate(technicianAvailableJobsProvider),
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AvailableJobCard extends ConsumerWidget {
  const _AvailableJobCard({required this.job, required this.onRefresh});

  final TechnicianJob job;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final location = <String>{
      job.town,
      job.county,
    }.where((value) => value.isNotEmpty).join(', ');
    final budget = job.budget > 0 ? _money(job.budget) : 'Budget not specified';
    return InkWell(
      onTap: () => context.push(
        '/jobs/${Uri.encodeComponent(job.id)}',
        extra: <String, dynamic>{
          'id': job.id,
          'customer_id': job.customerId,
          'service_type': job.serviceType,
          'description': job.description,
          'county': job.county,
          'town': job.town,
          'status': job.status,
          'mode': job.mode,
          'budget': job.budget,
          if (job.speedMbps != null) 'speed_mbps': job.speedMbps,
          if (job.createdAt != null)
            'created_at': job.createdAt!.toIso8601String(),
        },
      ),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: SoftSurface.cardDecoration(context, radius: AppRadius.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(job.serviceType, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      CopyableJobIdBadge(jobId: job.id, fontSize: 11),
                    ],
                  ),
                ),
                _SoftBadge(
                  label: 'Open',
                  color: AppStatusColors.of(context).info,
                ),
              ],
            ),
            if (location.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              _MetaLine(icon: Icons.place_outlined, label: location),
            ],
            if (job.latitude != null && job.longitude != null) ...[
              const SizedBox(height: AppSpacing.xs),
              OutlinedButton.icon(
                onPressed: () => showLocationMap(
                  context,
                  latitude: job.latitude!,
                  longitude: job.longitude!,
                  title: 'Customer request location',
                  description: job.description,
                  county: job.county,
                  town: job.town,
                  markerColor: scheme.primary,
                  markerIcon: Icons.home_repair_service_rounded,
                ),
                icon: const Icon(Icons.map_outlined, size: 18),
                label: const Text('Preview location and directions'),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            _MetaLine(
              icon: Icons.phone_outlined,
              label: 'Contact: ${job.displayContact}',
            ),
            const SizedBox(height: AppSpacing.xs),
            _MetaLine(
              icon: Icons.calendar_today_outlined,
              label: 'Posted on ${job.postedDay}',
            ),
            if (job.speedMbps != null) ...[
              const SizedBox(height: AppSpacing.xs),
              _MetaLine(
                icon: Icons.speed_rounded,
                label: '${job.speedMbps} Mbps preferred',
              ),
            ],
            if (job.description.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                job.description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),

          // ── Availability Toggle & Today's Schedule ───────────────────
          const _TechnicianAvailabilityAndScheduleCard(),

          const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Customer budget',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(budget, style: theme.textTheme.titleSmall),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    final currentUserId =
                        ref
                            .read(currentProfileProvider)
                            .asData
                            ?.value
                            .userId ??
                        '';
                    if (currentUserId.isNotEmpty &&
                        job.customerId == currentUserId) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'You cannot accept offers or jobs you requested yourself.',
                          ),
                        ),
                      );
                      return;
                    }
                    final sent = await showModalBottomSheet<bool>(
                      context: context,
                      useSafeArea: true,
                      isScrollControlled: true,
                      showDragHandle: true,
                      constraints: const BoxConstraints(maxWidth: 560),
                      builder: (context) => _ApplyOfferSheet(job: job),
                    );
                    if (sent == true) onRefresh();
                  },
                  icon: const Icon(Icons.send_rounded, size: 17),
                  label: const Text('Send offer'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ApplyOfferSheet extends ConsumerStatefulWidget {
  const _ApplyOfferSheet({required this.job});

  final TechnicianJob job;

  @override
  ConsumerState<_ApplyOfferSheet> createState() => _ApplyOfferSheetState();
}

class _ApplyOfferSheetState extends ConsumerState<_ApplyOfferSheet> {
  final _formKey = GlobalKey<FormState>();
  final _message = TextEditingController();
  final _price = TextEditingController();
  bool _busy = false;
  String? _error;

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
      await ref
          .read(technicianRepositoryProvider)
          .applyToJob(
            jobId: widget.job.id,
            message: _message.text,
            proposedPrice: double.parse(_price.text.replaceAll(',', '')),
          );
      if (mounted) Navigator.of(context).pop(true);
    } on TechnicianFailure catch (failure) {
      if (mounted) setState(() => _error = failure.safeMessage);
    } on FormatException {
      if (mounted) setState(() => _error = 'Check the proposed amount.');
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
              Text('Send an offer', style: theme.textTheme.headlineSmall),
              const SizedBox(height: AppSpacing.xs),
              Text(
                widget.job.serviceType,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),

          // ── Availability Toggle & Today's Schedule ───────────────────
          const _TechnicianAvailabilityAndScheduleCard(),

          const SizedBox(height: AppSpacing.lg),
              TextFormField(
                controller: _message,
                minLines: 2,
                maxLines: 4,
                maxLength: 1000,
                validator: (value) =>
                    AppValidators.requiredText(value, max: 1000),
                decoration: const InputDecoration(
                  labelText: 'Message to the customer',
                  hintText:
                      'Explain what you can do and when you’re available.',
                  alignLabelWithHint: true,
                  prefixIcon: Icon(Icons.chat_bubble_outline_rounded),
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
                validator: (value) => AppValidators.money(value, max: 10000000),
                decoration: const InputDecoration(
                  labelText: 'Your proposed amount',
                  prefixText: 'KES  ',
                  prefixIcon: Icon(Icons.payments_outlined),
                  helperText: 'The customer will review this before choosing.',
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
              const SizedBox(height: AppSpacing.md),

          // ── Availability Toggle & Today's Schedule ───────────────────
          const _TechnicianAvailabilityAndScheduleCard(),

          const SizedBox(height: AppSpacing.lg),
              SizedBox(
                height: AppSizes.primaryButton,
                child: FilledButton(
                  onPressed: _busy ? null : _send,
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Send offer'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MyTechnicianJobsView extends ConsumerStatefulWidget {
  const _MyTechnicianJobsView();

  @override
  ConsumerState<_MyTechnicianJobsView> createState() =>
      _MyTechnicianJobsViewState();
}

class _MyTechnicianJobsViewState extends ConsumerState<_MyTechnicianJobsView> {
  String _statusFilter = 'all'; // 'all' | 'active' | 'completed' | 'cancelled'
  Timer? _liveTimer;

  @override
  void initState() {
    super.initState();
    _liveTimer = startLiveRefreshTimer(const Duration(seconds: 30), () {
      if (mounted) {
        ref.invalidate(technicianMyJobsProvider(null));
      }
    });
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final jobs = ref.watch(technicianMyJobsProvider(null));
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(technicianMyJobsProvider(null).future),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              wide ? AppSpacing.screenTablet : AppSpacing.screen,
              AppSpacing.lg,
              wide ? AppSpacing.screenTablet : AppSpacing.screen,
              AppSpacing.xxl,
            ),
            sliver: SliverList.list(
              children: [
                _WorkspaceIntro(
                  eyebrow: 'YOUR ASSIGNMENTS',
                  title: 'My work',
                  body: 'Move each job forward one clear step at a time.',
                  trailing: IconButton.filledTonal(
                    tooltip: 'Refresh my work',
                    onPressed: () =>
                        ref.invalidate(technicianMyJobsProvider(null)),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                jobs.when(
                  loading: () => const _JobCardSkeletons(),
                  error: (_, _) => _InlineLoadError(
                    message: 'Your jobs are temporarily unavailable.',
                    onRetry: () =>
                        ref.invalidate(technicianMyJobsProvider(null)),
                  ),
                  data: (items) {
                    final completed = items
                        .where((j) => j.status == 'completed')
                        .length;
                    final active = items
                        .where(
                          (j) => const {
                            'assigned',
                            'accepted',
                            'scheduled',
                            'in_progress',
                          }.contains(j.status),
                        )
                        .length;
                    final cancelled = items
                        .where(
                          (j) => const {
                            'cancelled',
                            'rejected',
                            'terminated',
                          }.contains(j.status),
                        )
                        .length;
                    final filteredItems = switch (_statusFilter) {
                      'active' =>
                        items
                            .where(
                              (j) => const {
                                'assigned',
                                'accepted',
                                'scheduled',
                                'in_progress',
                              }.contains(j.status),
                            )
                            .toList(growable: false),
                      'completed' =>
                        items
                            .where((j) => j.status == 'completed')
                            .toList(growable: false),
                      'cancelled' =>
                        items
                            .where(
                              (j) => const {
                                'cancelled',
                                'rejected',
                                'terminated',
                              }.contains(j.status),
                            )
                            .toList(growable: false),
                      _ => items,
                    };

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _WorkPerformanceCard(
                          completedCount: completed,
                          activeCount: active,
                          cancelledCount: cancelled,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            ChoiceChip(
                              selected: _statusFilter == 'all',
                              label: Text('All (${items.length})'),
                              onSelected: (_) =>
                                  setState(() => _statusFilter = 'all'),
                            ),
                            ChoiceChip(
                              selected: _statusFilter == 'active',
                              label: Text('Active ($active)'),
                              onSelected: (_) =>
                                  setState(() => _statusFilter = 'active'),
                            ),
                            ChoiceChip(
                              selected: _statusFilter == 'completed',
                              label: Text('Completed ($completed)'),
                              onSelected: (_) =>
                                  setState(() => _statusFilter = 'completed'),
                            ),
                            ChoiceChip(
                              selected: _statusFilter == 'cancelled',
                              label: Text('Cancelled ($cancelled)'),
                              onSelected: (_) =>
                                  setState(() => _statusFilter = 'cancelled'),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),

          // ── Availability Toggle & Today's Schedule ───────────────────
          const _TechnicianAvailabilityAndScheduleCard(),

          const SizedBox(height: AppSpacing.lg),
                        if (items.isEmpty)
                          const _NoAssignedJobs()
                        else if (filteredItems.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.xl,
                            ),
                            child: Center(
                              child: Text(
                                'No $_statusFilter jobs right now.',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                          )
                        else
                          for (final (index, job) in filteredItems.indexed) ...[
                            if (index > 0)
                              const SizedBox(height: AppSpacing.md),
                            _MyJobCard(
                              job: job,
                              onUpdated: () => ref.invalidate(
                                technicianMyJobsProvider(null),
                              ),
                            ),
                          ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MyJobCard extends ConsumerWidget {
  const _MyJobCard({required this.job, required this.onUpdated});

  final TechnicianJob job;
  final VoidCallback onUpdated;

  String? get nextStatus => switch (job.status) {
    'assigned' => 'accepted',
    'accepted' || 'scheduled' => 'in_progress',
    _ => null,
  };

  String? get nextAction => switch (nextStatus) {
    'accepted' => 'Accept job',
    'in_progress' => 'Start work',
    _ => null,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final location = <String>{
      job.town,
      job.county,
    }.where((value) => value.isNotEmpty).join(', ');
    final statusColor = job.status == 'completed'
        ? AppStatusColors.of(context).success
        : job.status == 'in_progress'
        ? AppStatusColors.of(context).info
        : AppStatusColors.of(context).warning;

    return InkWell(
      onTap: () => context.push('/jobs/${Uri.encodeComponent(job.id)}'),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: SoftSurface.cardDecoration(context, radius: AppRadius.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(job.serviceType, style: theme.textTheme.titleMedium),
            if (location.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              _MetaLine(icon: Icons.place_outlined, label: location),
            ],
            if (job.latitude != null && job.longitude != null) ...[
              const SizedBox(height: AppSpacing.xs),
              TextButton.icon(
                onPressed: () => showLocationMap(
                  context,
                  latitude: job.latitude!,
                  longitude: job.longitude!,
                  title: 'Customer request location',
                  description: job.description,
                  county: job.county,
                  town: job.town,
                  markerColor: scheme.primary,
                  markerIcon: Icons.home_repair_service_rounded,
                ),
                icon: const Icon(Icons.map_outlined, size: 18),
                label: const Text('View location'),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Icon(Icons.circle, size: 8, color: statusColor),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    job.statusLabel,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: statusColor,
                    ),
                  ),
                ),
                if (job.budget > 0)
                  Text(_money(job.budget), style: theme.textTheme.titleSmall),
              ],
            ),
            if (job.status == 'in_progress') ...[
              const SizedBox(height: AppSpacing.md),
              const _TechnicianHint(
                text: 'When work is finished, handover must be confirmed by the customer. Use the secure QR or proof flow.',
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => _showHandoverQR(context, ref, job),
                      icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                      label: const Text('Handover Code'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _showProofSheet(context, ref, job),
                      icon: const Icon(
                        Icons.assignment_turned_in_outlined,
                        size: 18,
                      ),
                      label: const Text('Submit Proof'),
                    ),
                  ),
                ],
              ),
            ],
            if (job.status == 'assigned' ||
                job.status == 'accepted' ||
                job.status == 'scheduled' ||
                job.status == 'in_progress') ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  TextButton.icon(
                    onPressed: () => context.push(
                      '/jobs/${Uri.encodeComponent(job.id)}/chat?role=technician',
                    ),
                    icon: const Icon(Icons.forum_outlined, size: 18),
                    label: const Text('Message customer'),
                  ),
                  if (job.customerId.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => context.push(
                        '/quotations/new?request_id=${Uri.encodeQueryComponent(job.id)}&customer_id=${Uri.encodeQueryComponent(job.customerId)}',
                      ),
                      icon: const Icon(Icons.request_quote_outlined, size: 18),
                      label: const Text('Create quotation'),
                    ),
                ],
              ),
            ],
            if (nextStatus != null && nextAction != null) ...[
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonal(
                  onPressed: () async {
                    final currentUserId =
                        ref
                            .read(currentProfileProvider)
                            .asData
                            ?.value
                            .userId ??
                        '';
                    if (currentUserId.isNotEmpty &&
                        job.customerId == currentUserId &&
                        nextStatus == 'accepted') {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'You cannot accept offers or jobs you requested yourself.',
                          ),
                        ),
                      );
                      return;
                    }
                    try {
                      await ref
                          .read(technicianRepositoryProvider)
                          .updateJobStatus(jobId: job.id, status: nextStatus!);
                      onUpdated();
                    } on TechnicianFailure catch (failure) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(failure.safeMessage)),
                        );
                      }
                    }
                  },
                  child: Text(nextAction!),
                ),
              ),
            ],
            if (job.status == 'assigned' ||
                job.status == 'accepted' ||
                job.status == 'scheduled') ...[
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.error,
                    side: BorderSide(
                      color: scheme.error.withValues(alpha: 0.5),
                    ),
                  ),
                  onPressed: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (dialogCtx) => AlertDialog(
                        title: const Text('Decline this installation?'),
                        content: const Text(
                          'Are you sure you want to decline this job? It will be released back to the open marketplace or cancelled. Note: high cancellations are tracked on your work performance dashboard.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(dialogCtx).pop(false),
                            child: const Text('Keep job'),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: scheme.error,
                              foregroundColor: scheme.onError,
                            ),
                            onPressed: () => Navigator.of(dialogCtx).pop(true),
                            child: const Text('Decline job'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true) return;
                    try {
                      await ref
                          .read(technicianRepositoryProvider)
                          .updateJobStatus(jobId: job.id, status: 'rejected');
                      onUpdated();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Installation declined.'),
                          ),
                        );
                      }
                    } on TechnicianFailure catch (failure) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(failure.safeMessage)),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.cancel_outlined, size: 16),
                  label: const Text('Decline installation'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showHandoverQR(
    BuildContext context,
    WidgetRef ref,
    TechnicianJob job,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final session = await ref
          .read(jobPairingRepositoryProvider)
          .generatePairingQR(jobId: job.id, amount: job.budget);

      if (!context.mounted) return;

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheetContext) => StatefulBuilder(
          builder: (context, setSheetState) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.qr_code_2_rounded,
                      size: 28,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Customer Handover Code',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Present this 6-digit verification code to the customer to authorize work completion and trigger escrow release.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 20,
                    horizontal: 24,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(AppRadius.xl),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.primary
                          .withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        session.verificationCode,
                        style: Theme.of(context).textTheme.displaySmall
                            ?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onPrimaryContainer,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 8,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Verification Code (Valid for 10 min)',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onPrimaryContainer
                              .withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.tonalIcon(
                  onPressed: () async {
                    final currentUserId =
                        ref
                            .read(currentProfileProvider)
                            .asData
                            ?.value
                            .userId ??
                        '';
                    if (currentUserId.isNotEmpty &&
                        job.customerId == currentUserId &&
                        nextStatus == 'accepted') {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'You cannot accept offers or jobs you requested yourself.',
                          ),
                        ),
                      );
                      return;
                    }
                    try {
                      final status = await ref
                          .read(jobPairingRepositoryProvider)
                          .getPairingStatus(job.id);
                      if (status?.isConfirmed == true) {
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Customer confirmed handover! Escrow has been released.',
                            ),
                          ),
                        );
                        onUpdated();
                      } else {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Waiting for customer to verify code...',
                            ),
                          ),
                        );
                      }
                    } catch (_) {}
                  },
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Check Confirmation Status'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Text('Close'),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e is JobPairingUnavailable
                ? e.message
                : 'Failed to generate handover QR.',
          ),
        ),
      );
    }
  }

  Future<void> _showProofSheet(
    BuildContext context,
    WidgetRef ref,
    TechnicianJob job,
  ) async {
    final serialController = TextEditingController();
    final speedController = TextEditingController();
    final photoUrls = <String>[];
    var uploading = false;
    var submitting = false;
    String? submitError;
    final checklist = <String, bool>{
      'Optical signal verified (-18 to -24 dBm)': false,
      'Router / ONT configured and powered': false,
      'WiFi SSID & security passphrase tested': false,
      'Customer device speed test completed': false,
    };

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheetContext) => StatefulBuilder(
          builder: (context, setSheetState) => Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              10,
              20,
              MediaQuery.of(sheetContext).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Submit Installation Proof',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Record equipment details and verification checklist for customer signoff.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: serialController,
                    decoration: const InputDecoration(
                      labelText: 'Device Serial Number (ONT / Router)',
                      hintText: 'e.g. ONT-HUA-8245-8831',
                      prefixIcon: Icon(Icons.qr_code_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: speedController,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setSheetState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Measured Speed (Mbps)',
                      hintText: 'e.g. 50',
                      prefixIcon: const Icon(Icons.speed_rounded),
                      suffixIcon: TextButton(
                        onPressed: () => context.push('/speed-test'),
                        child: const Text('Test'),
                      ),
                    ),
                  ),
                  if ((double.tryParse(speedController.text.trim()) ?? 0) > 0) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Chip(
                        avatar: Icon(
                          Icons.verified_rounded,
                          size: 16,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        label: Text(
                          'Speed Verified · ${speedController.text.trim()} Mbps',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: uploading
                              ? null
                              : () async {
                                  setSheetState(() => uploading = true);
                                  try {
                                    final photo = await ImagePicker().pickImage(
                                      source: ImageSource.gallery,
                                      imageQuality: 85,
                                    );
                                    if (photo == null) return;
                                    final url = await ref
                                        .read(mediaRepositoryProvider)
                                        .upload(
                                          photo,
                                          MediaKind.installationProof,
                                        );
                                    if (sheetContext.mounted) {
                                      setSheetState(() {
                                        photoUrls.add(url);
                                        checklist['Before installation photo captured'] =
                                            true;
                                      });
                                    }
                                  } catch (error) {
                                    if (sheetContext.mounted) {
                                      ScaffoldMessenger.of(sheetContext)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            error is MediaUploadFailure
                                                ? error.message
                                                : 'Could not upload before photo.',
                                          ),
                                        ),
                                      );
                                    }
                                  } finally {
                                    if (sheetContext.mounted) {
                                      setSheetState(() => uploading = false);
                                    }
                                  }
                                },
                          icon: Icon(
                            checklist['Before installation photo captured'] ==
                                    true
                                ? Icons.check_circle_rounded
                                : Icons.photo_camera_front_outlined,
                            size: 18,
                          ),
                          label: const Text('Before Photo'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: uploading
                              ? null
                              : () async {
                                  setSheetState(() => uploading = true);
                                  try {
                                    final photo = await ImagePicker().pickImage(
                                      source: ImageSource.gallery,
                                      imageQuality: 85,
                                    );
                                    if (photo == null) return;
                                    final url = await ref
                                        .read(mediaRepositoryProvider)
                                        .upload(
                                          photo,
                                          MediaKind.installationProof,
                                        );
                                    if (sheetContext.mounted) {
                                      setSheetState(() {
                                        photoUrls.add(url);
                                        checklist['After installation photo captured'] =
                                            true;
                                      });
                                    }
                                  } catch (error) {
                                    if (sheetContext.mounted) {
                                      ScaffoldMessenger.of(sheetContext)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            error is MediaUploadFailure
                                                ? error.message
                                                : 'Could not upload after photo.',
                                          ),
                                        ),
                                      );
                                    }
                                  } finally {
                                    if (sheetContext.mounted) {
                                      setSheetState(() => uploading = false);
                                    }
                                  }
                                },
                          icon: Icon(
                            checklist['After installation photo captured'] ==
                                    true
                                ? Icons.check_circle_rounded
                                : Icons.add_photo_alternate_outlined,
                            size: 18,
                          ),
                          label: Text(
                            uploading
                                ? 'Uploading...'
                                : 'After Photo (${photoUrls.length})',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Signoff Checklist',
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  for (final entry in checklist.entries)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        entry.key,
                        style: const TextStyle(fontSize: 13),
                      ),
                      value: entry.value,
                      onChanged: (val) {
                        setSheetState(
                          () => checklist[entry.key] = val ?? false,
                        );
                      },
                    ),
                  if (submitError != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        submitError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: (uploading || submitting)
                        ? null
                        : () async {
                            final serial = serialController.text.trim();
                            if (serial.isEmpty) {
                              setSheetState(
                                () => submitError =
                                    'Please enter the device serial number.',
                              );
                              return;
                            }
                            final speed = double.tryParse(
                              speedController.text.trim(),
                            );
                            if (photoUrls.isEmpty ||
                                !checklist.values.every((value) => value)) {
                              setSheetState(
                                () => submitError = 'Add a real installation photo and complete each checklist item.',
                              );
                              return;
                            }
                            final completedChecklist = checklist.entries
                                .where((e) => e.value)
                                .map((e) => e.key)
                                .toList();

                            setSheetState(() {
                              submitting = true;
                              submitError = null;
                            });

                            try {
                              await ref
                                  .read(installationProofRepositoryProvider)
                                  .submitProof(
                                    jobId: job.id,
                                    deviceSerial: serial,
                                    photoUrls: photoUrls,
                                    checklist: completedChecklist,
                                    speedMbps: speed,
                                  );
                              if (sheetContext.mounted) {
                                Navigator.of(sheetContext).pop();
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Installation proof submitted! Awaiting customer signoff.',
                                    ),
                                  ),
                                );
                              }
                              onUpdated();
                            } catch (e) {
                              if (sheetContext.mounted) {
                                setSheetState(() {
                                  submitting = false;
                                  submitError =
                                      e is InstallationProofUnavailable
                                      ? e.message
                                      : 'Failed to submit installation proof. Please try again.';
                                });
                              }
                            }
                          },
                    child: submitting
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Submit Proof to Customer'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } finally {
      serialController.dispose();
      speedController.dispose();
    }
  }
}

class _EarningsView extends ConsumerWidget {
  const _EarningsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final earnings = ref.watch(technicianEarningsProvider('month'));
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return SecureScreen(
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              wide ? AppSpacing.screenTablet : AppSpacing.screen,
              AppSpacing.lg,
              wide ? AppSpacing.screenTablet : AppSpacing.screen,
              AppSpacing.xxl,
            ),
            sliver: SliverList.list(
              children: [
                const _WorkspaceIntro(
                  eyebrow: 'YOUR WORK, CLEARLY',
                  title: 'Earnings',
                  body: 'See settled income and amounts still waiting for release.',
                ),
                const SizedBox(height: AppSpacing.xl),
                earnings.when(
                  loading: () => const _EarningsSkeleton(),
                  error: (_, _) => _InlineLoadError(
                    message: 'Earnings are temporarily unavailable.',
                    onRetry: () =>
                        ref.invalidate(technicianEarningsProvider('month')),
                  ),
                  data: (data) => _EarningsDashboard(data: data),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EarningsDashboard extends StatelessWidget {
  const _EarningsDashboard({required this.data});

  final TechnicianEarnings data;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 760 ? 4 : 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpacing.sm,
          crossAxisSpacing: AppSpacing.sm,
          childAspectRatio: width >= 760 ? 1.65 : 1.42,
          children: [
            _MetricCard(
              label: 'Settled',
              value: _money(data.settled, data.currency),
              icon: Icons.check_circle_outline_rounded,
              tone: AppStatusColors.of(context).success,
            ),
            _MetricCard(
              label: 'Pending release',
              value: _money(data.pending, data.currency),
              icon: Icons.hourglass_bottom_rounded,
              tone: AppStatusColors.of(context).warning,
            ),
            _MetricCard(
              label: 'Jobs complete',
              value: '${data.completedJobs}',
              icon: Icons.task_alt_rounded,
              tone: Theme.of(context).colorScheme.primary,
            ),
            _MetricCard(
              label: 'Average rating',
              value: data.averageRating > 0
                  ? data.averageRating.toStringAsFixed(1)
                  : '—',
              icon: Icons.star_outline_rounded,
              tone: Theme.of(context).colorScheme.secondary,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        _EarningsChart(points: data.series),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Pending release isn’t available to withdraw until the customer confirms handover.',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.tone,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: SoftSurface.cardDecoration(context, radius: AppRadius.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, color: tone),
          Text(value, style: theme.textTheme.titleLarge),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _EarningsChart extends StatelessWidget {
  const _EarningsChart({required this.points});

  final List<EarningsPoint> points;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final visible = points.take(7).toList(growable: false);
    final maxAmount = visible.fold<double>(
      0,
      (maxValue, point) => point.amount > maxValue ? point.amount : maxValue,
    );
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Settled earnings', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.md),

          // ── Availability Toggle & Today's Schedule ───────────────────
          const _TechnicianAvailabilityAndScheduleCard(),

          const SizedBox(height: AppSpacing.lg),
          if (visible.isEmpty)
            Text(
              'Earnings activity will appear here.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          else
            SizedBox(
              height: 170,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final point in visible)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Container(
                              height: maxAmount <= 0
                                  ? 4
                                  : (point.amount / maxAmount * 112).clamp(
                                      4,
                                      112,
                                    ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    scheme.primary,
                                    Color.lerp(
                                      scheme.primary,
                                      scheme.shadow,
                                      0.20,
                                    )!,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.sm,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: scheme.primary.withValues(
                                      alpha: 0.20,
                                    ),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              point.label,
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
              ),
            ),
        ],
      ),
    );
  }
}

class _WorkspaceIntro extends StatelessWidget {
  const _WorkspaceIntro({
    required this.eyebrow,
    required this.title,
    required this.body,
    this.trailing,
  });

  final String eyebrow;
  final String title;
  final String body;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.primary,
                  letterSpacing: 1,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(title, style: theme.textTheme.headlineLarge),
              const SizedBox(height: AppSpacing.xs),
              Text(
                body,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.sm),
          trailing!,
        ],
      ],
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 16, color: scheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _SoftBadge extends StatelessWidget {
  const _SoftBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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

class _TechnicianHint extends StatelessWidget {
  const _TechnicianHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppStatusColors.of(context).infoContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: AppStatusColors.of(context).onInfoContainer,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppStatusColors.of(context).onInfoContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineLoadError extends StatelessWidget {
  const _InlineLoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(child: Text(message)),
          IconButton(
            onPressed: onRetry,
            tooltip: 'Try again',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
    );
  }
}

class _JobCardSkeletons extends StatelessWidget {
  const _JobCardSkeletons();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      SkeletonBox(height: 190, radius: AppRadius.lg),
      SizedBox(height: AppSpacing.md),
      SkeletonBox(height: 190, radius: AppRadius.lg),
    ],
  );
}

class _NoAvailableJobs extends StatelessWidget {
  const _NoAvailableJobs();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(Icons.search_off_rounded, color: scheme.onSurfaceVariant),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              'No available jobs are showing right now. Pull to refresh later.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoAssignedJobs extends StatelessWidget {
  const _NoAssignedJobs();

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(AppSpacing.xxl),
      child: Text('Your accepted and active work will appear here.'),
    ),
  );
}

class _EarningsSkeleton extends StatelessWidget {
  const _EarningsSkeleton();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      SkeletonBox(height: 180, radius: AppRadius.lg),
      SizedBox(height: AppSpacing.md),
      SkeletonBox(height: 200, radius: AppRadius.lg),
    ],
  );
}

String _money(double amount, [String currency = 'KES']) {
  return NumberFormat.currency(
    locale: 'en',
    symbol: '$currency ',
    decimalDigits: amount.roundToDouble() == amount ? 0 : 2,
  ).format(amount);
}

class _WorkPerformanceCard extends StatelessWidget {
  const _WorkPerformanceCard({
    required this.completedCount,
    required this.activeCount,
    required this.cancelledCount,
    this.onViewWork,
  });

  final int completedCount;
  final int activeCount;
  final int cancelledCount;
  final VoidCallback? onViewWork;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = AppStatusColors.of(context);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: SoftSurface.cardDecoration(context, radius: AppRadius.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.analytics_outlined, color: scheme.primary, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Work performance & cancellations',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (onViewWork != null)
                TextButton(
                  onPressed: onViewWork,
                  child: const Text('View work'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: 'Completed',
                  value: '$completedCount',
                  color: status.success,
                  icon: Icons.check_circle_outline_rounded,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _MetricTile(
                  label: 'In Progress',
                  value: '$activeCount',
                  color: scheme.primary,
                  icon: Icons.pending_actions_rounded,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _MetricTile(
                  label: 'Cancellations',
                  value: '$cancelledCount',
                  color: cancelledCount > 0
                      ? scheme.error
                      : scheme.onSurfaceVariant,
                  icon: Icons.cancel_outlined,
                  isWarning: cancelledCount > 0,
                ),
              ),
            ],
          ),
          if (cancelledCount > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: scheme.errorContainer.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: scheme.error.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: scheme.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Frequent job cancellations/rejections reduce automated dispatch priority.',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
    this.isWarning = false,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: isWarning
            ? color.withValues(alpha: 0.08)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: isWarning
              ? color.withValues(alpha: 0.3)
              : scheme.outlineVariant,
        ),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 4),
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: isWarning ? color : null,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _TechnicianAvailabilityAndScheduleCard extends ConsumerWidget {
  const _TechnicianAvailabilityAndScheduleCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final availability = ref.watch(technicianAvailabilityProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statusColors = AppStatusColors.of(context);

    final (Color toneBg, Color toneFg, IconData icon) = switch (availability) {
      TechnicianAvailabilityStatus.available => (
        statusColors.successContainer,
        statusColors.onSuccessContainer,
        Icons.check_circle_rounded,
      ),
      TechnicianAvailabilityStatus.busy => (
        statusColors.warningContainer,
        statusColors.onWarningContainer,
        Icons.engineering_rounded,
      ),
      TechnicianAvailabilityStatus.offDuty => (
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
        Icons.nights_stay_outlined,
      ),
    };

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: toneBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 15, color: toneFg),
                    const SizedBox(width: 6),
                    Text(
                      availability.label,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: toneFg,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => context.push('/technician/operations'),
                icon: const Icon(Icons.calendar_month_outlined, size: 17),
                label: const Text('Daily Schedule'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            availability.subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          SegmentedButton<TechnicianAvailabilityStatus>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: TechnicianAvailabilityStatus.available,
                label: Text('Available'),
              ),
              ButtonSegment(
                value: TechnicianAvailabilityStatus.busy,
                label: Text('Busy'),
              ),
              ButtonSegment(
                value: TechnicianAvailabilityStatus.offDuty,
                label: Text('Off-Duty'),
              ),
            ],
            selected: {availability},
            onSelectionChanged: (selection) async {
              final next = selection.first;
              final ok = await ref
                  .read(technicianAvailabilityProvider.notifier)
                  .setStatus(next);
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Could not update availability status. Check your connection and try again.',
                    ),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
