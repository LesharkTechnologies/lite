import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/security/url_allowlist.dart';
import '../../theme/app_tokens.dart';
import '../media/widgets/secure_media_image.dart';
import '../profile/providers.dart';
import 'data/mall_models.dart';
import 'providers.dart';
import 'widgets/mall_responsive_frame.dart';
import 'widgets/mall_story_rings_rail.dart';

/// Direct buyer-to-seller conversation screen wired to the live
/// Mall shop chat endpoints (`/shops/:slug/chat`, `/chats/:id/messages`,
/// `/chats/:id/share-cart`, `/chats/:id/request-quotation`).
///
/// Product payments are settled directly between buyer and seller (never via
/// Palpluss) — this chat lets them negotiate price, share cart items, and
/// request official quotations.
class MallShopChatScreen extends ConsumerStatefulWidget {
  const MallShopChatScreen({
    super.key,
    required this.shopSlug,
    required this.shopName,
    this.referencedListing,
  });

  final String shopSlug;
  final String shopName;
  final MallListingSummary? referencedListing;

  @override
  ConsumerState<MallShopChatScreen> createState() => _MallShopChatScreenState();
}

class _MallShopChatScreenState extends ConsumerState<MallShopChatScreen> {
  final TextEditingController _msgCtrl = TextEditingController();
  String? _conversationId;
  List<MallChatMessage> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  Timer? _poller;

  @override
  void initState() {
    super.initState();
    _initChat();
  }

