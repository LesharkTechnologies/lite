import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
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

  static const _offerPrefix = '[[OFFER]]|';
  static const _offerReplyPrefix = '[[OFFER_REPLY]]|';

  Future<void> _openMakeOfferDialog({String? initialTitle, int? initialAmount}) async {
    final convId = _conversationId;
    if (convId == null || _sending) return;
    final defaultTitle = initialTitle ??
        widget.referencedListing?.title ??
        'Product from ${widget.shopName}';
    final defaultKes = initialAmount ??
        ((widget.referencedListing?.priceMinor ?? 0) > 0
            ? (widget.referencedListing!.priceMinor ~/ 100)
            : 0);
    final amountCtrl = TextEditingController(
      text: defaultKes > 0 ? defaultKes.toString() : '',
    );
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Make an Offer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              defaultTitle,
              style: Theme.of(dCtx).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Your Offer (KES)',
                prefixText: 'KES ',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Note (optional, e.g. pickup today)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Send Offer'),
          ),
        ],
      ),
    );
    final kes = int.tryParse(amountCtrl.text.trim().replaceAll(',', '')) ?? 0;
    final note = noteCtrl.text.trim().replaceAll('|', ' ');
    amountCtrl.dispose();
    noteCtrl.dispose();
    if (ok == true && kes > 0) {
      final cleanTitle = defaultTitle.replaceAll('|', ' ');
      await _send('$_offerPrefix$cleanTitle|$kes|$note');
    }
  }

  Future<void> _sendOfferReply({
    required String decision,
    required String title,
    required int amountKes,
  }) async {
    final cleanTitle = title.replaceAll('|', ' ');
    await _send('$_offerReplyPrefix$decision|$cleanTitle|$amountKes');
  }

  Widget _buildOfferBubble({
    required String body,
    required bool isMine,
    required ColorScheme scheme,
    required ThemeData theme,
  }) {
    if (body.startsWith(_offerPrefix)) {
      final parts = body.substring(_offerPrefix.length).split('|');
      final title = parts.isNotEmpty ? parts[0] : 'Product';
      final kes = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
      final note = parts.length > 2 ? parts[2] : '';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'PRICE OFFER',
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: scheme.primary,
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'KES $kes',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w900,
              color: scheme.primary,
            ),
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(note, style: theme.textTheme.bodySmall),
          ],
          if (!isMine) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                FilledButton.tonal(
                  onPressed: _sending
                      ? null
                      : () => _sendOfferReply(
                            decision: 'accepted',
                            title: title,
                            amountKes: kes,
                          ),
                  child: const Text('Accept'),
                ),
                OutlinedButton(
                  onPressed: _sending
                      ? null
                      : () => _openMakeOfferDialog(
                            initialTitle: title,
                            initialAmount: kes,
                          ),
                  child: const Text('Counter'),
                ),
                TextButton(
                  onPressed: _sending
                      ? null
                      : () => _sendOfferReply(
                            decision: 'declined',
                            title: title,
                            amountKes: kes,
                          ),
                  child: const Text('Decline'),
                ),
              ],
            ),
          ],
        ],
      );
    }

    final parts = body.substring(_offerReplyPrefix.length).split('|');
    final decision = parts.isNotEmpty ? parts[0] : 'accepted';
    final title = parts.length > 1 ? parts[1] : 'Product';
    final kes = parts.length > 2 ? int.tryParse(parts[2]) ?? 0 : 0;
    final isAccepted = decision == 'accepted';
    final label = isAccepted
        ? 'OFFER ACCEPTED'
        : (decision == 'declined' ? 'OFFER DECLINED' : 'COUNTER OFFER');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: isAccepted ? Colors.green.shade700 : scheme.error,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '$title · KES $kes',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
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
    final myProfile = ref.watch(currentProfileProvider).asData?.value;
    final myUserId = myProfile?.userId.trim() ?? '';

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
                        final senderId = msg.senderUserId.trim();
                        final bool isMine;
                        if (senderId.isNotEmpty && myUserId.isNotEmpty) {
                          isMine = senderId == myUserId;
                        } else {
                          final isShopMember =
                              shop?.memberRole == 'owner' ||
                              shop?.memberRole == 'admin' ||
                              shop?.memberRole == 'manager';
                          isMine = isShopMember
                              ? msg.senderRole == 'seller'
                              : msg.senderRole != 'seller';
                        }
                        final olderMsg = index + 1 < _messages.length
                            ? _messages[_messages.length - 2 - index]
                            : null;
                        final showDateSeparator =
                            msg.createdAt != null &&
                            (olderMsg?.createdAt == null ||
                                !_sameChatDay(
                                  msg.createdAt!,
                                  olderMsg!.createdAt!,
                                ));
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
                        return Column(
                          children: [
                            if (showDateSeparator)
                              _ChatDaySeparator(date: msg.createdAt!),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                mainAxisAlignment: isMine
                                    ? MainAxisAlignment.end
                                    : MainAxisAlignment.start,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (!isMine) ...[
                                    MallShopProfileAvatar(
                                      shopName: headerName,
                                      shopAvatarUrl: shop?.logoUrl ?? '',
                                      ownerAvatarUrl:
                                          shop?.ownerAvatarUrl ?? '',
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
                                        color: isMine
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
                                              padding: const EdgeInsets.only(
                                                bottom: 4,
                                              ),
                                              child: Text(
                                                msg.messageType
                                                    .replaceAll('_', ' ')
                                                    .toUpperCase(),
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: scheme.primary,
                                                      fontSize: 10,
                                                    ),
                                              ),
                                            ),
                                          if (msg.body.startsWith(
                                                _offerPrefix,
                                              ) ||
                                              msg.body.startsWith(
                                                _offerReplyPrefix,
                                              ))
                                            _buildOfferBubble(
                                              body: msg.body,
                                              isMine: isMine,
                                              scheme: scheme,
                                              theme: theme,
                                            )
                                          else
                                            Text(msg.body),
                                          if (msg.quotedTotalMinor != null &&
                                              msg.quotedTotalMinor! > 0) ...[
                                            const SizedBox(height: 6),
                                            Text(
                                              'Total Quote: ${formatMinorMoney(msg.quotedTotalMinor!, 'KES')}',
                                              style: theme
                                                  .textTheme
                                                  .labelMedium
                                                  ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.w800,
                                                  ),
                                            ),
                                          ],
                                          if (msg.createdAt != null) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              DateFormat('h:mm a').format(
                                                msg.createdAt!.toLocal(),
                                              ),
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    fontSize: 10,
                                                    color: (isMine
                                                            ? scheme
                                                                  .onPrimaryContainer
                                                            : scheme
                                                                  .onSurfaceVariant)
                                                        .withValues(
                                                          alpha: 0.75,
                                                        ),
                                                  ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (isMine) ...[
                                    const SizedBox(width: 8),
                                    CircleAvatar(
                                      radius: 13,
                                      backgroundColor:
                                          scheme.secondaryContainer,
                                      foregroundColor:
                                          scheme.onSecondaryContainer,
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
                            ),
                          ],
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
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        avatar: Icon(
                          Icons.local_offer_outlined,
                          size: 16,
                          color: scheme.primary,
                        ),
                        label: const Text('Make Offer'),
                        visualDensity: VisualDensity.compact,
                        onPressed: _sending ? null : () => _openMakeOfferDialog(),
                      ),
                    ),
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

bool _sameChatDay(DateTime a, DateTime b) {
  final al = a.toLocal();
  final bl = b.toLocal();
  return al.year == bl.year && al.month == bl.month && al.day == bl.day;
}

class _ChatDaySeparator extends StatelessWidget {
  const _ChatDaySeparator({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final local = date.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final label = day == today
        ? 'Today'
        : day == today.subtract(const Duration(days: 1))
        ? 'Yesterday'
        : DateFormat('EEE, MMM d, y').format(local);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(child: Divider(color: scheme.outlineVariant)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(child: Divider(color: scheme.outlineVariant)),
        ],
      ),
    );
  }
}
