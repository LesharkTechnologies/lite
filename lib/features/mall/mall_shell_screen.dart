import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/connectivity_service.dart';
import '../../core/utils/external_url_opener.dart';
import '../../core/utils/live_refresh_timer.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/theme_mode_toggle_button.dart';
import '../auth/providers.dart';
import '../auth/widgets/guest_browse_overlay.dart';
import '../media/widgets/secure_media_image.dart';
import 'data/mall_models.dart';
import 'mall_buyer_hub_screen.dart';
import 'mall_product_detail_screen.dart';
import 'mall_seller_studio_screen.dart';
import 'mall_shop_storefront_screen.dart';
import 'providers.dart';
import 'widgets/mall_responsive_frame.dart';
import 'widgets/mall_story_rings_rail.dart';

/// Marketplace entry shell for ISPilo Mall.
///
/// Shows system-wide product rails:
/// - 24h Product Stories (circular rings)
/// - Sponsored Flash Deals
/// - Recently Uploaded (newest across all shops)
/// - Highest Views (most popular across all shops)
/// - Verified Shops & Official Stores (tappable to enter each shop)
/// - Random Products from Random Sellers (Just-for-You grid)
class MallShellScreen extends ConsumerStatefulWidget {
  const MallShellScreen({super.key});

  @override
  ConsumerState<MallShellScreen> createState() => _MallShellScreenState();
}

