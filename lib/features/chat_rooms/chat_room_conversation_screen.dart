import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/app_providers.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../chat/data/chat_realtime.dart';
import '../chat/widgets/chat_link_preview_card.dart';
import '../chat/widgets/unified_chat_widgets.dart';
import '../media/widgets/secure_media_image.dart';
import '../profile/providers.dart';
import 'data/chat_rooms_repository.dart';

const List<String> _kQuickReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];
const List<String> _kEmojiPalette = [
  '😀', '😂', '🤣', '😊', '😍', '🙏', '👍', '👎',
  '🔥', '🎉', '✅', '⚡', '📡', '📶', '🛠️', '💡',
  '📍', '💰', '📄', '📦', '🤝', '❤️', '😮', '😢',
];
const List<String> _kStickerLabels = [
  '👍 Copy that!',
  '✅ Issue resolved',
  '🛠️ On the way',
  '📡 Signal restored',
  '🙏 Asante sana!',
];

class _PendingRoomMessage {
  _PendingRoomMessage({
    required this.tempId,
    required this.content,
    required this.isImage,
    this.file,
    this.replyToId,
  });

  final String tempId;
  final String content;
  final bool isImage;
  final XFile? file;
  final String? replyToId;
  bool failed = false;
  String? errorText;
}

class ChatRoomConversationScreen extends ConsumerStatefulWidget {
  const ChatRoomConversationScreen({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<ChatRoomConversationScreen> createState() =>
      _ChatRoomConversationScreenState();
}

class _ChatRoomConversationScreenState
    extends ConsumerState<ChatRoomConversationScreen> {
  final _msgCtrl = TextEditingController();
  final _focusNode = FocusNode();
  final _scrollCtrl = ScrollController();
  final _picker = ImagePicker();

  ChatRoomRealtime? _realtime;
  StreamSubscription<ChatRealtimeEvent>? _liveSub;
  Timer? _draftTimer;
  Timer? _typingClearTimer;
  Timer? _typingDebounce;

  ChatRoom? _room;
  ChatRoomImageQuota? _quota;
  List<ChatRoomMessage> _messages = const [];
  final List<_PendingRoomMessage> _pending = [];
  final Set<String> _selectedIds = {};
  ChatRoomMessage? _replyTo;

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  bool _sending = false;
  bool _showScrollToBottom = false;
  int _unreadWhileScrolled = 0;
  String? _typingUser;
  String? _error;

  String get _draftKey => 'chat_room_draft_${widget.roomId}';

  bool get _hasSuspiciousMessage {
    final re = RegExp(
      r'(send\s+money|pin\s+number|otp|m-?pesa\s+pin|bit\.ly|tinyurl\.com|pay\s+here\s+now)',
      caseSensitive: false,
    );
    return _messages.take(15).any((m) => !m.isDeleted && re.hasMatch(m.content));
  }

  @override
  void initState() {
    super.initState();
    _restoreDraft();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) {
        _realtime?.sendTyping(false);
      }
    });
    _scrollCtrl.addListener(() {
      final away = _scrollCtrl.hasClients && _scrollCtrl.offset > 220;
      if (away != _showScrollToBottom && mounted) {
        setState(() {
          _showScrollToBottom = away;
          if (!away) _unreadWhileScrolled = 0;
        });
      }
    });
    _msgCtrl.addListener(_onDraftChanged);
    _load(initial: true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _connectRealtime());
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _typingClearTimer?.cancel();
    _typingDebounce?.cancel();
    _realtime?.sendTyping(false);
    _liveSub?.cancel();
    _realtime?.close();
    _msgCtrl.dispose();
    _focusNode.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _connectRealtime() {
    if (!mounted) return;
    final myId = ref.read(currentProfileProvider).asData?.value.userId ?? '';
    final socket = ChatRoomRealtime(ref.read(safeDioProvider), widget.roomId);
    _realtime = socket;
    _liveSub = socket.events.listen((event) {
      if (!mounted) return;
      switch (event.type) {
        case 'room.message.created':
        case 'room.message.updated':
        case 'room.message.deleted':
        case 'room.message.reaction':
          unawaited(_refreshMessages(isLiveNew: event.type == 'room.message.created'));
        case 'room.typing.started':
          if (!isRealtimeEventFromCurrentUser(event.data, myId)) {
            final who = (event.data['user_name'] ?? 'Someone').toString();
            setState(() => _typingUser = who);
            _typingClearTimer?.cancel();
            _typingClearTimer = Timer(const Duration(seconds: 4), () {
              if (mounted) setState(() => _typingUser = null);
            });
          }
        case 'room.typing.stopped':
          if (!isRealtimeEventFromCurrentUser(event.data, myId)) {
            setState(() => _typingUser = null);
          }
      }
    });
    unawaited(socket.connect());
  }

