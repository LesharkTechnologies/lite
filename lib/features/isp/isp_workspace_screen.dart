import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/utils/live_refresh_timer.dart';
import '../../core/widgets/maps/full_screen_map.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/copyable_job_id_badge.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import '../billing/billing_repository.dart';
import '../briefings/widgets/isp_briefing_card.dart';
import '../discovery/data/isp_card.dart';
import '../discovery/data/job_card.dart';
import '../discovery/data/technician_card.dart';
import '../discovery/marketplace_screen.dart';
import '../discovery/providers.dart';
import '../home/widgets/home_discovery_sections.dart';
import '../home/widgets/home_feed.dart';
import '../home/widgets/home_kit.dart';
import '../mall/providers.dart';
import '../notifications/providers.dart';
import '../social/providers.dart';
import '../operations/data/operations_repository.dart';
import '../profile/profile_screen.dart';
import '../profile/providers.dart';
import '../quotations/data/quotation_repository.dart';
import '../quotations/quotation_screens.dart';
import 'data/isp_providers.dart';
import 'isp_coverage_sheet.dart';
import 'isp_packages_view.dart';

final ispWorkProvider = FutureProvider.autoDispose<List<QuotationTarget>>((
  ref,
) async {
  final response = await ref
      .watch(safeDioProvider)
      .get<Object?>('/my/isp-jobs');
  final raw = response.data;
  final data = raw is Map ? raw['data'] : null;
  if (data is! List) throw const QuotationsUnavailable();
  return data
      .whereType<Map>()
      .map((item) => QuotationTarget.fromJson(Map<String, dynamic>.from(item)))
      .toList(growable: false);
});

class IspWorkspaceScreen extends ConsumerStatefulWidget {
  const IspWorkspaceScreen({super.key});

  @override
  ConsumerState<IspWorkspaceScreen> createState() => _IspWorkspaceScreenState();
}

