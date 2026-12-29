import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../features/discovery/providers.dart';
import '../../features/discovery/data/isp_card.dart';
import '../../features/discovery/data/job_card.dart';
import '../../features/discovery/data/technician_card.dart';
import '../auth/providers.dart';
import '../chat/providers.dart';
import '../profile/profile_screen.dart';
import '../profile/providers.dart';
import '../media/widgets/secure_media_image.dart';
import '../requests/requests_tab.dart';
import '../requests/providers.dart';
import '../technician/providers.dart';
import '../notifications/providers.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/copyable_job_id_badge.dart';
import '../../widgets/county_picker_sheet.dart';
import '../../widgets/entity_card.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.initialDestination = 0});

  final int initialDestination;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _destination = 0;
  String _search = '';
  String _query = '';
  Timer? _searchTimer;

  static const _destinations = <_DestinationData>[
    _DestinationData('Home', Icons.home_rounded),
    _DestinationData('Explore', Icons.explore_outlined),
    _DestinationData('Profile', Icons.person_outline_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _destination = widget.initialDestination.clamp(0, 4).toInt();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    super.dispose();
  }

  void _select(int index) => setState(() => _destination = index);

  void _updateSearch(String value) {
    setState(() => _search = value);
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = _search.trim());
    });
  }

  void _submitSearch(String value) {
    _searchTimer?.cancel();
    setState(() {
      _search = value;
      _query = value.trim();
      _destination = 1;
    });
  }

  void _openIsp(IspCard card) {
    context.push('/providers/${Uri.encodeComponent(card.id)}', extra: card);
  }

  void _openTechnician(TechnicianDirectoryCard card) {
    context.push('/technicians/${Uri.encodeComponent(card.id)}', extra: card);
  }

  Future<void> _chooseCounty() async {
    final current = ref.read(selectedCountyProvider);
    final result = await CountyPickerSheet.show(
      context,
      selectedCounty: current,
      allowNationwide: true,
    );
    if (result == null || !mounted) return;
    final selected = result.isEmpty ? null : result;
    await ref.read(selectedCountyProvider.notifier).setCounty(selected);
    ref.invalidate(featuredIspsProvider);
    ref.invalidate(technicianDirectoryProvider);
    if (_query.isNotEmpty) ref.invalidate(searchIspsProvider(_query));
    if (_query.isNotEmpty) ref.invalidate(technicianSearchProvider(_query));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
        return Scaffold(
          body: SafeArea(
            child: Row(
              children: [
                if (isWide)
                  _DesktopNavigation(
                    destinations: _destinations,
                    selected: _destination.clamp(0, 2),
                    onSelect: _select,
                    onSettings: () => context.push('/settings'),
                  ),
                Expanded(
                  child: ColoredBox(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1280),
                        child: _destinationBody(context),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: isWide || keyboardOpen
              ? null
              : _FloatingNavigation(
                  destinations: _destinations,
                  selected: _destination.clamp(0, 2),
                  onSelect: _select,
                ),
        );
      },
    );
  }

  Widget _destinationBody(BuildContext context) {
    final activeCounty = ref.watch(selectedCountyProvider);
    return switch (_destination) {
      0 => _HomeDashboard(
        search: _search,
        query: _query,
        county: activeCounty,
        onAreaTap: _chooseCounty,
        onSearchChanged: _updateSearch,
        onSearchSubmitted: _submitSearch,
        onExplore: () => _select(1),
        onOpenIsp: _openIsp,
        onSettings: () => context.push('/settings'),
      ),
      1 => _ExploreDashboard(
        search: _search,
        query: _query,
        county: activeCounty,
        onAreaTap: _chooseCounty,
        onSearchChanged: _updateSearch,
        onSearchSubmitted: _submitSearch,
        onOpenIsp: _openIsp,
        onOpenTechnician: _openTechnician,
      ),
      2 => _ProfileDestination(onSettings: () => context.push('/settings')),
      3 => const RequestsTab(),
      _ => _InboxDestination(onExplore: () => _select(1)),
    };
  }
}

class _HomeDashboard extends ConsumerWidget {
  const _HomeDashboard({
    required this.search,
    required this.query,
    required this.county,
    required this.onAreaTap,
    required this.onSearchChanged,
    required this.onSearchSubmitted,
    required this.onExplore,
    required this.onOpenIsp,
    required this.onSettings,
  });

  final String search;
  final String query;
  final String? county;
  final VoidCallback onAreaTap;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onSearchSubmitted;
  final VoidCallback onExplore;
  final ValueChanged<IspCard> onOpenIsp;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final desktop = width >= 900;
    final horizontal = width >= 600
        ? AppSpacing.screenTablet
        : AppSpacing.screen;

    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(horizontal, 20, horizontal, 120),
          sliver: SliverList.list(
            children: [
              _HomeHeader(
                county: county,
                onAreaTap: onAreaTap,
                onSettings: onSettings,
              ),
              const SizedBox(height: 28),
              _HeroPanel(onExplore: onExplore),
              const SizedBox(height: AppSpacing.md),
              _HomeProviderStrip(county: county),
              const SizedBox(height: 24),
              _PlatformStatsSummary(county: county, onExplore: onExplore),
              const SizedBox(height: 28),
              _SearchField(
                value: search,
                onChanged: onSearchChanged,
                onSubmitted: onSearchSubmitted,
              ),
              const SizedBox(height: 28),
              _SectionHeading(
                eyebrow: 'START WITH WHAT YOU NEED',
                title: 'Find the right connection',
                actionLabel: 'Browse all',
                onAction: onExplore,
              ),
              const SizedBox(height: AppSpacing.md),
              _ServiceGrid(onTap: onExplore),
              const SizedBox(height: 32),
              _CoveragePanel(onExplore: onExplore),
              const SizedBox(height: 32),
              _SectionHeading(
                eyebrow: 'A GOOD PLACE TO START',
                title: 'Providers to explore',
                actionLabel: 'See all',
                onAction: onExplore,
              ),
              const SizedBox(height: AppSpacing.md),
              _FeaturedProviders(
                desktop: desktop,
                onExplore: onExplore,
                onOpenIsp: onOpenIsp,
                query: query,
                county: county,
              ),
              const SizedBox(height: 30),
              _TrustStrip(),
              const SizedBox(height: 16),
              const _AppFooter(),
            ],
          ),
        ),
      ],
    );
  }
}