  Future<void> _restoreDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_draftKey) ?? '';
      if (saved.isNotEmpty && mounted && _msgCtrl.text.isEmpty) {
        _msgCtrl.text = saved;
        _msgCtrl.selection = TextSelection.collapsed(offset: saved.length);
      }
    } catch (_) {}
  }

  void _onDraftChanged() {
    final value = _msgCtrl.text;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 350), () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (value.trim().isEmpty) {
          await prefs.remove(_draftKey);
        } else {
          await prefs.setString(_draftKey, value);
        }
      } catch (_) {}
    });
    if (value.trim().isNotEmpty) {
      _realtime?.sendTyping(true);
      _typingDebounce?.cancel();
      _typingDebounce = Timer(const Duration(seconds: 3), () {
        _realtime?.sendTyping(false);
      });
    } else {
      _realtime?.sendTyping(false);
    }
  }

  Future<void> _clearDraft() async {
    _draftTimer?.cancel();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftKey);
    } catch (_) {}
  }

  Future<void> _load({bool initial = false}) async {
    if (initial) setState(() => _loading = true);
    try {
      final repo = ref.read(chatRoomsRepositoryProvider);
      final room = await repo.getRoom(widget.roomId);
      final messages = await repo.listMessages(widget.roomId);
      final quota = await repo.getImageQuota();
      await repo.markRead(widget.roomId);
      _realtime?.sendMarkRead();
      if (!mounted) return;
      setState(() {
        _room = room;
        _messages = messages;
        _hasMore = messages.length >= 50;
        _quota = quota;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      final is403 = e.toString().contains('403');
      setState(() {
        _error = is403
            ? 'You must be an active member to view this room.'
            : 'Could not load room: $e';
        _loading = false;
      });
    }
  }

  Future<void> _refreshMessages({bool isLiveNew = false}) async {
    if (!mounted) return;
    try {
      final repo = ref.read(chatRoomsRepositoryProvider);
      final messages = await repo.listMessages(widget.roomId);
      if (!mounted) return;
      setState(() {
        _messages = messages;
        if (isLiveNew && _showScrollToBottom) {
          _unreadWhileScrolled++;
        }
      });
      if (!_showScrollToBottom) {
        unawaited(repo.markRead(widget.roomId));
        _realtime?.sendMarkRead();
      }
    } catch (_) {}
  }

  Future<void> _loadOlder() async {
    if (_loadingMore || !_hasMore || _messages.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final oldest = _messages.last.createdAt.toUtc().toIso8601String();
      final older = await ref
          .read(chatRoomsRepositoryProvider)
          .listMessages(widget.roomId, before: oldest);
      if (!mounted) return;
      setState(() {
        final seen = _messages.map((m) => m.id).toSet();
        _messages = [..._messages, ...older.where((m) => !seen.contains(m.id))];
        _hasMore = older.length >= 50;
      });
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _sendText([String? overrideText]) async {
    final text = (overrideText ?? _msgCtrl.text).trim();
    if (text.isEmpty || _sending) return;
    final replyId = _replyTo?.id;
    final pending = _PendingRoomMessage(
      tempId: 'tmp_${DateTime.now().microsecondsSinceEpoch}',
      content: text,
      isImage: false,
      replyToId: replyId,
    );
    if (overrideText == null) {
      _msgCtrl.clear();
      unawaited(_clearDraft());
    }
    _realtime?.sendTyping(false);
    setState(() {
      _sending = true;
      _replyTo = null;
      _pending.insert(0, pending);
    });
    await _deliverPending(pending);
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _deliverPending(_PendingRoomMessage pending) async {
    try {
      final repo = ref.read(chatRoomsRepositoryProvider);
      if (pending.isImage && pending.file != null) {
        await repo.sendImageMessage(
          roomId: widget.roomId,
          file: pending.file!,
          caption: pending.content,
          replyToMessageId: pending.replyToId,
        );
        final updatedQuota = await repo.getImageQuota();
        if (mounted) setState(() => _quota = updatedQuota);
      } else {
        await repo.sendMessage(
          widget.roomId,
          pending.content,
          replyToMessageId: pending.replyToId,
        );
      }
      if (!mounted) return;
      setState(() => _pending.removeWhere((p) => p.tempId == pending.tempId));
      await _refreshMessages();
    } on ChatRoomImageLimitException catch (e) {
      if (!mounted) return;
      setState(() {
        _pending.removeWhere((p) => p.tempId == pending.tempId);
        _quota = ChatRoomImageQuota(
          limit: e.limit,
          used: e.used,
          remaining: e.remaining,
          resetAt: e.resetAt ?? '',
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${e.message} (${e.used} of ${e.limit} daily images used.)',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        pending.failed = true;
        pending.errorText = pending.isImage
            ? 'Upload failed (quota not used). Tap to retry.'
            : 'Send failed. Tap to retry.';
      });
    }
  }

  Future<void> _pickAndSendImage() async {
    if (_quota != null && _quota!.exhausted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '$kChatRoomDailyImageLimitMsg (7 of 7 daily images used.)',
          ),
        ),
      );
      return;
    }
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1600,
    );
    if (file == null || !mounted) return;
    final caption = _msgCtrl.text.trim();
    final replyId = _replyTo?.id;
    _msgCtrl.clear();
    unawaited(_clearDraft());
    final pending = _PendingRoomMessage(
      tempId: 'img_${DateTime.now().microsecondsSinceEpoch}',
      content: caption,
      isImage: true,
      file: file,
      replyToId: replyId,
    );
    setState(() {
      _sending = true;
      _replyTo = null;
      _pending.insert(0, pending);
    });
    await _deliverPending(pending);
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _openEmojiPicker() async {
    await showUnifiedChatSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Emojis', style: Theme.of(ctx).textTheme.titleSmall),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _kEmojiPalette
                    .map(
                      (e) => InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          _msgCtrl.text = '${_msgCtrl.text}$e';
                          _msgCtrl.selection = TextSelection.collapsed(
                            offset: _msgCtrl.text.length,
                          );
                          Navigator.pop(ctx);
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Text(e, style: const TextStyle(fontSize: 24)),
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
              const SizedBox(height: AppSpacing.md),
              Text('Quick Stickers', style: Theme.of(ctx).textTheme.titleSmall),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _kStickerLabels
                    .map(
                      (s) => ActionChip(
                        label: Text(s),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _sendText(s);
                        },
                      ),
                    )
                    .toList(growable: false),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openRichCardSheet() async {
    await showUnifiedChatSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.request_quote_outlined),
              title: const Text('Share Quotation Link'),
              onTap: () {
                Navigator.pop(ctx);
                _insertTemplate('📄 Quotation: https://ispilo.co.ke/quotation/');
              },
            ),
            ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: const Text('Share Mall Product'),
              onTap: () {
                Navigator.pop(ctx);
                _insertTemplate('📦 Product: https://ispilo.co.ke/mall/listing/');
              },
            ),
            ListTile(
              leading: const Icon(Icons.work_outline_rounded),
              title: const Text('Share Job Link'),
              onTap: () {
                Navigator.pop(ctx);
                _insertTemplate('🛠️ Job: https://ispilo.co.ke/jobs/');
              },
            ),
            ListTile(
              leading: const Icon(Icons.location_on_outlined),
              title: const Text('Share Location Pin'),
              onTap: () {
                Navigator.pop(ctx);
                _insertTemplate('📍 Location: Nairobi, Kenya');
              },
            ),
            ListTile(
              leading: const Icon(Icons.contact_phone_outlined),
              title: const Text('Share Contact Card'),
              onTap: () {
                Navigator.pop(ctx);
                final me = ref.read(currentProfileProvider).asData?.value;
                _insertTemplate(
                  '👤 Contact: ${me?.displayHandle ?? 'ISPilo Member'}',
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _insertTemplate(String template) {
    _msgCtrl.text = template;
    _msgCtrl.selection = TextSelection.collapsed(offset: template.length);
    _focusNode.requestFocus();
  }

  Future<void> _openRoomSearchSheet() async {
    final ctrl = TextEditingController();
    var type = '';
    var results = const <ChatRoomMessage>[];
    var searching = false;

    await showUnifiedChatSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          Future<void> run() async {
            setSheet(() => searching = true);
            try {
              final out = await ref
                  .read(chatRoomsRepositoryProvider)
                  .searchMessages(widget.roomId, query: ctrl.text, type: type);
              setSheet(() {
                results = out;
                searching = false;
              });
            } catch (_) {
              setSheet(() => searching = false);
            }
          }

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.72,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                children: [
                  TextField(
                    controller: ctrl,
                    decoration: InputDecoration(
                      hintText: 'Search messages in room...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.arrow_forward_rounded),
                        onPressed: run,
                      ),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (_) => run(),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      for (final opt in const [
                        ('', 'All'),
                        ('image', 'Photos'),
                        ('links', 'Links'),
                      ]) ...[
                        ChoiceChip(
                          label: Text(opt.$2),
                          selected: type == opt.$1,
                          onSelected: (_) {
                            setSheet(() => type = opt.$1);
                            run();
                          },
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Expanded(
                    child: searching
                        ? const Center(child: CircularProgressIndicator())
                        : results.isEmpty
                        ? const Center(child: Text('No matching messages.'))
                        : ListView.separated(
                            itemCount: results.length,
                            separatorBuilder: (_, _) => const Divider(height: 1),
                            itemBuilder: (_, i) {
                              final m = results[i];
                              return ListTile(
                                title: Text(m.senderName),
                                subtitle: Text(
                                  m.content.isNotEmpty ? m.content : 'Photo',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: Text(
                                  DateFormat('d MMM').format(m.createdAt.toLocal()),
                                  style: Theme.of(ctx).textTheme.labelSmall,
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _backupRoom() async {
    try {
      final data = await ref
          .read(chatRoomsRepositoryProvider)
          .backupRoom(widget.roomId);
      await Clipboard.setData(ClipboardData(text: jsonEncode(data)));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Room backup copied (${data['count'] ?? 0} messages).',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Backup failed: $e')));
    }
  }

  Future<void> _togglePinRoom() async {
    final room = _room;
    if (room == null) return;
    await ref
        .read(chatRoomsRepositoryProvider)
        .setPinned(widget.roomId, !room.isPinned);
    await _load();
  }

  Future<void> _toggleArchiveRoom() async {
    final room = _room;
    if (room == null) return;
    await ref
        .read(chatRoomsRepositoryProvider)
        .setArchived(widget.roomId, !room.isArchived);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(room.isArchived ? 'Room unarchived.' : 'Room archived.'),
      ),
    );
    if (!room.isArchived) context.pop();
  }

  Future<void> _copySelected() async {
    final texts = _messages
        .where((m) => _selectedIds.contains(m.id) && !m.isDeleted)
        .map((m) => '${m.senderName}: ${m.content}')
        .join('\n');
    if (texts.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: texts));
    }
    if (mounted) {
      setState(() => _selectedIds.clear());
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Copied selected messages.')));
    }
  }

  Future<void> _deleteSelected() async {
    final ids = List<String>.from(_selectedIds);
    final repo = ref.read(chatRoomsRepositoryProvider);
    for (final id in ids) {
      try {
        await repo.deleteMessage(widget.roomId, id);
      } catch (_) {}
    }
    if (mounted) setState(() => _selectedIds.clear());
    await _refreshMessages();
  }

  Future<void> _reportMessage(ChatRoomMessage msg) async {
    final ctrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Report message'),
        content: TextField(
          controller: ctrl,
          maxLines: 2,
          decoration: const InputDecoration(
            hintText: 'Reason (spam, abuse, harassment...)',
            border: OutlineInputBorder(),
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
    if (reason != null && reason.isNotEmpty) {
      await ref
          .read(chatRoomsRepositoryProvider)
          .reportRoom(widget.roomId, reason, messageId: msg.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Message reported to moderators.')),
        );
      }
    }
  }

  void _showMessageActions(ChatRoomMessage msg, String myId) {
    final isMine = msg.senderId == myId;
    final canDelete = isMine || (_room?.isAdmin ?? false);
    showUnifiedChatSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: _kQuickReactions
                    .map(
                      (e) => IconButton(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          final mine = msg.reactions.any(
                            (r) => r.emoji == e && r.mine,
                          );
                          await ref
                              .read(chatRoomsRepositoryProvider)
                              .toggleReaction(widget.roomId, msg.id, e, mine);
                          await _refreshMessages();
                        },
                        icon: Text(e, style: const TextStyle(fontSize: 22)),
                      ),
                    )
                    .toList(growable: false),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.reply_rounded),
              title: const Text('Reply'),
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _replyTo = msg);
              },
            ),
            ListTile(
              leading: const Icon(Icons.checklist_rounded),
              title: const Text('Select'),
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _selectedIds.add(msg.id));
              },
            ),
            if (!msg.isDeleted && msg.content.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copy'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await Clipboard.setData(ClipboardData(text: msg.content));
                },
              ),
            if (isMine && !msg.isDeleted && !msg.isImage)
              ListTile(
                leading: const Icon(Icons.edit_rounded),
                title: const Text('Edit'),
                onTap: () {
                  Navigator.pop(ctx);
                  _editDialog(msg);
                },
              ),
            if (canDelete && !msg.isDeleted)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded),
                title: const Text('Delete'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await ref
                      .read(chatRoomsRepositoryProvider)
                      .deleteMessage(widget.roomId, msg.id);
                  await _refreshMessages();
                },
              ),
            if (!isMine && !msg.isDeleted)
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: const Text('Report message'),
                onTap: () {
                  Navigator.pop(ctx);
                  _reportMessage(msg);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _editDialog(ChatRoomMessage msg) async {
    final ctrl = TextEditingController(text: msg.content);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit message'),
        content: TextField(controller: ctrl, maxLines: 3),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (updated != null && updated.isNotEmpty) {
      await ref
          .read(chatRoomsRepositoryProvider)
          .editMessage(widget.roomId, msg.id, updated);
      await _refreshMessages();
    }
  }

  String _dateLabel(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('d MMM yyyy').format(local);
  }

  bool _sameDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final myId = ref.watch(currentProfileProvider).asData?.value.userId ?? '';
    final isSelecting = _selectedIds.isNotEmpty;
    final maxBubbleWidth = math.min(MediaQuery.of(context).size.width * 0.78, 360.0);

    return Scaffold(
      appBar: isSelecting
          ? AppBar(
              leading: IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(() => _selectedIds.clear()),
              ),
              title: Text('${_selectedIds.length} selected'),
              actions: [
                IconButton(
                  tooltip: 'Copy',
                  onPressed: _copySelected,
                  icon: const Icon(Icons.copy_rounded),
                ),
                IconButton(
                  tooltip: 'Delete',
                  onPressed: _deleteSelected,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            )
          : AppBar(
              leading: const AppBackButton(),
              title: InkWell(
                onTap: _room == null
                    ? null
                    : () => context.push('/rooms/${widget.roomId}/info'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _room?.name ?? 'Chat Room',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      _typingUser != null
                          ? '$_typingUser is typing...'
                          : _room != null
                          ? '${_room!.memberCount} members • ${_room!.visibility}'
                          : '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: _typingUser != null
                            ? cs.primary
                            : cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                IconButton(
                  tooltip: 'Search room messages',
                  icon: const Icon(Icons.search_rounded),
                  onPressed: _openRoomSearchSheet,
                ),
                PopupMenuButton<String>(
                  onSelected: (act) {
                    if (act == 'info') {
                      context.push('/rooms/${widget.roomId}/info');
                    } else if (act == 'pin') {
                      _togglePinRoom();
                    } else if (act == 'archive') {
                      _toggleArchiveRoom();
                    } else if (act == 'backup') {
                      _backupRoom();
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'info',
                      child: Text('Group info & settings'),
                    ),
                    PopupMenuItem(
                      value: 'pin',
                      child: Text(
                        (_room?.isPinned ?? false) ? 'Unpin group' : 'Pin group',
                      ),
                    ),
                    PopupMenuItem(
                      value: 'archive',
                      child: Text(
                        (_room?.isArchived ?? false)
                            ? 'Unarchive group'
                            : 'Archive group',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'backup',
                      child: Text('Backup & sync room'),
                    ),
                  ],
                ),
              ],
            ),
      floatingActionButton: _showScrollToBottom
          ? Padding(
              padding: const EdgeInsets.only(bottom: 64),
              child: FloatingActionButton.small(
                onPressed: () {
                  _scrollCtrl.animateTo(
                    0,
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                  );
                  setState(() => _unreadWhileScrolled = 0);
                },
                child: Badge(
                  isLabelVisible: _unreadWhileScrolled > 0,
                  label: Text('$_unreadWhileScrolled'),
                  child: const Icon(Icons.keyboard_arrow_down_rounded),
                ),
              ),
            )
          : null,
      body: UnifiedChatContainer(
        child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(child: Text(_error!))
              : Column(
                  children: [
                    if (_quota != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        color: _quota!.exhausted
                            ? cs.errorContainer
                            : cs.surfaceContainerHighest,
                        child: Text(
                          _quota!.exhausted
                              ? '$kChatRoomDailyImageLimitMsg (${_quota!.used}/${_quota!.limit})'
                              : 'Daily room images: ${_quota!.used} of ${_quota!.limit} used (resets midnight EAT)',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: _quota!.exhausted
                                    ? cs.onErrorContainer
                                    : cs.onSurfaceVariant,
                              ),
                        ),
                      ),
                    if (_hasSuspiciousMessage)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        color: cs.tertiaryContainer,
                        child: Row(
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 16,
                              color: cs.onTertiaryContainer,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Be careful with payment requests, OTPs, or suspicious links.',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: cs.onTertiaryContainer),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: _messages.isEmpty && _pending.isEmpty
                          ? const Center(
                              child: Text('No messages yet. Say hello!'),
                            )
                          : ListView.builder(
                              controller: _scrollCtrl,
                              reverse: true,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              itemCount:
                                  _pending.length +
                                  _messages.length +
                                  (_hasMore ? 1 : 0),
                              itemBuilder: (_, idx) {
                                if (idx < _pending.length) {
                                  final p = _pending[idx];
                                  return Align(
                                    alignment: Alignment.centerRight,
                                    child: GestureDetector(
                                      onTap: p.failed
                                          ? () {
                                              setState(() => p.failed = false);
                                              _deliverPending(p);
                                            }
                                          : null,
                                      child: Container(
                                        margin: const EdgeInsets.symmetric(
                                          vertical: 4,
                                        ),
                                        padding: const EdgeInsets.all(10),
                                        constraints: BoxConstraints(
                                          maxWidth: maxBubbleWidth,
                                        ),
                                        decoration: BoxDecoration(
                                          color: p.failed
                                              ? cs.errorContainer
                                              : cs.primaryContainer,
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              p.isImage
                                                  ? (p.content.isNotEmpty
                                                        ? 'Uploading photo: ${p.content}'
                                                        : 'Uploading photo...')
                                                  : p.content,
                                            ),
                                            const SizedBox(height: 4),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (p.failed) ...[
                                                  Icon(
                                                    Icons.error_outline_rounded,
                                                    size: 14,
                                                    color: cs.error,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    p.errorText ?? 'Retry',
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: cs.error,
                                                        ),
                                                  ),
                                                ] else ...[
                                                  const SizedBox(
                                                    width: 12,
                                                    height: 12,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 1.5,
                                                        ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Icon(
                                                    Icons.schedule_rounded,
                                                    size: 13,
                                                    color: cs.onSurfaceVariant,
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }
                                final i = idx - _pending.length;
                                if (i == _messages.length) {
                                  return Center(
                                    child: TextButton(
                                      onPressed: _loadingMore
                                          ? null
                                          : _loadOlder,
                                      child: Text(
                                        _loadingMore
                                            ? 'Loading...'
                                            : 'Load older messages',
                                      ),
                                    ),
                                  );
                                }
                                final msg = _messages[i];
                                final isMine =
                                    myId.isNotEmpty && msg.senderId == myId;
                                final selected = _selectedIds.contains(msg.id);
                                final showDateHeader =
                                    i == _messages.length - 1 ||
                                    !_sameDay(
                                      msg.createdAt,
                                      _messages[i + 1].createdAt,
                                    );
                                return Column(
                                  children: [
                                    if (showDateHeader)
                                      UnifiedChatDateSeparator(
                                        label: _dateLabel(msg.createdAt),
                                      ),
                                    Dismissible(
                                      key: ValueKey('room_msg_${msg.id}'),
                                      confirmDismiss: (dir) async {
                                        if (dir ==
                                            DismissDirection.startToEnd) {
                                          setState(() => _replyTo = msg);
                                        } else if (dir ==
                                                DismissDirection.endToStart &&
                                            (isMine ||
                                                (_room?.isAdmin ?? false)) &&
                                            !msg.isDeleted) {
                                          await ref
                                              .read(chatRoomsRepositoryProvider)
                                              .deleteMessage(
                                                widget.roomId,
                                                msg.id,
                                              );
                                          await _refreshMessages();
                                        }
                                        return false;
                                      },
                                      background: Container(
                                        alignment: Alignment.centerLeft,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                        child: const Icon(Icons.reply_rounded),
                                      ),
                                      secondaryBackground: Container(
                                        alignment: Alignment.centerRight,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                        child: Icon(
                                          Icons.delete_outline_rounded,
                                          color: cs.error,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisAlignment: isMine
                                            ? MainAxisAlignment.end
                                            : MainAxisAlignment.start,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          if (!isMine) ...[
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                right: 6,
                                                bottom: 4,
                                              ),
                                              child: CachedUserAvatar(
                                                userId: msg.senderId,
                                                displayName: msg.senderName,
                                                avatarUrl: msg.senderAvatar,
                                                radius: 15,
                                              ),
                                            ),
                                          ],
                                          Flexible(
                                            child: UnifiedChatBubble(
                                        isMine: isMine,
                                        selected: selected,
                                        senderName: isMine
                                            ? null
                                            : msg.senderName,
                                        replySender:
                                            msg.replyToMessageId.isNotEmpty
                                            ? msg.replyToSender
                                            : null,
                                        replyPreview:
                                            msg.replyToMessageId.isNotEmpty &&
                                                msg.replyToContent.isNotEmpty
                                            ? msg.replyToContent
                                            : null,
                                        timestamp: DateFormat(
                                          'HH:mm',
                                        ).format(msg.createdAt.toLocal()),
                                        isEdited: msg.isEdited,
                                        showReadTick: isMine && !msg.isDeleted,
                                        onTap: isSelecting
                                            ? () => setState(() {
                                                if (selected) {
                                                  _selectedIds.remove(msg.id);
                                                } else {
                                                  _selectedIds.add(msg.id);
                                                }
                                              })
                                            : null,
                                        onLongPress: () =>
                                            _showMessageActions(msg, myId),
                                        reactions: msg.reactions.isEmpty
                                            ? null
                                            : Wrap(
                                                spacing: 4,
                                                children: msg.reactions
                                                    .map(
                                                      (r) => InkWell(
                                                        onTap: () async {
                                                          await ref
                                                              .read(
                                                                chatRoomsRepositoryProvider,
                                                              )
                                                              .toggleReaction(
                                                                widget.roomId,
                                                                msg.id,
                                                                r.emoji,
                                                                r.mine,
                                                              );
                                                          await _refreshMessages();
                                                        },
                                                        child: Chip(
                                                          label: Text(
                                                            '${r.emoji} ${r.count}',
                                                          ),
                                                          visualDensity:
                                                              VisualDensity
                                                                  .compact,
                                                        ),
                                                      ),
                                                    )
                                                    .toList(growable: false),
                                              ),
                                        child: msg.isDeleted
                                            ? Text(
                                                'Message deleted',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodyMedium
                                                    ?.copyWith(
                                                      fontStyle:
                                                          FontStyle.italic,
                                                      color: cs
                                                          .onSurfaceVariant,
                                                    ),
                                              )
                                            : Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  if (msg.isImage &&
                                                      msg.mediaUrl.isNotEmpty)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                            bottom: 4,
                                                          ),
                                                      child: ClipRRect(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              10,
                                                            ),
                                                        child: SecureMediaImage(
                                                          url: msg.mediaUrl,
                                                          width: math.min(
                                                            maxBubbleWidth - 24,
                                                            240,
                                                          ),
                                                          height: 180,
                                                          fit: BoxFit.cover,
                                                        ),
                                                      ),
                                                    ),
                                                  if (msg.content.isNotEmpty)
                                                    Text(msg.content),
                                                  if (extractFirstUrl(
                                                        msg.content,
                                                      )
                                                      case final String url)
                                                    ChatLinkPreviewCard(
                                                      url: url,
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                    ),
                    UnifiedChatComposer(
                      controller: _msgCtrl,
                      focusNode: _focusNode,
                      hintText: 'Message room...',
                      sending: _sending,
                      onSend: () => _sendText(),
                      replyLabel: _replyTo != null
                          ? 'Replying to ${_replyTo!.senderName}: ${_replyTo!.content}'
                          : null,
                      onCancelReply: () => setState(() => _replyTo = null),
                      leadingActions: [
                        IconButton(
                          tooltip: 'Emoji & stickers',
                          onPressed: _openEmojiPicker,
                          icon: const Icon(
                            Icons.sentiment_satisfied_alt_outlined,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Share ISPilo card',
                          onPressed: _openRichCardSheet,
                          icon: const Icon(Icons.add_box_outlined),
                        ),
                        IconButton(
                          onPressed: _sending ? null : _pickAndSendImage,
                          icon: const Icon(Icons.image_outlined),
                          tooltip: 'Send image (7/day across all rooms)',
                        ),
                      ],
                    ),
                  ],
                ),
      ),
    );
  }
}
