import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/security/url_allowlist.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';
import '../auth/providers.dart';
import '../auth/widgets/guest_browse_overlay.dart';
import '../media/widgets/secure_media_image.dart';
import 'data/mall_models.dart';
import 'mall_product_detail_screen.dart';
import 'mall_shop_chat_screen.dart';
import 'providers.dart';
import 'widgets/mall_responsive_frame.dart';
import 'widgets/mall_shop_location_card.dart';

/// Customer-facing Individual Shop Storefront.
/// Accessible from any shop card or product detail screen across ISPilo Mall.
class MallShopStorefrontScreen extends ConsumerStatefulWidget {
  const MallShopStorefrontScreen({
    super.key,
    required this.shopSlug,
    this.shopName = '',
  });

  final String shopSlug;
  final String shopName;

  @override
  ConsumerState<MallShopStorefrontScreen> createState() =>
      _MallShopStorefrontScreenState();
}

class _MallShopStorefrontScreenState
    extends ConsumerState<MallShopStorefrontScreen> {
  String? _selectedShelfId;
  bool _following = false;
  final _shopSearchCtrl = TextEditingController();
  String _shopSearch = '';
  bool _inStockOnly = false;

  @override
  void dispose() {
    _shopSearchCtrl.dispose();
    super.dispose();
  }

  String get _shopRoute => '/mall/shop/${Uri.encodeComponent(widget.shopSlug)}';
  String get _publicShopUrl => 'https://ispilo.co.ke$_shopRoute';

  Future<void> _copyShopLink() async {
    await Clipboard.setData(ClipboardData(text: _publicShopUrl));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Store link copied: $_publicShopUrl')),
    );
  }

  Future<void> _followShop() async {
    final allowed = await requireSignedIn(
      context,
      ref,
      next: _shopRoute,
      reason: 'Sign in to follow this shop and return to its storefront.',
    );
    if (!allowed || !mounted) return;
    setState(() => _following = true);
    try {
      await ref.read(mallRepositoryProvider).followShop(widget.shopSlug);
      ref.invalidate(mallShopStorefrontProvider(widget.shopSlug));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Following shop! New arrivals will appear in your feed.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not follow shop: $e')));
      }
    } finally {
      if (mounted) setState(() => _following = false);
    }
  }

  Future<void> _addToCart(MallListingSummary item) async {
    final allowed = await requireSignedIn(
      context,
      ref,
      next: '/mall/listing/${Uri.encodeComponent(item.id)}',
      reason: 'Sign in to add this product to your cart and return to it.',
    );
    if (!allowed || !mounted) return;
    try {
      await ref.read(mallRepositoryProvider).addToCart(listingId: item.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Added "${item.title}" to cart')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not add to cart: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final storefrontAsync = ref.watch(
      mallShopStorefrontProvider(widget.shopSlug),
    );
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final signedIn = ref.watch(hasSessionProvider).asData?.value ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.shopName.isNotEmpty ? widget.shopName : 'Shop Storefront',
        ),
        actions: [
          IconButton(
            tooltip: 'Copy public store link',
            icon: const Icon(Icons.share_outlined),
            onPressed: _copyShopLink,
          ),
          IconButton(
            tooltip: 'Refresh shop',
            icon: const Icon(Icons.refresh),
            onPressed: () =>
                ref.invalidate(mallShopStorefrontProvider(widget.shopSlug)),
          ),
        ],
      ),
      body: MallResponsiveFrame(
        maxWidth: 1240,
        child: storefrontAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.storefront_outlined, size: 42),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Could not load this shop right now.',
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton(
                    onPressed: () => ref.invalidate(
                      mallShopStorefrontProvider(widget.shopSlug),
                    ),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
          data: (sf) {
            final shop = sf.shop;
            final shelfProductsAsync = _selectedShelfId == null
                ? null
                : ref.watch(
                    mallShopProductsByShelfProvider((
                      shopSlug: widget.shopSlug,
                      shelfId: _selectedShelfId,
                    )),
                  );
            final rawProducts = _selectedShelfId == null
                ? sf.products
                : (shelfProductsAsync?.asData?.value ?? sf.products);
            final products = rawProducts.where((p) {
              if (_inStockOnly && p.quantity <= 0) return false;
              if (_shopSearch.isNotEmpty) {
                final q = _shopSearch;
                return p.title.toLowerCase().contains(q) ||
                    p.brandName.toLowerCase().contains(q) ||
                    p.description.toLowerCase().contains(q);
              }
              return true;
            }).toList();
            final loadingShelf =
                _selectedShelfId != null &&
                shelfProductsAsync?.isLoading == true;
            return RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(mallShopStorefrontProvider(widget.shopSlug));
                if (_selectedShelfId != null) {
                  ref.invalidate(
                    mallShopProductsByShelfProvider((
                      shopSlug: widget.shopSlug,
                      shelfId: _selectedShelfId,
                    )),
                  );
                }
                await ref.read(
                  mallShopStorefrontProvider(widget.shopSlug).future,
                );
              },
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  // Shop Hero Banner
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          scheme.primaryContainer,
                          scheme.secondaryContainer,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Builder(
                              builder: (context) {
                                final rawLogo = shop.logoUrl.isNotEmpty
                                    ? shop.logoUrl
                                    : shop.ownerAvatarUrl;
                                final logoUri = UrlAllowlist.parse(rawLogo);
                                final initial = shop.name.isNotEmpty
                                    ? shop.name[0].toUpperCase()
                                    : 'S';
                                return CircleAvatar(
                                  radius: 26,
                                  backgroundColor: scheme.primary,
                                  foregroundColor: scheme.onPrimary,
                                  child: logoUri == null
                                      ? Text(
                                          initial,
                                          style: theme.textTheme.titleLarge
                                              ?.copyWith(
                                                color: scheme.onPrimary,
                                                fontWeight: FontWeight.w800,
                                              ),
                                        )
                                      : SecureMediaAvatar(
                                          url: logoUri.toString(),
                                          radius: 26,
                                          fallback: Text(
                                            initial,
                                            style: theme.textTheme.titleLarge
                                                ?.copyWith(
                                                  color: scheme.onPrimary,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                        ),
                                );
                              },
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    shop.name,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    '${shop.shopType.toUpperCase()} · ${shop.followerCount} followers · ★ ${shop.averageRating.toStringAsFixed(1)} (${shop.reviewCount})',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (shop.description.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            shop.description,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        if (signedIn)
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              FilledButton.icon(
                                onPressed: _following ? null : _followShop,
                                icon: const Icon(
                                  Icons.person_add_alt_1,
                                  size: 18,
                                ),
                                label: const Text('Follow Shop'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final allowed = await requireSignedIn(
                                    context,
                                    ref,
                                    next: _shopRoute,
                                    reason: 'Sign in to chat with this seller and return to the shop.',
                                  );
                                  if (!allowed || !context.mounted) return;
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => MallShopChatScreen(
                                        shopSlug: widget.shopSlug,
                                        shopName: shop.name,
                                        referencedListing: products.isNotEmpty
                                            ? products.first
                                            : null,
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(
                                  Icons.chat_bubble_outline,
                                  size: 18,
                                ),
                                label: const Text('Chat with Seller'),
                              ),
                            ],
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm,
                              vertical: AppSpacing.xs,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surface.withValues(alpha: 0.78),
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.visibility_outlined,
                                  size: 16,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Flexible(
                                  child: Text(
                                    'Read-only shop view · Sign in to follow or chat',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurface,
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

                  // Shop Physical Location (flutter_map + External Maps)
                  if (shop.hasCoordinates ||
                      shop.addressText.isNotEmpty ||
                      shop.countyName.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.lg),
                    MallShopLocationCard(shop: shop),
                  ],

                  // Shop Shelves Filter Chips
                  if (sf.shelves.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.lg),
                    Text('Shop Shelves', style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      height: 38,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(
                              right: AppSpacing.xs,
                            ),
                            child: ChoiceChip(
                              label: const Text('All Shelves'),
                              selected: _selectedShelfId == null,
                              onSelected: (_) =>
                                  setState(() => _selectedShelfId = null),
                            ),
                          ),
                          for (final shelf in sf.shelves)
                            Padding(
                              padding: const EdgeInsets.only(
                                right: AppSpacing.xs,
                              ),
                              child: ChoiceChip(
                                label: Text(shelf.title),
                                selected: _selectedShelfId == shelf.id,
                                onSelected: (_) =>
                                    setState(() => _selectedShelfId = shelf.id),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],

                  // Shop Products Grid
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Shop Products (${products.length})',
                        style: theme.textTheme.titleMedium,
                      ),
                      if (sf.planStatus?.maxVisibleProducts == 3)
                        const Chip(
                          label: Text('Free Tier · 3 items'),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: 200,
                          maxWidth: 340,
                        ),
                        child: TextField(
                          controller: _shopSearchCtrl,
                          onChanged: (v) => setState(
                            () => _shopSearch = v.trim().toLowerCase(),
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Search in ${sf.shop.name}...',
                            prefixIcon: const Icon(Icons.search_rounded, size: 18),
                            suffixIcon: _shopSearch.isNotEmpty
                                ? IconButton(
                                    onPressed: () {
                                      _shopSearchCtrl.clear();
                                      setState(() => _shopSearch = '');
                                    },
                                    icon: const Icon(Icons.close_rounded, size: 18),
                                  )
                                : null,
                          ),
                        ),
                      ),
                      FilterChip(
                        label: const Text('In Stock Only'),
                        selected: _inStockOnly,
                        onSelected: (v) => setState(() => _inStockOnly = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (loadingShelf)
                    const Padding(
                      padding: EdgeInsets.only(bottom: AppSpacing.sm),
                      child: LinearProgressIndicator(),
                    ),
                  if (products.isEmpty)
                    SoftSurface(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        _selectedShelfId != null
                            ? 'No products on this shelf yet.'
                            : 'This shop has not published products yet.',
                      ),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 162,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            childAspectRatio: 0.67,
                          ),
                      itemCount: products.length,
                      itemBuilder: (context, index) {
                        final item = products[index];
                        return _StorefrontProductTile(
                          item: item,
                          onTap: () {
                            if (signedIn) {
                              ref
                                  .read(mallRepositoryProvider)
                                  .recordListingClick(item.id);
                            }
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => MallProductDetailScreen(
                                  initialListing: item,
                                ),
                              ),
                            );
                          },
                          onAddToCart: signedIn ? () => _addToCart(item) : null,
                        );
                      },
                    ),

                  // Related Stores
                  if (sf.relatedStores.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xl),
                    Text(
                      'Related Stores Selling Similar Gear',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      height: 92,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: sf.relatedStores.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(width: AppSpacing.sm),
                        itemBuilder: (context, idx) {
                          final rel = sf.relatedStores[idx];
                          return InkWell(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => MallShopStorefrontScreen(
                                    shopSlug: rel.slug,
                                    shopName: rel.name,
                                  ),
                                ),
                              );
                            },
                            child: SizedBox(
                              width: 190,
                              child: SoftSurface(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      rel.name,
                                      style: theme.textTheme.titleSmall,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      'Visit store →',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(color: scheme.primary),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],

                  // Verified Shop Reviews
                  if (sf.reviews.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xl),
                    Text(
                      'Verified Customer Reviews (${sf.reviews.length})',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (final rev in sf.reviews)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: SoftSurface(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '★' * rev.rating + '☆' * (5 - rev.rating),
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: Colors.amber.shade700,
                                    ),
                                  ),
                                  Text(
                                    'Delivery ${rev.onTimeDeliveryScore}/5 · Quality ${rev.qualityScore}/5',
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ],
                              ),
                              if (rev.comment.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  rev.comment,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _StorefrontProductTile extends StatelessWidget {
  const _StorefrontProductTile({
    required this.item,
    required this.onTap,
    this.onAddToCart,
  });

  final MallListingSummary item;
  final VoidCallback onTap;
  final VoidCallback? onAddToCart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final discount = item.discountPercent;

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: SoftSurface(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Container(
                    width: double.infinity,
                    height: double.infinity,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: item.primaryImageUrl.isNotEmpty
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            child: SecureMediaImage(
                              url: item.primaryImageUrl,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: double.infinity,
                            ),
                          )
                        : Center(
                            child: Icon(
                              Icons.router_outlined,
                              size: 40,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                  ),
                  if (discount != null)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.deepOrange,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '-$discount%',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              item.formattedPrice,
              style: theme.textTheme.titleSmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (item.formattedCompareAtPrice != null)
              Text(
                item.formattedCompareAtPrice!,
                style: theme.textTheme.labelSmall?.copyWith(
                  decoration: TextDecoration.lineThrough,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  Icons.visibility_outlined,
                  size: 12,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 3),
                Text('${item.clicksCount}', style: theme.textTheme.labelSmall),
                const Spacer(),
                if (onAddToCart != null)
                  InkWell(
                    onTap: onAddToCart,
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '+ Cart',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