class _IspWorkspaceScreenState extends ConsumerState<IspWorkspaceScreen>
    with WidgetsBindingObserver {
  int _tab = 0;
  String _exploreKind = 'isp';
  Timer? _homeTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _homeTimer = startLiveRefreshTimer(const Duration(minutes: 1), () {
      if (!mounted) return;
      _refreshTab(_tab);
    });
  }

  @override
  void dispose() {
    _homeTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshTab(_tab);
    }
  }

  void _refreshTab(int i) {
    final county = ref.read(selectedCountyProvider);
    ref.invalidate(unreadNotificationCountProvider);
    if (i == 0) {
      ref.invalidate(myIspProfileProvider);
      ref.invalidate(myIspPackagesProvider);
      ref.invalidate(ispWorkProvider);
      ref.invalidate(allPublicJobsProvider(county));
      ref.invalidate(allIspsProvider(county));
      ref.invalidate(allTechniciansProvider(county));
    } else if (i == 1) {
      ref.invalidate(allIspsProvider(county));
      ref.invalidate(allTechniciansProvider(county));
      ref.invalidate(allPublicJobsProvider(county));
    } else if (i == 2) {
      ref.invalidate(currentProfileProvider);
    } else if (i == 3) {
      ref.invalidate(ispWorkProvider);
    }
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

  void _goExplore(String kind) {
    setState(() {
      _exploreKind = kind;
      _tab = 1;
    });
    _refreshTab(1);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<int>>(unreadNotificationCountProvider, (prev, next) {
      final p = prev?.asData?.value;
      final n = next.asData?.value;
      if (p != null && n != null && n != p) {
        final county = ref.read(selectedCountyProvider);
        ref.invalidate(ispWorkProvider);
        ref.invalidate(allPublicJobsProvider(county));
      }
    });
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    final body = switch (_tab) {
      0 => _IspHomeOverview(onNavigate: _goExplore, onTab: _setTab),
      1 => MarketplaceScreen(
        key: ValueKey('isp-explore-$_exploreKind'),
        initialKind: _exploreKind,
        showAppBar: false,
      ),
      2 => ProfileScreen(onSettings: () => context.push('/settings')),
      3 => const _IspWork(),
      4 => const QuotationsScreen(),
      _ => _IspHomeOverview(onNavigate: _goExplore, onTab: _setTab),
    };

    // AppBar only for Work / Quotes
    final showAppBar = _tab == 3 || _tab == 4;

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
                title: Text(_tab == 3 ? 'Customer work' : 'Quotations'),
                actions: [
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
                  onDestinationSelected: _setTab,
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
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: KeyedSubtree(key: ValueKey(_tab), child: body),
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
                onDestinationSelected: _setTab,
                destinations: _destinations,
              ),
      ),
    );
  }

  void _setTab(int i) {
    setState(() => _tab = i);
    _refreshTab(i);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Home + Overview — hero banner, sliding shortcuts, then the full ISP overview
// ─────────────────────────────────────────────────────────────────────────────
class _IspHomeOverview extends ConsumerWidget {
  const _IspHomeOverview({required this.onNavigate, required this.onTab});

  /// Jump to Explore tab with a specific kind.
  final ValueChanged<String> onNavigate;

  /// Jump to any tab index.
  final ValueChanged<int> onTab;

  void _openCoverageEditor(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic>? profile,
  ) {
    final mainCounty = profile?['county']?.toString() ?? '';
    final subCounty = profile?['sub_county']?.toString() ?? '';
    final rawCoverage = profile?['coverage_areas'];
    final workingCounties = rawCoverage is List
        ? rawCoverage.whereType<String>().toList()
        : <String>[];
    IspCoverageSheet.show(
      context,
      initialMainCounty: mainCounty,
      initialSubCounty: subCounty,
      initialWorkingCounties: workingCounties,
      onSaved: () {
        ref.invalidate(myIspProfileProvider);
        ref.invalidate(myIspPackagesProvider);
        ref.invalidate(currentProfileProvider);
      },
    );
  }

  void _openPackages(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const IspPackagesView()));
  }

  Future<void> _copyPublicLink(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final userId = ref.read(currentProfileProvider).asData?.value.userId ?? '';
    if (userId.isEmpty) return;
    final url = 'https://ispilo.co.ke/isps/${Uri.encodeComponent(userId)}';
    await Clipboard.setData(ClipboardData(text: url));
    messenger.showSnackBar(
      SnackBar(content: Text('Copied public ISP link: $url')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(myIspProfileProvider);
    final currentProfile = ref.watch(currentProfileProvider).asData?.value;
    final profile = profileAsync.asData?.value;
    final providerAccess = ref.watch(providerAccessProvider).asData?.value;
    final unreadCount =
        ref.watch(unreadNotificationCountProvider).asData?.value ?? 0;
    final county = ref.watch(selectedCountyProvider);
    final jobsAsync = ref.watch(allPublicJobsProvider(county));
    final ispsAsync = ref.watch(allIspsProvider(county));
    final techniciansAsync = ref.watch(allTechniciansProvider(county));

    final ispName =
        profile?['display_name']?.toString().trim().isNotEmpty == true
        ? profile!['display_name'].toString().trim()
        : (profile?['name']?.toString() ??
              currentProfile?.name.trim() ??
              'ISP workspace');
    final handleLabel = currentProfile != null &&
            currentProfile.username.trim().isNotEmpty
        ? currentProfile.displayHandle
        : '';
    final rawCoverage = profile?['coverage_areas'];
    final coverageCount = rawCoverage is List
        ? rawCoverage.whereType<String>().length
        : 0;
    final workCount = ref.watch(ispWorkProvider).asData?.value.length ?? 0;
    final pkgCount = ref.watch(myIspPackagesProvider).asData?.value.length ?? 0;

    final quickItems = <HomeQuickItem>[
      HomeQuickItem(
        icon: Icons.inventory_2_outlined,
        label: 'Packages',
        onTap: () => _openPackages(context),
      ),
      HomeQuickItem(
        icon: Icons.map_outlined,
        label: 'Coverage',
        tone: HomeTone.secondary,
        onTap: () => _openCoverageEditor(context, ref, profile),
      ),
      HomeQuickItem(
        icon: Icons.assignment_outlined,
        label: 'Customer work',
        tone: HomeTone.secondary,
        badge: workCount,
        onTap: () => onTab(3),
      ),
      HomeQuickItem(
        icon: Icons.request_quote_outlined,
        label: 'Quotations',
        tone: HomeTone.tertiary,
        onTap: () => onTab(4),
      ),
      HomeQuickItem(
        icon: Icons.manage_accounts_outlined,
        label: 'Business account',
        tone: HomeTone.neutral,
        onTap: () => context.push('/business-profile'),
      ),
      HomeQuickItem(
        icon: Icons.receipt_long_outlined,
        label: 'Billing',
        onTap: () => context.push('/billing-systems'),
      ),
      HomeQuickItem(
        icon: Icons.groups_outlined,
        label: 'ISP Ops',
        tone: HomeTone.secondary,
        onTap: () => context.push('/isp/operations'),
      ),
      HomeQuickItem(
        icon: Icons.verified_user_outlined,
        label: 'Matches',
        tone: HomeTone.tertiary,
        onTap: () => context.push('/support/issues?tab=matches'),
      ),
      HomeQuickItem(
        icon: Icons.add_task_rounded,
        label: 'Post request',
        tone: HomeTone.tertiary,
        onTap: () => context.push('/requests/new'),
      ),
      HomeQuickItem(
        icon: Icons.handyman_outlined,
        label: 'Hire tech',
        tone: HomeTone.secondary,
        onTap: () => onNavigate('technician'),
      ),
      HomeQuickItem(
        icon: Icons.newspaper_rounded,
        label: 'ISP briefing',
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
      HomeQuickItem(
        icon: Icons.share_outlined,
        label: 'Share link',
        tone: HomeTone.neutral,
        onTap: () => _copyPublicLink(context, ref),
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
        ref.invalidate(myIspProfileProvider);
        ref.invalidate(myIspPackagesProvider);
        ref.invalidate(allPublicJobsProvider);
        ref.invalidate(allIspsProvider);
        ref.invalidate(allTechniciansProvider);
        ref.invalidate(ispWorkProvider);
        ref.invalidate(mallDiscoveryProvider);
        ref.invalidate(socialFeedProvider('for_you'));
        ref.invalidate(homeStackQuestionsProvider);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.lg,
          AppSpacing.xl,
          AppSpacing.xxl + AppSpacing.sm,
        ),
        children: [
          HomeTopBar(
            title: ref.strings.welcomeToIspilo,
            subtitle: handleLabel.isNotEmpty && handleLabel != ispName
                ? '${ref.strings.isSw ? 'Habari' : 'Hello'}, $handleLabel · $ispName'
                : ispName,
            avatarUrl: currentProfile?.avatarUrl,
            unreadCount: unreadCount,
          ),
          const SizedBox(height: AppSpacing.md),
          const HomeUniversalSearchBar(),
          const SizedBox(height: AppSpacing.md),
          HomeStatStrip(
            stats: [
              HomeStat(
                value: '$workCount',
                label: 'Work orders',
                icon: Icons.work_outline_rounded,
                onTap: () => onTab(3),
              ),
              HomeStat(
                value: '$pkgCount',
                label: 'Packages',
                icon: Icons.wifi_rounded,
                onTap: () => _openPackages(context),
              ),
              HomeStat(
                value: '${coverageCount < 1 ? 1 : coverageCount}',
                label: 'Counties',
                icon: Icons.map_outlined,
                onTap: () => _openCoverageEditor(context, ref, profile),
              ),
              HomeStat(
                value: '+',
                label: 'New request',
                icon: Icons.add_task_rounded,
                highlighted: true,
                onTap: () => context.push('/requests/new'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          HomeQuickGrid(items: quickItems),
          HomeSponsoredStrip(seed: seed),
          const SizedBox(height: AppSpacing.lg),

          // ── Open jobs ──────────────────────────────────────────────────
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

          const SizedBox(height: AppSpacing.section),
          const IspBriefingCard(),
          HomeMallProductsRail(seed: seed),
          const SizedBox(height: AppSpacing.section),

          // ── Internet providers (excludes yourself) ─────────────────────
          ispsAsync.when(
            loading: () => const HomeFeedSkeleton(count: 3),
            error: (_, _) => const SizedBox.shrink(),
            data: (snapshot) {
              final selfId = currentProfile?.userId ?? '';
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

          const SizedBox(height: AppSpacing.section),

          // ── Technicians (vertical) ─────────────────────────────────────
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

// ─────────────────────────────────────────────────────────────────────────────
// Customer work tab
// ─────────────────────────────────────────────────────────────────────────────
class _IspWork extends ConsumerWidget {
  const _IspWork();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(ispWorkProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => SystemStateView(
          variant: SystemStateVariant.offline,
          title: 'Work is temporarily unavailable',
          body: 'Check your connection and try again.',
          primaryLabel: 'Try again',
          onPrimary: () => ref.invalidate(ispWorkProvider),
        ),
        data: (jobs) => RefreshIndicator(
          onRefresh: () => ref.refresh(ispWorkProvider.future),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                'Customer work',
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: 8),
              const Text('Only requests belonging to your ISP appear here.'),
              const SizedBox(height: 24),
              if (jobs.isEmpty)
                const SoftSurface(
                  child: Text(
                    'No requests yet. New customer work will appear here.',
                  ),
                ),
              for (final job in jobs) ...[
                SoftSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        job.serviceType,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      CopyableJobIdBadge(jobId: job.requestId, fontSize: 11),
                      const SizedBox(height: 6),
                      Text(
                        [
                          job.town,
                          job.county,
                        ].where((v) => v.isNotEmpty).join(', '),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        job.status.replaceAll('_', ' '),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (job.latitude != null && job.longitude != null)
                            OutlinedButton.icon(
                              onPressed: () => showLocationMap(
                                context,
                                latitude: job.latitude!,
                                longitude: job.longitude!,
                                title: 'Customer request location',
                                county: job.county,
                                town: job.town,
                                markerColor: Theme.of(context)
                                    .colorScheme
                                    .primary,
                                markerIcon: Icons.home_repair_service_rounded,
                              ),
                              icon: const Icon(Icons.map_outlined),
                              label: const Text('Location'),
                            ),
                          OutlinedButton.icon(
                            onPressed: () => context.push(
                              '/jobs/${Uri.encodeComponent(job.requestId)}',
                            ),
                            icon: const Icon(Icons.info_outline_rounded),
                            label: const Text('Details'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => context.push(
                              '/jobs/${Uri.encodeComponent(job.requestId)}/chat?role=isp',
                            ),
                            icon: const Icon(Icons.forum_outlined),
                            label: const Text('Messages'),
                          ),
                          if (job.requesterRole == 'customer')
                            FilledButton.icon(
                              onPressed: () => context.push(
                                '/quotations/new?request_id=${Uri.encodeQueryComponent(job.requestId)}&customer_id=${Uri.encodeQueryComponent(job.customerId)}',
                              ),
                              icon: const Icon(Icons.request_quote_outlined),
                              label: const Text('Prepare quote'),
                            ),
                          if (job.requesterRole == 'customer' &&
                              const {
                                'open',
                                'viewed',
                                'quoted',
                              }.contains(job.status) &&
                              job.serviceType.toLowerCase().contains('install'))
                            FilledButton.icon(
                              onPressed: () async {
                                try {
                                  await ref
                                      .read(safeDioProvider)
                                      .put<Object?>(
                                        '/installations/${Uri.encodeComponent(job.requestId)}',
                                        data: const {'status': 'accepted'},
                                      );
                                  ref.invalidate(ispWorkProvider);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Installation accepted.'),
                                      ),
                                    );
                                  }
                                } on DioException catch (error) {
                                  if (context.mounted) {
                                    final message =
                                        error.response?.data is Map &&
                                            error.response?.data['message']
                                                is String
                                        ? error.response?.data['message']
                                              as String
                                        : 'Could not accept installation.';
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(message)),
                                    );
                                  }
                                }
                              },
                              icon: const Icon(Icons.check_circle_outline),
                              label: const Text('Accept installation'),
                            ),
                          if (job.requesterRole == 'customer' &&
                              job.serviceType.toLowerCase().contains(
                                'install',
                              ) &&
                              const {
                                'accepted',
                                'scheduled',
                                'in_progress',
                              }.contains(job.status))
                            OutlinedButton.icon(
                              onPressed: () async {
                                final nextStatus = switch (job.status) {
                                  'accepted' => 'scheduled',
                                  'scheduled' => 'in_progress',
                                  _ => 'completed',
                                };
                                try {
                                  await ref
                                      .read(safeDioProvider)
                                      .put<Object?>(
                                        '/installations/${Uri.encodeComponent(job.requestId)}',
                                        data: {'status': nextStatus},
                                      );
                                  ref.invalidate(ispWorkProvider);
                                } on DioException catch (error) {
                                  if (context.mounted) {
                                    final body = error.response?.data;
                                    final message =
                                        body is Map && body['message'] is String
                                        ? body['message'] as String
                                        : 'Could not update installation.';
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(message)),
                                    );
                                  }
                                }
                              },
                              icon: const Icon(Icons.arrow_forward_rounded),
                              label: Text(
                                job.status == 'in_progress'
                                    ? 'Mark done'
                                    : 'Move forward',
                              ),
                            ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final techIdCtrl = TextEditingController();
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (dCtx) => AlertDialog(
                                  title: const Text('Assign Technician'),
                                  content: TextField(
                                    controller: techIdCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Technician ID',
                                    ),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(dCtx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(dCtx, true),
                                      child: const Text('Assign'),
                                    ),
                                  ],
                                ),
                              );
                              if (ok == true &&
                                  techIdCtrl.text.trim().isNotEmpty) {
                                await ref
                                    .read(operationsRepositoryProvider)
                                    .assignTechnicianToRequest(
                                      job.requestId,
                                      techIdCtrl.text.trim(),
                                    );
                                ref.invalidate(ispWorkProvider);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Technician assigned.'),
                                    ),
                                  );
                                }
                              }
                              techIdCtrl.dispose();
                            },
                            icon: const Icon(Icons.engineering_outlined),
                            label: const Text('Assign Tech'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ],
          ),
        ),
      );
}
