import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/ispilo_share_sheet.dart';
import '../../widgets/media_viewer_sheet.dart';
import '../../widgets/soft_surface.dart';
import '../auth/providers.dart';
import '../auth/widgets/guest_browse_overlay.dart';
import '../media/widgets/secure_media_image.dart';
import '../quotations/create_quotation_screen.dart';
import '../quotations/data/quotation_repository.dart';
import 'data/mall_models.dart';
import 'mall_shop_chat_screen.dart';
import 'mall_shop_storefront_screen.dart';
import 'providers.dart';
import 'widgets/mall_cached_video_player.dart';
import 'widgets/mall_price_trend_chart.dart';
import 'widgets/mall_responsive_frame.dart';
import 'widgets/mall_shop_location_card.dart';
import 'widgets/mall_story_rings_rail.dart';

/// Product detail view showing up to 6 images + 1 video slots, delivery mode,
/// warranty, shop summary, and competing multi-vendor prices.
class MallProductDetailScreen extends ConsumerStatefulWidget {
  const MallProductDetailScreen({super.key, required this.initialListing})
    : listingId = null;

  const MallProductDetailScreen.byId({super.key, required this.listingId})
    : initialListing = null;

  final MallListingSummary? initialListing;
  final String? listingId;

  @override
  ConsumerState<MallProductDetailScreen> createState() =>
      _MallProductDetailScreenState();
}

