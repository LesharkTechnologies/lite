import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/security/url_allowlist.dart';
import '../core/utils/external_url_opener.dart';
import '../features/auth/providers.dart';
import '../features/chat/providers.dart';
import '../features/media/widgets/secure_media_image.dart';
import '../features/profile/providers.dart';
import '../features/social/data/social_repository.dart';
import '../features/social/providers.dart';
import '../theme/app_tokens.dart';
import 'brand_mark.dart';
import 'soft_surface.dart';

/// Rich deep-link share sheet with preview card, direct "Send in ISPilo Chat"
/// picker (including `You (@username)` saved messages), and one-tap actions
/// for WhatsApp, Telegram, X, Instagram, and Copy Link.
class IspiloShareSheet extends ConsumerStatefulWidget {
  const IspiloShareSheet({
    super.key,
    required this.category,
    required this.title,
    required this.url,
    this.subtitle,
    this.badge,
    this.shareText,
    this.inAppRoute,
    this.previewImageUrl,
    this.previewIsVideo = false,
  });

  final String category;
  final String title;
  final String url;
  final String? subtitle;
  final String? badge;
  final String? shareText;
  final String? inAppRoute;
  final String? previewImageUrl;
  final bool previewIsVideo;

  /// Infers an in-app GoRouter path from canonical `ispilo.co.ke` /
  /// `mall.ispilo.co.ke` URLs when [explicitRoute] is omitted.
  static String resolveInAppRoute(String rawUrl, [String? explicitRoute]) {
    if (explicitRoute != null && explicitRoute.trim().startsWith('/')) {
      return explicitRoute.trim();
    }
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return '';
    final host = uri.host.toLowerCase();
    final path = uri.path;
    if (host.contains('mall.ispilo.co.ke')) {
      if (path.startsWith('/shops/')) {
        final slug = path.substring('/shops/'.length);
        if (slug.isNotEmpty) return '/mall/shop/$slug';
      }
      if (path.startsWith('/products/') || path.startsWith('/listings/')) {
        final segs = uri.pathSegments;
        if (segs.length >= 2) return '/mall/listing/${segs[1]}';
      }
      return '/mall';
    }
    if (host.contains('ispilo.co.ke') && path.startsWith('/')) {
      if (path.startsWith('/quotation/')) {
        final code = path.substring('/quotation/'.length);
        if (code.isNotEmpty) return '/public/quotations/$code';
      }
      return uri.hasQuery ? '$path?${uri.query}' : path;
    }
    return '';
  }

  static Future<void> show(
    BuildContext context, {
    required String category,
    required String title,
    required String url,
    String? subtitle,
    String? badge,
    String? shareText,
    String? inAppRoute,
    String? previewImageUrl,
    bool previewIsVideo = false,
  }) {
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Share link is not available yet.')),
      );
      return Future<void>.value();
    }
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => IspiloShareSheet(
        category: category,
        title: title,
        url: cleanUrl,
        subtitle: subtitle,
        badge: badge,
        shareText: shareText,
        inAppRoute: resolveInAppRoute(cleanUrl, inAppRoute),
        previewImageUrl: previewImageUrl,
        previewIsVideo: previewIsVideo,
      ),
    );
  }

  @override
  ConsumerState<IspiloShareSheet> createState() => _IspiloShareSheetState();
}

class _IspiloShareSheetState extends ConsumerState<IspiloShareSheet> {
  bool _copied = false;

  String get _composedMessage {
    final custom = widget.shareText?.trim();
    if (custom != null && custom.isNotEmpty) {
      return '$custom\n${widget.url}';
    }
    final sub = widget.subtitle?.trim();
    if (sub != null && sub.isNotEmpty) {
      return '${widget.title} — $sub\n${widget.url}';
    }
    return '${widget.title} on ISPilo Kenya\n${widget.url}';
  }

  Map<String, String> get _sharedCardPayload => <String, String>{
    'category': widget.category,
    'title': widget.title,
    if (widget.subtitle != null && widget.subtitle!.trim().isNotEmpty)
      'subtitle': widget.subtitle!.trim(),
    'url': widget.url,
    if (widget.inAppRoute != null && widget.inAppRoute!.trim().isNotEmpty)
      'in_app_route': widget.inAppRoute!.trim(),
    if (widget.badge != null && widget.badge!.trim().isNotEmpty)
      'badge': widget.badge!.trim(),
    if (_previewUri != null) 'preview_image_url': _previewUri.toString(),
    if (widget.previewIsVideo) 'preview_is_video': 'true',
  };