class _HomeHeader extends ConsumerWidget {
  const _HomeHeader({
    required this.county,
    required this.onAreaTap,
    required this.onSettings,
  });

  final String? county;
  final VoidCallback onAreaTap;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Keep the area selector on a second row until the same desktop
    // breakpoint used by the rest of the home page. At tablet widths the
    // brand copy, selector, and actions cannot fit safely in one row.
    final desktop = MediaQuery.sizeOf(context).width >= 900;
    final session = ref.watch(hasSessionProvider);
    final unreadCount = session.asData?.value == true
        ? ref.watch(unreadNotificationCountProvider).asData?.value
        : null;
    final unreadChats = session.asData?.value == true
        ? ref.watch(unreadChatCountProvider)
        : 0;
    final profile = session.asData?.value == true
        ? ref.watch(currentProfileProvider).asData?.value
        : null;
    final isTech = profile?.role.toLowerCase() == 'technician';

    return Column(
      children: [
        Row(
          children: [
            const BrandMark(size: 46),
            const SizedBox(width: AppSpacing.md),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Ispilo', style: theme.textTheme.titleLarge),
                Text(
                  'BETTER CONNECTIVITY, CLOSER TO HOME',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    letterSpacing: 0.65,
                  ),
                ),
              ],
            ),
            const Spacer(),
            if (desktop) _AreaSelector(county: county, onTap: onAreaTap),
            if (isTech)
              IconButton(
                tooltip: 'Technician Workspace',
                onPressed: () => context.push('/technician'),
                icon: const Icon(Icons.handyman_outlined),
              ),
            IconButton(
              tooltip: 'Chats',
              onPressed: () => context.push('/chats'),
              icon: unreadChats > 0
                  ? Badge(
                      label: Text(unreadChats > 9 ? '9+' : '$unreadChats'),
                      child: const Icon(Icons.chat_bubble_outline_rounded),
                    )
                  : const Icon(Icons.chat_bubble_outline_rounded),
            ),
            IconButton(
              tooltip: 'Notifications',
              onPressed: () => context.push('/notifications'),
              icon: unreadCount != null && unreadCount > 0
                  ? Badge(
                      label: Text(unreadCount > 9 ? '9+' : '$unreadCount'),
                      child: const Icon(Icons.notifications_outlined),
                    )
                  : const Icon(Icons.notifications_outlined),
            ),
            IconButton(
              tooltip: 'Settings',
              onPressed: onSettings,
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
        ),
        if (!desktop) ...[
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: Alignment.centerLeft,
            child: _AreaSelector(county: county, onTap: onAreaTap),
          ),
        ],
      ],
    );
  }
}

class _AreaSelector extends StatelessWidget {
  const _AreaSelector({required this.county, required this.onTap});