class _MallProductDetailScreenState
    extends ConsumerState<MallProductDetailScreen> {
  MallListingDetail? _detail;
  MallProductPriceHistory? _priceHistory;
  List<MallListingSummary> _peopleAlsoViewed = const [];
  List<MallListingSummary> _youMayAlsoLike = const [];
  int _galleryIndex = 0;
  int _selectedYear = DateTime.now().year;
  String _selectedCondition = 'all';
  bool _loadFailed = false;

  String get _listingId => widget.listingId ?? widget.initialListing!.id;

  String get _productRoute =>
      '/mall/listing/${Uri.encodeComponent(_listingId)}';

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _retryDetail() async {
    if (!mounted) return;
    setState(() => _loadFailed = false);
    await _loadDetail();
  }

  Future<void> _loadDetail() async {
    final repo = ref.read(mallRepositoryProvider);
    final listingId = _listingId;
    try {
      final results = await Future.wait<Object?>([
        repo.fetchListingDetail(listingId),
        repo
            .fetchPeopleAlsoViewed(listingId)
            .catchError((_) => const <MallListingSummary>[]),
        repo
            .fetchYouMayAlsoLike(listingId)
            .catchError((_) => const <MallListingSummary>[]),
      ]);
      final d = results[0] as MallListingDetail;
      final pav = results[1] as List<MallListingSummary>;
      final ymal = results[2] as List<MallListingSummary>;
      if (mounted) {
        ref.read(mallRecentlyViewedProvider.notifier).record(d.listing);
        setState(() {
          _detail = d;
          _peopleAlsoViewed = pav;
          _youMayAlsoLike = ymal;
          _loadFailed = false;
        });
      }
      final catId =
          d.listing.catalogueProductId ??
          widget.initialListing?.catalogueProductId;
      if (catId != null && catId.isNotEmpty) {
        await _loadPriceHistory(catId, _selectedYear, _selectedCondition);
      }
    } catch (_) {
      // Fallback to initialListing summary if detail endpoint is offline.
      try {
        final recs = await Future.wait<List<MallListingSummary>>([
          repo
              .fetchPeopleAlsoViewed(listingId)
              .catchError((_) => const <MallListingSummary>[]),
          repo
              .fetchYouMayAlsoLike(listingId)
              .catchError((_) => const <MallListingSummary>[]),
        ]);
        if (mounted) {
          setState(() {
            _peopleAlsoViewed = recs[0];
            _youMayAlsoLike = recs[1];
          });
        }
      } catch (_) {}
      if (mounted && _detail == null && widget.initialListing == null) {
        setState(() => _loadFailed = true);
      }
    }
  }

  Future<void> _loadPriceHistory(String catId, int year, String cond) async {
    try {
      final hist = await ref
          .read(mallRepositoryProvider)
          .fetchProductPriceHistory(
            catalogueProductId: catId,
            year: year,
            condition: cond,
          );
      if (mounted) {
        setState(() {
          _priceHistory = hist;
          _selectedYear = hist.year;
          _selectedCondition = hist.conditionTier;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final listing = _detail?.listing ?? widget.initialListing;
    final textTheme = Theme.of(context).textTheme;
    if (listing == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Product')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: _loadFailed
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off_outlined, size: 42),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'This product is unavailable right now.',
                        style: textTheme.titleSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FilledButton(
                        onPressed: _retryDetail,
                        child: const Text('Try again'),
                      ),
                    ],
                  )
                : const CircularProgressIndicator(),
          ),
        ),
      );
    }

    final signedIn = ref.watch(hasSessionProvider).asData?.value ?? false;
    final shop = _detail?.shop;
    final offers = _detail?.competingOffers ?? const <MallCompetingOffer>[];
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(listing.title),
        actions: [
          IconButton(
            tooltip: 'Share Product',
            icon: const Icon(Icons.share_outlined),
            onPressed: () {
              IspiloShareSheet.show(
                context,
                category: 'Product',
                title: listing.title,
                url: 'https://ispilo.co.ke/mall/listing/${Uri.encodeComponent(listing.id)}',
                subtitle: '${listing.formattedPrice}${listing.shopName.isNotEmpty ? ' · ${listing.shopName}' : ''}',
                badge: 'ISPILO MALL',
                inAppRoute: _productRoute,
                previewImageUrl: listing.primaryImageUrl.isNotEmpty
                    ? listing.primaryImageUrl
                    : null,
              );
            },
          ),
          if (signedIn) ...[
            IconButton(
              tooltip: 'Save to Wishlist',
              icon: const Icon(Icons.favorite_border),
              onPressed: () async {
                final allowed = await requireSignedIn(
                  context,
                  ref,
                  next: _productRoute,
                  reason: 'Sign in to save this product to your wishlist and return to it.',
                );
                if (!allowed) return;
                try {
                  await ref
                      .read(mallRepositoryProvider)
                      .addToWishlist(listing.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Saved to Wishlist (price-drop alerts active)',
                        ),
                      ),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Could not save product: $e')),
                    );
                  }
                }
              },
            ),
            if (listing.shopSlug.isNotEmpty)
              IconButton(
                tooltip: 'Ask Seller for Quotation',
                icon: const Icon(Icons.chat_bubble_outline),
                onPressed: () async {
                  final allowed = await requireSignedIn(
                    context,
                    ref,
                    next: _productRoute,
                    reason: 'Sign in to ask the seller about this product and return to it.',
                  );
                  if (!allowed) return;
                  try {
                    await ref
                        .read(mallRepositoryProvider)
                        .openShopChatAndRequestQuote(
                          shopSlug: listing.shopSlug,
                          listingId: listing.id,
                          productTitle: listing.title,
                        );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Quotation request sent to seller chat!',
                          ),
                        ),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Could not contact seller: $e')),
                      );
                    }
                  }
                },
              ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: signedIn
              ? FilledButton.icon(
                  onPressed: () async {
                    final allowed = await requireSignedIn(
                      context,
                      ref,
                      next: _productRoute,
                      reason: 'Sign in to add this product to your cart and return to it.',
                    );
                    if (!allowed) return;
                    try {
                      await ref
                          .read(mallRepositoryProvider)
                          .addToCart(listingId: listing.id, quantity: 1);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Added to your Mall cart'),
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Could not add to cart: $e')),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.add_shopping_cart),
                  label: Text('Add to Cart · ${listing.formattedPrice}'),
                )
              : OutlinedButton.icon(
                  onPressed: () => requireSignedIn(
                    context,
                    ref,
                    next: _productRoute,
                    reason: 'Sign in to save, chat, or buy this product and return to it.',
                  ),
                  icon: const Icon(Icons.lock_open_rounded),
                  label: Text(
                    'Read-only · Sign in to buy ${listing.formattedPrice}',
                  ),
                ),
        ),
      ),
      body: MallResponsiveFrame(
        maxWidth: 1020,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            if (!signedIn) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: scheme.primary.withValues(alpha: 0.18),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      size: 18,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Read-only product view. Explore specs, prices, shop, and reviews. Sign in to save, chat, or add to cart.',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            SoftSurface(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.photo_library_outlined, size: 18),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        'Gallery: ${listing.imageCount}/6 images · ${listing.videoCount}/1 video',
                        style: textTheme.labelMedium,
                      ),
                    ],
                  ),
                  Builder(
                    builder: (context) {
                      final galleryUrls = <String>[
                        for (final m in listing.media)
                          if (m.mediaKind != 'video' &&
                              m.mediaUrl.trim().isNotEmpty)
                            m.mediaUrl.trim(),
                      ];
                      if (galleryUrls.isEmpty &&
                          listing.primaryImageUrl.isNotEmpty) {
                        galleryUrls.add(listing.primaryImageUrl);
                      }
                      if (galleryUrls.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      final scheme = Theme.of(context).colorScheme;
                      return Column(
                        children: [
                          const SizedBox(height: AppSpacing.sm),
                          SizedBox(
                            height: 240,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              child: Stack(
                                children: [
                                  PageView.builder(
                                    itemCount: galleryUrls.length,
                                    onPageChanged: (idx) =>
                                        setState(() => _galleryIndex = idx),
                                    itemBuilder: (context, idx) {
                                      final url = galleryUrls[idx];
                                      return GestureDetector(
                                        onTap: () => MediaViewer.showPhoto(
                                          context,
                                          url: url,
                                          title: listing.title,
                                        ),
                                        child: SecureMediaImage(
                                          url: url,
                                          fit: BoxFit.cover,
                                          width: double.infinity,
                                          height: 240,
                                        ),
                                      );
                                    },
                                  ),
                                  if (listing.videoCount > 0)
                                    Positioned(
                                      top: 8,
                                      right: 8,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.65,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.videocam_outlined,
                                              size: 14,
                                              color: Colors.white,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              '${listing.videoCount} video',
                                              style: textTheme.labelSmall
                                                  ?.copyWith(
                                                    color: Colors.white,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          if (galleryUrls.length > 1) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                for (var i = 0; i < galleryUrls.length; i++)
                                  Container(
                                    width: i == _galleryIndex ? 16 : 6,
                                    height: 6,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: i == _galleryIndex
                                          ? scheme.primary
                                          : scheme.outlineVariant,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                  Builder(
                    builder: (context) {
                      String? videoUrl;
                      for (final m in listing.media) {
                        if (m.mediaKind == 'video' &&
                            m.mediaUrl.trim().isNotEmpty) {
                          videoUrl = m.mediaUrl.trim();
                          break;
                        }
                      }
                      if (videoUrl == null) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              const Icon(Icons.play_circle_outline, size: 18),
                              const SizedBox(width: AppSpacing.xs),
                              Text(
                                'Product Demo Video',
                                style: textTheme.labelMedium,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            child: SizedBox(
                              height: 220,
                              width: double.infinity,
                              child: ColoredBox(
                                color: Colors.black,
                                child: MallCachedVideoPlayer(
                                  url: videoUrl,
                                  showControls: true,
                                  looping: true,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(listing.title, style: textTheme.titleLarge),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Text(
                        listing.formattedPrice,
                        style: textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (listing.formattedCompareAtPrice != null) ...[
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          listing.formattedCompareAtPrice!,
                          style: textTheme.bodyMedium?.copyWith(
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      Chip(label: Text('Condition: ${listing.condition}')),
                      Chip(label: Text('Delivery: ${listing.deliveryLabel}')),
                      if (listing.warrantyText.isNotEmpty)
                        Chip(label: Text('Warranty: ${listing.warrantyText}')),
                      if (listing.quantity > 0 && listing.quantity <= 3)
                        Chip(
                          backgroundColor: scheme.errorContainer,
                          label: Text(
                            'Only ${listing.quantity} left!',
                            style: TextStyle(
                              color: scheme.onErrorContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      else if (listing.quantity <= 0)
                        Chip(
                          backgroundColor: scheme.errorContainer,
                          label: Text(
                            'Out of Stock',
                            style: TextStyle(
                              color: scheme.onErrorContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      if (listing.sponsored)
                        const Chip(label: Text('Sponsored')),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _BulkTiersCard(
              listingId: listing.id,
              basePriceMinor: listing.priceMinor,
            ),
            const SizedBox(height: AppSpacing.md),
            _ListingProofCard(listingId: listing.id),
            const SizedBox(height: AppSpacing.md),
            SoftSurface(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Specifications & Details', style: textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  for (final entry in <(String, String)>[
                    if (listing.brandName.trim().isNotEmpty)
                      ('Brand', listing.brandName.trim()),
                    if (listing.productSize.trim().isNotEmpty)
                      ('Model / Size', listing.productSize.trim()),
                    ('Condition', listing.condition),
                    if (listing.warrantyText.trim().isNotEmpty)
                      ('Warranty', listing.warrantyText.trim()),
                    ('Delivery', listing.deliveryLabel),
                    (
                      'Availability',
                      listing.quantity > 0
                          ? '${listing.quantity} in stock'
                          : 'Out of stock',
                    ),
                    if (listing.countyName.trim().isNotEmpty ||
                        listing.townName.trim().isNotEmpty)
                      (
                        'Location',
                        [listing.townName, listing.countyName]
                            .where((s) => s.trim().isNotEmpty)
                            .join(', '),
                      ),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 115,
                            child: Text(
                              entry.$1,
                              style: textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              entry.$2,
                              style: textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            SoftSurface(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Product Description & Specs',
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    children: [
                      if (listing.brandName.isNotEmpty)
                        Chip(label: Text('Brand: ${listing.brandName}')),
                      if (listing.productSize.isNotEmpty)
                        Chip(label: Text('Size: ${listing.productSize}')),
                      Chip(label: Text('Stock: ${listing.quantity} left')),
                      Chip(label: Text('Views: ${listing.clicksCount}')),
                      if (listing.countyName.isNotEmpty)
                        Chip(
                          label: Text(
                            listing.townName.isNotEmpty
                                ? '${listing.countyName} · ${listing.townName}'
                                : listing.countyName,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    listing.description.isEmpty
                        ? 'No description provided by seller.'
                        : listing.description,
                    style: textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            if (_priceHistory != null) ...[
              const SizedBox(height: AppSpacing.lg),
              MallPriceTrendChart(
                history: _priceHistory!,
                onYearChanged: (year) {
                  final catId = listing.catalogueProductId;
                  if (catId != null && catId.isNotEmpty) {
                    _loadPriceHistory(catId, year, _selectedCondition);
                  }
                },
                onConditionChanged: (cond) {
                  final catId = listing.catalogueProductId;
                  if (catId != null && catId.isNotEmpty) {
                    _loadPriceHistory(catId, _selectedYear, cond);
                  }
                },
              ),
            ],
            if (shop != null && shop.name.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              SoftSurface(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Seller Storefront', style: textTheme.titleMedium),
                        if (shop.slug.isNotEmpty)
                          TextButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => MallShopStorefrontScreen(
                                    shopSlug: shop.slug,
                                    shopName: shop.name,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.storefront_outlined,
                              size: 18,
                            ),
                            label: const Text('Visit Shop'),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        MallShopProfileAvatar(
                          shopName: shop.name,
                          shopAvatarUrl: shop.logoUrl,
                          ownerAvatarUrl: shop.ownerAvatarUrl,
                          radius: 20,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(shop.name, style: textTheme.titleSmall),
                              const SizedBox(height: 2),
                              Text(
                                '${shop.totalListings} products · ${shop.inStockListings} in stock · '
                                'Rating ${shop.averageRating.toStringAsFixed(1)} (${shop.reviewCount})',
                                style: textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (signedIn && shop.slug.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          FilledButton.icon(
                            onPressed: () async {
                              final allowed = await requireSignedIn(
                                context,
                                ref,
                                next: _productRoute,
                                reason: 'Sign in to chat with this seller and return to this product.',
                              );
                              if (!allowed || !context.mounted) return;
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => MallShopChatScreen(
                                    shopSlug: shop.slug,
                                    shopName: shop.name,
                                    referencedListing: listing,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.chat_bubble_outline),
                            label: const Text('Chat with Seller'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final allowed = await requireSignedIn(
                                context,
                                ref,
                                next: _productRoute,
                                reason: 'Sign in to negotiate a price with this seller.',
                              );
                              if (!allowed || !context.mounted) return;
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => MallShopChatScreen(
                                    shopSlug: shop.slug,
                                    shopName: shop.name,
                                    referencedListing: listing,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.local_offer_outlined),
                            label: const Text('Make Offer'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              final unitPrice = listing.priceMinor / 100.0;
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => CreateQuotationScreen(
                                    mallSellerName: shop.name.isNotEmpty
                                        ? shop.name
                                        : null,
                                    mallItems: [
                                      QuotationLineItem(
                                        name: listing.title,
                                        description: listing.description,
                                        quantity: 1,
                                        unitName: 'pcs',
                                        unitPrice: unitPrice,
                                        amount: unitPrice,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.receipt_long_outlined),
                            label: const Text('Add to Quotation'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SoftSurface(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: scheme.primaryContainer,
                      foregroundColor: scheme.onPrimaryContainer,
                      child: const Icon(Icons.handyman_outlined),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Need installation or setup?',
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Book a verified technician on Ispilo to install & configure ${listing.title}.',
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton.tonal(
                      onPressed: () => context.push(
                        '/requests/new?title=${Uri.encodeQueryComponent('Install ${listing.title}')}',
                      ),
                      child: const Text('Book Tech'),
                    ),
                  ],
                ),
              ),
              if (shop.hasCoordinates ||
                  shop.addressText.isNotEmpty ||
                  shop.countyName.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                MallShopLocationCard(shop: shop),
              ],
              if (shop.slug.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                _ShopDeliveryZonesCard(shopSlug: shop.slug),
              ],
            ],
            const SizedBox(height: AppSpacing.lg),
            _ListingQuestionsSection(
              listingId: listing.id,
              signedIn: signedIn,
              productRoute: _productRoute,
            ),
            if (offers.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Compare Prices from Other Sellers',
                style: textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final offer in offers)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: SoftSurface(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(offer.shopName, style: textTheme.titleSmall),
                              Text(
                                '${offer.condition} · ${offer.deliveryMode}',
                                style: textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        Text(
                          offer.formattedPrice,
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            if (_peopleAlsoViewed.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xl),
              Text('People Also Viewed', style: textTheme.titleMedium),
              const SizedBox(height: AppSpacing.sm),
              _RecommendationRail(
                items: _peopleAlsoViewed,
                onTap: (rec) {
                  if (signedIn) {
                    ref.read(mallRepositoryProvider).recordListingClick(rec.id);
                  }
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          MallProductDetailScreen(initialListing: rec),
                    ),
                  );
                },
              ),
            ],
            if (_youMayAlsoLike.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xl),
              Text('You May Also Like', style: textTheme.titleMedium),
              const SizedBox(height: AppSpacing.sm),
              _RecommendationRail(
                items: _youMayAlsoLike,
                onTap: (rec) {
                  if (signedIn) {
                    ref.read(mallRepositoryProvider).recordListingClick(rec.id);
                  }
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          MallProductDetailScreen(initialListing: rec),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RecommendationRail extends StatelessWidget {
  const _RecommendationRail({required this.items, required this.onTap});

  final List<MallListingSummary> items;
  final ValueChanged<MallListingSummary> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      height: 208,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (context, index) {
          final rec = items[index];
          return InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () => onTap(rec),
            child: SizedBox(
              width: 150,
              child: SoftSurface(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: rec.primaryImageUrl.isNotEmpty
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.sm,
                                ),
                                child: SecureMediaImage(
                                  url: rec.primaryImageUrl,
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: double.infinity,
                                ),
                              )
                            : Icon(
                                Icons.router_outlined,
                                size: 32,
                                color: scheme.onSurfaceVariant,
                              ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      rec.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      rec.formattedPrice,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: Colors.deepOrange.shade700,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _BulkTiersCard extends ConsumerWidget {
  const _BulkTiersCard({
    required this.listingId,
    required this.basePriceMinor,
  });

  final String listingId;
  final int basePriceMinor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tiersAsync = ref.watch(mallListingBulkTiersProvider(listingId));
    return tiersAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (tiers) {
        if (tiers.isEmpty) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        return SoftSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.layers_outlined, size: 18, color: scheme.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Wholesale / Bulk Pricing',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final t in tiers)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${t.minQty}+ pcs',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '${t.formattedUnitPrice} / pc',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (basePriceMinor > t.unitPriceMinor)
                            Text(
                              'Save ${(((basePriceMinor - t.unitPriceMinor) * 100) / basePriceMinor).round()}%',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.green.shade700,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ListingProofCard extends ConsumerWidget {
  const _ListingProofCard({required this.listingId});

  final String listingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proofAsync = ref.watch(mallListingProofProvider(listingId));
    return proofAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (proof) {
        if (!proof.isProofVerified &&
            proof.proofPhotoUrl.isEmpty &&
            proof.serialOrImei.isEmpty) {
          return const SizedBox.shrink();
        }
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        return SoftSurface(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: Colors.green.shade50,
                foregroundColor: Colors.green.shade700,
                child: const Icon(Icons.verified_user_outlined),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Verified Serial / Box Proof',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (proof.serialOrImei.isNotEmpty)
                      Text(
                        'Serial / IMEI: ${proof.serialOrImei}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (proof.proofPhotoUrl.isNotEmpty)
                GestureDetector(
                  onTap: () => MediaViewer.showPhoto(
                    context,
                    url: proof.proofPhotoUrl,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 52,
                      height: 52,
                      child: SecureMediaImage(
                        url: proof.proofPhotoUrl,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ShopDeliveryZonesCard extends ConsumerWidget {
  const _ShopDeliveryZonesCard({required this.shopSlug});

  final String shopSlug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zonesAsync = ref.watch(mallShopDeliveryZonesProvider(shopSlug));
    return zonesAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (zones) {
        if (zones.isEmpty) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        return SoftSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.local_shipping_outlined,
                    size: 18,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Delivery Fees & Pickup Stations',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final z in zones)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Icon(
                        z.isPickup
                            ? Icons.store_mall_directory_outlined
                            : Icons.pin_drop_outlined,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              z.zoneName,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (z.county.isNotEmpty || z.etaText.isNotEmpty)
                              Text(
                                [
                                  if (z.isPickup) 'Pickup Station',
                                  if (z.county.isNotEmpty) z.county,
                                  if (z.etaText.isNotEmpty) z.etaText,
                                ].join(' · '),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        z.formattedFee,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: z.feeMinor <= 0
                              ? Colors.green.shade700
                              : scheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _ListingQuestionsSection extends ConsumerStatefulWidget {
  const _ListingQuestionsSection({
    required this.listingId,
    required this.signedIn,
    required this.productRoute,
  });

  final String listingId;
  final bool signedIn;
  final String productRoute;

  @override
  ConsumerState<_ListingQuestionsSection> createState() =>
      _ListingQuestionsSectionState();
}

class _ListingQuestionsSectionState
    extends ConsumerState<_ListingQuestionsSection> {
  final _qCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _qCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitQuestion() async {
    final text = _qCtrl.text.trim();
    if (text.length < 4 || _submitting) return;
    if (!await requireSignedIn(
      context,
      ref,
      next: widget.productRoute,
      reason: 'Sign in to ask a question about this product.',
    )) {
      return;
    }
    setState(() => _submitting = true);
    try {
      await ref.read(mallRepositoryProvider).askListingQuestion(
            listingId: widget.listingId,
            askerName: 'Buyer',
            question: text,
          );
      _qCtrl.clear();
      ref.invalidate(mallListingQuestionsProvider(widget.listingId));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not post question: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final questionsAsync = ref.watch(
      mallListingQuestionsProvider(widget.listingId),
    );

    return SoftSurface(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.help_outline_rounded, size: 18, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                'Product Q&A',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _qCtrl,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Ask about warranty, specs, or compatibility...',
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              FilledButton(
                onPressed: _submitting ? null : _submitQuestion,
                child: Text(_submitting ? '...' : 'Ask'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          questionsAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => const Text('Could not load questions.'),
            data: (questions) {
              if (questions.isEmpty) {
                return Text(
                  'No questions yet. Be the first to ask the seller!',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                );
              }
              return Column(
                children: [
                  for (final q in questions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest.withValues(
                            alpha: 0.45,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Q: ${q.question}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            if (q.answer.trim().isNotEmpty)
                              Text(
                                'A: ${q.answer}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            else
                              Text(
                                'Awaiting seller answer',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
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
      ),
    );
  }
}
