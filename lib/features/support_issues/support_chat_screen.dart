import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/system_state_view.dart';
import '../chat/data/chat_realtime.dart';
import 'data/support_chat_repository.dart';

/// Full-screen Support Live Chat screen (Customer/Provider <-> Agent/Admin).
class SupportChatScreen extends ConsumerWidget {
  const SupportChatScreen({
    super.key,
    this.threadId,
    this.isAdmin = false,
  });

  final String? threadId;
  final bool isAdmin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Row(
          children: [
            const BrandMark(size: 32),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isAdmin ? 'Support Thread' : 'Ispilo Support · Agent',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    isAdmin
                        ? 'Replies appear as Agent in customer chat'
                        : 'Live support & instant assistance',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: SupportLiveChatView(
            threadId: threadId,
            isAdmin: isAdmin,
          ),
        ),
      ),
    );
  }
}

/// Reusable live support chat box with WebSocket typing/reply sync.
/// Used in [SupportChatScreen], the floating live chat widget, and Admin Console.
class SupportLiveChatView extends ConsumerStatefulWidget {
  const SupportLiveChatView({
    super.key,
    this.threadId,
    this.isAdmin = false,
    this.compact = false,
  });

  final String? threadId;
  final bool isAdmin;
  final bool compact;

  @override
  ConsumerState<SupportLiveChatView> createState() =>
      _SupportLiveChatViewState();
}

class _SupportLiveChatViewState extends ConsumerState<SupportLiveChatView> {
  final _ctrl = TextEditingController();
  final _focusNode = FocusNode();
  final _scrollCtrl = ScrollController();
  SupportChatRealtime? _realtime;
  StreamSubscription<ChatRealtimeEvent>? _sub;
  Timer? _typingTimer;
  Timer? _selfTypingTimer;
  DateTime? _lastTypingSentAt;
  String? _connectedThreadId;
  bool _peerTyping = false;
  bool _sending = false;
  bool _socketConnected = false;