  @override
  void dispose() {
    _poller?.cancel();
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _initChat() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(mallRepositoryProvider);
      final convId = await repo.openShopChat(widget.shopSlug);
      final msgs = await repo.fetchShopChatMessages(convId);
      if (!mounted) return;
      setState(() {
        _conversationId = convId;
        _messages = msgs;
        _loading = false;
      });
      _poller?.cancel();
      _poller = Timer.periodic(const Duration(seconds: 6), (_) => _refresh());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Sign in to ISPilo to chat directly with ${widget.shopName}.';
      });
    }
  }

  Future<void> _refresh() async {
    final convId = _conversationId;
    if (convId == null || convId.isEmpty) return;
    try {
      final msgs = await ref
          .read(mallRepositoryProvider)
          .fetchShopChatMessages(convId);
      if (mounted) setState(() => _messages = msgs);
    } catch (_) {}
  }

  Future<void> _send([String? quickText]) async {
    final convId = _conversationId;
    final text = (quickText ?? _msgCtrl.text).trim();
    if (convId == null || text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(mallRepositoryProvider)
          .sendShopChatMessage(
            conversationId: convId,
            body: text,
            referencedListingId: widget.referencedListing?.id,
          );
      if (quickText == null) _msgCtrl.clear();
      await _refresh();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not send message: $e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _shareCart() async {
    final convId = _conversationId;
    if (convId == null || _sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(mallRepositoryProvider).shareCartInShopChat(convId);
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Shared your cart items with the seller!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not share cart: $e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _requestQuotation() async {
    final convId = _conversationId;
    if (convId == null || _sending) return;
    setState(() => _sending = true);
    try {
      final listing = widget.referencedListing;
      await ref
          .read(mallRepositoryProvider)
          .requestQuotationInShopChat(
            convId,
            note: listing != null
                ? 'Good afternoon, kindly send a quotation for ${listing.title}.'
                : 'Good afternoon, kindly send me a quotation.',
            taggedListingIds: listing != null ? [listing.id] : const [],
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Quotation request sent to seller!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not request quotation: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final listing = widget.referencedListing;

    final storefront = ref
        .watch(mallShopStorefrontProvider(widget.shopSlug))
        .asData
        ?.value;
    final shop = storefront?.shop;
    final headerName = (shop != null && shop.name.isNotEmpty)
        ? shop.name
        : widget.shopName;
    final rawShopAvatar = (shop != null && shop.logoUrl.isNotEmpty)
        ? shop.logoUrl
        : (shop?.ownerAvatarUrl ?? '');
    final shopAvatarUri = UrlAllowlist.parse(rawShopAvatar);
    final initialChar = headerName.trim().isNotEmpty
        ? headerName.trim()[0].toUpperCase()
        : 'S';

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: scheme.primaryContainer,
              foregroundColor: scheme.onPrimaryContainer,
              child: shopAvatarUri == null
                  ? Text(
                      initialChar,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    )
                  : SecureMediaAvatar(
                      url: shopAvatarUri.toString(),
                      radius: 18,
                      fallback: Text(
                        initialChar,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    headerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '@${widget.shopSlug} · Direct Seller Chat',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Share my cart items for this shop',
            icon: const Icon(Icons.shopping_cart_checkout_outlined),
            onPressed: _conversationId == null ? null : _shareCart,
          ),
          IconButton(
            tooltip: 'Request official quotation',
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: _conversationId == null ? null : _requestQuotation,
          ),
        ],
      ),
      body: MallResponsiveFrame(
        maxWidth: 880,
        child: Column(
          children: [
            // Referenced product and direct-deal safety strip
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (listing != null) ...[
                    Row(
                      children: [
                        const Icon(Icons.shopping_bag_outlined, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${listing.title} · ${listing.formattedPrice}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    'Direct shop chat: agree on price and delivery, then pay the seller only after inspecting the product.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),

            // Messages List (reverse: true so newest message sits right above input)
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.chat_bubble_outline, size: 42),
                            const SizedBox(height: AppSpacing.md),
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: AppSpacing.md),
                            FilledButton(
                              onPressed: _initChat,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : _messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Text(
                          'Say hello to ${widget.shopName} or tap a quick message below.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      itemCount: _messages.length,
                      itemBuilder: (_, index) {
                        final msg = _messages[_messages.length - 1 - index];
                        final isBuyer = msg.senderRole != 'seller';
                        final myProfile = ref
                            .watch(currentProfileProvider)
                            .asData
                            ?.value;
                        final myAvatarUri = UrlAllowlist.parse(
                          myProfile?.avatarUrl ?? '',
                        );
                        final myClean =
                            (myProfile?.displayHandle
                                    .replaceFirst('@', '')
                                    .trim() ??
                                '');
                        final myInit = myClean.isEmpty
                            ? 'Y'
                            : myClean[0].toUpperCase();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            mainAxisAlignment: isBuyer
                                ? MainAxisAlignment.end
                                : MainAxisAlignment.start,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (!isBuyer) ...[
                                MallShopProfileAvatar(
                                  shopName: headerName,
                                  shopAvatarUrl: shop?.logoUrl ?? '',
                                  ownerAvatarUrl: shop?.ownerAvatarUrl ?? '',
                                  radius: 13,
                                ),
                                const SizedBox(width: 8),
                              ],
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  constraints: const BoxConstraints(
                                    maxWidth: 320,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isBuyer
                                        ? scheme.primaryContainer
                                        : scheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (msg.messageType != 'text')
                                        Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text(
                                      msg.messageType
                                          .replaceAll('_', ' ')
                                          .toUpperCase(),
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            color: scheme.primary,
                                            fontSize: 10,
                                          ),
                                    ),
                                  ),
                                Text(msg.body),
                                if (msg.quotedTotalMinor != null &&
                                    msg.quotedTotalMinor! > 0) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'Total Quote: ${formatMinorMoney(msg.quotedTotalMinor!, 'KES')}',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ],
                            ),
                          ),
                              ),
                              if (isBuyer) ...[
                                const SizedBox(width: 8),
                                CircleAvatar(
                                  radius: 13,
                                  backgroundColor: scheme.secondaryContainer,
                                  foregroundColor: scheme.onSecondaryContainer,
                                  child: myAvatarUri == null
                                      ? Text(
                                          myInit,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        )
                                      : SecureMediaAvatar(
                                          url: myAvatarUri.toString(),
                                          radius: 13,
                                          fallback: Text(
                                            myInit,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                            ),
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

            // Quick conversation starters
            if (_conversationId != null)
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  children: [
                    for (final q in [
                      'Is this still available?',
                      'What is your last price?',
                      'Can you deliver today?',
                      'Where is your shop located?',
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                          label: Text(q),
                          visualDensity: VisualDensity.compact,
                          onPressed: _sending ? null : () => _send(q),
                        ),
                      ),
                  ],
                ),
              ),

            // Message Input Bar
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.sm,
                  AppSpacing.xs,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _msgCtrl,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: 'Write a message to ${widget.shopName}…',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _sending ? null : () => _send(),
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
