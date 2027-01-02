import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/security/url_allowlist.dart';
import '../../../theme/app_tokens.dart';
import '../../media/widgets/secure_media_image.dart';
import '../../profile/providers.dart';
import '../../social/data/social_repository.dart';
import '../../social/providers.dart';
import '../providers.dart';

/// Compact header rendered at the top of a forwarded chat bubble:
/// - `↪ Forwarded from @username` (tapping `@username` opens the original
///   sender's public profile / ISP page / Technician page).
/// - `↪↪ Frequently forwarded · from @username` when [forwardCount] >= 5.
/// - `↪ Forwarded` when origin attribution was omitted (e.g. forwarded from
///   personal self-notes or deleted account).
class ForwardedMessageBanner extends StatelessWidget {
  const ForwardedMessageBanner({
    super.key,
    required this.fromUserId,
    required this.fromHandle,
    this.fromRole = '',
    this.fromTechId = '',
    this.forwardCount = 1,
  });

  final String fromUserId;
  final String fromHandle;
  final String fromRole;
  final String fromTechId;
  final int forwardCount;

  void _openOriginalSender(BuildContext context) {
    if (fromUserId.isEmpty) return;
    final role = fromRole.toLowerCase();
    if (role == 'technician' && fromTechId.isNotEmpty) {
      context.push('/technicians/${Uri.encodeComponent(fromTechId)}');
      return;
    }
    if (role == 'isp') {
      context.push('/isps/${Uri.encodeComponent(fromUserId)}');
      return;
    }
    final label = fromHandle.isNotEmpty ? fromHandle : 'ISPilo user';
    context.push(
      '/social/user/${Uri.encodeComponent(fromUserId)}?name=${Uri.encodeQueryComponent(label)}&role=${Uri.encodeQueryComponent(fromRole)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final frequent = forwardCount >= 5;
    final hasAuthor = fromHandle.trim().isNotEmpty && fromUserId.isNotEmpty;
    final prefix = frequent ? 'Frequently forwarded' : 'Forwarded';

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: hasAuthor ? () => _openOriginalSender(context) : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              frequent ? Icons.double_arrow_rounded : Icons.shortcut_rounded,
              size: 13,
              color: scheme.primary,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text.rich(
                TextSpan(
                  style: TextStyle(
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                    color: scheme.onSurfaceVariant,
                  ),
                  children: [
                    TextSpan(text: hasAuthor ? '$prefix from ' : prefix),
                    if (hasAuthor)
                      TextSpan(
                        text: fromHandle.trim(),
                        style: TextStyle(
                          fontStyle: FontStyle.normal,
                          fontWeight: FontWeight.w800,
                          color: scheme.primary,
                        ),
                      ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Multi-recipient zero-reupload Forward bottom sheet shared by
/// `SocialChatScreen` and `JobChatScreen`.
class ChatForwardSheet extends ConsumerStatefulWidget {
  const ChatForwardSheet({
    super.key,
    required this.sourceType,
    required this.sourceMessageId,
    required this.previewText,
    this.sourceMessageIds = const [],
    this.attachmentCount = 0,
    this.sourceIsSelf = false,
  });

  final String sourceType; // 'social' or 'job'
  final String sourceMessageId;
  final List<String> sourceMessageIds;
  final String previewText;
  final int attachmentCount;
  final bool sourceIsSelf;

  static Future<void> show(
    BuildContext context, {
    required String sourceType,
    required String sourceMessageId,
    required String previewText,
    List<String> sourceMessageIds = const [],
    int attachmentCount = 0,
    bool sourceIsSelf = false,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final multiMessage = sourceMessageIds.length > 1;
    final count = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => ChatForwardSheet(
        sourceType: sourceType,
        sourceMessageId: sourceMessageId,
        sourceMessageIds: sourceMessageIds,
        previewText: previewText,
        attachmentCount: attachmentCount,
        sourceIsSelf: sourceIsSelf,
      ),
    );
    if (count != null && count > 0) {
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            multiMessage
                ? 'Selected messages forwarded'
                : (count == 1
                      ? 'Message forwarded'
                      : 'Forwarded to $count conversations'),
          ),
        ),
      );
    }
  }

  @override
  ConsumerState<ChatForwardSheet> createState() => _ChatForwardSheetState();
}

class _ChatForwardSheetState extends ConsumerState<ChatForwardSheet> {
  final _searchCtrl = TextEditingController();
  final _commentCtrl = TextEditingController();
  final Set<String> _selectedUserIds = <String>{};
  final Set<String> _selectedJobIds = <String>{};
  Timer? _debounce;
  List<SocialDirectoryUser> _searchResults = const [];
  bool _searching = false;
  bool _sending = false;
  bool _showMyHandleFromSelf = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  int get _totalSelected => _selectedUserIds.length + _selectedJobIds.length;

  void _toggleUser(String userId) {
    setState(() {
      if (_selectedUserIds.contains(userId)) {
        _selectedUserIds.remove(userId);
      } else if (_selectedUserIds.length < 10) {
        _selectedUserIds.add(userId);
      }
    });
  }

  void _toggleJob(String jobId) {
    setState(() {
      if (_selectedJobIds.contains(jobId)) {
        _selectedJobIds.remove(jobId);
      } else if (_selectedJobIds.length < 5) {
        _selectedJobIds.add(jobId);
      }
    });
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

  Future<void> _submitForward() async {
    if (_sending || _totalSelected == 0) return;
    setState(() => _sending = true);
    try {
      final repo = ref.read(socialRepositoryProvider);
      final ids = widget.sourceMessageIds.isNotEmpty
          ? widget.sourceMessageIds
          : [widget.sourceMessageId];
      final comment = _commentCtrl.text.trim();
      var count = 0;
      for (var i = 0; i < ids.length; i++) {
        final forwarded = await repo.forwardChatMessage(
          sourceType: widget.sourceType,
          sourceMessageId: ids[i],
          recipientUserIds: _selectedUserIds.toList(growable: false),
          targetJobIds: _selectedJobIds.toList(growable: false),
          hideOriginIfSelf: widget.sourceIsSelf && !_showMyHandleFromSelf,
          comment: i == ids.length - 1 ? comment : '',
        );
        count += forwarded;
      }
      ref.invalidate(chatConversationsProvider(''));
      for (final uid in _selectedUserIds) {
        ref.invalidate(socialChatProvider(uid));
      }
      for (final jid in _selectedJobIds) {
        ref.invalidate(jobChatMessagesProvider(jid));
      }
      if (!mounted) return;
      Navigator.of(context).pop(count);
    } catch (_) {
      if (mounted) {
        setState(() => _sending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not forward messages. Please try again.'),
          ),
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

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.shortcut_rounded, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.sourceMessageIds.length > 1
                        ? 'Forward ${widget.sourceMessageIds.length} messages'
                        : 'Forward message',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (widget.attachmentCount > 0)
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
                      '${widget.attachmentCount} media · Instant reuse',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Text(
                widget.previewText.trim().isNotEmpty
                    ? widget.previewText.trim()
                    : (widget.attachmentCount > 0
                          ? 'Photo / media attachment'
                          : 'Shared ISPilo card'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            if (widget.sourceIsSelf) ...[
              const SizedBox(height: 6),
              SwitchListTile.adaptive(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Show my ${myProfile?.displayHandle ?? '@username'} as original sender',
                  style: theme.textTheme.labelMedium,
                ),
                value: _showMyHandleFromSelf,
                onChanged: (v) => setState(() => _showMyHandleFromSelf = v),
              ),
            ],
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
            const SizedBox(height: AppSpacing.xs),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (myProfile != null &&
                      myProfile.userId.isNotEmpty &&
                      _searchCtrl.text.trim().isEmpty)
                    _ForwardSelectableTile(
                      label: 'You (${myProfile.displayHandle})',
                      subtitle: 'Save to your personal messages',
                      avatarUrl: myProfile.avatarUrl,
                      iconOverride: Icons.bookmark_added_outlined,
                      selected: _selectedUserIds.contains(myProfile.userId),
                      onTap: () => _toggleUser(myProfile.userId),
                    ),
                  if (_searchCtrl.text.trim().length >= 2) ...[
                    for (final user in _searchResults)
                      _ForwardSelectableTile(
                        label: user.displayTitle,
                        subtitle: user.isSelf
                            ? 'Save to your personal messages'
                            : (user.role.isEmpty ? 'ISPilo member' : user.role),
                        avatarUrl: user.avatarUrl,
                        selected: _selectedUserIds.contains(user.id),
                        onTap: () => _toggleUser(user.id),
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
                    for (final conv in recentConvs)
                      if (conv.conversationType == 'social' &&
                          conv.peerId.isNotEmpty &&
                          (myProfile == null ||
                              conv.peerId != myProfile.userId))
                        _ForwardSelectableTile(
                          label: conv.peerName.isNotEmpty
                              ? conv.peerName
                              : conv.title,
                          subtitle: 'Direct chat',
                          avatarUrl: conv.peerAvatar,
                          selected: _selectedUserIds.contains(conv.peerId),
                          onTap: () => _toggleUser(conv.peerId),
                        )
                      else if (conv.conversationType == 'job' &&
                          conv.jobId.isNotEmpty)
                        _ForwardSelectableTile(
                          label: conv.peerName.isNotEmpty
                              ? '${conv.peerName} · ${conv.title}'
                              : conv.title,
                          subtitle: 'Job conversation',
                          avatarUrl: conv.peerAvatar,
                          selected: _selectedJobIds.contains(conv.jobId),
                          onTap: () => _toggleJob(conv.jobId),
                        ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _commentCtrl,
                    minLines: 1,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      hintText: 'Add an optional comment…',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _sending || _totalSelected == 0
                      ? null
                      : _submitForward,
                  icon: _sending
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded, size: 17),
                  label: Text(
                    _totalSelected > 0
                        ? 'Forward ($_totalSelected)'
                        : 'Forward',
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

class _ForwardSelectableTile extends StatelessWidget {
  const _ForwardSelectableTile({
    required this.label,
    required this.subtitle,
    required this.avatarUrl,
    required this.selected,
    required this.onTap,
    this.iconOverride,
  });

  final String label;
  final String subtitle;
  final String avatarUrl;
  final bool selected;
  final VoidCallback onTap;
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
    return CheckboxListTile(
      value: selected,
      onChanged: (_) => onTap(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      secondary: CircleAvatar(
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
    );
  }
}
