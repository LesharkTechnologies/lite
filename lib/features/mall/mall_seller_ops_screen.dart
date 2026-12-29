import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../core/cache/video_file_controller.dart';
import '../../core/security/input_validators.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';
import '../media/media_repository.dart';
import '../media/widgets/secure_media_image.dart';
import '../profile/data/profile_repository.dart';
import '../profile/providers.dart';
import 'data/mall_models.dart';
import 'mall_shop_chat_screen.dart';
import 'providers.dart';
import 'widgets/mall_edit_shop_sheet.dart';
import 'widgets/mall_responsive_frame.dart';
import 'widgets/mall_story_rings_rail.dart';

/// Seller Operations Console inside My Shop Portal:
/// - **Products**: edit price/stock, mark as sold, delete.
/// - **Inbox & Quotes**: reply to buyer chats + inline quote shortcut (`Tenda=1200`).
/// - **Shelves & Stories**: create shop shelves + publish 24h product stories.
/// - **Analytics & Staff**: view KPIs + invite/revoke shop staff.
class MallSellerOpsScreen extends ConsumerStatefulWidget {
  const MallSellerOpsScreen({
    super.key,
    required this.shop,
    this.initialTab = 0,
  });

  final MallShopSummary shop;
  final int initialTab;

  @override
  ConsumerState<MallSellerOpsScreen> createState() =>
      _MallSellerOpsScreenState();
}