  static const _adminQuickReplies = <String>[
    'Hello! How can we help you today?',
    'We are checking your account and will update you shortly.',
    'Please share your job ID or phone number so we can assist.',
    'Your issue has been resolved. Let us know if you need anything else.',
  ];

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) _stopSelfTyping();
    });
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    _selfTypingTimer?.cancel();
    _sub?.cancel();
    _realtime?.close();
    _focusNode.dispose();
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _stopSelfTyping() {
    _selfTypingTimer?.cancel();
    _selfTypingTimer = null;
    _lastTypingSentAt = null;
    _realtime?.sendTyping(false);
  }

  void _ensureSocket(String threadId) {
    if (threadId.isEmpty || _connectedThreadId == threadId) return;
    _connectedThreadId = threadId;
    _sub?.cancel();
    _realtime?.close();
    final rt = SupportChatRealtime(ref.read(safeDioProvider), threadId);
    _realtime = rt;
    rt.status.addListener(() {
      if (mounted) {
        setState(() {
          _socketConnected = rt.status.value == ChatSocketStatus.connected;
        });
      }
    });
    _sub = rt.events.listen((event) {
      if (!mounted) return;
      if (event.type == 'chat_message') {
        _refresh();
        final senderRole = '${event.data['sender_role'] ?? ''}';
        if ((widget.isAdmin && senderRole == 'user') ||
            (!widget.isAdmin && senderRole != 'user')) {
          setState(() => _peerTyping = false);
          rt.sendMarkRead();
        }
      } else if (event.type == 'typing') {
        final fromAdmin = event.data['is_admin'] == true ||
            event.data['sender_label'] == 'Agent';
        if ((!widget.isAdmin && fromAdmin) || (widget.isAdmin && !fromAdmin)) {
          setState(() => _peerTyping = true);
          _typingTimer?.cancel();
          _typingTimer = Timer(const Duration(seconds: 3), () {
            if (mounted) setState(() => _peerTyping = false);
          });
        }
      } else if (event.type == 'stopped_typing') {
        _typingTimer?.cancel();
        if (mounted) setState(() => _peerTyping = false);
      }
    });
    rt.connect();
  }

  void _refresh() {
    if (widget.isAdmin && widget.threadId != null) {
      ref.invalidate(adminSupportThreadDetailProvider(widget.threadId!));
      ref.invalidate(adminSupportThreadsProvider);
    } else {
      ref.invalidate(mySupportChatProvider);
    }
  }

  Future<void> _send([String? overrideText]) async {
    final text = (overrideText ?? _ctrl.text).trim();
    if (text.isEmpty || _sending) return;
    _stopSelfTyping();
    setState(() => _sending = true);
    try {
      final repo = ref.read(supportChatRepositoryProvider);
      if (widget.isAdmin && widget.threadId != null) {
        await repo.adminReply(widget.threadId!, text);
      } else {
        await repo.sendMessage(text);
      }
      if (overrideText == null) _ctrl.clear();
      _refresh();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not send message. Try again.')),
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
    final status = AppStatusColors.of(context);
    final snapshotAsync = (widget.isAdmin && widget.threadId != null)
        ? ref.watch(adminSupportThreadDetailProvider(widget.threadId!))
        : ref.watch(mySupportChatProvider);

    return snapshotAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: SkeletonBox(height: 220, radius: AppRadius.lg),
      ),
      error: (_, _) => SystemStateView(
        variant: SystemStateVariant.offline,
        statusLabel: 'Support chat unavailable',
        title: 'Could not load support chat',
        body: 'Check your connection and try again.',
        primaryLabel: 'Retry',
        onPrimary: _refresh,
      ),
      data: (snapshot) {
        _ensureSocket(snapshot.thread.id);
        final messages = snapshot.messages;
        final peerLabel = widget.isAdmin
            ? '${snapshot.thread.userName}${snapshot.thread.userPhone.isNotEmpty ? ' · ${snapshot.thread.userPhone}' : ''}'
            : 'Agent';

        return Column(
          children: [
            // Live status strip
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _socketConnected
                          ? status.success
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _peerTyping
                          ? (widget.isAdmin
                              ? '$peerLabel is typing…'
                              : 'Agent is replying…')
                          : (widget.isAdmin
                              ? peerLabel
                              : 'Agent · ${_socketConnected ? 'Online' : 'Live support'}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: _peerTyping
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (!widget.isAdmin && snapshot.adminPhone.isNotEmpty)
                    Text(
                      snapshot.adminPhone,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),

            // Messages list
            Expanded(
              child: messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const BrandMark(size: 44),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              widget.isAdmin
                                  ? 'No messages in this thread yet.'
                                  : 'Say hello to Ispilo Support',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.isAdmin
                                  ? 'Use a quick reply below or type your message.'
                                  : 'Send a message below. An Agent or Ispilo Team member will reply right here.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollCtrl,
                      reverse: true,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final msg = messages[messages.length - 1 - index];
                        final olderMsg = index + 1 < messages.length
                            ? messages[messages.length - 2 - index]
                            : null;
                        final showDateSeparator =
                            olderMsg == null ||
                            !_sameSupportChatDay(
                              msg.createdAt,
                              olderMsg.createdAt,
                            );
                        final isMine = widget.isAdmin
                            ? msg.isFromAgent
                            : !msg.isFromAgent;
                        return Column(
                          children: [
                            if (showDateSeparator)
                              _SupportChatDaySeparator(date: msg.createdAt),
                            Align(
                              alignment: isMine
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                constraints: BoxConstraints(
                                  maxWidth: widget.compact ? 260 : 480,
                                ),
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: isMine
                                      ? scheme.primaryContainer
                                      : scheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.lg,
                                  ),
                                  border: Border.all(
                                    color: isMine
                                        ? scheme.primary.withValues(alpha: 0.3)
                                        : scheme.outlineVariant,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      msg.isFromAgent
                                          ? 'Agent'
                                          : (msg.senderLabel.isEmpty
                                                ? 'Customer'
                                                : msg.senderLabel),
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: isMine
                                                ? scheme.onPrimaryContainer
                                                : scheme.primary,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      msg.body,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: isMine
                                                ? scheme.onPrimaryContainer
                                                : scheme.onSurface,
                                          ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      DateFormat('h:mm a').format(
                                        msg.createdAt.toLocal(),
                                      ),
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontSize: 10,
                                            color: (isMine
                                                    ? scheme
                                                          .onPrimaryContainer
                                                    : scheme.onSurfaceVariant)
                                                .withValues(alpha: 0.75),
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
            ),

            // Admin quick-reply chips
            if (widget.isAdmin)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  6,
                  AppSpacing.md,
                  4,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  border: Border(
                    top: BorderSide(color: scheme.outlineVariant),
                  ),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final q in _adminQuickReplies)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ActionChip(
                            label: Text(
                              q,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onPressed: _sending ? null : () => _send(q),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

            // Composer (Enter key for new line, Send button to submit)
            Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                8,
                AppSpacing.md,
                10,
              ),
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(
                  top: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        focusNode: _focusNode,
                        minLines: 1,
                        maxLines: 4,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        onChanged: (v) {
                          if (v.trim().isEmpty) {
                            _stopSelfTyping();
                            return;
                          }
                          final now = DateTime.now();
                          if (_lastTypingSentAt == null ||
                              now.difference(_lastTypingSentAt!) >=
                                  const Duration(milliseconds: 2500)) {
                            _lastTypingSentAt = now;
                            _realtime?.sendTyping(true);
                          }
                          _selfTypingTimer?.cancel();
                          _selfTypingTimer = Timer(
                            const Duration(seconds: 3),
                            () {
                              _lastTypingSentAt = null;
                              _realtime?.sendTyping(false);
                            },
                          );
                        },
                        decoration: InputDecoration(
                          hintText: widget.isAdmin
                              ? 'Reply as Agent…'
                              : 'Ask Ispilo Support…',
                          isDense: true,
                          filled: true,
                          fillColor: scheme.surfaceContainerLow,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                            borderSide: BorderSide(
                              color: scheme.outlineVariant,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                            borderSide: BorderSide(
                              color: scheme.outlineVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton(
                      onPressed: _sending ? null : () => _send(),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      child: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

bool _sameSupportChatDay(DateTime a, DateTime b) {
  final al = a.toLocal();
  final bl = b.toLocal();
  return al.year == bl.year && al.month == bl.month && al.day == bl.day;
}

class _SupportChatDaySeparator extends StatelessWidget {
  const _SupportChatDaySeparator({required this.date});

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
