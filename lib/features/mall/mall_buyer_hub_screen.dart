import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';
import '../media/media_repository.dart';
import '../media/widgets/secure_media_image.dart';
import '../quotations/create_quotation_screen.dart';
import '../quotations/data/quotation_repository.dart';
import 'data/mall_models.dart';
import 'mall_product_detail_screen.dart';
import 'mall_shop_chat_screen.dart';
import 'providers.dart';
import 'widgets/mall_responsive_frame.dart';
import 'widgets/mall_story_rings_rail.dart';

/// Unified Buyer Hub for ISPilo Mall covering all buyer-side live Go APIs:
/// - **Cart**: review cart items grouped by seller and share a cart in shop chat.
/// - **Wishlist & Following**: saved products + new arrivals from followed shops.
/// - **Looking For**: post "I'm looking for..." requests with instant matching suggestions.
/// - **Orders & Reviews**: delivery tracking timelines + verified reviews (with up to 3 photos).
/// - **Quotes & Calculator**: received seller quotations (PDF composer handoff) + price calculator.
class MallBuyerHubScreen extends ConsumerStatefulWidget {
  const MallBuyerHubScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  ConsumerState<MallBuyerHubScreen> createState() => _MallBuyerHubScreenState();
}

class _MallBuyerHubScreenState extends ConsumerState<MallBuyerHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 5,
      initialIndex: widget.initialTab.clamp(0, 4),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mall Buyer Hub'),
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabs: const [
            Tab(icon: Icon(Icons.shopping_cart_outlined), text: 'Cart'),
            Tab(
              icon: Icon(Icons.favorite_border),
              text: 'Wishlist & Following',
            ),
            Tab(icon: Icon(Icons.search_rounded), text: 'Looking For'),
            Tab(
              icon: Icon(Icons.local_shipping_outlined),
              text: 'Orders & Reviews',
            ),
            Tab(
              icon: Icon(Icons.calculate_outlined),
              text: 'Quotes & Calculator',
            ),
          ],
        ),
      ),
      body: MallResponsiveFrame(
        maxWidth: 1000,
        child: TabBarView(
          controller: _tabCtrl,
          children: const [
            _CartTab(),
            _WishlistFollowingTab(),
            _LookingForTab(),
            _OrdersReviewsTab(),
            _QuotesCalculatorTab(),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 1: Cart (share cart directly with a seller through shop chat)
// ---------------------------------------------------------------------------
class _CartTab extends ConsumerStatefulWidget {
  const _CartTab();

  @override
  ConsumerState<_CartTab> createState() => _CartTabState();
}

class _CartTabState extends ConsumerState<_CartTab> {
  List<MallCartItem> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await ref.read(mallRepositoryProvider).fetchCart();
      if (mounted) setState(() => _items = items);
    } catch (e) {
      if (mounted) setState(() => _error = 'Sign in to view your Mall cart.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remove(String listingId) async {
    try {
      await ref.read(mallRepositoryProvider).removeFromCart(listingId);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not remove item: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!),
            const SizedBox(height: AppSpacing.md),
            FilledButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_items.isEmpty) {
      return const Center(child: Text('Your Mall cart is empty.'));
    }

    final grouped = <String, List<MallCartItem>>{};
    for (final item in _items) {
      grouped.putIfAbsent(item.shopName, () => []).add(item);
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          for (final entry in grouped.entries) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: SoftSurface(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            entry.key.isNotEmpty ? entry.key : 'Mall Seller',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          formatMinorMoney(
                            entry.value.fold<int>(
                              0,
                              (acc, i) => acc + i.lineTotal,
                            ),
                            'KES',
                          ),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: Colors.deepOrange.shade700,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const Divider(),
                    for (final item in entry.value)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(item.title),
                        subtitle: Text(
                          '${item.quantity} × ${formatMinorMoney(item.priceMinor, item.currency)}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _remove(item.listingId),
                        ),
                      ),
                    const SizedBox(height: AppSpacing.xs),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () {
                          final slug = entry.key.toLowerCase().replaceAll(
                            RegExp(r'[^a-z0-9]+'),
                            '-',
                          );
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => MallShopChatScreen(
                                shopSlug: slug,
                                shopName: entry.key,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.chat_bubble_outline, size: 18),
                        label: const Text('Chat & Share Cart with Seller'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 2: Wishlist & Following Feed
// ---------------------------------------------------------------------------
class _WishlistFollowingTab extends ConsumerStatefulWidget {
  const _WishlistFollowingTab();

  @override
  ConsumerState<_WishlistFollowingTab> createState() =>
      _WishlistFollowingTabState();
}

class _WishlistFollowingTabState extends ConsumerState<_WishlistFollowingTab> {
  List<MallWishlistItem> _wishlist = const [];
  MallFollowingFeed _feed = const MallFollowingFeed();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(mallRepositoryProvider);
      final res = await Future.wait<Object?>([
        repo.fetchWishlist(),
        repo.fetchFollowingFeed(),
      ]);
      if (mounted) {
        setState(() {
          _wishlist = res[0] as List<MallWishlistItem>;
          _feed = res[1] as MallFollowingFeed;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Sign in to view your wishlist and followed shops.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _removeWishlist(String listingId) async {
    try {
      await ref.read(mallRepositoryProvider).removeFromWishlist(listingId);
      await _load();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!),
            const SizedBox(height: AppSpacing.md),
            FilledButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(
            'Wishlist (${_wishlist.length})',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_wishlist.isEmpty)
            const SoftSurface(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Text('No saved products yet.'),
            )
          else
            for (final w in _wishlist)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: SoftSurface(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: ListTile(
                    leading: w.coverMediaUrl.isNotEmpty
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: SecureMediaImage(
                                url: w.coverMediaUrl,
                                fit: BoxFit.cover,
                              ),
                            ),
                          )
                        : const Icon(Icons.favorite_outline),
                    title: Text(w.title),
                    subtitle: Text('${w.shopName} · ${w.formattedPrice}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _removeWishlist(w.listingId),
                    ),
                  ),
                ),
              ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Following Feed (${_feed.followedShopCount} shops)',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_feed.stories.isNotEmpty) ...[
            MallStoryRingsRail(
              stories: _feed.stories,
              listings: _feed.newArrivals,
              ringDiameter: 62,
              onOpenListing: (listing) {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        MallProductDetailScreen(initialListing: listing),
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (_feed.newArrivals.isEmpty)
            const SoftSurface(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Text(
                'Follow shops to see their latest product drops here.',
              ),
            )
          else
            for (final item in _feed.newArrivals)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: SoftSurface(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: ListTile(
                    leading: item.primaryImageUrl.isNotEmpty
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: SecureMediaImage(
                                url: item.primaryImageUrl,
                                fit: BoxFit.cover,
                              ),
                            ),
                          )
                        : const Icon(Icons.storefront_outlined),
                    title: Text(item.title),
                    subtitle: Text('${item.shopName} · ${item.formattedPrice}'),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              MallProductDetailScreen(initialListing: item),
                        ),
                      );
                    },
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 3: "I'm Looking For..." Buyer Requests + Instant Suggestions
// ---------------------------------------------------------------------------
class _LookingForTab extends ConsumerStatefulWidget {
  const _LookingForTab();

  @override
  ConsumerState<_LookingForTab> createState() => _LookingForTabState();
}

class _LookingForTabState extends ConsumerState<_LookingForTab> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _budgetCtrl = TextEditingController();
  List<MallBuyerRequest> _requests = const [];
  MallRequestSuggestions? _instantSuggestions;
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _budgetCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await ref.read(mallRepositoryProvider).fetchMyRequests();
      if (mounted) setState(() => _requests = items);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    final title = _titleCtrl.text.trim();
    if (title.length < 3) return;
    final locations =
        ref.read(mallDiscoveryProvider).asData?.value.locations ?? const [];
    if (locations.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No Mall locations loaded yet. Refresh Mall first.'),
        ),
      );
      return;
    }
    final budgetKes = double.tryParse(_budgetCtrl.text.trim());
    setState(() => _submitting = true);
    try {
      final res = await ref
          .read(mallRepositoryProvider)
          .createBuyerRequest(
            locationId: locations.first.id,
            title: title,
            description: _descCtrl.text.trim(),
            maxBudgetMinor: budgetKes != null && budgetKes > 0
                ? (budgetKes * 100).round()
                : null,
          );
      _titleCtrl.clear();
      _descCtrl.clear();
      _budgetCtrl.clear();
      if (mounted) {
        setState(() => _instantSuggestions = res.suggestions);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Request posted! Check suggested matches below.'),
          ),
        );
      }
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to post request: $e')));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _cancel(String id) async {
    try {
      await ref.read(mallRepositoryProvider).cancelBuyerRequest(id);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not cancel: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text('I am looking for...', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        SoftSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            children: [
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Gadget / Product Name *',
                  hintText: 'e.g. MikroTik L009UiGS-RM Router',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Details (optional)',
                  hintText: 'Condition, quantity, delivery preference...',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _budgetCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Max Budget (KES, optional)',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _submitting ? null : _submit,
                  icon: const Icon(Icons.search),
                  label: Text(
                    _submitting ? 'Searching…' : 'Post & Find Matches',
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_instantSuggestions != null &&
            _instantSuggestions!.allUnique.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(
            _instantSuggestions!.headline.isNotEmpty
                ? _instantSuggestions!.headline
                : 'Have a look at these matches',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final item in _instantSuggestions!.allUnique)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: SoftSurface(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: ListTile(
                  title: Text(item.title),
                  subtitle: Text('${item.shopName} · ${item.formattedPrice}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          MallProductDetailScreen(initialListing: item),
                    ),
                  ),
                ),
              ),
            ),
        ],
        const SizedBox(height: AppSpacing.xl),
        Text('My Requests', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        if (_loading)
          const LinearProgressIndicator()
        else if (_requests.isEmpty)
          const SoftSurface(
            padding: EdgeInsets.all(AppSpacing.md),
            child: Text('No buyer requests posted yet.'),
          )
        else
          for (final r in _requests)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: SoftSurface(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.title, style: theme.textTheme.titleSmall),
                          Text(
                            'Status: ${r.state}${r.formattedMaxBudget != null ? ' · Max ${r.formattedMaxBudget}' : ''}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (r.state == 'open')
                      TextButton(
                        onPressed: () => _cancel(r.id),
                        child: const Text('Cancel'),
                      ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 4: Orders, Delivery Tracking & Verified Reviews (up to 3 photos)
// ---------------------------------------------------------------------------
class _OrdersReviewsTab extends ConsumerStatefulWidget {
  const _OrdersReviewsTab();

  @override
  ConsumerState<_OrdersReviewsTab> createState() => _OrdersReviewsTabState();
}

class _OrdersReviewsTabState extends ConsumerState<_OrdersReviewsTab> {
  List<MallOrderSummary> _orders = const [];
  List<MallPendingReview> _pendingReviews = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final repo = ref.read(mallRepositoryProvider);
      final res = await Future.wait<Object?>([
        repo.fetchMyOrders().catchError((_) => const <MallOrderSummary>[]),
        repo.fetchPendingReviews().catchError(
          (_) => const <MallPendingReview>[],
        ),
      ]);
      if (mounted) {
        setState(() {
          _orders = res[0] as List<MallOrderSummary>;
          _pendingReviews = res[1] as List<MallPendingReview>;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showTracking(MallOrderSummary order) async {
    try {
      final timeline = await ref
          .read(mallRepositoryProvider)
          .fetchOrderTracking(order.id);
      if (!mounted) return;
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Order Tracking · ${timeline.currentStage.toUpperCase()}',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (timeline.events.isEmpty)
                const Text('No tracking updates yet.')
              else
                for (final ev in timeline.events)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.check_circle_outline, size: 18),
                    title: Text(ev.stage.replaceAll('_', ' ').toUpperCase()),
                    subtitle: Text(ev.note),
                  ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    await ref
                        .read(mallRepositoryProvider)
                        .requestOrderTracking(order.id);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Seller alerted to update progress!'),
                        ),
                      );
                    }
                  },
                  child: const Text('Request Tracking Update'),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not load tracking: $e')));
      }
    }
  }

  Future<void> _openReviewDialog(MallPendingReview pending) async {
    final commentCtrl = TextEditingController();
    var rating = 5;
    var deliveryScore = 5;
    var qualityScore = 5;
    final pickedPhotos = <XFile>[];

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Review ${pending.shopName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: rating,
                  decoration: const InputDecoration(
                    labelText: 'Overall Rating',
                  ),
                  items: [
                    for (var i = 5; i >= 1; i--)
                      DropdownMenuItem(value: i, child: Text('$i Stars')),
                  ],
                  onChanged: (v) => setModalState(() => rating = v ?? 5),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: deliveryScore,
                  decoration: const InputDecoration(
                    labelText: 'On-time Delivery',
                  ),
                  items: [
                    for (var i = 5; i >= 1; i--)
                      DropdownMenuItem(value: i, child: Text('$i / 5')),
                  ],
                  onChanged: (v) => setModalState(() => deliveryScore = v ?? 5),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: qualityScore,
                  decoration: const InputDecoration(labelText: 'Quality Score'),
                  items: [
                    for (var i = 5; i >= 1; i--)
                      DropdownMenuItem(value: i, child: Text('$i / 5')),
                  ],
                  onChanged: (v) => setModalState(() => qualityScore = v ?? 5),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: commentCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Your Review'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: pickedPhotos.length >= 3
                      ? null
                      : () async {
                          final files = await ImagePicker().pickMultiImage(
                            imageQuality: 80,
                          );
                          if (files.isEmpty) return;
                          setModalState(() {
                            pickedPhotos.addAll(
                              files.take(3 - pickedPhotos.length),
                            );
                          });
                        },
                  icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                  label: Text('Photos (${pickedPhotos.length}/3)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Submit Review'),
            ),
          ],
        ),
      ),
    );

    if (submitted == true) {
      try {
        final mediaRepo = ref.read(mediaRepositoryProvider);
        for (final photo in pickedPhotos) {
          await mediaRepo.upload(photo, MediaKind.mallImage);
        }
        await ref
            .read(mallRepositoryProvider)
            .createShopReview(
              shopSlug: pending.shopSlug,
              orderId: pending.orderId,
              rating: rating,
              deliveryTimeScore: deliveryScore,
              qualityScore: qualityScore,
              returnPolicyScore: 5,
              body: commentCtrl.text.trim(),
            );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Review submitted! Thank you.')),
          );
        }
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not submit review: $e')),
          );
        }
      }
    }
    commentCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (_pendingReviews.isNotEmpty) ...[
            Text(
              'Awaiting Your Review (${_pendingReviews.length})',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final pr in _pendingReviews)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: SoftSurface(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pr.shopName,
                              style: theme.textTheme.titleSmall,
                            ),
                            Text(
                              'Delivered · ${pr.formattedTotal}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      FilledButton(
                        onPressed: () => _openReviewDialog(pr),
                        child: const Text('Review'),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.xl),
          ],
          Text(
            'My Orders (${_orders.length})',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_orders.isEmpty)
            const SoftSurface(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Text('No orders yet.'),
            )
          else
            for (final o in _orders)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: SoftSurface(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      o.shopName.isNotEmpty ? o.shopName : 'Mall Order',
                    ),
                    subtitle: Text(
                      '${o.state.toUpperCase()} · ${o.formattedTotal}',
                    ),
                    trailing: TextButton(
                      onPressed: () => _showTracking(o),
                      child: const Text('Track'),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 5: Received Quotations (PDF composer handoff) & 30-Product Calculator
// ---------------------------------------------------------------------------
class _QuotesCalculatorTab extends ConsumerStatefulWidget {
  const _QuotesCalculatorTab();

  @override
  ConsumerState<_QuotesCalculatorTab> createState() =>
      _QuotesCalculatorTabState();
}

class _QuotesCalculatorTabState extends ConsumerState<_QuotesCalculatorTab> {
  List<MallCustomerQuotation> _quotes = const [];
  final _calcLinesCtrl = TextEditingController(
    text: 'MikroTik L009 x 2\nCat6 305m x 1\nONU GPON x 10',
  );
  MallCalculatorResult? _calcResult;
  bool _loading = true;
  bool _calculating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _calcLinesCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final quotes = await ref.read(mallRepositoryProvider).fetchMyQuotations();
      if (mounted) setState(() => _quotes = quotes);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _calculate() async {
    final rawLines = _calcLinesCtrl.text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (rawLines.isEmpty) return;

    final items = <Map<String, dynamic>>[];
    for (final line in rawLines) {
      final match = RegExp(r'^(.*?)\s*[xX\*]\s*(\d+)$').firstMatch(line);
      if (match != null) {
        items.add({
          'title': match.group(1)!.trim(),
          'quantity': int.tryParse(match.group(2)!) ?? 1,
        });
      } else {
        items.add({'title': line, 'quantity': 1});
      }
    }

    setState(() => _calculating = true);
    try {
      final res = await ref
          .read(mallRepositoryProvider)
          .estimateCalculator(title: 'Mall Plan Draft', items: items);
      if (mounted) setState(() => _calcResult = res);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Calculator error: $e')));
      }
    } finally {
      if (mounted) setState(() => _calculating = false);
    }
  }

  void _openInQuotationPdf(MallCustomerQuotation q) {
    final items = q.lines.map((raw) {
      final qty = (raw['quantity'] as num?)?.toDouble() ?? 1;
      final unitMinor = (raw['unit_price_minor'] as num?)?.toDouble() ?? 0;
      final unitPrice = unitMinor > 0
          ? unitMinor / 100.0
          : ((raw['unit_price'] as num?)?.toDouble() ?? 0);
      return QuotationLineItem(
        name: (raw['name'] ?? raw['title'] ?? 'Product').toString(),
        description: (raw['description'] ?? '').toString(),
        quantity: qty,
        unitName: (raw['unit_name'] ?? 'pcs').toString(),
        unitPrice: unitPrice,
        amount: qty * unitPrice,
      );
    }).toList();

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CreateQuotationScreen(
          mallSellerName: q.sellerName,
          mallCustomerName: q.customerName,
          mallReceiptNumber: q.receiptNumber,
          mallDeliveryFee: q.deliveryFeeMinor / 100.0,
          mallItems: items,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(
          'Received Seller Quotations (${_quotes.length})',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_loading)
          const LinearProgressIndicator()
        else if (_quotes.isEmpty)
          const SoftSurface(
            padding: EdgeInsets.all(AppSpacing.md),
            child: Text(
              'No quotations received yet. Ask any seller for a quote inside chat.',
            ),
          )
        else
          for (final q in _quotes)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: SoftSurface(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${q.sellerName} · #${q.receiptNumber}',
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(
                            'Total: ${q.formattedTotal} (incl. ${q.formattedDeliveryFee} delivery)',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed: () => _openInQuotationPdf(q),
                      child: const Text('PDF / Edit'),
                    ),
                  ],
                ),
              ),
            ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          'Market Price Calculator Draft (Up to 30+ Products)',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Enter one product per line as "Product Name x Qty" to average 30-day market prices.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        SoftSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            children: [
              TextField(
                controller: _calcLinesCtrl,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Items List',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _calculating ? null : _calculate,
                  icon: const Icon(Icons.calculate_outlined),
                  label: Text(
                    _calculating ? 'Calculating…' : 'Estimate Market Average',
                  ),
                ),
              ),
              if (_calcResult != null) ...[
                const SizedBox(height: AppSpacing.md),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${_calcResult!.totalItemsCount} items (${_calcResult!.totalUnitsCount} units)',
                      style: theme.textTheme.labelMedium,
                    ),
                    Text(
                      'Avg: ${_calcResult!.formattedAvg}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                Text(
                  'Range: ${_calcResult!.formattedMin} – ${_calcResult!.formattedMax}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