class _MallSellerOpsScreenState extends ConsumerState<MallSellerOpsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 4,
      initialIndex: widget.initialTab.clamp(0, 3),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  late MallShopSummary _shop = widget.shop;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            MallShopProfileAvatar(
              shopName: _shop.name,
              shopAvatarUrl: _shop.logoUrl,
              ownerAvatarUrl: _shop.ownerAvatarUrl,
              radius: 17,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${_shop.name} · Portal',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Edit Shop Profile, Logo & GPS',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final updated = await MallEditShopSheet.show(context, _shop);
              if (updated != null && mounted) {
                setState(() => _shop = updated);
                messenger.showSnackBar(
                  const SnackBar(content: Text('Shop profile updated!')),
                );
              }
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabs: const [
            Tab(icon: Icon(Icons.inventory_2_outlined), text: 'Products'),
            Tab(icon: Icon(Icons.chat_outlined), text: 'Inbox & Quotes'),
            Tab(
              icon: Icon(Icons.view_carousel_outlined),
              text: 'Shelves & Stories',
            ),
            Tab(icon: Icon(Icons.analytics_outlined), text: 'Analytics & Staff'),
          ],
        ),
      ),
      body: MallResponsiveFrame(
        maxWidth: 1080,
        child: TabBarView(
        controller: _tabCtrl,
        children: [
          _ManageProductsTab(shop: _shop),
          _SellerInboxTab(shop: _shop),
          _ShelvesStoriesTab(shop: _shop),
          _AnalyticsStaffTab(shop: _shop),
        ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 1: Manage My Products (edit price/stock, mark sold, delete)
// ---------------------------------------------------------------------------
class _ManageProductsTab extends ConsumerStatefulWidget {
  const _ManageProductsTab({required this.shop});
  final MallShopSummary shop;

  @override
  ConsumerState<_ManageProductsTab> createState() => _ManageProductsTabState();
}

class _ManageProductsTabState extends ConsumerState<_ManageProductsTab> {
  List<MallListingSummary> _products = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await ref
          .read(mallRepositoryProvider)
          .fetchShopProducts(widget.shop.slug, limit: 100);
      if (mounted) setState(() => _products = items);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editProduct(MallListingSummary item) async {
    final priceCtrl = TextEditingController(
      text: (item.priceMinor / 100.0).toStringAsFixed(0),
    );
    final qtyCtrl = TextEditingController(text: '${item.quantity}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Update ${item.title}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'New Price (KES)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: qtyCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Pieces Left'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final repo = ref.read(mallRepositoryProvider);
      final newPrice = double.tryParse(priceCtrl.text.trim());
      final newQty = int.tryParse(qtyCtrl.text.trim());
      try {
        if (newPrice != null && newPrice >= 0) {
          await repo.updateListingPrice(
            shopId: widget.shop.id,
            listingId: item.id,
            priceMinor: (newPrice * 100).round(),
          );
        }
        if (newQty != null && newQty >= 0) {
          await repo.updateListingStock(
            shopId: widget.shop.id,
            listingId: item.id,
            piecesLeft: newQty,
          );
        }
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Update failed: $e')));
        }
      }
    }
    priceCtrl.dispose();
    qtyCtrl.dispose();
  }

  Future<void> _markSold(MallListingSummary item) async {
    try {
      await ref
          .read(mallRepositoryProvider)
          .markListingSold(shopId: widget.shop.id, listingId: item.id);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('"${item.title}" marked sold.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _delete(MallListingSummary item) async {
    try {
      await ref
          .read(mallRepositoryProvider)
          .deleteListing(shopId: widget.shop.id, listingId: item.id);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_products.isEmpty) {
      return const Center(child: Text('No products published yet.'));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(AppSpacing.lg),
        itemCount: _products.length,
        itemBuilder: (context, index) {
          final item = _products[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: SoftSurface(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (item.primaryImageUrl.isNotEmpty) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 52,
                            height: 52,
                            child: SecureMediaImage(
                              url: item.primaryImageUrl,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: Theme.of(context).textTheme.titleSmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${item.formattedPrice} · ${item.quantity} left · ${item.clicksCount} views',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: () => _editProduct(item),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Edit'),
                      ),
                      TextButton.icon(
                        onPressed: () => _markSold(item),
                        icon: const Icon(Icons.check_circle_outline, size: 16),
                        label: const Text('Mark Sold'),
                      ),
                      TextButton.icon(
                        onPressed: () => _delete(item),
                        icon: const Icon(Icons.delete_outline, size: 16),
                        label: const Text('Delete'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 2: Shop Inbox & Quick Price Quote Shortcut
// ---------------------------------------------------------------------------
class _SellerInboxTab extends ConsumerStatefulWidget {
  const _SellerInboxTab({required this.shop});
  final MallShopSummary shop;

  @override
  ConsumerState<_SellerInboxTab> createState() => _SellerInboxTabState();
}

class _SellerInboxTabState extends ConsumerState<_SellerInboxTab> {
  List<MallChatThreadSummary> _threads = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await ref.read(mallRepositoryProvider).fetchMyShopChats();
      if (mounted) setState(() => _threads = list);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendQuickQuote(MallChatThreadSummary thread) async {
    final shortcutCtrl = TextEditingController(text: 'Tenda=1200');
    final deliveryCtrl = TextEditingController(text: '300');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send Inline Price Quote'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: shortcutCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Items (Name=Price per line)',
                hintText: 'Tenda=1200\nCat6 305m=6500',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: deliveryCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Delivery Fee (KES)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Send Quote'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final feeKes = double.tryParse(deliveryCtrl.text.trim()) ?? 0;
      try {
        await ref.read(mallRepositoryProvider).sendChatPriceQuote(
              conversationId: thread.id,
              shortcutText: shortcutCtrl.text.trim(),
              deliveryFeeMinor: (feeKes * 100).round(),
            );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Price quote sent into chat!')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Failed to send quote: $e')));
        }
      }
    }
    shortcutCtrl.dispose();
    deliveryCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_threads.isEmpty) {
      return const Center(child: Text('No buyer chats yet.'));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(AppSpacing.lg),
        itemCount: _threads.length,
        itemBuilder: (context, index) {
          final t = _threads[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: SoftSurface(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text(t.shopName),
                subtitle: Text('Thread #${t.id.substring(0, 8)}'),
                trailing: FilledButton.tonal(
                  onPressed: () => _sendQuickQuote(t),
                  child: const Text('Quote'),
                ),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MallShopChatScreen(
                        shopSlug: t.shopSlug.isNotEmpty
                            ? t.shopSlug
                            : widget.shop.slug,
                        shopName: widget.shop.name,
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 3: Create Shelves & Publish 24h Product Stories
// ---------------------------------------------------------------------------
class _ShelvesStoriesTab extends ConsumerStatefulWidget {
  const _ShelvesStoriesTab({required this.shop});
  final MallShopSummary shop;

  @override
  ConsumerState<_ShelvesStoriesTab> createState() => _ShelvesStoriesTabState();
}

class _ShelvesStoriesTabState extends ConsumerState<_ShelvesStoriesTab> {
  final _shelfTitleCtrl = TextEditingController();
  final _shelfDescCtrl = TextEditingController();
  final _storyCaptionCtrl = TextEditingController();
  XFile? _storyMedia;
  bool _storyIsVideo = false;
  int _storyDurationSeconds = 5;
  bool _saving = false;

  @override
  void dispose() {
    _shelfTitleCtrl.dispose();
    _shelfDescCtrl.dispose();
    _storyCaptionCtrl.dispose();
    super.dispose();
  }

  Future<void> _createShelf() async {
    final title = _shelfTitleCtrl.text.trim();
    if (title.length < 2) return;
    setState(() => _saving = true);
    try {
      await ref.read(mallRepositoryProvider).createShelf(
            shopId: widget.shop.id,
            title: title,
            description: _shelfDescCtrl.text.trim(),
          );
      _shelfTitleCtrl.clear();
      _shelfDescCtrl.clear();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Shelf created!')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not create shelf: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickStoryPhoto() async {
    final img = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (img == null || !mounted) return;
    setState(() {
      _storyMedia = img;
      _storyIsVideo = false;
      _storyDurationSeconds = 5;
    });
  }

  Future<void> _pickStoryVideo() async {
    final video = await ImagePicker().pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 90),
    );
    if (video == null || !mounted) return;
    var seconds = 60;
    final probe = createLocalVideoController(video.path);
    if (probe != null) {
      try {
        await probe.initialize();
        final detected = probe.value.duration.inSeconds;
        if (detected > 90) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Story videos cannot exceed 1 min 30 sec (90s). Please pick a shorter video.',
                ),
              ),
            );
          }
          return;
        }
        if (detected > 0) seconds = detected;
      } on Object {
        // Keep default duration when local probe is unavailable.
      } finally {
        await probe.dispose();
      }
    }
    if (!mounted) return;
    setState(() {
      _storyMedia = video;
      _storyIsVideo = true;
      _storyDurationSeconds = seconds;
    });
  }

  Future<void> _publishStory() async {
    final file = _storyMedia;
    if (file == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick a story photo or video first.')),
      );
      return;
    }
    if (_storyIsVideo && _storyDurationSeconds > 90) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Story videos cannot exceed 1 min 30 sec (90s).'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final url = await ref.read(mediaRepositoryProvider).upload(
            file,
            _storyIsVideo ? MediaKind.mallVideo : MediaKind.mallImage,
          );
      final profile = ref.read(currentProfileProvider).asData?.value ??
          await ref
              .read(currentProfileProvider.future)
              .then<CurrentProfile?>((v) => v, onError: (_) => null);
      final ownerAvatarUrl = profile?.avatarUrl.trim() ?? '';
      await ref.read(mallRepositoryProvider).createShopStory(
            shopId: widget.shop.id,
            mediaUrl: url,
            mediaKind: _storyIsVideo ? 'video' : 'image',
            durationSeconds: _storyDurationSeconds,
            ownerAvatarUrl: ownerAvatarUrl,
            caption: _storyCaptionCtrl.text.trim(),
          );
      _storyCaptionCtrl.clear();
      if (mounted) {
        setState(() {
          _storyMedia = null;
          _storyIsVideo = false;
          _storyDurationSeconds = 5;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('24h Story published! (auto-deletes after 24 hours)'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Story failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text('Create Shop Shelf', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        SoftSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            children: [
              TextField(
                controller: _shelfTitleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Shelf Name *',
                  hintText: 'e.g. Fibre ONUs & Splitters',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _shelfDescCtrl,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _saving ? null : _createShelf,
                  child: const Text('Create Shelf'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          'Publish 24h Product Story (10/day EAT)',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        SoftSurface(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  OutlinedButton.icon(
                    onPressed: _saving ? null : _pickStoryPhoto,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: const Text('Pick Photo (5s)'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _saving ? null : _pickStoryVideo,
                    icon: const Icon(Icons.videocam_outlined),
                    label: const Text('Pick Video (max 1m 30s)'),
                  ),
                ],
              ),
              if (_storyMedia != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  _storyIsVideo
                      ? 'Video selected: ${_storyMedia!.name} (${_storyDurationSeconds}s · plays up to 60s)'
                      : 'Photo selected: ${_storyMedia!.name} (plays 5s)',
                  style: theme.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _storyCaptionCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Story Caption',
                  hintText: 'Fresh stock arrived today — tap to view!',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _publishStory,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Publish 24h Story'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 4: Seller Analytics & Staff Invitations
// ---------------------------------------------------------------------------
class _AnalyticsStaffTab extends ConsumerStatefulWidget {
  const _AnalyticsStaffTab({required this.shop});
  final MallShopSummary shop;

  @override
  ConsumerState<_AnalyticsStaffTab> createState() => _AnalyticsStaffTabState();
}

class _AnalyticsStaffTabState extends ConsumerState<_AnalyticsStaffTab> {
  MallSellerAnalytics? _analytics;
  List<MallShopMember> _members = const [];
  final _inviteIdCtrl = TextEditingController();
  String _inviteRole = 'attendant';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _inviteIdCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final repo = ref.read(mallRepositoryProvider);
      final res = await Future.wait<Object?>([
        repo.fetchSellerAnalytics(widget.shop.id),
        repo.fetchShopMembers(widget.shop.id),
      ]);
      if (mounted) {
        setState(() {
          _analytics = res[0] as MallSellerAnalytics;
          _members = res[1] as List<MallShopMember>;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _invite() async {
    final raw = _inviteIdCtrl.text.trim();
    if (raw.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      String uid = raw;
      final isUuid = RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
      ).hasMatch(raw);
      if (!isUuid) {
        final normalizedPhone = AppValidators.normalizeKenyanPhone(raw);
        final res = await ref.read(safeDioProvider).get<Object?>(
          '/users/lookup',
          queryParameters: normalizedPhone != null
              ? {'phone': normalizedPhone}
              : {'username': raw},
        );
        final body = res.data;
        final data = body is Map ? body['data'] : null;
        final resolvedId = data is Map ? (data['user_id'] ?? '').toString() : '';
        if (resolvedId.isEmpty) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('No active ISPilo account found for that phone number or username.'),
            ),
          );
          return;
        }
        uid = resolvedId;
      }
      await ref.read(mallRepositoryProvider).inviteShopMember(
            shopId: widget.shop.id,
            identityUserId: uid,
            memberRole: _inviteRole,
          );
      _inviteIdCtrl.clear();
      messenger.showSnackBar(
        const SnackBar(content: Text('Staff member invited successfully.')),
      );
      await _load();
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Invite failed: $e')));
      }
    }
  }

  Future<void> _revoke(String targetId) async {
    try {
      await ref
          .read(mallRepositoryProvider)
          .revokeShopMember(shopId: widget.shop.id, targetUserId: targetId);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Revoke failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    final an = _analytics;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (an != null) ...[
            Text('Shop Performance Analytics', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                _KpiChip(label: 'Listings', value: '${an.totalListings}'),
                _KpiChip(label: 'Views', value: '${an.totalProductClicks}'),
                _KpiChip(label: 'Cart Adds', value: '${an.activeCartAdds}'),
                _KpiChip(label: 'Chats', value: '${an.totalChatThreads}'),
                _KpiChip(label: 'Quotes Sent', value: '${an.quotesSentCount}'),
                _KpiChip(label: 'Followers', value: '${an.followerCount}'),
                _KpiChip(label: 'Orders', value: '${an.totalOrders}'),
                _KpiChip(label: 'Revenue', value: an.formattedRevenue),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
          Text(
            'Shop Staff (${_members.length})',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          SoftSurface(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              children: [
                TextField(
                  controller: _inviteIdCtrl,
                  keyboardType: TextInputType.text,
                  decoration: const InputDecoration(
                    labelText: 'Staff Phone Number or Username',
                    hintText: 'e.g. 0712345678 or jkamau',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: _inviteRole,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: const [
                    DropdownMenuItem(value: 'manager', child: Text('Manager')),
                    DropdownMenuItem(
                      value: 'attendant',
                      child: Text('Attendant'),
                    ),
                    DropdownMenuItem(value: 'analyst', child: Text('Analyst')),
                  ],
                  onChanged: (v) => setState(() => _inviteRole = v ?? 'attendant'),
                ),
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _invite,
                    child: const Text('Invite Staff Member'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          for (final m in _members)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: SoftSurface(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: ListTile(
                  dense: true,
                  title: Text(m.memberRole.toUpperCase()),
                  subtitle: Text(m.identityUserId),
                  trailing: m.memberRole == 'owner'
                      ? const Chip(label: Text('Owner'))
                      : IconButton(
                          icon: const Icon(Icons.person_remove_outlined),
                          onPressed: () => _revoke(m.identityUserId),
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _KpiChip extends StatelessWidget {
  const _KpiChip({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 112,
      child: SoftSurface(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(label, style: theme.textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}