  Uri? get _previewUri {
    final raw = widget.previewImageUrl?.trim() ?? '';
    if (raw.isEmpty) return null;
    return UrlAllowlist.parse(raw);
  }

  Future<void> _copyLink({bool fullCaption = false, String? notice}) async {
    await Clipboard.setData(
      ClipboardData(text: fullCaption ? _composedMessage : widget.url),
    );
    if (!mounted) return;
    setState(() => _copied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(notice ?? 'Link copied to clipboard!'),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _openInAppChatShare() async {
    final signedIn = ref.read(hasSessionProvider).asData?.value ?? false;
    final rootMessenger = ScaffoldMessenger.maybeOf(context);
    final router = GoRouter.maybeOf(context);
    if (!signedIn) {
      Navigator.of(context).pop();
      router?.push('/sign-in');
      return;
    }
    final sentTo = await showModalBottomSheet<_ChatShareResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => _IspiloChatSharePicker(cardPayload: _sharedCardPayload),
    );
    if (!mounted || sentTo == null) return;
    Navigator.of(context).pop();
    rootMessenger?.showSnackBar(
      SnackBar(
        content: Text('Shared with ${sentTo.displayLabel}'),
        action: router == null
            ? null
            : SnackBarAction(
                label: 'Open chat',
                onPressed: () => router.push(
                  '/social/chat/${Uri.encodeComponent(sentTo.recipientId)}?name=${Uri.encodeQueryComponent(sentTo.displayLabel)}&avatar=${Uri.encodeQueryComponent(sentTo.avatarUrl)}',
                ),
              ),
      ),
    );
  }

  Future<void> _launchChannel({
    required String targetUrl,
    required String channelName,
    bool copyCaptionFirst = false,
  }) async {
    if (copyCaptionFirst) {
      await Clipboard.setData(ClipboardData(text: _composedMessage));
    }
    final opened = await openExternalShareUrl(targetUrl);
    if (!mounted) return;
    if (!opened) {
      await _copyLink(
        fullCaption: true,
        notice: 'Copied for $channelName — paste to share!',
      );
      return;
    }
    if (copyCaptionFirst) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Caption & link copied — paste in $channelName!'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final encodedMsg = Uri.encodeComponent(_composedMessage);
    final encodedUrl = Uri.encodeComponent(widget.url);
    final encodedTextOnly = Uri.encodeComponent(
      widget.shareText?.trim().isNotEmpty == true
          ? widget.shareText!.trim()
          : (widget.subtitle?.trim().isNotEmpty == true
                ? '${widget.title} — ${widget.subtitle!.trim()}'
                : '${widget.title} on ISPilo Kenya'),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.share_rounded, color: scheme.primary, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Share ${widget.category}',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Rich Preview Card
          RaisedPanel(
            color: scheme.surfaceContainerLow,
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_previewUri != null || widget.previewIsVideo) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (_previewUri != null)
                            SecureMediaImage(
                              url: _previewUri.toString(),
                              fit: BoxFit.cover,
                              error: ColoredBox(
                                color: scheme.surfaceContainerHighest,
                                child: const Center(
                                  child: Icon(
                                    Icons.image_not_supported_outlined,
                                  ),
                                ),
                              ),
                            )
                          else
                            ColoredBox(
                              color: scheme.surfaceContainerHighest,
                              child: const Center(
                                child: Icon(Icons.videocam_outlined, size: 36),
                              ),
                            ),
                          if (widget.previewIsVideo)
                            const Center(
                              child: CircleAvatar(
                                radius: 24,
                                backgroundColor: Colors.black54,
                                child: Icon(
                                  Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 32,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    const BrandMark(size: 34),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.category.toUpperCase(),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                            ),
                          ),
                          Text(
                            widget.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.badge != null &&
                        widget.badge!.trim().isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          widget.badge!.trim(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (widget.subtitle != null &&
                    widget.subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    widget.subtitle!.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.link_rounded, size: 16, color: scheme.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          widget.url,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.md),

          // Direct In-App ISPilo Chat Forwarding
          FilledButton.tonalIcon(
            onPressed: _openInAppChatShare,
            icon: const Icon(Icons.forum_outlined, size: 19),
            label: const Text('Send in ISPilo Chat'),
          ),

          const SizedBox(height: AppSpacing.md),

          // Primary One-Tap External Targets
          Wrap(
            alignment: WrapAlignment.spaceEvenly,
            spacing: 12,
            runSpacing: 12,
            children: [
              _ShareTargetButton(
                label: 'WhatsApp',
                icon: Icons.chat_rounded,
                background: const Color(0xFF25D366),
                foreground: Colors.white,
                onTap: () => _launchChannel(
                  targetUrl: 'https://wa.me/?text=$encodedMsg',
                  channelName: 'WhatsApp',
                ),
              ),
              _ShareTargetButton(
                label: 'Telegram',
                icon: Icons.send_rounded,
                background: const Color(0xFF229ED9),
                foreground: Colors.white,
                onTap: () => _launchChannel(
                  targetUrl:
                      'https://t.me/share/url?url=$encodedUrl&text=$encodedTextOnly',
                  channelName: 'Telegram',
                ),
              ),
              _ShareTargetButton(
                label: 'X',
                icon: Icons.alternate_email_rounded,
                background: isDark ? Colors.white : const Color(0xFF14171A),
                foreground: isDark ? Colors.black : Colors.white,
                onTap: () => _launchChannel(
                  targetUrl:
                      'https://twitter.com/intent/tweet?text=$encodedTextOnly&url=$encodedUrl',
                  channelName: 'X',
                ),
              ),
              _ShareTargetButton(
                label: 'Instagram',
                icon: Icons.camera_alt_rounded,
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFFF58529),
                    Color(0xFFDD2A7B),
                    Color(0xFF8134AF),
                  ],
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                ),
                foreground: Colors.white,
                onTap: () => _launchChannel(
                  targetUrl: 'https://www.instagram.com/',
                  channelName: 'Instagram',
                  copyCaptionFirst: true,
                ),
              ),
              _ShareTargetButton(
                label: _copied ? 'Copied' : 'Copy Link',
                icon: _copied ? Icons.check_rounded : Icons.copy_rounded,
                background: scheme.primaryContainer,
                foreground: scheme.onPrimaryContainer,
                onTap: () => _copyLink(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChatShareResult {
  const _ChatShareResult({
    required this.recipientId,
    required this.displayLabel,
    required this.avatarUrl,
  });
  final String recipientId;
  final String displayLabel;
  final String avatarUrl;
}

class _IspiloChatSharePicker extends ConsumerStatefulWidget {
  const _IspiloChatSharePicker({required this.cardPayload});
  final Map<String, String> cardPayload;

  @override
  ConsumerState<_IspiloChatSharePicker> createState() =>
      _IspiloChatSharePickerState();
}

class _IspiloChatSharePickerState
    extends ConsumerState<_IspiloChatSharePicker> {
  final _searchCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  Timer? _debounce;
  List<SocialDirectoryUser> _searchResults = const [];
  bool _searching = false;
  String? _sendingUserId;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) {
    _debounce?.cancel();
    final q = raw.trim();
    if (q.length < 2) {
      setState(() {
        _searchResults = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 280), () async {
      try {
        final items = await ref.read(socialRepositoryProvider).searchUsers(q);
        if (mounted) {
          setState(() {
            _searchResults = items;
            _searching = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  Future<void> _sendTo({
    required String recipientId,
    required String label,
    required String avatarUrl,
  }) async {
    if (_sendingUserId != null) return;
    setState(() => _sendingUserId = recipientId);
    try {
      final repo = ref.read(socialRepositoryProvider);
      final conv = await repo.openSocialConversation(recipientId);
      final convId = '${conv['id'] ?? ''}';
      if (convId.isEmpty) throw StateError('No conversation id');
      await repo.sendSocialMessage(
        convId,
        _noteCtrl.text.trim(),
        sharedCard: widget.cardPayload,
      );
      ref.invalidate(chatConversationsProvider(''));
      if (!mounted) return;
      Navigator.of(context).pop(
        _ChatShareResult(
          recipientId: recipientId,
          displayLabel: label,
          avatarUrl: avatarUrl,
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() => _sendingUserId = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not send into chat. Try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final myProfile = ref.watch(currentProfileProvider).asData?.value;
    final recentConvs =
        ref.watch(chatConversationsProvider('')).asData?.value ?? const [];
    final recentSocialPeers = recentConvs
        .where(
          (c) =>
              c.peerId.isNotEmpty &&
              (myProfile == null || c.peerId != myProfile.userId),
        )
        .take(12)
        .toList(growable: false);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Send in ISPilo Chat',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _noteCtrl,
              maxLines: 2,
              minLines: 1,
              decoration: const InputDecoration(
                hintText: 'Add an optional message…',
                prefixIcon: Icon(Icons.edit_note_rounded),
                isDense: true,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: _searchCtrl,
              onChanged: _onQueryChanged,
              decoration: const InputDecoration(
                hintText: 'Search @username, company, or phone…',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
            if (_searching) const LinearProgressIndicator(),
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (myProfile != null &&
                      myProfile.userId.isNotEmpty &&
                      _searchCtrl.text.trim().isEmpty)
                    _RecipientShareTile(
                      label: 'You (${myProfile.displayHandle})',
                      subtitle: 'Save to your personal messages',
                      avatarUrl: myProfile.avatarUrl,
                      iconOverride: Icons.bookmark_added_outlined,
                      sending: _sendingUserId == myProfile.userId,
                      onSend: () => _sendTo(
                        recipientId: myProfile.userId,
                        label: 'You (${myProfile.displayHandle})',
                        avatarUrl: myProfile.avatarUrl,
                      ),
                    ),
                  if (_searchCtrl.text.trim().length >= 2) ...[
                    for (final user in _searchResults)
                      _RecipientShareTile(
                        label: user.displayTitle,
                        subtitle: user.isSelf
                            ? 'Save to your personal messages'
                            : (user.role.isEmpty ? 'ISPilo member' : user.role),
                        avatarUrl: user.avatarUrl,
                        sending: _sendingUserId == user.id,
                        onSend: () => _sendTo(
                          recipientId: user.id,
                          label: user.displayTitle,
                          avatarUrl: user.avatarUrl,
                        ),
                      ),
                    if (!_searching && _searchResults.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Text(
                          'No matching users found.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ] else ...[
                    for (final conv in recentSocialPeers)
                      _RecipientShareTile(
                        label: conv.peerName.isNotEmpty
                            ? conv.peerName
                            : conv.title,
                        subtitle: 'Recent chat',
                        avatarUrl: conv.peerAvatar,
                        sending: _sendingUserId == conv.peerId,
                        onSend: () => _sendTo(
                          recipientId: conv.peerId,
                          label: conv.peerName.isNotEmpty
                              ? conv.peerName
                              : conv.title,
                          avatarUrl: conv.peerAvatar,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecipientShareTile extends StatelessWidget {
  const _RecipientShareTile({
    required this.label,
    required this.subtitle,
    required this.avatarUrl,
    required this.sending,
    required this.onSend,
    this.iconOverride,
  });

  final String label;
  final String subtitle;
  final String avatarUrl;
  final bool sending;
  final VoidCallback onSend;
  final IconData? iconOverride;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final uri = UrlAllowlist.parse(avatarUrl);
    final clean = label
        .replaceFirst('You (', '')
        .replaceFirst(')', '')
        .replaceFirst('@', '')
        .trim();
    final initial = clean.isEmpty ? '?' : clean[0].toUpperCase();
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: CircleAvatar(
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
        child: iconOverride != null && uri == null
            ? Icon(iconOverride, size: 19)
            : (uri == null
                  ? Text(
                      initial,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    )
                  : SecureMediaAvatar(
                      url: uri.toString(),
                      radius: 20,
                      fallback: Text(initial),
                    )),
      ),
      title: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: sending
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : FilledButton.tonal(onPressed: onSend, child: const Text('Send')),
    );
  }
}

class _ShareTargetButton extends StatelessWidget {
  const _ShareTargetButton({
    required this.label,
    required this.icon,
    required this.foreground,
    required this.onTap,
    this.background,
    this.gradient,
  });

  final String label;
  final IconData icon;
  final Color? background;
  final Gradient? gradient;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: SizedBox(
        width: 68,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: gradient == null ? background : null,
                gradient: gradient,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, color: foreground, size: 23),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