class _MallShellScreenState extends ConsumerState<MallShellScreen>
    with WidgetsBindingObserver {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _countyCtrl = TextEditingController();
  final TextEditingController _townCtrl = TextEditingController();
  Timer? _autoRefreshTimer;
  String _selectedSort = 'randomized';
  String? _selectedParentCategoryId;
  String? _selectedSubCategoryId;
  String _randomSeed = DateTime.now().millisecondsSinceEpoch.toString();
  MallSearchResult? _searchResult;
  List<MallSearchSuggestion> _suggestions = const [];
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _autoRefreshTimer = startLiveRefreshTimer(const Duration(seconds: 60), () {
      if (!mounted) return;
      unawaited(_refreshAll());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_refreshAll());
    }
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _searchCtrl.dispose();
    _countyCtrl.dispose();
    _townCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSuggestions(String query) async {
    if (query.trim().length < 2) {
      if (mounted && _suggestions.isNotEmpty) {
        setState(() => _suggestions = const []);
      }
      return;
    }
    try {
      final items = await ref.read(mallRepositoryProvider).suggestSearch(query);
      if (mounted) {
        setState(() => _suggestions = items);
      }
    } catch (_) {}
  }

  Future<void> _runSearch([String? overrideQuery]) async {
    final q = (overrideQuery ?? _searchCtrl.text).trim();
    final county = _countyCtrl.text.trim();
    final town = _townCtrl.text.trim();
    final activeCategoryId =
        _selectedSubCategoryId ?? _selectedParentCategoryId;
    if (q.isEmpty &&
        county.isEmpty &&
        town.isEmpty &&
        activeCategoryId == null &&
        _selectedSort == 'randomized') {
      setState(() {
        _searchResult = null;
        _suggestions = const [];
      });
      return;
    }
    setState(() {
      _searching = true;
      _suggestions = const [];
    });
    try {
      final result = await ref
          .read(mallRepositoryProvider)
          .searchListings(
            query: q,
            categoryId: activeCategoryId,
            countyCode: county,
            townCode: town,
            sort: _selectedSort,
            randomSeed: _randomSeed,
          );
      if (mounted) {
        setState(() => _searchResult = result);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Search temporarily unavailable.')),
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _refreshAll() async {
    setState(() {
      _randomSeed = DateTime.now().millisecondsSinceEpoch.toString();
      _searchResult = null;
    });
    ref.invalidate(mallDiscoveryProvider);
    await ref.read(mallDiscoveryProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(mallEnabledProvider);
    if (!enabled) {
      return Scaffold(
        appBar: AppBar(title: const Text('ISPilo Mall')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: SoftSurface(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.storefront_outlined, size: 48),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'ISPilo Mall is currently disabled in this build.',
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Rebuild without --dart-define=ENABLE_MALL=false to enable the Mall marketplace.',
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    ref.listen<int>(connectivityStateProvider.select((s) => s.recoveryTick), (
      prev,
      next,
    ) {
      if (prev != null && next != prev && mounted) {
        unawaited(_refreshAll());
      }
    });
    final discovery = ref.watch(mallDiscoveryProvider);
    final signedIn = ref.watch(hasSessionProvider).asData?.value ?? false;
    final myAccount = signedIn
        ? ref.watch(mallMyAccountProvider).asData?.value
        : null;
    final isSeller = myAccount?.isSeller == true;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ISPilo Mall'),
        actions: [
          if (signedIn) ...[
            IconButton(
              tooltip: 'My Cart',
              icon: const Icon(Icons.shopping_cart_outlined),
              onPressed: () async {
                final allowed = await requireSignedIn(
                  context,
                  ref,
                  next: '/mall',
                  reason:
                      'Sign in to open your Mall cart and return to the Mall.',
                );
                if (!allowed || !context.mounted) return;
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const MallBuyerHubScreen(initialTab: 0),
                  ),
                );
              },
            ),
            IconButton(
              tooltip: 'Orders, Wishlist & Calculator',
              icon: const Icon(Icons.dashboard_customize_outlined),
              onPressed: () async {
                final allowed = await requireSignedIn(
                  context,
                  ref,
                  next: '/mall',
                  reason: 'Sign in to open your orders and wishlist and return to the Mall.',
                );
                if (!allowed || !context.mounted) return;
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const MallBuyerHubScreen(initialTab: 1),
                  ),
                );
              },
            ),
            TextButton.icon(
              onPressed: () async {
                final allowed = await requireSignedIn(
                  context,
                  ref,
                  next: '/mall',
                  reason: 'Sign in to manage your shop and return to the Mall.',
                );
                if (!allowed || !context.mounted) return;
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        MallSellerStudioScreen(initialTab: isSeller ? 0 : 1),
                  ),
                );
              },
              icon: Icon(
                isSeller ? Icons.store_outlined : Icons.add_business_outlined,
                size: 18,
              ),
              label: const Text('My Shop'),
            ),
          ] else
            TextButton.icon(
              onPressed: () => requireSignedIn(
                context,
                ref,
                next: '/mall',
                reason: 'Sign in to save products, add to cart, follow shops, and chat with sellers.',
              ),
              icon: const Icon(Icons.login_rounded, size: 18),
              label: const Text('Sign in'),
            ),
          IconButton(
            tooltip: 'Refresh live deals',
            icon: const Icon(Icons.refresh),
            onPressed: _refreshAll,
          ),
          const ThemeModeToggleButton(),
        ],
      ),
      body: MallResponsiveFrame(
        maxWidth: 1280,
        child: Column(
          children: [
            _SearchHeader(
              controller: _searchCtrl,
              countyController: _countyCtrl,
              townController: _townCtrl,
              selectedSort: _selectedSort,
              searching: _searching,
              suggestions: _suggestions,
              onChanged: _loadSuggestions,
              onSuggestionTap: (s) {
                _searchCtrl.text = s.title;
                _runSearch(s.title);
              },
              onSubmit: _runSearch,
              onSortChanged: (sort) {
                setState(() {
                  _selectedSort = sort;
                  if (sort == 'randomized') {
                    _randomSeed = DateTime.now().millisecondsSinceEpoch
                        .toString();
                  }
                });
                _runSearch();
              },
            ),
            if (!signedIn) const _MallGuestReadOnlyBanner(),
            Expanded(
              child: discovery.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xxl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_outlined, size: 40),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Unable to reach ISPilo Mall right now.',
                          style: Theme.of(context).textTheme.titleSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        FilledButton(
                          onPressed: _refreshAll,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (snapshot) => RefreshIndicator(
                  onRefresh: _refreshAll,
                  child: _MallMarketplaceBody(
                    snapshot: snapshot,
                    searchResult: _searchResult,
                    signedIn: signedIn,
                    selectedParentCategoryId: _selectedParentCategoryId,
                    selectedSubCategoryId: _selectedSubCategoryId,
                    onCategorySelected: (parentId, subId) {
                      setState(() {
                        _selectedParentCategoryId = parentId;
                        _selectedSubCategoryId = subId;
                      });
                      _runSearch();
                    },
                    onOpenListing: (item) {
                      if (signedIn) {
                        ref
                            .read(mallRepositoryProvider)
                            .recordListingClick(item.id);
                      }
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              MallProductDetailScreen(initialListing: item),
                        ),
                      );
                    },
                    onOpenShop: (slug, name) {
                      if (slug.isEmpty) return;
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => MallShopStorefrontScreen(
                            shopSlug: slug,
                            shopName: name,
                          ),
                        ),
                      );
                    },
                    onAddToCart: (item) async {
                      final allowed = await requireSignedIn(
                        context,
                        ref,
                        next: '/mall/listing/${Uri.encodeComponent(item.id)}',
                        reason: 'Sign in to add this product to your cart and return to it.',
                      );
                      if (!allowed || !context.mounted) return;
                      try {
                        await ref
                            .read(mallRepositoryProvider)
                            .addToCart(listingId: item.id);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Added "${item.title}" to cart'),
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Could not add to cart: $e'),
                            ),
                          );
                        }
                      }
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MallGuestReadOnlyBanner extends ConsumerWidget {
  const _MallGuestReadOnlyBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      color: scheme.primaryContainer.withValues(alpha: 0.45),
      child: Row(
        children: [
          Icon(Icons.visibility_outlined, size: 18, color: scheme.primary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Browsing products read-only as a guest. Sign in to save, chat, follow, or buy.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: () => requireSignedIn(
              context,
              ref,
              next: '/mall',
              reason: 'Sign in to save products, add to cart, follow shops, and chat with sellers.',
            ),
            child: const Text('Sign in'),
          ),
        ],
      ),
    );
  }
}