  final String? county;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.location_on_outlined, size: 18, color: scheme.primary),
              const SizedBox(width: AppSpacing.xs),
              Text(
                county ?? 'Choose your area',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(width: AppSpacing.xs),
              Icon(
                Icons.expand_more_rounded,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountyPickerSheet extends StatefulWidget {
  const _CountyPickerSheet();

  @override
  State<_CountyPickerSheet> createState() => _CountyPickerSheetState();
}

class _CountyPickerSheetState extends State<_CountyPickerSheet> {
  static const _counties = <String>[
    'Baringo',
    'Bomet',
    'Bungoma',
    'Busia',
    'Elgeyo-Marakwet',
    'Embu',
    'Garissa',
    'Homa Bay',
    'Isiolo',
    'Kajiado',
    'Kakamega',
    'Kericho',
    'Kiambu',
    'Kilifi',
    'Kirinyaga',
    'Kisii',
    'Kisumu',
    'Kitui',
    'Kwale',
    'Laikipia',
    'Lamu',
    'Machakos',
    'Makueni',
    'Mandera',
    'Marsabit',
    'Meru',
    'Migori',
    'Mombasa',
    "Murang'a",
    'Nairobi',
    'Nakuru',
    'Nandi',
    'Narok',
    'Nyamira',
    'Nyandarua',
    'Nyeri',
    'Samburu',
    'Siaya',
    'Taita-Taveta',
    'Tana River',
    'Tharaka-Nithi',
    'Trans Nzoia',
    'Turkana',
    'Uasin Gishu',
    'Vihiga',
    'Wajir',
    'West Pokot',
  ];

  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final query = _search.text.trim().toLowerCase();
    final matches = _counties
        .where((county) => county.toLowerCase().contains(query))
        .toList(growable: false);

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.76,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Choose your service area',
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'We’ll use this to show nearby internet providers.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: 'Search counties',
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              leading: Icon(Icons.public_rounded, color: scheme.primary),
              title: const Text('Anywhere in Kenya'),
              subtitle: const Text('Show providers without a county filter'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).pop(''),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Expanded(
              child: ListView.builder(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: matches.length,
                itemBuilder: (context, index) => ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: Icon(
                    Icons.location_on_outlined,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: Text(matches[index]),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).pop(matches[index]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel({required this.onExplore});

  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 430;

    return Container(
      height: compact ? 200 : 220,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.18)),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -40,
            top: -64,
            child: _Orbit(size: 210, color: scheme.primary),
          ),
          Positioned(
            right: 24,
            bottom: -72,
            child: _Orbit(size: 160, color: scheme.primary),
          ),
          Positioned(
            right: compact ? 8 : 24,
            top: 12,
            child: _FloatingCoverageArt(compact: compact),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 18 : 24,
              20,
              compact ? 116 : 168,
              20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Better connectivity,\ncloser to home.',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontSize: compact ? 20 : 22,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Compare local providers before you commit.',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: onExplore,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                  label: const Text('Explore providers'),
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.primary,
                    backgroundColor: scheme.surface,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.xs),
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

class _Orbit extends StatelessWidget {
  const _Orbit({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.10), width: 1.3),
      ),
    );
  }
}

class _FloatingCoverageArt extends StatelessWidget {
  const _FloatingCoverageArt({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = compact ? 125.0 : 168.0;
    return SizedBox(
      width: compact ? 148 : 225,
      height: compact ? 190 : 218,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 16,
            right: 0,
            child: Transform.rotate(
              angle: 0.10,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: scheme.onPrimary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(34),
                  border: Border.all(
                    color: scheme.onPrimary.withValues(alpha: 0.23),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: compact ? 11 : 23,
            child: Transform.rotate(
              angle: -0.08,
              child: Container(
                width: size,
                height: size,
                padding: EdgeInsets.all(compact ? 15 : 20),
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(color: scheme.surface),
                  boxShadow: [
                    BoxShadow(
                      color: scheme.shadow.withValues(alpha: 0.16),
                      blurRadius: 20,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.wifi_rounded,
                        color: scheme.onPrimaryContainer,
                        size: 21,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'YOUR AREA',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Service\narea',
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(color: scheme.onSurface, height: 1.15),
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Icon(
                          Icons.north_east_rounded,
                          size: 14,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Choose area',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: scheme.primary),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 1,
            left: 1,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: scheme.shadow.withValues(alpha: 0.16),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(
                Icons.bolt_rounded,
                color: scheme.onSecondaryContainer,
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Horizontal sequence of ISP boxes shown right after the green hero card.
/// Tapping any box opens the marketplace listing with every ISP profile.
class _HomeProviderStrip extends ConsumerWidget {
  const _HomeProviderStrip({required this.county});

  final String? county;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(featuredIspsProvider(county));
    return result.when(
      loading: () => const SizedBox(
        height: 112,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              SkeletonBox(width: 128, height: 112, radius: AppRadius.lg),
              SizedBox(width: AppSpacing.sm),
              SkeletonBox(width: 128, height: 112, radius: AppRadius.lg),
              SizedBox(width: AppSpacing.sm),
              SkeletonBox(width: 128, height: 112, radius: AppRadius.lg),
            ],
          ),
        ),
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (snapshot) {
        final cards = snapshot.cards.take(8).toList(growable: false);
        if (cards.isEmpty) return const SizedBox.shrink();
        return SizedBox(
          height: 112,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (index, card) in cards.indexed) ...[
                  if (index > 0) const SizedBox(width: AppSpacing.sm),
                  _ProviderBox(
                    card: card,
                    onTap: () => context.push(
                      '/providers/${Uri.encodeComponent(card.id)}',
                      extra: card,
                    ),
                  ),
                ],
                const SizedBox(width: AppSpacing.sm),
                _AllProvidersBox(
                  onTap: () => context.push('/marketplace?kind=isp'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ProviderBox extends StatelessWidget {
  const _ProviderBox({required this.card, required this.onTap});

  final IspCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final imageUrl = card.imageUrl;
    final initials = _initials(card.publicName.replaceFirst('@', ''));
    Widget fallback() => Container(
      color: scheme.primaryContainer,
      alignment: Alignment.center,
      child: Text(
        initials,
        style: theme.textTheme.labelLarge?.copyWith(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    return SizedBox(
      width: 128,
      child: Material(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ClipOval(
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: imageUrl == null
                        ? fallback()
                        : SecureMediaImage(
                            url: imageUrl,
                            width: 36,
                            height: 36,
                            fit: BoxFit.cover,
                            error: fallback(),
                          ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  card.publicName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(Icons.star_rounded, size: 13, color: scheme.secondary),
                    const SizedBox(width: 2),
                    Expanded(
                      child: Text(
                        card.rating > 0
                            ? card.rating.toStringAsFixed(1)
                            : card.county.isNotEmpty
                            ? card.county
                            : 'Provider',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _initials(String title) {
    final words = title
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .toList(growable: false);
    if (words.isEmpty) return '?';
    return words.map((word) => word[0].toUpperCase()).join();
  }
}

class _AllProvidersBox extends StatelessWidget {
  const _AllProvidersBox({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final foreground = scheme.onPrimaryContainer;
    return SizedBox(
      width: 128,
      child: Material(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(Icons.grid_view_rounded, color: foreground),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'All providers',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: foreground,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      'Marketplace',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: foreground.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 12,
                      color: foreground.withValues(alpha: 0.8),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Displays real-time platform statistics on the Home page:
/// - Number of visitors who logged in
/// - Total ISPs who have joined
/// - Total Technicians who have joined
/// - Total Customers connected
/// - Number of Listed open jobs
class _PlatformStatsSummary extends ConsumerWidget {
  const _PlatformStatsSummary({required this.county, required this.onExplore});

  final String? county;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(platformSummaryProvider(county));
    final ispsAsync = ref.watch(featuredIspsProvider(county));
    final techsAsync = ref.watch(technicianDirectoryProvider(county));
    final jobsAsync = ref.watch(publicJobCardsProvider(county));

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isWide = MediaQuery.sizeOf(context).width >= 720;

    final summary = summaryAsync.value;
    final loggedInVisitors = summary != null && summary.loggedInVisitors > 0
        ? summary.loggedInVisitors
        : 1;
    final totalIsps = summary != null && summary.totalIsps > 0
        ? summary.totalIsps
        : (ispsAsync.value?.cards.length ?? 0);
    final totalTechs = summary != null && summary.totalTechnicians > 0
        ? summary.totalTechnicians
        : (techsAsync.value?.length ?? 0);
    final totalCustomers = summary != null && summary.totalCustomers > 0
        ? summary.totalCustomers
        : (jobsAsync.value?.length ?? 0);
    final totalJobs = summary != null && summary.totalJobs > 0
        ? summary.totalJobs
        : (jobsAsync.value?.length ?? 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeading(
          eyebrow: 'COMMUNITY & NETWORK OVERVIEW',
          title: 'Ispilo at a glance',
          actionLabel: 'Explore directory',
          onAction: onExplore,
        ),
        const SizedBox(height: AppSpacing.md),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardSpacing = isWide ? AppSpacing.md : AppSpacing.xs;
            final isVeryCompact = constraints.maxWidth < 360;

            if (isWide) {
              return Row(
                children: [
                  Expanded(
                    child: _StatMetricCard(
                      icon: Icons.people_outline_rounded,
                      count: loggedInVisitors,
                      label: 'Visitors',
                      caption: 'Logged in',
                      color: Colors.blue.shade600,
                      onTap: onExplore,
                      compact: isVeryCompact,
                    ),
                  ),
                  SizedBox(width: cardSpacing),
                  Expanded(
                    child: _StatMetricCard(
                      icon: Icons.business_rounded,
                      count: totalIsps,
                      label: 'Total ISPs',
                      caption: 'Verified providers',
                      color: scheme.primary,
                      onTap: () => context.push('/marketplace?kind=isp'),
                      compact: isVeryCompact,
                    ),
                  ),
                  SizedBox(width: cardSpacing),
                  Expanded(
                    child: _StatMetricCard(
                      icon: Icons.engineering_rounded,
                      count: totalTechs,
                      label: 'Total Techs',
                      caption: 'Field specialists',
                      color: scheme.tertiary,
                      onTap: () => context.push('/marketplace?kind=technician'),
                      compact: isVeryCompact,
                    ),
                  ),
                  SizedBox(width: cardSpacing),
                  Expanded(
                    child: _StatMetricCard(
                      icon: Icons.person_pin_circle_outlined,
                      count: totalCustomers,
                      label: 'Customers',
                      caption: 'Connected users',
                      color: Colors.indigo.shade600,
                      onTap: () =>
                          context.push('/marketplace?kind=customer_with_jobs'),
                      compact: isVeryCompact,
                    ),
                  ),
                  SizedBox(width: cardSpacing),
                  Expanded(
                    child: _StatMetricCard(
                      icon: Icons.work_outline_rounded,
                      count: totalJobs,
                      label: 'Listed Jobs',
                      caption: 'Open requests',
                      color: scheme.secondary,
                      onTap: () => context.push('/marketplace?kind=jobs'),
                      compact: isVeryCompact,
                    ),
                  ),
                ],
              );
            }

            // Compact / Mobile 2-row layout
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StatMetricCard(
                        icon: Icons.people_outline_rounded,
                        count: loggedInVisitors,
                        label: 'Visitors',
                        caption: 'Logged in',
                        color: Colors.blue.shade600,
                        onTap: onExplore,
                        compact: true,
                      ),
                    ),
                    SizedBox(width: cardSpacing),
                    Expanded(
                      child: _StatMetricCard(
                        icon: Icons.business_rounded,
                        count: totalIsps,
                        label: 'Total ISPs',
                        caption: 'Verified',
                        color: scheme.primary,
                        onTap: () => context.push('/marketplace?kind=isp'),
                        compact: true,
                      ),
                    ),
                    SizedBox(width: cardSpacing),
                    Expanded(
                      child: _StatMetricCard(
                        icon: Icons.engineering_rounded,
                        count: totalTechs,
                        label: 'Total Techs',
                        caption: 'Field experts',
                        color: scheme.tertiary,
                        onTap: () =>
                            context.push('/marketplace?kind=technician'),
                        compact: true,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: cardSpacing),
                Row(
                  children: [
                    Expanded(
                      child: _StatMetricCard(
                        icon: Icons.person_pin_circle_outlined,
                        count: totalCustomers,
                        label: 'Total Customers',
                        caption: 'Connected users',
                        color: Colors.indigo.shade600,
                        onTap: () => context.push(
                          '/marketplace?kind=customer_with_jobs',
                        ),
                        compact: isVeryCompact,
                      ),
                    ),
                    SizedBox(width: cardSpacing),
                    Expanded(
                      child: _StatMetricCard(
                        icon: Icons.work_outline_rounded,
                        count: totalJobs,
                        label: 'Listed Jobs',
                        caption: 'Open customer jobs',
                        color: scheme.secondary,
                        onTap: () => context.push('/marketplace?kind=jobs'),
                        compact: isVeryCompact,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _StatMetricCard extends StatelessWidget {
  const _StatMetricCard({
    required this.icon,
    required this.count,
    required this.label,
    required this.caption,
    required this.color,
    required this.onTap,
    this.compact = false,
  });

  final IconData icon;
  final int count;
  final String label;
  final String caption;
  final Color color;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.xs),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? AppSpacing.xs : AppSpacing.sm,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xs),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(height: 4),
              Text(
                count > 0 ? '$count' : '0',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                textAlign: TextAlign.center,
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
    );
  }
}

class _SearchField extends StatefulWidget {
  const _SearchField({
    required this.value,
    required this.onChanged,
    required this.onSubmitted,
    this.hintText = 'Search internet providers',
  });

  final String value;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final String hintText;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );

  @override
  void didUpdateWidget(covariant _SearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.text != widget.value) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Material(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            elevation: 1,
            shadowColor: scheme.shadow.withValues(alpha: 0.08),
            child: TextField(
              key: const ValueKey('provider-search'),
              controller: _controller,
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: widget.hintText,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _controller.clear();
                          widget.onChanged('');
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  borderSide: BorderSide(color: scheme.outlineVariant),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  borderSide: BorderSide(color: scheme.primary, width: 1.6),
                ),
                filled: true,
                fillColor: scheme.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 17),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        IconButton.filledTonal(
          tooltip: 'Search filters',
          onPressed: () => widget.onSubmitted(_controller.text),
          icon: const Icon(Icons.tune_rounded),
          style: IconButton.styleFrom(
            minimumSize: const Size(AppSizes.tapTarget, AppSizes.tapTarget),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.eyebrow,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String eyebrow;
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.primary,
                  letterSpacing: 1.0,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton.icon(
            onPressed: onAction,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward_rounded, size: 17),
            label: Text(actionLabel!),
          ),
      ],
    );
  }
}

class _ServiceGrid extends StatelessWidget {
  const _ServiceGrid({required this.onTap});

  final VoidCallback onTap;

  static const _services = <_ServiceData>[
    _ServiceData('Home fibre', Icons.home_work_outlined),
    _ServiceData('Fixed wireless', Icons.router_outlined),
    _ServiceData('Business', Icons.apartment_rounded),
    _ServiceData('Setup & repair', Icons.handyman_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 900 ? 4 : 2;
    return GridView.builder(
      itemCount: _services.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisExtent: 102,
        mainAxisSpacing: AppSpacing.sm,
        crossAxisSpacing: AppSpacing.sm,
      ),
      itemBuilder: (context, index) =>
          _ServiceTile(data: _services[index], onTap: onTap),
    );
  }
}

class _ServiceData {
  const _ServiceData(this.label, this.icon);

  final String label;
  final IconData icon;
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.data, required this.onTap});

  final _ServiceData data;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.xs),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xs),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: [
              Icon(data.icon, color: scheme.primary, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  data.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoveragePanel extends StatelessWidget {
  const _CoveragePanel({required this.onExplore});

  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = AppStatusColors.of(context);
    final theme = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 760;

    return Container(
      padding: EdgeInsets.all(wide ? 16 : 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.place_outlined, color: status.info),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      'BEFORE YOU CHOOSE',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Find providers near you.',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Choose a county and compare local providers before you commit.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                OutlinedButton.icon(
                  onPressed: onExplore,
                  icon: const Icon(Icons.location_searching_rounded, size: 18),
                  label: const Text('Browse providers'),
                ),
              ],
            ),
          ),
          if (wide) ...[
            const SizedBox(width: AppSpacing.xl),
            Expanded(
              flex: 2,
              child: _CoverageIllustration(
                primary: scheme.primary,
                surface: scheme.surface,
                accent: scheme.secondary,
                outline: scheme.outlineVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CoverageIllustration extends StatelessWidget {
  const _CoverageIllustration({
    required this.primary,
    required this.surface,
    required this.accent,
    required this.outline,
  });

  final Color primary;
  final Color surface;
  final Color accent;
  final Color outline;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 150,
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (var i = 2; i >= 0; i--)
            Container(
              width: 105 + i * 35,
              height: 82 + i * 24,
              decoration: BoxDecoration(
                color: surface.withValues(alpha: 0.45 - i * 0.08),
                borderRadius: BorderRadius.circular(30 + i * 7),
                border: Border.all(color: outline.withValues(alpha: 0.55)),
              ),
            ),
          Transform.translate(
            offset: const Offset(28, 0),
            child: Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                color: surface,
                shape: BoxShape.circle,
                border: Border.all(color: outline),
                boxShadow: [
                  BoxShadow(
                    color: primary.withValues(alpha: 0.16),
                    blurRadius: 18,
                    offset: const Offset(0, 9),
                  ),
                ],
              ),
              child: Icon(Icons.wifi_rounded, size: 37, color: primary),
            ),
          ),
          Positioned(
            bottom: 8,
            left: 36,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
            ),
          ),
        ],
      ),
    );
  }
}

/// Horizontal sequence of provider boxes shown right after the first card.
class _ProviderSequence extends StatelessWidget {
  const _ProviderSequence({required this.cards, required this.onOpen});

  final List<EntityCardData> cards;
  final ValueChanged<EntityCardData> onOpen;

  static const double _cardWidth = 300;

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 340,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(width: AppSpacing.md),
              SizedBox(
                width: _cardWidth,
                child: EntityCard(
                  data: cards[i],
                  onTap: () => onOpen(cards[i]),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FeaturedProviders extends ConsumerWidget {
  const _FeaturedProviders({
    required this.desktop,
    required this.onExplore,
    required this.onOpenIsp,
    required this.county,
    this.query = '',
  });

  final bool desktop;
  final VoidCallback onExplore;
  final ValueChanged<IspCard> onOpenIsp;
  final String? county;
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final normalized = query.trim();
    final result = normalized.isEmpty
        ? ref.watch(featuredIspsProvider(county))
        : ref.watch(searchIspsProvider(normalized));
    final theme = Theme.of(context);
    void retry() {
      if (normalized.isEmpty) {
        ref.invalidate(featuredIspsProvider(county));
      } else {
        ref.invalidate(searchIspsProvider(normalized));
      }
    }

    return result.when(
      loading: () => Column(
        children: [
          for (var i = 0; i < 2; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.sm),
            const EntityCardSkeleton(),
          ],
        ],
      ),
      error: (_, _) => _DiscoveryMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Providers are temporarily unavailable',
        body: 'Check your connection and try again.',
        action: 'Try again',
        onAction: retry,
      ),
      data: (snapshot) {
        final cards = snapshot.cards;
        final visibleCards = normalized.isEmpty ? cards.take(4) : cards;
        if (cards.isEmpty) {
          return _DiscoveryMessage(
            icon: Icons.travel_explore_outlined,
            title: normalized.isEmpty
                ? 'No providers to show yet'
                : 'No providers match that search',
            body: normalized.isEmpty
                ? 'Try exploring another area or check back soon.'
                : 'Try a provider name, town, or county.',
            action: 'Refresh',
            onAction: retry,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (snapshot.isStale) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: AppStatusColors.of(context).warningContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.wifi_off_rounded,
                      size: 18,
                      color: AppStatusColors.of(context).onWarningContainer,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'You’re offline. Showing recently saved providers.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppStatusColors.of(context).onWarningContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            if (desktop)
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  for (final card in visibleCards)
                    SizedBox(
                      width: 420,
                      child: EntityCard(
                        data: card.toEntityCard(),
                        onTap: () => onOpenIsp(card),
                      ),
                    ),
                ],
              )
            else ...[
              EntityCard(
                data: visibleCards.first.toEntityCard(),
                onTap: () => onOpenIsp(visibleCards.first),
              ),
              if (visibleCards.length > 1) ...[
                const SizedBox(height: AppSpacing.md),
                _ProviderSequence(
                  cards: [
                    for (final card in visibleCards.skip(1))
                      card.toEntityCard(),
                  ],
                  onOpen: (entity) {
                    final match = visibleCards
                        .skip(1)
                        .where((c) => c.name == entity.title)
                        .firstOrNull;
                    if (match != null) {
                      onOpenIsp(match);
                    } else {
                      onExplore();
                    }
                  },
                ),
              ],
            ],
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onExplore,
                icon: const Icon(Icons.arrow_forward_rounded),
                label: const Text('Explore the provider directory'),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DiscoveryMessage extends StatelessWidget {
  const _DiscoveryMessage({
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
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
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
          const SizedBox(width: AppSpacing.sm),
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

class _TrustStrip extends StatelessWidget {
  const _TrustStrip();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        children: [
          Icon(Icons.shield_outlined, color: scheme.primary, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Clear next steps. No surprise commitments.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AppFooter extends StatelessWidget {
  const _AppFooter();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Divider(color: scheme.outlineVariant.withValues(alpha: 0.4)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const BrandMark(size: 22),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Ispilo',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Copyright © 2026 LesharkTechnologies. All rights reserved.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Better connectivity, closer to home.',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExploreDashboard extends ConsumerStatefulWidget {
  const _ExploreDashboard({
    required this.search,
    required this.query,
    required this.county,
    required this.onAreaTap,
    required this.onSearchChanged,
    required this.onSearchSubmitted,
    required this.onOpenIsp,
    required this.onOpenTechnician,
  });

  final String search;
  final String query;
  final String? county;
  final VoidCallback onAreaTap;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onSearchSubmitted;
  final ValueChanged<IspCard> onOpenIsp;
  final ValueChanged<TechnicianDirectoryCard> onOpenTechnician;

  @override
  ConsumerState<_ExploreDashboard> createState() => _ExploreDashboardState();
}

class _ExploreDashboardState extends ConsumerState<_ExploreDashboard> {
  int _directory = 0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final query = widget.query.trim();
    final showTechnicians = _directory == 1;
    final showJobs = _directory == 2;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            MediaQuery.sizeOf(context).width >= 600
                ? AppSpacing.screenTablet
                : AppSpacing.screen,
            20,
            MediaQuery.sizeOf(context).width >= 600
                ? AppSpacing.screenTablet
                : AppSpacing.screen,
            120,
          ),
          sliver: SliverList.list(
            children: [
              Text('Explore', style: Theme.of(context).textTheme.headlineLarge),
              const SizedBox(height: AppSpacing.xs),
              Text(
                showTechnicians
                    ? 'Find independent technicians for installation and service work.'
                    : showJobs
                    ? 'Browse open service requests from customers.'
                    : 'Browse internet providers available through Ispilo.',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: Alignment.centerLeft,
                child: _AreaSelector(
                  county: widget.county,
                  onTap: widget.onAreaTap,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  ChoiceChip(
                    avatar: const Icon(Icons.wifi_rounded, size: 17),
                    label: const Text('Internet'),
                    selected: _directory == 0,
                    onSelected: (_) => setState(() => _directory = 0),
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.handyman_outlined, size: 17),
                    label: const Text('Technicians'),
                    selected: _directory == 1,
                    onSelected: (_) => setState(() => _directory = 1),
                  ),
                  ChoiceChip(
                    avatar: const Icon(Icons.work_outline_rounded, size: 17),
                    label: const Text('Job listings'),
                    selected: _directory == 2,
                    onSelected: (_) => setState(() => _directory = 2),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              _SearchField(
                value: widget.search,
                onChanged: widget.onSearchChanged,
                onSubmitted: widget.onSearchSubmitted,
                hintText: showTechnicians
                    ? 'Search technicians, skills, or towns'
                    : showJobs
                    ? 'Search job types or areas'
                    : 'Search internet providers',
              ),
              const SizedBox(height: AppSpacing.xl),
              _SectionHeading(
                eyebrow: 'PUBLIC DIRECTORY',
                title: showTechnicians
                    ? 'Technicians'
                    : showJobs
                    ? 'Open job listings'
                    : 'Internet providers',
              ),
              const SizedBox(height: AppSpacing.md),
              if (showTechnicians)
                _FeaturedTechnicians(
                  desktop: wide,
                  county: widget.county,
                  query: query,
                  onOpen: widget.onOpenTechnician,
                )
              else if (showJobs)
                _FeaturedJobs(
                  desktop: wide,
                  county: widget.county,
                  query: query,
                )
              else
                _FeaturedProviders(
                  desktop: wide,
                  onExplore: () => context.push('/marketplace?kind=isp'),
                  onOpenIsp: widget.onOpenIsp,
                  query: query,
                  county: widget.county,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FeaturedTechnicians extends ConsumerWidget {
  const _FeaturedTechnicians({
    required this.desktop,
    required this.county,
    required this.query,
    required this.onOpen,
  });

  final bool desktop;
  final String? county;
  final String query;
  final ValueChanged<TechnicianDirectoryCard> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final term = query.trim();
    final results = term.isEmpty
        ? ref.watch(technicianDirectoryProvider(county))
        : ref.watch(technicianSearchProvider(term));
    return results.when(
      loading: () => const Column(
        children: [
          EntityCardSkeleton(),
          SizedBox(height: AppSpacing.md),
          EntityCardSkeleton(),
        ],
      ),
      error: (_, _) => _DiscoveryMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Technicians are temporarily unavailable',
        body: 'Check your connection and try again.',
        action: 'Try again',
        onAction: () {
          if (term.isEmpty) {
            ref.invalidate(technicianDirectoryProvider(county));
          } else {
            ref.invalidate(technicianSearchProvider(term));
          }
        },
      ),
      data: (technicians) {
        if (technicians.isEmpty) {
          return _DiscoveryMessage(
            icon: Icons.handyman_outlined,
            title: term.isEmpty
                ? 'No technicians to show yet'
                : 'No technicians match that search',
            body: 'Try a skill, provider name, town, or county.',
            action: 'Refresh',
            onAction: () {
              if (term.isEmpty) {
                ref.invalidate(technicianDirectoryProvider(county));
              } else {
                ref.invalidate(technicianSearchProvider(term));
              }
            },
          );
        }

        final visible = term.isEmpty ? technicians.take(6) : technicians;
        if (desktop) {
          return Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              for (final technician in visible)
                SizedBox(
                  width: 420,
                  child: EntityCard(
                    data: technician.toEntityCard(),
                    onTap: () => onOpen(technician),
                  ),
                ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EntityCard(
              data: visible.first.toEntityCard(),
              onTap: () => onOpen(visible.first),
            ),
            if (visible.length > 1) ...[
              const SizedBox(height: AppSpacing.md),
              _ProviderSequence(
                cards: [
                  for (final technician in visible.skip(1))
                    technician.toEntityCard(),
                ],
                onOpen: (entity) {
                  final match = visible
                      .skip(1)
                      .where((t) => t.name == entity.title)
                      .firstOrNull;
                  if (match != null) {
                    onOpen(match);
                  } else {
                    context.push('/marketplace?kind=technician');
                  }
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

class _FeaturedJobs extends ConsumerWidget {
  const _FeaturedJobs({
    required this.desktop,
    required this.county,
    required this.query,
  });

  final bool desktop;
  final String? county;
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs = ref.watch(publicJobCardsProvider(county));
    final term = query.toLowerCase();
    return jobs.when(
      loading: () => const Column(
        children: [
          EntityCardSkeleton(),
          SizedBox(height: AppSpacing.md),
          EntityCardSkeleton(),
        ],
      ),
      error: (_, _) => _DiscoveryMessage(
        icon: Icons.cloud_off_outlined,
        title: 'Job listings are temporarily unavailable',
        body: 'Check your connection and try again.',
        action: 'Try again',
        onAction: () => ref.invalidate(publicJobCardsProvider(county)),
      ),
      data: (items) {
        final filtered = items
            .where(
              (job) =>
                  job.status == 'open' &&
                  job.status.toLowerCase() != 'completed',
            )
            .where((job) {
              if (term.isEmpty) return true;
              return <String>[
                job.title,
                job.serviceType,
                job.description,
                job.county,
                job.town,
              ].any((value) => value.toLowerCase().contains(term));
            })
            .toList(growable: false);
        if (filtered.isEmpty) {
          return _DiscoveryMessage(
            icon: Icons.work_off_outlined,
            title: term.isEmpty
                ? 'No open jobs to show'
                : 'No jobs match that search',
            body: term.isEmpty
                ? 'New service requests will appear here when customers need help.'
                : 'Try a service type, town, or county.',
            action: 'Refresh',
            onAction: () => ref.invalidate(publicJobCardsProvider(county)),
          );
        }
        final visible = term.isEmpty ? filtered.take(6) : filtered;
        if (desktop) {
          return Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              for (final job in visible)
                SizedBox(width: 440, child: _PublicJobCard(job: job)),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PublicJobCard(
              job: visible.first,
              onTap: () => showModalBottomSheet<void>(
                context: context,
                useSafeArea: true,
                showDragHandle: true,
                constraints: const BoxConstraints(maxWidth: 600),
                builder: (context) => _PublicJobQuickView(job: visible.first),
              ),
            ),
            if (visible.length > 1) ...[
              const SizedBox(height: AppSpacing.md),
              _JobSequence(
                jobs: visible.skip(1).toList(growable: false),
                onOpen: (_) => context.push('/marketplace?kind=jobs'),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _PublicJobCard extends StatelessWidget {
  const _PublicJobCard({required this.job, this.onTap});

  final PublicJobCard job;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final location = <String>{
      job.town,
      job.county,
    }.where((value) => value.isNotEmpty).join(', ');
    final amount = job.budget > 0
        ? NumberFormat.currency(
            locale: 'en',
            symbol: '${job.currency} ',
            decimalDigits: job.budget.roundToDouble() == job.budget ? 0 : 2,
          ).format(job.budget)
        : 'Budget not specified';

    return SharpBlock(
      padding: const EdgeInsets.all(AppSpacing.lg),
      onTap:
          onTap ??
          () => showModalBottomSheet<void>(
            context: context,
            useSafeArea: true,
            showDragHandle: true,
            constraints: const BoxConstraints(maxWidth: 600),
            builder: (context) => _PublicJobQuickView(job: job),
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
            icon: Icons.phone_outlined,
            label: job.displayContact,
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

/// Horizontal sequence of open job boxes shown right after the first card.
class _JobSequence extends StatelessWidget {
  const _JobSequence({required this.jobs, required this.onOpen});

  final List<PublicJobCard> jobs;
  final ValueChanged<PublicJobCard> onOpen;

  static const double _cardWidth = 340;

  @override
  Widget build(BuildContext context) {
    if (jobs.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 380,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < jobs.length; i++) ...[
              if (i > 0) const SizedBox(width: AppSpacing.md),
              SizedBox(
                width: _cardWidth,
                child: _PublicJobCard(
                  job: jobs[i],
                  onTap: () => onOpen(jobs[i]),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PublicJobQuickView extends StatelessWidget {
  const _PublicJobQuickView({required this.job});

  final PublicJobCard job;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final amount = job.budget > 0
        ? NumberFormat.currency(
            locale: 'en',
            symbol: '${job.currency} ',
            decimalDigits: job.budget.roundToDouble() == job.budget ? 0 : 2,
          ).format(job.budget)
        : 'Budget not specified';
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
            if (job.town.isNotEmpty || job.county.isNotEmpty)
              _ListingMetaLine(
                icon: Icons.place_outlined,
                label: <String>{
                  job.town,
                  job.county,
                }.where((value) => value.isNotEmpty).join(', '),
              ),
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
            FilledButton.icon(
              onPressed: () => context.push('/sign-in'),
              icon: const Icon(Icons.lock_open_rounded),
              label: const Text('Provider sign in to send offer'),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: () =>
                  shareJobLink(context, job.id, serviceType: job.title),
              icon: const Icon(Icons.share_rounded, size: 18),
              label: const Text('Share job link via WhatsApp / SMS'),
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

class _InboxDestination extends ConsumerWidget {
  const _InboxDestination({required this.onExplore});

  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(hasSessionProvider);
    return session.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.xxl),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (_, _) => _GuestDestination(
        title: 'Your conversations',
        subtitle:
            'Messages with providers will live here, attached to a request.',
        icon: Icons.forum_outlined,
        action: 'Sign in to view inbox',
      ),
      data: (hasSession) {
        if (!hasSession) {
          return _GuestDestination(
            title: 'Your conversations',
            subtitle: 'Messages with providers will live here, attached to a request.',
            icon: Icons.forum_outlined,
            action: 'Sign in to view inbox',
          );
        }

        final profile = ref.watch(currentProfileProvider).asData?.value;
        final isTech = profile?.role.toLowerCase() == 'technician';

        return _ActiveInboxView(isTechnician: isTech, onExplore: onExplore);
      },
    );
  }
}

class _ActiveInboxView extends ConsumerWidget {
  const _ActiveInboxView({required this.isTechnician, required this.onExplore});

  final bool isTechnician;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width >= 600
        ? AppSpacing.screenTablet
        : AppSpacing.screen;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(horizontal, 24, horizontal, 120),
          sliver: SliverList.list(
            children: [
              Text('Inbox & Chats', style: theme.textTheme.headlineMedium),
              const SizedBox(height: AppSpacing.xs),
              Text(
                isTechnician
                    ? 'Messages with customers attached to your assigned work orders.'
                    : 'Real-time conversation threads with your internet providers and technicians.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              if (isTechnician)
                _TechnicianInboxList(onExplore: onExplore)
              else
                _CustomerInboxList(onExplore: onExplore),
            ],
          ),
        ),
      ],
    );
  }
}

class _CustomerInboxList extends ConsumerWidget {
  const _CustomerInboxList({required this.onExplore});

  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requestsResult = ref.watch(customerRequestsProvider);
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return requestsResult.when(
      loading: () => const Column(
        children: [
          SkeletonBox(height: 80, radius: AppRadius.lg),
          SizedBox(height: AppSpacing.md),
          SkeletonBox(height: 80, radius: AppRadius.lg),
        ],
      ),
      error: (_, _) => Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Row(
          children: [
            const Expanded(
              child: Text('Unable to load conversations. Check your network.'),
            ),
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => ref.invalidate(customerRequestsProvider),
            ),
          ],
        ),
      ),
      data: (requests) {
        if (requests.isEmpty) {
          return _EmptyInbox(isTechnician: false, onExplore: onExplore);
        }

        return Column(
          children: [
            for (final job in requests)
              Container(
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: SoftSurface.cardDecoration(
                  context,
                  radius: AppRadius.lg,
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.sm,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: scheme.primaryContainer,
                    foregroundColor: scheme.onPrimaryContainer,
                    child: const Icon(Icons.forum_outlined, size: 22),
                  ),
                  title: Text(
                    job.serviceType,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 3),
                      Text(
                        job.town.isNotEmpty
                            ? '${job.statusLabel} · ${job.town}'
                            : job.statusLabel,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(
                    '/jobs/${Uri.encodeComponent(job.id)}/chat?role=customer',
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _TechnicianInboxList extends ConsumerWidget {
  const _TechnicianInboxList({required this.onExplore});

  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobsResult = ref.watch(technicianMyJobsProvider(null));
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    return jobsResult.when(
      loading: () => const Column(
        children: [
          SkeletonBox(height: 80, radius: AppRadius.lg),
          SizedBox(height: AppSpacing.md),
          SkeletonBox(height: 80, radius: AppRadius.lg),
        ],
      ),
      error: (_, _) => Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Row(
          children: [
            const Expanded(
              child: Text('Unable to load conversations. Check your network.'),
            ),
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => ref.invalidate(technicianMyJobsProvider(null)),
            ),
          ],
        ),
      ),
      data: (jobs) {
        if (jobs.isEmpty) {
          return _EmptyInbox(isTechnician: true, onExplore: onExplore);
        }

        return Column(
          children: [
            for (final job in jobs)
              Container(
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: SoftSurface.cardDecoration(
                  context,
                  radius: AppRadius.lg,
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.sm,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: scheme.primaryContainer,
                    foregroundColor: scheme.onPrimaryContainer,
                    child: const Icon(Icons.forum_outlined, size: 22),
                  ),
                  title: Text(
                    job.serviceType,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    job.town.isNotEmpty
                        ? '${job.statusLabel} · ${job.town}'
                        : job.statusLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(
                    '/jobs/${Uri.encodeComponent(job.id)}/chat?role=technician',
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _EmptyInbox extends StatelessWidget {
  const _EmptyInbox({required this.isTechnician, required this.onExplore});

  final bool isTechnician;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xxl),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(Icons.forum_outlined, size: 44, color: scheme.onSurfaceVariant),
          const SizedBox(height: AppSpacing.md),
          Text('No active conversations', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            isTechnician
                ? 'When customers assign you or contact you regarding a job, conversation threads will appear here.'
                : 'When you submit an installation request or inquire with a provider, you can chat with them directly here.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton.icon(
            onPressed: isTechnician
                ? () => context.push('/technician')
                : onExplore,
            icon: Icon(
              isTechnician
                  ? Icons.travel_explore_outlined
                  : Icons.search_rounded,
            ),
            label: Text(
              isTechnician ? 'Check available jobs' : 'Explore providers',
            ),
          ),
        ],
      ),
    );
  }
}

class _GuestDestination extends StatelessWidget {
  const _GuestDestination({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.action,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: scheme.shadow.withValues(alpha: 0.08),
                      blurRadius: 24,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Icon(icon, color: scheme.onPrimaryContainer, size: 34),
              ),
              const SizedBox(height: AppSpacing.xl),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton.icon(
                onPressed: () => context.push('/sign-in'),
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text(action),
              ),
              const SizedBox(height: AppSpacing.md),
              TextButton(
                onPressed: () => context.push('/settings'),
                child: const Text('Browse settings'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileDestination extends StatelessWidget {
  const _ProfileDestination({required this.onSettings});

  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => ProfileScreen(onSettings: onSettings);
}

class _DestinationData {
  const _DestinationData(this.label, this.icon);

  final String label;
  final IconData icon;
}

class _FloatingNavigation extends StatelessWidget {
  const _FloatingNavigation({
    required this.destinations,
    required this.selected,
    required this.onSelect,
  });

  final List<_DestinationData> destinations;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
        decoration: SoftSurface.cardDecoration(
          context,
          radius: AppRadius.pill,
          color: Theme.of(context).brightness == Brightness.dark
              ? scheme.surfaceContainerHigh
              : scheme.surface,
        ),
        child: Row(
          children: [
            for (var i = 0; i < destinations.length; i++)
              Expanded(
                child: _NavItem(
                  data: destinations[i],
                  selected: selected == i,
                  compact: MediaQuery.sizeOf(context).width < 370,
                  onTap: () => onSelect(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DesktopNavigation extends StatelessWidget {
  const _DesktopNavigation({
    required this.destinations,
    required this.selected,
    required this.onSelect,
    required this.onSettings,
  });

  final List<_DestinationData> destinations;
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Container(
      width: 236,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(right: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 25, 18, 28),
            child: Row(
              children: [
                const BrandMark(size: 42),
                const SizedBox(width: AppSpacing.md),
                Text('Ispilo', style: theme.textTheme.titleLarge),
              ],
            ),
          ),
          for (var i = 0; i < destinations.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              child: _NavItem(
                data: destinations[i],
                selected: selected == i,
                desktop: true,
                onTap: () => onSelect(i),
              ),
            ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 18),
            child: _NavItem(
              data: const _DestinationData('Settings', Icons.settings_outlined),
              selected: false,
              desktop: true,
              onTap: onSettings,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.data,
    required this.selected,
    required this.onTap,
    this.desktop = false,
    this.compact = false,
  });

  final _DestinationData data;
  final bool selected;
  final VoidCallback onTap;
  final bool desktop;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final foreground = selected ? scheme.primary : scheme.onSurfaceVariant;

    return Semantics(
      selected: selected,
      button: true,
      label: data.label,
      child: Tooltip(
        message: data.label,
        child: Material(
          color: selected
              ? scheme.primaryContainer
              : scheme.surface.withValues(alpha: 0),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: SizedBox(
              height: desktop ? 48 : 58,
              child: desktop
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Icon(data.icon, color: foreground, size: 21),
                          const SizedBox(width: AppSpacing.md),
                          Text(
                            data.label,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: selected
                                  ? scheme.onPrimaryContainer
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(data.icon, color: foreground, size: 21),
                        if (!compact || selected) ...[
                          const SizedBox(height: 2),
                          Text(
                            data.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: foreground,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
