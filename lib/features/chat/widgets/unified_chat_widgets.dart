import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../../media/widgets/secure_media_image.dart';

/// Shared responsive max width for chat lists, timelines, and info screens
/// across phone, tablet, foldable, and web viewports.
const double kChatMaxContentWidth = 760.0;

/// Proportional bubble max width that never overflows small phones or stretches
/// awkwardly on tablets/desktop web.
double chatBubbleMaxWidth(BuildContext context) =>
    math.min(MediaQuery.of(context).size.width * 0.78, 360.0);

/// Centers chat content and constrains it to [kChatMaxContentWidth].
class UnifiedChatContainer extends StatelessWidget {
  const UnifiedChatContainer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kChatMaxContentWidth),
        child: child,
      ),
    );
  }
}

/// Centered date separator pill shared by 1:1 Chats and Chat Rooms.
class UnifiedChatDateSeparator extends StatelessWidget {
  const UnifiedChatDateSeparator({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// Unified message bubble matching the app's Material color tokens in both
/// light and dark mode.
class UnifiedChatBubble extends StatelessWidget {
  const UnifiedChatBubble({
    super.key,
    required this.isMine,
    required this.timestamp,
    required this.child,
    this.senderName,
    this.replySender,
    this.replyPreview,
    this.selected = false,
    this.isEdited = false,
    this.showReadTick = false,
    this.reactions,
    this.onTap,
    this.onLongPress,
  });

  final bool isMine;
  final String timestamp;
  final Widget child;
  final String? senderName;
  final String? replySender;
  final String? replyPreview;
  final bool selected;
  final bool isEdited;
  final bool showReadTick;
  final Widget? reactions;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = selected
        ? cs.secondaryContainer
        : isMine
        ? cs.primaryContainer
        : cs.surfaceContainerHigh;
    final fg = selected
        ? cs.onSecondaryContainer
        : isMine
        ? cs.onPrimaryContainer
        : cs.onSurface;
    final metaColor = isMine
        ? cs.onPrimaryContainer.withValues(alpha: 0.72)
        : cs.onSurfaceVariant;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          constraints: BoxConstraints(maxWidth: chatBubbleMaxWidth(context)),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMine ? 16 : 4),
              bottomRight: Radius.circular(isMine ? 4 : 16),
            ),
            border: selected
                ? Border.all(color: cs.primary, width: 1.5)
                : null,
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: fg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isMine &&
                    senderName != null &&
                    senderName!.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      senderName!,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (replyPreview != null && replyPreview!.trim().isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: cs.surface.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(8),
                      border: Border(
                        left: BorderSide(color: cs.primary, width: 3),
                      ),
                    ),
                    child: Text(
                      '${replySender?.isNotEmpty == true ? '$replySender: ' : ''}$replyPreview',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                child,
                const SizedBox(height: 3),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$timestamp${isEdited ? ' • edited' : ''}',
                      style: Theme.of(
                        context,
                      ).textTheme.labelSmall?.copyWith(color: metaColor),
                    ),
                    if (showReadTick) ...[
                      const SizedBox(width: 4),
                      Icon(Icons.done_all_rounded, size: 13, color: cs.primary),
                    ],
                  ],
                ),
                if (reactions != null) ...[
                  const SizedBox(height: 4),
                  reactions!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Unified composer bar with optional reply strip, leading actions, rounded
/// pill input, and keyboard-safe padding.
class UnifiedChatComposer extends StatelessWidget {
  const UnifiedChatComposer({
    super.key,
    required this.controller,
    required this.onSend,
    this.focusNode,
    this.hintText = 'Type a message...',
    this.sending = false,
    this.leadingActions = const [],
    this.replyLabel,
    this.onCancelReply,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final VoidCallback onSend;
  final String hintText;
  final bool sending;
  final List<Widget> leadingActions;
  final String? replyLabel;
  final VoidCallback? onCancelReply;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (replyLabel != null)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 6,
            ),
            color: cs.surfaceContainerHighest,
            child: Row(
              children: [
                Icon(Icons.reply_rounded, size: 16, color: cs.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    replyLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: onCancelReply,
                ),
              ],
            ),
          ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 8, 8),
            decoration: BoxDecoration(
              color: cs.surface,
              border: Border(top: BorderSide(color: cs.outlineVariant)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ...leadingActions,
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: hintText,
                      filled: true,
                      fillColor: cs.surfaceContainerHighest,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    onSubmitted: (_) => onSend(),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  onPressed: sending ? null : onSend,
                  icon: sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Shared modal bottom sheet helper with drag handle, safe area, and keyboard
/// inset padding so sheets never clip on small Android/iOS screens.
Future<T?> showUnifiedChatSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: builder(ctx),
    ),
  );
}

/// Cached user avatar across chats & groups. Because `SecureMediaImage` caches
/// by URL, the image stays cached locally and automatically refreshes whenever
/// the user updates their profile picture URL.
///
/// Tapping opens a WhatsApp-style popup with the zoomed profile image and
/// buttons to open the user's profile or start a direct chat.
class CachedUserAvatar extends StatelessWidget {
  const CachedUserAvatar({
    super.key,
    required this.userId,
    required this.displayName,
    required this.avatarUrl,
    this.role = '',
    this.radius = 20,
    this.enablePopup = true,
  });

  final String userId;
  final String displayName;
  final String avatarUrl;
  final String role;
  final double radius;
  final bool enablePopup;

  String get _initial {
    final clean = displayName.replaceFirst('@', '').trim();
    return clean.isEmpty ? '?' : clean[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cleanUrl = avatarUrl.trim();
    final size = radius * 2;
    final avatar = ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: cleanUrl.isNotEmpty
            ? SecureMediaImage(
                url: cleanUrl,
                width: size,
                height: size,
                fit: BoxFit.cover,
              )
            : Container(
                color: cs.primaryContainer,
                alignment: Alignment.center,
                child: Text(
                  _initial,
                  style: TextStyle(
                    color: cs.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                    fontSize: radius * 0.85,
                  ),
                ),
              ),
      ),
    );
    if (!enablePopup) return avatar;
    return GestureDetector(
      onTap: () => showUserAvatarPopup(
        context: context,
        userId: userId,
        displayName: displayName,
        avatarUrl: cleanUrl,
        role: role,
      ),
      child: avatar,
    );
  }
}