class _SearchHeader extends StatelessWidget {
  const _SearchHeader({
    required this.controller,
    required this.countyController,
    required this.townController,
    required this.selectedSort,
    required this.searching,
    required this.suggestions,
    required this.onChanged,
    required this.onSuggestionTap,
    required this.onSubmit,
    required this.onSortChanged,
  });

  final TextEditingController controller;
  final TextEditingController countyController;
  final TextEditingController townController;
  final String selectedSort;
  final bool searching;
  final List<MallSearchSuggestion> suggestions;
  final ValueChanged<String> onChanged;
  final ValueChanged<MallSearchSuggestion> onSuggestionTap;
  final VoidCallback onSubmit;
  final ValueChanged<String> onSortChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerLow,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Column(
        children: [
          TextField(
            controller: controller,
            textInputAction: TextInputAction.search,
            onChanged: onChanged,
            onSubmitted: (_) => onSubmit(),
            decoration: InputDecoration(
              filled: true,
              fillColor: scheme.surface,
              hintText:
                  'Search on ISPilo Mall — routers, ONUs, fiber, shops...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : IconButton(
                      icon: const Icon(Icons.arrow_forward),
                      onPressed: onSubmit,
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              isDense: true,
            ),
          ),
          if (suggestions.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            SoftSurface(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final s in suggestions.take(5))
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.search, size: 18),
                      title: Text(
                        s.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        s.shopName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Text(s.formattedPrice),
                      onTap: () => onSuggestionTap(s),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: countyController,
                  onSubmitted: (_) => onSubmit(),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: scheme.surface,
                    hintText: 'County (e.g. Nairobi)',
                    prefixIcon: const Icon(Icons.location_city, size: 18),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: TextField(
                  controller: townController,
                  onSubmitted: (_) => onSubmit(),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: scheme.surface,
                    hintText: 'Town (e.g. Ruiru)',
                    prefixIcon: const Icon(Icons.place_outlined, size: 18),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final entry in const [
                  ('randomized', 'Random Picks'),
                  ('newest', 'Recently Uploaded'),
                  ('popularity', 'Highest Views'),
                  ('price_asc', 'Lowest Price'),
                  ('price_desc', 'Highest Price'),
                  ('brand_new_first', 'Brand New'),
                  ('refurbished_first', 'Refurbished'),
                  ('second_hand_first', 'Second Hand'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: ChoiceChip(
                      label: Text(entry.$2),
                      selected: selectedSort == entry.$1,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => onSortChanged(entry.$1),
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

class _MallMarketplaceBody extends ConsumerWidget {
  const _MallMarketplaceBody({
    required this.snapshot,
    required this.searchResult,
    required this.signedIn,
    required this.selectedParentCategoryId,
    required this.selectedSubCategoryId,
    required this.onCategorySelected,
    required this.onOpenListing,
    required this.onOpenShop,
    required this.onAddToCart,
  });

  final MallDiscoverySnapshot snapshot;
  final MallSearchResult? searchResult;
  final bool signedIn;
  final String? selectedParentCategoryId;
  final String? selectedSubCategoryId;
  final void Function(String? parentId, String? subId) onCategorySelected;
  final ValueChanged<MallListingSummary> onOpenListing;
  final void Function(String slug, String name) onOpenShop;
  final ValueChanged<MallListingSummary> onAddToCart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final scheme = theme.colorScheme;
    final randomListings = searchResult?.listings ?? snapshot.listings;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        // 1. 24-hour product stories
        if (snapshot.stories.isNotEmpty) ...[
          Text('24h Product Stories', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          MallStoryRingsRail(
            stories: snapshot.stories,
            listings: randomListings,
            onOpenListing: onOpenListing,
          ),
          const SizedBox(height: AppSpacing.lg),
        ],

        // 2. Sponsored Flash Deals Banner Strip
        if (snapshot.sponsored.isNotEmpty) ...[
          _MallSectionHeader(
            title: 'Flash Deals & Sponsored',
            badge: 'SPONSORED',
            bannerColor: Colors.deepOrange,
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 112,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: snapshot.sponsored.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
              itemBuilder: (context, index) {
                final sp = snapshot.sponsored[index];
                return _SponsorshipImpressionTracker(
                  ad: sp,
                  signedIn: signedIn,
                  child: SizedBox(
                    width: 260,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      onTap: () async {
                        if (signedIn && sp.id.isNotEmpty) {
                          await ref
                              .read(mallRepositoryProvider)
                              .recordSponsorshipClick(sp.id);
                        }
                        final destination = sp.targetUrl.trim();
                        final uri = Uri.tryParse(destination);
                        if (destination.isNotEmpty && uri?.scheme == 'https') {
                          await openExternalShareUrl(destination);
                          return;
                        }
                        if (destination.startsWith('/')) {
                          if (context.mounted) {
                            final router = GoRouter.maybeOf(context);
                            if (router != null) {
                              router.push(destination);
                            } else {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const MallShellScreen(),
                                ),
                              );
                            }
                          }
                          return;
                        }
                        if (sp.targetType == 'listing' &&
                            sp.targetId.isNotEmpty) {
                          try {
                            if (signedIn) {
                              await ref
                                  .read(mallRepositoryProvider)
                                  .recordListingClick(sp.targetId);
                            }
                            final detail = await ref
                                .read(mallRepositoryProvider)
                                .fetchListingDetail(sp.targetId);
                            if (context.mounted) {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => MallProductDetailScreen(
                                    initialListing: detail.listing,
                                  ),
                                ),
                              );
                            }
                          } catch (_) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'This promoted product is unavailable.',
                                  ),
                                ),
                              );
                            }
                          }
                          return;
                        }
                        if (sp.targetType == 'shop' && sp.targetId.isNotEmpty) {
                          MallShopSummary? shop;
                          for (final candidate in snapshot.shops) {
                            if (candidate.id == sp.targetId ||
                                candidate.slug == sp.targetId) {
                              shop = candidate;
                              break;
                            }
                          }
                          if (shop == null) {
                            try {
                              final fresh = await ref
                                  .read(mallRepositoryProvider)
                                  .fetchDiscovery();
                              for (final candidate in fresh.shops) {
                                if (candidate.id == sp.targetId ||
                                    candidate.slug == sp.targetId) {
                                  shop = candidate;
                                  break;
                                }
                              }
                            } catch (_) {}
                          }
                          if (!context.mounted) return;
                          if (shop != null) {
                            final matchedShop = shop;
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => MallShopStorefrontScreen(
                                  shopSlug: matchedShop.slug,
                                  shopName: matchedShop.name,
                                ),
                              ),
                            );
                          } else if (!RegExp(r'^[0-9a-fA-F-]{36}$')
                              .hasMatch(sp.targetId)) {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => MallShopStorefrontScreen(
                                  shopSlug: sp.targetId,
                                  shopName: sp.headline,
                                ),
                              ),
                            );
                          } else {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'This promoted shop is unavailable.',
                                ),
                              ),
                            );
                          }
                          return;
                        }
                        if (context.mounted) {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const MallShellScreen(),
                            ),
                          );
                        }
                      },
                      child: SoftSurface(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.deepOrange.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'SPONSORED DEAL',
                                style: textTheme.labelSmall?.copyWith(
                                  color: Colors.deepOrange,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              sp.headline,
                              style: textTheme.titleSmall,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Row(
                              children: [
                                const Icon(Icons.open_in_new_rounded, size: 14),
                                const SizedBox(width: 4),
                                Text(
                                  sp.targetType == 'listing'
                                      ? 'View product & message seller'
                                      : 'View shop',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w700,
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
              },
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],

        // 3. Recently Uploaded across the whole system
        if (searchResult == null && snapshot.recentlyUploaded.isNotEmpty) ...[
          const _MallSectionHeader(
            title: 'Recently Uploaded',
            badge: 'NEW ARRIVALS',
            bannerColor: Colors.teal,
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 204,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: snapshot.recentlyUploaded.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final item = snapshot.recentlyUploaded[idx];
                return SizedBox(
                  width: 136,
                  child: _MallProductCard(
                    item: item,
                    onTap: () => onOpenListing(item),
                    onShopTap: () => onOpenShop(item.shopSlug, item.shopName),
                    onAddToCart: signedIn ? () => onAddToCart(item) : null,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],

        // 4. Highest Views / Most Popular across the whole system
        if (searchResult == null && snapshot.mostViewed.isNotEmpty) ...[
          const _MallSectionHeader(
            title: 'Highest Views & Trending',
            badge: 'POPULAR',
            bannerColor: Colors.indigo,
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 204,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: snapshot.mostViewed.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final item = snapshot.mostViewed[idx];
                return SizedBox(
                  width: 136,
                  child: _MallProductCard(
                    item: item,
                    highlightViews: true,
                    onTap: () => onOpenListing(item),
                    onShopTap: () => onOpenShop(item.shopSlug, item.shopName),
                    onAddToCart: signedIn ? () => onAddToCart(item) : null,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],

        // 5. Verified Shops & Official Stores (tap to enter each shop)
        if (snapshot.shops.isNotEmpty) ...[
          Text(
            'Official Stores & Verified Shops',
            style: textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 118,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: snapshot.shops.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, index) {
                final shop = snapshot.shops[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  onTap: () => onOpenShop(shop.slug, shop.name),
                  child: SizedBox(
                    width: 215,
                    child: SoftSurface(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: scheme.primaryContainer,
                                child: Text(
                                  shop.name.isNotEmpty
                                      ? shop.name[0].toUpperCase()
                                      : 'S',
                                  style: textTheme.labelLarge,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  shop.name,
                                  style: textTheme.titleSmall,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            shop.description.isEmpty
                                ? '${shop.shopType.toUpperCase()} · Tap to enter shop'
                                : shop.description,
                            style: textTheme.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '★ ${shop.averageRating.toStringAsFixed(1)} · ${shop.totalListings} items',
                                  style: textTheme.labelSmall,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Visit →',
                                style: textTheme.labelSmall?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],

        // 6. Hierarchical Categories & Sub-branches (Fibre, Wireless, Cabling...)
        if (snapshot.categories.isNotEmpty) ...[
          Text('Shop by Category & Sub-branch', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Builder(
            builder: (_) {
              final roots = snapshot.categories
                  .where((c) => c.isRoot)
                  .toList(growable: false);
              final children = selectedParentCategoryId == null
                  ? const <MallCategory>[]
                  : snapshot.categories
                        .where((c) => c.parentId == selectedParentCategoryId)
                        .toList(growable: false);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: selectedParentCategoryId == null,
                        onSelected: (_) => onCategorySelected(null, null),
                      ),
                      for (final cat in roots)
                        ChoiceChip(
                          label: Text(cat.name),
                          selected: selectedParentCategoryId == cat.id,
                          onSelected: (_) => onCategorySelected(cat.id, null),
                        ),
                    ],
                  ),
                  if (children.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        for (final sub in children)
                          FilterChip(
                            label: Text(sub.name),
                            selected: selectedSubCategoryId == sub.id,
                            visualDensity: VisualDensity.compact,
                            onSelected: (sel) => onCategorySelected(
                              selectedParentCategoryId,
                              sel ? sub.id : null,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.xl),
        ],

        // 7. Random Products from Random Sellers (Responsive Grid)
        _MallSectionHeader(
          title: searchResult != null
              ? 'Search Results (${searchResult!.total} via ${searchResult!.engine})'
              : 'Recommended & Random Picks from All Sellers',
          badge: 'JUST FOR YOU',
          bannerColor: scheme.primary,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (randomListings.isEmpty)
          const SoftSurface(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Text('No products found matching your filters yet.'),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 162,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.67,
            ),
            itemCount: randomListings.length,
            itemBuilder: (context, index) {
              final item = randomListings[index];
              return _MallProductCard(
                item: item,
                onTap: () => onOpenListing(item),
                onShopTap: () => onOpenShop(item.shopSlug, item.shopName),
                onAddToCart: signedIn ? () => onAddToCart(item) : null,
              );
            },
          ),
      ],
    );
  }
}

class _MallSectionHeader extends StatelessWidget {
  const _MallSectionHeader({
    required this.title,
    required this.badge,
    required this.bannerColor,
  });

  final String title;
  final String badge;
  final Color bannerColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: bannerColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border(left: BorderSide(color: bannerColor, width: 4)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: bannerColor,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badge,
              style: theme.textTheme.labelSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MallProductCard extends StatelessWidget {
  const _MallProductCard({
    required this.item,
    required this.onTap,
    required this.onShopTap,
    this.onAddToCart,
    this.highlightViews = false,
  });

  final MallListingSummary item;
  final VoidCallback onTap;
  final VoidCallback onShopTap;
  final VoidCallback? onAddToCart;
  final bool highlightViews;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final discount = item.discountPercent;
    final badgeText = item.sponsored
        ? 'AD'
        : (item.warrantyText.trim().isNotEmpty ? 'WARRANTY' : null);

    return Material(
      color: isDark ? scheme.surfaceContainerLow : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isDark
              ? scheme.outlineVariant.withValues(alpha: 0.4)
              : const Color(0xFFECEFF3),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Compact product image box with top-right circular "+" button
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    color: isDark
                        ? scheme.surfaceContainerHighest
                        : const Color(0xFFF8F9FB),
                    child: item.primaryImageUrl.isNotEmpty
                        ? SecureMediaImage(
                            url: item.primaryImageUrl,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                          )
                        : Center(
                            child: Icon(
                              Icons.router_outlined,
                              size: 32,
                              color: scheme.onSurfaceVariant.withValues(
                                alpha: 0.6,
                              ),
                            ),
                          ),
                  ),
                  if (badgeText != null)
                    Positioned(
                      top: 5,
                      left: 5,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: item.sponsored
                              ? Colors.deepOrange
                              : const Color(0xFFF2C94C),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            color: item.sponsored
                                ? Colors.white
                                : Colors.black87,
                            fontWeight: FontWeight.w800,
                            fontSize: 8.5,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                  // Circular quick-add "+" button (signed-in shoppers only)
                  if (onAddToCart != null)
                    Positioned(
                      top: 5,
                      right: 5,
                      child: Material(
                        color: isDark
                            ? Colors.black.withValues(alpha: 0.65)
                            : const Color(0xFF2B2B2B).withValues(alpha: 0.82),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: onAddToCart,
                          child: const SizedBox(
                            width: 24,
                            height: 24,
                            child: Icon(
                              Icons.add_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Tight, precise metadata stack
            Padding(
              padding: const EdgeInsets.fromLTRB(7, 6, 7, 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      height: 1.18,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  if (item.reviewsCount > 0) ...[
                    Row(
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 12,
                          color: Color(0xFFF5A623),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${item.averageRating.toStringAsFixed(1)} (${item.reviewsCount})',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 9.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    item.formattedPrice,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (item.formattedCompareAtPrice != null ||
                      discount != null) ...[
                    const SizedBox(height: 1),
                    Row(
                      children: [
                        if (item.formattedCompareAtPrice != null)
                          Flexible(
                            child: Text(
                              item.formattedCompareAtPrice!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9.5,
                                decoration: TextDecoration.lineThrough,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        if (discount != null) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1F8E43),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              '-$discount%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 8.5,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      MallShopProfileAvatar(
                        shopName: item.shopName.isNotEmpty
                            ? item.shopName
                            : 'Shop',
                        shopAvatarUrl: item.shopLogoUrl,
                        ownerAvatarUrl: item.shopOwnerAvatarUrl,
                        radius: 7.5,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: GestureDetector(
                          onTap: onShopTap,
                          child: Text(
                            item.shopName.isNotEmpty
                                ? item.shopName
                                : 'Verified Stall',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 9.5,
                              color: scheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      if (highlightViews) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.visibility_outlined,
                          size: 10,
                          color: Colors.indigo,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${item.clicksCount}',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: Colors.indigo,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SponsorshipImpressionTracker extends ConsumerStatefulWidget {
  const _SponsorshipImpressionTracker({
    required this.ad,
    required this.signedIn,
    required this.child,
  });

  final MallSponsoredItem ad;
  final bool signedIn;
  final Widget child;

  @override
  ConsumerState<_SponsorshipImpressionTracker> createState() =>
      _SponsorshipImpressionTrackerState();
}

class _SponsorshipImpressionTrackerState
    extends ConsumerState<_SponsorshipImpressionTracker> {
  bool _recorded = false;

  @override
  Widget build(BuildContext context) {
    if (!_recorded && widget.signedIn && widget.ad.id.isNotEmpty) {
      _recorded = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          ref
              .read(mallRepositoryProvider)
              .recordSponsorshipImpression(widget.ad.id),
        );
      });
    }
    return widget.child;
  }
}
