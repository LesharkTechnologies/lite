import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/soft_surface.dart';
import '../chat/data/chat_realtime.dart';
import 'providers.dart';

class SocialChatScreen extends ConsumerStatefulWidget {
  const SocialChatScreen({
    super.key,
    required this.recipientId,
    this.recipientName = 'ISPilo user',
  });
  final String recipientId;
  final String recipientName;
  @override
  ConsumerState<SocialChatScreen> createState() => _SocialChatScreenState();
}

class _SocialChatScreenState extends ConsumerState<SocialChatScreen> {
  final _message = TextEditingController();
  Timer? _poller;
  SocialChatRealtime? _realtime;
  StreamSubscription<ChatRealtimeEvent>? _liveSubscription;
  Timer? _typingTimer;
  Timer? _selfTypingTimer;
  String? _realtimeStartedFor;
  bool _sending = false;
  bool _peerTyping = false;

  @override
  void initState() {
    super.initState();
    _poller = Timer.periodic(
      const Duration(seconds: 8),
      (_) => ref
          .read(socialChatProvider(widget.recipientId).notifier)
          .refreshMessages(),
    );
  }

  @override
  void dispose() {
    _poller?.cancel();
    _liveSubscription?.cancel();
    _realtime?.close();
    _typingTimer?.cancel();
    _selfTypingTimer?.cancel();
    _message.dispose();
    super.dispose();
  }

  Future<void> _startRealtime(String conversationId) async {
    if (_realtimeStartedFor == conversationId) return;
    _realtimeStartedFor = conversationId;
    final realtime = SocialChatRealtime(
      ref.read(safeDioProvider),
      conversationId,
    );
    _realtime = realtime;
    _liveSubscription = realtime.events.listen((event) {
      if (!mounted) return;
      final ctrl = ref.read(socialChatProvider(widget.recipientId).notifier);
      if (event.type == 'social_chat_message') ctrl.refreshMessages();
      if (event.type == 'social_chat_accepted') ctrl.setStatus('accepted');
      if (event.type == 'social_chat_declined') ctrl.setStatus('blocked');
      if (event.type == 'typing') {
        setState(() => _peerTyping = true);
        _typingTimer?.cancel();
        _typingTimer = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _peerTyping = false);
        });
      }
      if (event.type == 'stopped_typing') {
        setState(() => _peerTyping = false);
      }
    });
    await realtime.connect();
  }

  Future<void> _send(String conversationId) async {
    final body = _message.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(socialRepositoryProvider)
          .sendSocialMessage(conversationId, body);
      _message.clear();
      await ref
          .read(socialChatProvider(widget.recipientId).notifier)
          .refreshMessages();
    } catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _accept(String conversationId) async {
    try {
      await ref
          .read(socialRepositoryProvider)
          .acceptSocialConversation(conversationId);
      if (mounted) {
        ref
            .read(socialChatProvider(widget.recipientId).notifier)
            .setStatus('accepted');
      }
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _decline(String conversationId) async {
    try {
      await ref
          .read(socialRepositoryProvider)
          .declineSocialConversation(conversationId);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  void _showError(Object error) {
    var message = 'Could not complete that chat action.';
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['message'] != null)
        message = data['message'].toString();
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _reportTarget({
    required String title,
    required Future<void> Function(String reason) submit,
    required String successText,
  }) async {
    final ctrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Reason',
            hintText: 'Describe the issue...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Report'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (reason == null || reason.isEmpty) return;
    try {
      await submit(reason);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(successText)));
      }
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/social'),
        title: Text(widget.recipientName),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'report_user') {
                _reportTarget(
                  title: 'Report ${widget.recipientName}',
                  submit: (reason) => ref
                      .read(socialRepositoryProvider)
                      .reportUser(widget.recipientId, reason),
                  successText: 'User reported for moderation.',
                );
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'report_user', child: Text('Report user')),
            ],
          ),
        ],
      ),
      body: ResponsivePageFrame(
        maxWidth: 820,
        child: ref
            .watch(socialChatProvider(widget.recipientId))
            .when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Could not open conversation.'),
                    const SizedBox(height: AppSpacing.sm),
                    FilledButton.tonalIcon(
                      onPressed: () =>
                          ref.invalidate(socialChatProvider(widget.recipientId)),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
              data: (session) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _startRealtime(session.conversationId);
                });
                final messages = session.messages;
                return Column(
                  children: [
                    if (session.status == 'pending')
                      Container(
                        width: double.infinity,
                        color: scheme.secondaryContainer,
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        child: Text(
                          session.isRecipient
                              ? 'Message request. Reply twice or accept to continue chatting.'
                              : 'Message request sent. You can send up to three messages until it is accepted.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    if (session.isRecipient && session.status == 'pending')
                      Align(
                        alignment: Alignment.centerRight,
                        child: Wrap(
                          children: [
                            TextButton.icon(
                              onPressed: () => _decline(session.conversationId),
                              icon: const Icon(Icons.close),
                              label: const Text('Decline'),
                            ),
                            TextButton.icon(
                              onPressed: () => _accept(session.conversationId),
                              icon: const Icon(Icons.check),
                              label: const Text('Accept chat'),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: messages.isEmpty
                          ? const Center(child: Text('Start the conversation.'))
                          : ListView.builder(
                              reverse: true,
                              padding: const EdgeInsets.all(AppSpacing.md),
                              itemCount: messages.length,
                              itemBuilder: (_, index) {
                                final item =
                                    messages[messages.length - 1 - index];
                            final mine =
                                item['sender_id']?.toString() !=
                                widget.recipientId;
                            final msgId = item['id']?.toString() ?? '';
                            return Align(
                              alignment: mine
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: GestureDetector(
                                onLongPress: !mine && msgId.isNotEmpty
                                    ? () => _reportTarget(
                                        title: 'Report message',
                                        submit: (reason) => ref
                                            .read(socialRepositoryProvider)
                                            .reportChatMessage(msgId, reason),
                                        successText:
                                            'Message reported for moderation.',
                                      )
                                    : null,
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  constraints: const BoxConstraints(
                                    maxWidth: 320,
                                  ),
                                  decoration: BoxDecoration(
                                    color: mine
                                        ? scheme.primaryContainer
                                        : scheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Text('${item['body'] ?? ''}'),
                                ),
                              ),
                            );
                          },
                        ),
                ),
                if (_peerTyping)
                  const Padding(
                    padding: EdgeInsets.only(left: AppSpacing.sm, bottom: 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Typing…'),
                    ),
                  ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sm,
                      4,
                      AppSpacing.sm,
                      AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _message,
                            minLines: 1,
                            maxLines: 4,
                            onChanged: (value) {
                              _realtime?.sendTyping(value.trim().isNotEmpty);
                              _selfTypingTimer?.cancel();
                              if (value.trim().isNotEmpty) {
                                _selfTypingTimer = Timer(
                                  const Duration(seconds: 2),
                                  () => _realtime?.sendTyping(false),
                                );
                              }
                            },
                            decoration: const InputDecoration(
                              hintText: 'Write a message',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: _sending
                              ? null
                              : () => _send(session.conversationId),
                          icon: const Icon(Icons.send),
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
    );
  }
}