/// Opens a compact WhatsApp-style on-screen popup showing a zoomable profile
/// picture with quick actions to open the user's profile or message them.
Future<void> showUserAvatarPopup({
  required BuildContext context,
  required String userId,
  required String displayName,
  required String avatarUrl,
  String role = '',
}) {
  final isCustomer = role.trim().toLowerCase() == 'customer';
  final cs = Theme.of(context).colorScheme;
  final cleanUrl = avatarUrl.trim();
  final cleanInitial = displayName.replaceFirst('@', '').trim();
  final initial = cleanInitial.isEmpty ? '?' : cleanInitial[0].toUpperCase();

  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: cs.surfaceContainerHighest,
              child: Text(
                displayName.isEmpty ? 'ISPilo Member' : displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            AspectRatio(
              aspectRatio: 1,
              child: cleanUrl.isNotEmpty
                  ? InteractiveViewer(
                      minScale: 1,
                      maxScale: 3.5,
                      child: SecureMediaImage(
                        url: cleanUrl,
                        fit: BoxFit.cover,
                      ),
                    )
                  : Container(
                      color: cs.primaryContainer,
                      alignment: Alignment.center,
                      child: Text(
                        initial,
                        style: TextStyle(
                          fontSize: 72,
                          fontWeight: FontWeight.w700,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton.icon(
                    onPressed: userId.isEmpty
                        ? null
                        : () {
                            Navigator.pop(ctx);
                            context.push(
                              '/social/chat/${Uri.encodeComponent(userId)}?name=${Uri.encodeQueryComponent(displayName)}&avatar=${Uri.encodeQueryComponent(cleanUrl)}',
                            );
                          },
                    icon: const Icon(Icons.chat_outlined),
                    label: const Text('Message'),
                  ),
                  if (!isCustomer)
                    TextButton.icon(
                      onPressed: userId.isEmpty
                          ? null
                          : () {
                              Navigator.pop(ctx);
                              context.push(
                                '/social/user/${Uri.encodeComponent(userId)}?name=${Uri.encodeQueryComponent(displayName)}&avatar=${Uri.encodeQueryComponent(cleanUrl)}',
                              );
                            },
                      icon: const Icon(Icons.person_outline_rounded),
                      label: const Text('Profile'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
