import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/app_providers.dart';
import '../../core/network/connectivity_service.dart';
import '../../core/security/url_allowlist.dart';
import '../../core/utils/external_url_opener.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/ispilo_share_sheet.dart';
import '../../widgets/media_viewer_sheet.dart';
import '../../widgets/soft_surface.dart';
import '../chat/data/chat_realtime.dart';
import '../chat/widgets/forward_message_sheet.dart';
import '../media/media_repository.dart';
import '../media/widgets/secure_media_image.dart';
import '../profile/providers.dart';
import '../quotations/data/quotation_repository.dart';
import '../quotations/providers.dart';
import 'data/social_chat_outbox.dart';
import 'providers.dart';

class SocialChatScreen extends ConsumerStatefulWidget {
  const SocialChatScreen({
    super.key,
    required this.recipientId,
    this.recipientName = 'ISPilo user',
    this.recipientAvatar = '',
    this.initialRequestContact = false,
    this.initialMessage,
  });
  final String recipientId;
  final String recipientName;
  final String recipientAvatar;
  final bool initialRequestContact;
  final String? initialMessage;
  @override
  ConsumerState<SocialChatScreen> createState() => _SocialChatScreenState();
}

class _SocialChatScreenState extends ConsumerState<SocialChatScreen> {
  static const _quickReactions = ['👍', '❤️', '🔥', '😂', '🙏', '👏'];
  static const _contactReqPrefix = '[ISPILO_CONTACT_REQ]|';

  final _message = TextEditingController();
  final _messageFocus = FocusNode();
  final _scrollCtrl = ScrollController();
  final _searchCtrl = TextEditingController();
  final _outbox = SocialChatOutbox();
  final AudioRecorder _recorder = AudioRecorder();
  final List<XFile> _pendingFiles = [];
  final Map<String, String> _respondedContactReqs = {};
  final Set<String> _selectedMsgIds = {};
  bool get _selectMode => _selectedMsgIds.isNotEmpty;
  bool _viewOnce = false;
  int _disappearingTtl = 0;
  List<PendingSocialMessage> _outboxItems = const [];
  bool _sentInitialContactRequest = false;
  bool _sentInitialMessage = false;
  Timer? _poller;
  SocialChatRealtime? _realtime;
  StreamSubscription<ChatRealtimeEvent>? _liveSubscription;
  Timer? _typingTimer;
  Timer? _selfTypingTimer;
  Timer? _recordingTimer;
  Timer? _draftTimer;
  String? _realtimeStartedFor;
  String _myUserId = '';
  bool _sending = false;
  double? _uploadProgress;
  CancelToken? _uploadCancelToken;
  bool _flushingOutbox = false;
  bool _recording = false;
  Duration _recordingElapsed = Duration.zero;
  double _recordingSlideDx = 0;
  bool _peerTyping = false;
  bool _searchOpen = false;
  String _searchQuery = '';
  String _searchFilter = 'all'; // all, media, docs, links, mine, theirs
  bool _showScrollToBottom = false;
  int _unreadBelow = 0;
  bool _muted = false;
  bool _tenthMessagePromptShown = false;
  bool _peerBlocked = false;
  final Set<String> _knownMessageIds = <String>{};
  bool _initialMessagesLoaded = false;
  Map<String, dynamic>? _replyingTo;
  String? _editingMessageId;

  String get _draftKey => 'social_chat_draft_${widget.recipientId}';
  bool get _isNearBottom =>
      !_scrollCtrl.hasClients || _scrollCtrl.offset <= 80;

  @override
  void initState() {
    super.initState();
    _loadOutbox();
    _loadDraft();
    _messageFocus.addListener(() {
      if (!_messageFocus.hasFocus) {
        _selfTypingTimer?.cancel();
        _realtime?.sendTyping(false);
      }
    });
    _scrollCtrl.addListener(() {
      if (!_scrollCtrl.hasClients || !mounted) return;
      final offset = _scrollCtrl.offset;
      if (offset <= 80) {
        final hadUnread = _unreadBelow > 0;
        if (hadUnread || _showScrollToBottom) {
          setState(() {
            _showScrollToBottom = false;
            _unreadBelow = 0;
          });
        }
        if (hadUnread) {
          unawaited(
            ref
                .read(socialChatProvider(widget.recipientId).notifier)
                .refreshMessages(markRead: true),
          );
        }
      } else {
        final show = _unreadBelow > 0 || offset > 240;
        if (show != _showScrollToBottom) {
          setState(() => _showScrollToBottom = show);
        }
      }
    });
    if (widget.initialRequestContact) {
      unawaited(_sendInitialContactRequest());
    } else if (widget.initialMessage != null &&
        widget.initialMessage!.trim().isNotEmpty) {
      unawaited(_sendInitialMessage(widget.initialMessage!.trim()));
    }
    _poller = Timer.periodic(const Duration(seconds: 8), (_) {
      ref
          .read(socialChatProvider(widget.recipientId).notifier)
          .refreshMessages(markRead: _isNearBottom);
    });
  }

  void _syncSessionSettings(SocialChatSession session) {
    if (!mounted) return;
    if (_disappearingTtl != session.disappearingTtlSeconds ||
        _muted != session.isMuted) {
      setState(() {
        _disappearingTtl = session.disappearingTtlSeconds;
        _muted = session.isMuted;
      });
    }
  }

  void _syncIncomingMessages(SocialChatSession session) {
    if (!mounted) return;
    final all = session.messages;
    final currentIds = <String>{};
    for (final m in all) {
      final id = '${m['id'] ?? ''}'.trim();
      if (id.isNotEmpty) currentIds.add(id);
    }
    if (!_initialMessagesLoaded) {
      _initialMessagesLoaded = true;
      _knownMessageIds
        ..clear()
        ..addAll(currentIds);
      return;
    }
    final fresh = all.where((m) {
      final id = '${m['id'] ?? ''}'.trim();
      return id.isNotEmpty && !_knownMessageIds.contains(id);
    }).toList(growable: false);
    _knownMessageIds
      ..clear()
      ..addAll(currentIds);
    if (fresh.isEmpty || session.isSelf) return;
    final peerId = widget.recipientId.trim();
    var newPeerCount = 0;
    for (final m in fresh) {
      if ('${m['sender_id'] ?? ''}'.trim() == peerId) newPeerCount++;
    }
    if (newPeerCount <= 0 || _isNearBottom) return;
    setState(() {
      _unreadBelow += newPeerCount;
      _showScrollToBottom = true;
    });
  }

  Future<void> _loadDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_draftKey) ?? '';
      if (saved.isNotEmpty && mounted && _message.text.isEmpty) {
        setState(() => _message.text = saved);
      }
    } catch (_) {}
  }

  void _scheduleDraftSave(String value) {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 400), () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (value.trim().isEmpty) {
          await prefs.remove(_draftKey);
        } else {
          await prefs.setString(_draftKey, value);
        }
      } catch (_) {}
    });
  }

  Future<void> _clearDraft() async {
    _draftTimer?.cancel();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftKey);
    } catch (_) {}
  }

  void _scrollToBottom() {
    if (!_scrollCtrl.hasClients) return;
    final hadUnread = _unreadBelow > 0;
    _scrollCtrl.animateTo(
      0,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
    if (mounted) {
      setState(() {
        _showScrollToBottom = false;
        _unreadBelow = 0;
      });
    }
    if (hadUnread) {
      unawaited(
        ref
            .read(socialChatProvider(widget.recipientId).notifier)
            .refreshMessages(markRead: true),
      );
    }
  }

  String _formatDaySeparator(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[local.month - 1]} ${local.day}, ${local.year}';
  }

  bool _isSameCalendarDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  bool _hasSuspiciousContent(List<Map<String, dynamic>> messages) {
    final re = RegExp(
      r'\b(otp|m-?pesa\s+pin|send\s+your\s+pin|password|bit\.ly|tinyurl|claim\s+prize|urgent\s+refund)\b',
      caseSensitive: false,
    );
    for (final m in messages.reversed.take(12)) {
      if (m['sender_id']?.toString() == widget.recipientId) {
        final text = m['body']?.toString() ?? '';
        if (re.hasMatch(text)) return true;
      }
    }
    return false;
  }

  void _openEmojiPicker() {
    const emojis = [
      '👍', '❤️', '😂', '😮', '😢', '🙏', '🔥', '👏',
      '✅', '👌', '🎉', '🤝', '💯', '🚀', '⚡', '📍',
      '📱', '💻', '🛠️', '📦', '💰', '🧾', '🕒', '✨',
    ];
    const stickers = [
      'ON MY WAY 🚀',
      'JOB DONE ✅',
      'PAYMENT SENT 💸',
      'THANK YOU 🙏',
      'CALL ME 📞',
      'CONFIRMED 👍',
    ];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Emojis',
                style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final e in emojis)
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Navigator.pop(ctx);
                        final text = _message.text;
                        final next = '$text$e';
                        setState(() {
                          _message.text = next;
                          _message.selection = TextSelection.collapsed(
                            offset: next.length,
                          );
                        });
                        _scheduleDraftSave(next);
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(e, style: const TextStyle(fontSize: 26)),
                      ),
                    ),
                ],
              ),
              const Divider(height: AppSpacing.md),
              Text(
                'Quick Stickers',
                style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in stickers)
                    ActionChip(
                      label: Text(
                        s,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() {
                          _message.text = s;
                          _message.selection = TextSelection.collapsed(
                            offset: s.length,
                          );
                        });
                        _scheduleDraftSave(s);
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openContactCardDialog(String conversationId) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Share Contact Card'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Contact Name'),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone Number'),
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
            child: const Text('Share'),
          ),
        ],
      ),
    );
    final name = nameCtrl.text.trim();
    final phone = phoneCtrl.text.trim();
    nameCtrl.dispose();
    phoneCtrl.dispose();
    if (ok == true && name.isNotEmpty && phone.isNotEmpty) {
      await _sendSmartCard(conversationId, {
        'card_type': 'contact',
        'category': 'CONTACT CARD',
        'title': name,
        'subtitle': phone,
        'badge': 'CALL',
      });
    }
  }

  Future<void> _openJobStatusCardDialog(String conversationId) async {
    final titleCtrl = TextEditingController(text: 'Router / Fiber Installation');
    String status = 'On the way';
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setModalState) => AlertDialog(
          title: const Text('Share Job / Repair Status'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Job / Repair Title'),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: status,
                decoration: const InputDecoration(labelText: 'Current Status'),
                items: const [
                  DropdownMenuItem(value: 'Scheduled', child: Text('Scheduled')),
                  DropdownMenuItem(value: 'On the way', child: Text('On the way')),
                  DropdownMenuItem(value: 'In progress', child: Text('In progress')),
                  DropdownMenuItem(value: 'Testing', child: Text('Testing')),
                  DropdownMenuItem(value: 'Completed', child: Text('Completed')),
                ],
                onChanged: (v) => setModalState(() => status = v ?? status),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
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
              child: const Text('Send Status'),
            ),
          ],
        ),
      ),
    );
    final title = titleCtrl.text.trim();
    final note = noteCtrl.text.trim();
    titleCtrl.dispose();
    noteCtrl.dispose();
    if (ok == true && title.isNotEmpty) {
      await _sendSmartCard(conversationId, {
        'card_type': 'job_status',
        'category': 'REPAIR / INSTALL STATUS',
        'title': '$title · $status',
        'subtitle': note.isNotEmpty ? note : 'Live update from technician',
        'badge': status.toUpperCase(),
      });
    }
  }

  String _disappearingLabel(int seconds) {
    return switch (seconds) {
      86400 => '24 hours',
      604800 => '7 days',
      2592000 => '30 days',
      7776000 => '90 days',
      31536000 => '1 year',
      _ => 'Off (Never)',
    };
  }

  Future<void> _openDisappearingPicker(String conversationId) async {
    const options = <(int, String)>[
      (0, 'Off (Never disappear)'),
      (86400, '24 hours'),
      (604800, '7 days'),
      (2592000, '30 days'),
      (7776000, '90 days'),
      (31536000, '1 year'),
    ];
    final chosen = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                'Disappearing messages',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            for (final opt in options)
              ListTile(
                leading: Icon(
                  opt.$1 == _disappearingTtl
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: opt.$1 == _disappearingTtl
                      ? Theme.of(ctx).colorScheme.primary
                      : null,
                ),
                title: Text(opt.$2),
                onTap: () => Navigator.pop(ctx, opt.$1),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    try {
      await ref
          .read(socialRepositoryProvider)
          .setSocialDisappearing(conversationId, chosen);
      if (mounted) {
        ref
            .read(socialChatProvider(widget.recipientId).notifier)
            .setDisappearingTtl(chosen);
        setState(() => _disappearingTtl = chosen);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              chosen == 0
                  ? 'Disappearing messages turned off.'
                  : 'New messages will disappear after ${_disappearingLabel(chosen)}.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  Future<void> _openViewOnce(String msgId) async {
    try {
      final urls = await ref
          .read(socialRepositoryProvider)
          .openViewOnceMedia(msgId);
      if (!mounted) return;
      if (urls.isNotEmpty) {
        await MediaViewer.showPhoto(
          context,
          url: urls.first,
          allowDownload: false,
          protectScreen: true,
        );
      }
      await ref
          .read(socialChatProvider(widget.recipientId).notifier)
          .refreshMessages();
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  Future<void> _openAutoReplySheet() async {
    final repo = ref.read(socialRepositoryProvider);
    bool enabled = false;
    String? validationError;
    final msgCtrl = TextEditingController();
    try {
      final data = await repo.getChatAutoReply();
      enabled = data['enabled'] == true;
      msgCtrl.text = (data['message'] ?? '').toString();
    } catch (_) {}
    if (!mounted) {
      msgCtrl.dispose();
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setModalState) => AlertDialog(
          title: const Text('Away / Auto-Reply Message'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Enable auto-reply'),
                subtitle: const Text(
                  'Sent automatically when someone messages you (once per 6h).',
                ),
                value: enabled,
                onChanged: (v) => setModalState(() {
                  enabled = v;
                  validationError = null;
                }),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: msgCtrl,
                maxLines: 3,
                onChanged: (_) {
                  if (validationError != null) {
                    setModalState(() => validationError = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: 'Auto-reply message',
                  hintText: 'Thanks for reaching out! We open at 8 AM.',
                  errorText: validationError,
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
              onPressed: () {
                final text = msgCtrl.text.trim();
                if (enabled && text.isEmpty) {
                  setModalState(
                    () => validationError = 'Enter an auto-reply message',
                  );
                  return;
                }
                Navigator.pop(dCtx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final msg = msgCtrl.text.trim();
    msgCtrl.dispose();
    if (ok != true) return;
    try {
      await repo.setChatAutoReply(enabled: enabled, message: msg);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              enabled ? 'Auto-reply enabled.' : 'Auto-reply turned off.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  void _openMediaGallerySheet(List<Map<String, dynamic>> messages) {
    final photos = <String>[];
    final docs = <String>[];
    final links = <String>[];
    final urlRe = RegExp(r'https?://\S+');
    for (final m in messages) {
      if (m['view_once'] == true) continue;
      final atts = (m['attachment_urls'] is List)
          ? (m['attachment_urls'] as List).map((e) => e.toString())
          : const <String>[];
      for (final u in atts) {
        if (u.isEmpty) continue;
        if (MediaViewer.isPdfUrl(u)) {
          docs.add(u);
        } else if (!_isAudioUrl(u)) {
          photos.add(u);
        }
      }
      final body = m['body']?.toString() ?? '';
      for (final match in urlRe.allMatches(body)) {
        links.add(match.group(0)!);
      }
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => DefaultTabController(
        length: 3,
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.65,
          child: Column(
            children: [
              const TabBar(
                tabs: [
                  Tab(text: 'Photos'),
                  Tab(text: 'Docs'),
                  Tab(text: 'Links'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    photos.isEmpty
                        ? const Center(child: Text('No shared photos yet.'))
                        : GridView.builder(
                            padding: const EdgeInsets.all(12),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  mainAxisSpacing: 6,
                                  crossAxisSpacing: 6,
                                ),
                            itemCount: photos.length,
                            itemBuilder: (_, i) => GestureDetector(
                              onTap: () =>
                                  MediaViewer.showPhoto(ctx, url: photos[i]),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: SecureMediaImage(
                                  url: photos[i],
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                    docs.isEmpty
                        ? const Center(child: Text('No shared documents yet.'))
                        : ListView.builder(
                            itemCount: docs.length,
                            itemBuilder: (_, i) => Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              child: _SocialPdfAttachmentCard(url: docs[i]),
                            ),
                          ),
                    links.isEmpty
                        ? const Center(child: Text('No shared links yet.'))
                        : ListView.builder(
                            itemCount: links.length,
                            itemBuilder: (_, i) => ListTile(
                              leading: const Icon(Icons.link_rounded),
                              title: Text(
                                links[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onTap: () => openExternalShareUrl(links[i]),
                            ),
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

  Future<void> _openPaymentRequestDialog(String conversationId) async {
    final amtCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    String? amountError;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setModalState) => AlertDialog(
          title: const Text('Request Payment'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amtCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) {
                  if (amountError != null) {
                    setModalState(() => amountError = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: 'Amount (KES)',
                  prefixText: 'KES ',
                  errorText: amountError,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'For (e.g. Router installation, deposit)',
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
              onPressed: () {
                final cleaned = amtCtrl.text
                    .trim()
                    .replaceAll(',', '')
                    .replaceAll(' ', '');
                final value = double.tryParse(cleaned);
                if (value == null || !value.isFinite || value <= 0) {
                  setModalState(
                    () => amountError = 'Enter a valid amount above zero',
                  );
                  return;
                }
                Navigator.pop(dCtx, true);
              },
              child: const Text('Send Request'),
            ),
          ],
        ),
      ),
    );
    final amt = amtCtrl.text
        .trim()
        .replaceAll(',', '')
        .replaceAll(' ', '');
    final reason = reasonCtrl.text.trim();
    amtCtrl.dispose();
    reasonCtrl.dispose();
    final value = double.tryParse(amt);
    if (ok == true && value != null && value > 0) {
      final displayAmount = value == value.roundToDouble()
          ? value.toStringAsFixed(0)
          : value.toStringAsFixed(2);
      await _sendSmartCard(conversationId, {
        'card_type': 'payment_request',
        'category': 'PAYMENT REQUEST',
        'title': 'KES $displayAmount',
        'subtitle': reason.isNotEmpty ? reason : 'Requested via ISPilo Chat',
        'badge': 'KES',
        'amount': amt,
      });
    }
  }

  @override
  void dispose() {
    _poller?.cancel();
    _liveSubscription?.cancel();
    _realtime?.close();
    _typingTimer?.cancel();
    _selfTypingTimer?.cancel();
    _recordingTimer?.cancel();
    _draftTimer?.cancel();
    _uploadCancelToken?.cancel();
    _recorder.dispose();
    _messageFocus.dispose();
    _scrollCtrl.dispose();
    _message.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  String _maskPhone(String raw) {
    final clean = raw.trim();
    if (clean.length <= 4) return '•••• •••';
    return '${clean.substring(0, 3)}••••${clean.substring(clean.length - 2)}';
  }

  Future<void> _sendInitialContactRequest() async {
    if (_sentInitialContactRequest) return;
    _sentInitialContactRequest = true;
    try {
      final profile = await ref.read(currentProfileProvider.future);
      final masked = _maskPhone(profile.phone);
      final repo = ref.read(socialRepositoryProvider);
      final opened = await repo.openSocialConversation(widget.recipientId);
      final convId = '${opened['id'] ?? ''}';
      if (convId.isEmpty) return;
      final payload =
          '$_contactReqPrefix$masked|Customer ($masked) requested your contact information.';
      await repo.sendSocialMessage(convId, payload);
      if (mounted) {
        await ref
            .read(socialChatProvider(widget.recipientId).notifier)
            .refreshMessages();
      }
    } catch (_) {}
  }

  Future<void> _sendInitialMessage(String text) async {
    if (_sentInitialMessage || text.trim().isEmpty) return;
    _sentInitialMessage = true;
    try {
      final repo = ref.read(socialRepositoryProvider);
      final opened = await repo.openSocialConversation(widget.recipientId);
      final convId = '${opened['id'] ?? ''}';
      if (convId.isEmpty) return;
      await repo.sendSocialMessage(convId, text.trim());
      if (mounted) {
        await ref
            .read(socialChatProvider(widget.recipientId).notifier)
            .refreshMessages();
      }
    } catch (_) {}
  }

  Future<void> _showTenthMessageAcceptedPopup(String peerName) async {
    final display = peerName.trim().isEmpty ? 'this user' : peerName.trim();
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final scheme = Theme.of(ctx).colorScheme;
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
            contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            title: Row(
              children: [
                Icon(
                  Icons.verified_outlined,
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    '1:1 chat accepted',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            content: Text(
              _peerBlocked
                  ? '$display is currently blocked. Tap Unblock to continue chatting.'
                  : 'You have reached 10 messages with $display. You can keep chatting, or block/unblock anytime.',
              style: Theme.of(ctx).textTheme.bodyMedium,
            ),
            actions: [
              TextButton.icon(
                onPressed: () async {
                  final repo = ref.read(socialRepositoryProvider);
                  try {
                    if (_peerBlocked) {
                      await repo.unblockUser(widget.recipientId);
                      if (mounted) setState(() => _peerBlocked = false);
                      setDialogState(() {});
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('$display unblocked.')),
                        );
                      }
                    } else {
                      await repo.blockUser(widget.recipientId);
                      if (mounted) setState(() => _peerBlocked = true);
                      setDialogState(() {});
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('$display blocked.')),
                        );
                      }
                    }
                  } catch (_) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Could not update block status.'),
                        ),
                      );
                    }
                  }
                },
                icon: Icon(
                  _peerBlocked ? Icons.lock_open_rounded : Icons.block_rounded,
                  size: 18,
                  color: _peerBlocked ? scheme.primary : scheme.error,
                ),
                label: Text(
                  _peerBlocked ? 'Unblock' : 'Block',
                  style: TextStyle(
                    color: _peerBlocked ? scheme.primary : scheme.error,
                  ),
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('OK'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _respondConversationRequest(
    String conversationId, {
    required bool accept,
  }) async {
    try {
      final repo = ref.read(socialRepositoryProvider);
      if (accept) {
        await repo.acceptSocialConversation(conversationId);
        if (mounted) {
          ref
              .read(socialChatProvider(widget.recipientId).notifier)
              .setStatus('accepted');
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Message request accepted.')),
          );
        }
      } else {
        await repo.declineSocialConversation(conversationId);
        if (mounted) {
          ref
              .read(socialChatProvider(widget.recipientId).notifier)
              .setStatus('blocked');
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Message request declined.')),
          );
          context.pop();
        }
      }
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  Future<void> _respondContactRequest({
    required String msgId,
    required String conversationId,
    required bool accept,
  }) async {
    if (_respondedContactReqs.containsKey(msgId)) return;
    setState(() => _respondedContactReqs[msgId] = accept ? 'yes' : 'no');
    try {
      final repo = ref.read(socialRepositoryProvider);
      if (accept) {
        final profile = await ref.read(currentProfileProvider.future);
        final name = profile.name.trim().isNotEmpty
            ? profile.name.trim()
            : profile.displayHandle;
        final phone = profile.phone.trim().isNotEmpty
            ? profile.phone.trim()
            : 'Not provided';
        await repo.sendSocialMessage(
          conversationId,
          'Contact details:\nName: $name\nPhone: $phone',
        );
      } else {
        await repo.sendSocialMessage(
          conversationId,
          'Contact request declined.',
        );
      }
      if (mounted) {
        await ref
            .read(socialChatProvider(widget.recipientId).notifier)
            .refreshMessages();
      }
    } catch (error) {
      if (mounted) {
        setState(() => _respondedContactReqs.remove(msgId));
        _showError(error);
      }
    }
  }

  Widget _buildContactRequestCard({
    required String msgId,
    required String body,
    required String conversationId,
    required bool mine,
    required ColorScheme scheme,
    required ThemeData theme,
  }) {
    final parts = body.split('|');
    final maskedPhone = parts.length > 1 ? parts[1].trim() : '••••';
    final promptText = parts.length > 2 && parts[2].trim().isNotEmpty
        ? parts[2].trim()
        : 'Customer ($maskedPhone) requested your contact information.';
    final response = _respondedContactReqs[msgId];
    return Container(
      width: 230,
      height: 156,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Top 3/4: Request details
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.contact_phone_outlined,
                        size: 16,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Contact Request',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    promptText,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          // Bottom 1/4: Split into 2 equal Yes / No buttons
          Expanded(
            flex: 1,
            child: mine
                ? Center(
                    child: Text(
                      'Waiting for response',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : response != null
                ? Center(
                    child: Text(
                      response == 'yes' ? 'Shared contact details' : 'Declined',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: response == 'yes'
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                : Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => _respondContactRequest(
                            msgId: msgId,
                            conversationId: conversationId,
                            accept: true,
                          ),
                          child: Container(
                            color: scheme.primary.withValues(alpha: 0.10),
                            alignment: Alignment.center,
                            child: Text(
                              'Yes',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                      VerticalDivider(width: 1, color: scheme.outlineVariant),
                      Expanded(
                        child: InkWell(
                          onTap: () => _respondContactRequest(
                            msgId: msgId,
                            conversationId: conversationId,
                            accept: false,
                          ),
                          child: Container(
                            alignment: Alignment.center,
                            child: Text(
                              'No',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadOutbox() async {
    final items = await _outbox.readForRecipient(widget.recipientId);
    if (mounted) setState(() => _outboxItems = items);
  }

  Future<void> _flushOutbox() async {
    if (_flushingOutbox) return;
    final items = await _outbox.readForRecipient(widget.recipientId);
    if (items.isEmpty) return;
    _flushingOutbox = true;
    try {
      final repo = ref.read(socialRepositoryProvider);
      var sentAny = false;
      for (final item in items) {
        try {
          var convId = item.conversationId;
          if (convId.isEmpty) {
            final opened = await repo.openSocialConversation(
              widget.recipientId,
            );
            convId = '${opened['id'] ?? ''}';
          }
          if (convId.isEmpty) continue;
          await repo.sendSocialMessage(
            convId,
            item.body,
            attachmentUrls: item.attachmentUrls,
            replyToId: item.replyToId,
            sharedCard: item.sharedCard,
            clientMessageId: item.id,
          );
          await _outbox.remove(item.id);
          sentAny = true;
        } catch (_) {
          break;
        }
      }
      await _loadOutbox();
      if (sentAny && mounted) {
        await ref
            .read(socialChatProvider(widget.recipientId).notifier)
            .refreshMessages();
      }
    } finally {
      _flushingOutbox = false;
    }
  }

  Future<void> _startRealtime(String conversationId) async {
    if (_realtimeStartedFor == conversationId) return;
    _realtimeStartedFor = conversationId;
    if (_myUserId.isEmpty) {
      try {
        final profile = await ref.read(currentProfileProvider.future);
        _myUserId = profile.userId.trim();
      } catch (_) {}
    }
    if (!mounted) return;
    final realtime = SocialChatRealtime(
      ref.read(safeDioProvider),
      conversationId,
    );
    _realtime = realtime;
    _liveSubscription = realtime.events.listen((event) {
      if (!mounted) return;
      final ctrl = ref.read(socialChatProvider(widget.recipientId).notifier);
      if (event.type == 'social_chat_message' ||
          event.type == 'social_chat_read') {
        ctrl.refreshMessages(markRead: _isNearBottom);
      }
      if (event.type == 'social_chat_pinned') {
        ctrl.refreshSessionMetadata();
      }
      if (event.type == 'social_chat_settings') {
        final ttl =
            int.tryParse('${event.data['disappearing_ttl_seconds'] ?? ''}') ??
            0;
        ctrl.setDisappearingTtl(ttl);
        if (mounted) setState(() => _disappearingTtl = ttl);
      }
      if (event.type == 'social_chat_accepted') ctrl.setStatus('accepted');
      if (event.type == 'social_chat_declined') ctrl.setStatus('blocked');
      if (event.type == 'typing' || event.type == 'stopped_typing') {
        final me = _myUserId.isNotEmpty
            ? _myUserId
            : (ref.read(currentProfileProvider).asData?.value.userId.trim() ??
                  '');
        final isSelfChat = me.isNotEmpty && widget.recipientId.trim() == me;
        if (isSelfChat || isRealtimeEventFromCurrentUser(event.data, me)) {
          return;
        }
      }
      if (event.type == 'typing') {
        setState(() => _peerTyping = true);
        _typingTimer?.cancel();
        _typingTimer = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _peerTyping = false);
        });
      }
      if (event.type == 'stopped_typing') {
        _typingTimer?.cancel();
        if (mounted) setState(() => _peerTyping = false);
      }
    });
    await realtime.connect();
  }

  Future<void> _pickImages() async {
    if (_pendingFiles.length >= 4 || _sending) return;
    final picked = await ImagePicker().pickMultiImage(
      imageQuality: 85,
      maxWidth: 2048,
    );
    if (picked.isEmpty || !mounted) return;
    setState(() {
      for (final f in picked) {
        if (_pendingFiles.length >= 4) break;
        _pendingFiles.add(f);
      }
    });
  }

  Future<void> _toggleVoiceRecording(String conversationId) async {
    if (_recording) {
      _recordingTimer?.cancel();
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() {
        _recording = false;
        _recordingSlideDx = 0;
      });
      if (path != null && path.isNotEmpty) {
        final mediaRepo = ref.read(mediaRepositoryProvider);
        final socialRepo = ref.read(socialRepositoryProvider);
        final replyTo = _replyingTo?['id']?.toString();
        final ttl =
            ref
                .read(socialChatProvider(widget.recipientId))
                .asData
                ?.value
                .disappearingTtlSeconds ??
            _disappearingTtl;
        setState(() {
          _sending = true;
          _uploadProgress = 0;
          _uploadCancelToken = CancelToken();
        });
        try {
          final url = await mediaRepo.upload(
            XFile(path, mimeType: 'audio/mp4', name: 'voice-note.m4a'),
            MediaKind.chat,
            cancelToken: _uploadCancelToken,
            onProgress: (p) {
              if (mounted) setState(() => _uploadProgress = p);
            },
          );
          if (!mounted) return;
          await socialRepo.sendSocialMessage(
            conversationId,
            '',
            attachmentUrls: [url],
            replyToId: replyTo,
            ttlSeconds: ttl,
          );
          if (mounted) setState(() => _replyingTo = null);
          await ref
              .read(socialChatProvider(widget.recipientId).notifier)
              .refreshMessages();
        } catch (e) {
          if (mounted) {
            if (_isUploadCancelled(e)) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Upload cancelled.')),
              );
            } else {
              _showError(e);
            }
          }
        } finally {
          if (mounted) {
            setState(() {
              _sending = false;
              _uploadProgress = null;
              _uploadCancelToken = null;
            });
          }
        }
      }
      return;
    }
    if (!await _recorder.hasPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone permission is required.')),
        );
      }
      return;
    }
    final targetPath = kIsWeb
        ? 'voice-${DateTime.now().millisecondsSinceEpoch}.m4a'
        : '${(await getTemporaryDirectory()).path}/voice-${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        noiseSuppress: true,
        echoCancel: true,
        autoGain: true,
        sampleRate: 44100,
        bitRate: 128000,
      ),
      path: targetPath,
    );
    _recordingTimer?.cancel();
    if (mounted) {
      setState(() {
        _recording = true;
        _recordingElapsed = Duration.zero;
        _recordingSlideDx = 0;
      });
    }
    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _recording) {
        setState(() => _recordingElapsed += const Duration(seconds: 1));
      }
    });
  }

  Future<void> _cancelVoiceRecording() async {
    _recordingTimer?.cancel();
    await _recorder.stop();
    if (mounted) {
      setState(() {
        _recording = false;
        _recordingElapsed = Duration.zero;
        _recordingSlideDx = 0;
      });
    }
  }

  bool _isNetworkFailure(Object error) {
    if (error is! DioException) return false;
    if (error.type == DioExceptionType.cancel) return false;
    return error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.response == null;
  }

  bool _isUploadCancelled(Object error) {
    return error is DioException && error.type == DioExceptionType.cancel;
  }

  Future<void> _send(String conversationId) async {
    final body = _message.text.trim();
    if (_sending) return;
    if (_editingMessageId != null) {
      if (body.isEmpty) return;
      setState(() => _sending = true);
      try {
        await ref
            .read(socialRepositoryProvider)
            .editSocialMessage(_editingMessageId!, body);
        _message.clear();
        setState(() => _editingMessageId = null);
        await ref
            .read(socialChatProvider(widget.recipientId).notifier)
            .refreshMessages();
      } catch (error) {
        if (mounted) _showError(error);
      } finally {
        if (mounted) setState(() => _sending = false);
      }
      return;
    }

    if (body.isEmpty && _pendingFiles.isEmpty) return;
    _selfTypingTimer?.cancel();
    _realtime?.sendTyping(false);
    setState(() {
      _sending = true;
      _uploadProgress = _pendingFiles.isNotEmpty ? 0.0 : null;
      _uploadCancelToken = _pendingFiles.isNotEmpty ? CancelToken() : null;
    });
    final replyToId = _replyingTo?['id']?.toString();
    try {
      final uploadedUrls = <String>[];
      if (_pendingFiles.isNotEmpty) {
        final mediaRepo = ref.read(mediaRepositoryProvider);
        for (var i = 0; i < _pendingFiles.length; i++) {
          final file = _pendingFiles[i];
          final url = await mediaRepo.upload(
            file,
            MediaKind.chat,
            cancelToken: _uploadCancelToken,
            onProgress: (p) {
              if (mounted) {
                setState(
                  () => _uploadProgress =
                      ((i + p) / _pendingFiles.length).clamp(0.0, 1.0),
                );
              }
            },
          );
          uploadedUrls.add(url);
        }
      }
      final sendRes = await ref
          .read(socialRepositoryProvider)
          .sendSocialMessage(
            conversationId,
            body,
            attachmentUrls: uploadedUrls,
            replyToId: replyToId,
            viewOnce: _viewOnce && uploadedUrls.isNotEmpty,
            ttlSeconds: _disappearingTtl,
          );
      _message.clear();
      unawaited(_clearDraft());
      if (mounted) {
        setState(() {
          _pendingFiles.clear();
          _viewOnce = false;
          _replyingTo = null;
          _uploadProgress = null;
          _uploadCancelToken = null;
        });
      }
      final chatCtrl = ref.read(socialChatProvider(widget.recipientId).notifier);
      final newStatus = sendRes['status']?.toString();
      final autoAccepted = sendRes['auto_accepted'] == true;
      final messageCount = int.tryParse('${sendRes['message_count'] ?? ''}');
      if (newStatus == 'accepted' || autoAccepted) {
        chatCtrl.setStatus('accepted');
      }
      await chatCtrl.refreshMessages();
      if (mounted && autoAccepted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('1:1 chat automatically accepted.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      final isSelf = _myUserId.isNotEmpty && widget.recipientId.trim() == _myUserId;
      if (mounted &&
          !isSelf &&
          !_tenthMessagePromptShown &&
          messageCount != null &&
          messageCount == 10) {
        _tenthMessagePromptShown = true;
        unawaited(_showTenthMessageAcceptedPopup(widget.recipientName));
      }
    } catch (error) {
      if (_isUploadCancelled(error)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Upload cancelled.')),
          );
        }
      } else if (_pendingFiles.isEmpty && _isNetworkFailure(error)) {
        await _outbox.enqueue(
          recipientId: widget.recipientId,
          conversationId: conversationId,
          body: body,
          replyToId: replyToId,
        );
        _message.clear();
        unawaited(_clearDraft());
        if (mounted) {
          setState(() => _replyingTo = null);
          await _loadOutbox();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Offline · Message queued and will send automatically.',
                ),
              ),
            );
          }
        }
      } else if (mounted) {
        _showError(error);
      }
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _uploadProgress = null;
          _uploadCancelToken = null;
        });
      }
    }
  }

  Future<void> _sendSmartCard(
    String conversationId,
    Map<String, String> card, {
    String body = '',
  }) async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(socialRepositoryProvider)
          .sendSocialMessage(
            conversationId,
            body,
            sharedCard: card,
            replyToId: _replyingTo?['id']?.toString(),
          );
      if (mounted) setState(() => _replyingTo = null);
      await ref
          .read(socialChatProvider(widget.recipientId).notifier)
          .refreshMessages();
    } catch (error) {
      if (_isNetworkFailure(error)) {
        await _outbox.enqueue(
          recipientId: widget.recipientId,
          conversationId: conversationId,
          body: body,
          sharedCard: card,
          replyToId: _replyingTo?['id']?.toString(),
        );
        if (mounted) {
          setState(() => _replyingTo = null);
          await _loadOutbox();
        }
      } else if (mounted) {
        _showError(error);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openRichAttachmentSheet(String conversationId) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Photo from gallery'),
              subtitle: const Text('Up to 4 images per message'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _pickImages();
              },
            ),
            ListTile(
              leading: const Icon(Icons.location_on_outlined),
              title: const Text('Share location pin'),
              subtitle: const Text('Send GPS coordinates or estate landmark'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _openLocationPinDialog(conversationId);
              },
            ),
            ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: const Text('Request payment'),
              subtitle: const Text('Send a KES payment request card'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _openPaymentRequestDialog(conversationId);
              },
            ),
            ListTile(
              leading: const Icon(Icons.contact_phone_outlined),
              title: const Text('Share contact card'),
              subtitle: const Text('Send a name and phone number card'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _openContactCardDialog(conversationId);
              },
            ),
            ListTile(
              leading: const Icon(Icons.build_circle_outlined),
              title: const Text('Repair / install status'),
              subtitle: const Text('Send a live technician progress card'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _openJobStatusCardDialog(conversationId);
              },
            ),
            ListTile(
              leading: const Icon(Icons.request_quote_outlined),
              title: const Text('Attach quotation'),
              subtitle: const Text('Share a saved ISPilo quotation card'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _openQuotationPicker(conversationId);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openLocationPinDialog(String conversationId) async {
    final countyCtrl = TextEditingController();
    final townCtrl = TextEditingController();
    final landmarkCtrl = TextEditingController();
    double? lat;
    double? lng;
    bool fetchingGps = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setModalState) => AlertDialog(
          title: const Text('Share location pin'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: fetchingGps
                      ? null
                      : () async {
                          setModalState(() => fetchingGps = true);
                          try {
                            var perm = await Geolocator.checkPermission();
                            if (perm == LocationPermission.denied) {
                              perm = await Geolocator.requestPermission();
                            }
                            if (perm == LocationPermission.denied ||
                                perm == LocationPermission.deniedForever) {
                              throw Exception('Location permission denied');
                            }
                            final pos = await Geolocator.getCurrentPosition(
                              locationSettings: const LocationSettings(
                                accuracy: LocationAccuracy.high,
                                timeLimit: Duration(seconds: 10),
                              ),
                            );
                            setModalState(() {
                              lat = pos.latitude;
                              lng = pos.longitude;
                            });
                          } catch (_) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Could not get GPS fix. You can still enter the landmark.',
                                  ),
                                ),
                              );
                            }
                          } finally {
                            setModalState(() => fetchingGps = false);
                          }
                        },
                  icon: fetchingGps
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          lat != null
                              ? Icons.my_location_rounded
                              : Icons.gps_fixed_rounded,
                        ),
                  label: Text(
                    lat != null
                        ? 'GPS: ${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)}'
                        : 'Capture current GPS',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: countyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'County (optional)',
                    hintText: 'e.g. Nairobi',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: townCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Town / Estate (optional)',
                    hintText: 'e.g. Kilimani',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: landmarkCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Landmark / Gate / Floor',
                    hintText: 'e.g. Next to Quickmart, Gate B',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, true),
              child: const Text('Send pin'),
            ),
          ],
        ),
      ),
    );
    final county = countyCtrl.text.trim();
    final town = townCtrl.text.trim();
    final landmark = landmarkCtrl.text.trim();
    countyCtrl.dispose();
    townCtrl.dispose();
    landmarkCtrl.dispose();

    if (confirmed != true || !mounted) return;
    if (lat == null && county.isEmpty && town.isEmpty && landmark.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Capture GPS or enter a landmark first.')),
      );
      return;
    }
    final areaParts = [
      if (town.isNotEmpty) town,
      if (county.isNotEmpty) county,
    ].join(', ');
    final title = landmark.isNotEmpty
        ? landmark
        : (areaParts.isNotEmpty ? areaParts : 'Shared GPS Location');
    final subtitleParts = <String>[
      if (landmark.isNotEmpty && areaParts.isNotEmpty) areaParts,
      if (lat != null && lng != null)
        '${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)}',
    ];
    final mapUrl = (lat != null && lng != null)
        ? 'https://maps.google.com/?q=${lat!.toStringAsFixed(6)},${lng!.toStringAsFixed(6)}'
        : '';
    await _sendSmartCard(conversationId, {
      'card_type': 'location',
      'category': 'LOCATION PIN',
      'title': title,
      'subtitle': subtitleParts.join(' · '),
      if (mapUrl.isNotEmpty) 'url': mapUrl,
      if (county.isNotEmpty) 'county': county,
      if (town.isNotEmpty) 'town': town,
      if (landmark.isNotEmpty) 'landmark': landmark,
      if (lat != null) 'latitude': lat!.toStringAsFixed(6),
      if (lng != null) 'longitude': lng!.toStringAsFixed(6),
      'badge': lat != null ? 'GPS' : 'Pin',
    });
  }

  Future<void> _openQuotationPicker(String conversationId) async {
    List<QuotationSummary> quotes;
    try {
      quotes = await ref.read(quotationsProvider(null).future);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load your quotations.')),
        );
      }
      return;
    }
    if (!mounted) return;
    if (quotes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You have no saved quotations yet.')),
      );
      return;
    }
    final picked = await showModalBottomSheet<QuotationSummary>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Attach a quotation',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: quotes.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, idx) {
                  final q = quotes[idx];
                  final label = q.number.isNotEmpty ? '#${q.number}' : q.id;
                  return ListTile(
                    leading: const Icon(Icons.request_quote_outlined),
                    title: Text('Quotation $label'),
                    subtitle: Text(
                      '${q.currency} ${q.total.toStringAsFixed(0)} · ${q.customerName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(
                      q.status.toUpperCase(),
                      style: Theme.of(sheetCtx).textTheme.labelSmall,
                    ),
                    onTap: () => Navigator.pop(sheetCtx, q),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final label = picked.number.isNotEmpty ? '#${picked.number}' : picked.id;
    final amountText = '${picked.currency} ${picked.total.toStringAsFixed(0)}';
    await _sendSmartCard(conversationId, {
      'card_type': 'quotation',
      'category': 'QUOTATION',
      'title': 'Quotation $label',
      'subtitle':
          '$amountText · ${picked.items.length} item${picked.items.length == 1 ? '' : 's'} · ${picked.customerName}',
      'in_app_route': '/quotations/${Uri.encodeComponent(picked.id)}',
      'badge': picked.status.toUpperCase(),
      'amount': amountText,
      if (picked.number.isNotEmpty) 'quotation_number': picked.number,
    });
  }

  Future<void> _toggleReaction(String messageId, String emoji) async {
    if (messageId.isEmpty) return;
    try {
      await ref
          .read(socialRepositoryProvider)
          .reactSocialMessage(messageId, emoji);
      await ref
          .read(socialChatProvider(widget.recipientId).notifier)
          .refreshMessages();
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  Future<void> _togglePinMessage(
    String conversationId,
    String messageId,
  ) async {
    try {
      await ref
          .read(socialRepositoryProvider)
          .pinSocialMessage(conversationId, messageId);
      await ref
          .read(socialChatProvider(widget.recipientId).notifier)
          .refreshSessionMetadata();
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  Future<void> _deleteMessage(String messageId, {bool mine = true}) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Delete message?'),
        content: const Text(
          'Choose whether to remove this message only for you or for everyone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, 'cancel'),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dCtx, 'me'),
            child: const Text('Delete for me'),
          ),
          if (mine)
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, 'everyone'),
              child: const Text('Delete for everyone'),
            ),
        ],
      ),
    );
    if (choice == null || choice == 'cancel' || !mounted) return;
    try {
      await ref
          .read(socialRepositoryProvider)
          .deleteSocialMessage(messageId, forMe: choice == 'me');
      await ref
          .read(socialChatProvider(widget.recipientId).notifier)
          .refreshMessages();
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  String _messagePreview(Map<String, dynamic> item) {
    final body = item['body']?.toString().trim() ?? '';
    if (body.isNotEmpty) return body;
    final card = item['shared_card'];
    if (card is Map) return '${card['title'] ?? 'Shared item'}';
    final attachments = (item['attachment_urls'] is List)
        ? (item['attachment_urls'] as List).length
        : 0;
    return attachments > 0 ? 'Media attachment' : '';
  }

  void _forwardMessage(Map<String, dynamic> item, {required bool isSelf}) {
    final msgId = item['id']?.toString() ?? '';
    if (msgId.isEmpty) return;
    if (item['view_once'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('View-once messages cannot be forwarded.')),
      );
      return;
    }
    final attachments = (item['attachment_urls'] is List)
        ? (item['attachment_urls'] as List).length
        : 0;
    ChatForwardSheet.show(
      context,
      sourceType: 'social',
      sourceMessageId: msgId,
      previewText: _messagePreview(item),
      attachmentCount: attachments,
      sourceIsSelf: isSelf,
    );
  }

  void _forwardMessages(
    List<Map<String, dynamic>> items, {
    required bool isSelf,
  }) {
    final forwardable = items
        .where(
          (m) =>
              '${m['id'] ?? ''}'.trim().isNotEmpty && m['view_once'] != true,
        )
        .toList(growable: false);
    if (forwardable.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('View-once messages cannot be forwarded.')),
      );
      return;
    }
    if (forwardable.length == 1) {
      _forwardMessage(forwardable.first, isSelf: isSelf);
      return;
    }
    final ids = forwardable
        .map((m) => '${m['id']}'.trim())
        .toList(growable: false);
    var attachments = 0;
    for (final m in forwardable) {
      if (m['attachment_urls'] is List) {
        attachments += (m['attachment_urls'] as List).length;
      }
    }
    final preview = forwardable
        .map(_messagePreview)
        .where((e) => e.trim().isNotEmpty)
        .take(2)
        .join(' · ');
    ChatForwardSheet.show(
      context,
      sourceType: 'social',
      sourceMessageId: ids.first,
      sourceMessageIds: ids,
      previewText: '${ids.length} selected messages'
          '${preview.isEmpty ? '' : ' · $preview'}',
      attachmentCount: attachments,
      sourceIsSelf: isSelf,
    );
  }

  void _shareMessages(List<Map<String, dynamic>> items) {
    if (items.isEmpty) return;
    final lines = <String>[];
    for (final m in items) {
      final body = m['body']?.toString().trim() ?? '';
      if (body.isNotEmpty) lines.add(body);
      final card = m['shared_card'];
      if (card is Map) {
        final title = '${card['title'] ?? ''}'.trim();
        final url = '${card['url'] ?? ''}'.trim();
        if (title.isNotEmpty) lines.add(title);
        if (url.isNotEmpty) lines.add(url);
      }
    }
    if (lines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No text or links to share from selected messages.'),
        ),
      );
      return;
    }
    IspiloShareSheet.show(
      context,
      category: 'CHAT',
      title: 'Shared from ISPilo Chat',
      subtitle: '${items.length} message${items.length == 1 ? '' : 's'}',
      url: 'https://ispilo.co.ke',
      shareText: lines.join('\n\n'),
    );
  }

  void _showMessageActions(
    Map<String, dynamic> item, {
    required String conversationId,
    required bool isPinnedMessage,
    required bool mine,
    required bool isSelf,
  }) {
    final msgId = item['id']?.toString() ?? '';
    final body = item['body']?.toString() ?? '';
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (msgId.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final emoji in _quickReactions)
                      InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          _toggleReaction(msgId, emoji);
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 22),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (msgId.isNotEmpty) const Divider(height: 1),
            if (msgId.isNotEmpty)
              ListTile(
                leading: Icon(
                  isPinnedMessage
                      ? Icons.push_pin_rounded
                      : Icons.push_pin_outlined,
                ),
                title: Text(isPinnedMessage ? 'Unpin message' : 'Pin message'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _togglePinMessage(
                    conversationId,
                    isPinnedMessage ? '' : msgId,
                  );
                },
              ),
            if (msgId.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.checklist_rounded),
                title: const Text('Select messages'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  setState(() => _selectedMsgIds.add(msgId));
                },
              ),
            if (body.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.translate_rounded),
                title: const Text('Translate message'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  final uri = Uri.https('translate.google.com', '/', {
                    'sl': 'auto',
                    'tl': 'en',
                    'text': body,
                    'op': 'translate',
                  });
                  openExternalShareUrl(uri.toString());
                },
              ),
            if (msgId.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.shortcut_rounded),
                title: const Text('Forward'),
                subtitle: const Text('Reshare without re-uploading media'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _forwardMessage(item, isSelf: isSelf);
                },
              ),
            ListTile(
              leading: const Icon(Icons.reply_rounded),
              title: const Text('Reply'),
              onTap: () {
                Navigator.pop(sheetCtx);
                setState(() {
                  _editingMessageId = null;
                  _replyingTo = item;
                });
              },
            ),
            if (body.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copy text'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Clipboard.setData(ClipboardData(text: body));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Message copied')),
                  );
                },
              ),
            if (mine && msgId.isNotEmpty && body.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit message'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  setState(() {
                    _replyingTo = null;
                    _editingMessageId = msgId;
                    _message.text = body;
                    _message.selection = TextSelection.collapsed(
                      offset: body.length,
                    );
                  });
                },
              ),
            if (msgId.isNotEmpty)
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: Theme.of(sheetCtx).colorScheme.error,
                ),
                title: Text(
                  mine ? 'Delete message' : 'Delete for me',
                  style: TextStyle(color: Theme.of(sheetCtx).colorScheme.error),
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _deleteMessage(msgId, mine: mine);
                },
              ),
            if (!mine && msgId.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: const Text('Report message'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _reportTarget(
                    title: 'Report message',
                    submit: (reason) => ref
                        .read(socialRepositoryProvider)
                        .reportChatMessage(msgId, reason),
                    successText: 'Message reported for moderation.',
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openSharedCard(
    Map<String, dynamic> card, {
    required String conversationId,
    required bool mine,
  }) async {
    final cardType = '${card['card_type'] ?? 'link'}'.trim().toLowerCase();
    final title = '${card['title'] ?? ''}'.trim();
    final subtitle = '${card['subtitle'] ?? ''}'.trim();
    if (cardType == 'contact') {
      final phone = '${card['phone'] ?? subtitle}'.trim();
      if (phone.isNotEmpty) {
        await Clipboard.setData(ClipboardData(text: phone));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Phone number copied: $phone')),
          );
        }
      }
      return;
    }
    if (cardType == 'job_status') {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dCtx) => AlertDialog(
          title: Text(title.isEmpty ? 'Repair / installation status' : title),
          content: Text(
            subtitle.isEmpty ? 'Status update from ISPilo' : subtitle,
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      return;
    }
    if (cardType == 'payment_request') {
      if (mine) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Waiting for the recipient to confirm payment.'),
            ),
          );
        }
        return;
      }
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dCtx) => AlertDialog(
          title: const Text('Confirm payment'),
          content: Text(
            'Confirm that you have paid ${title.isEmpty ? 'this request' : title}'
            '${subtitle.isNotEmpty ? '\n\n$subtitle' : ''}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, true),
              child: const Text('Send confirmation'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      var amount = '${card['amount'] ?? ''}'.trim();
      if (amount.isEmpty) {
        final match = RegExp(r'\d+(?:[.,]\d+)?').firstMatch(title);
        amount = match?.group(0)?.replaceAll(',', '') ?? '';
      }
      final parsedAmount = double.tryParse(amount.replaceAll(',', ''));
      if (parsedAmount == null || !parsedAmount.isFinite || parsedAmount <= 0) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Payment amount is missing.')),
          );
        }
        return;
      }
      final displayAmount = parsedAmount == parsedAmount.roundToDouble()
          ? parsedAmount.toStringAsFixed(0)
          : parsedAmount.toStringAsFixed(2);
      await _sendSmartCard(conversationId, {
        'card_type': 'payment_confirmation',
        'category': 'PAYMENT CONFIRMATION',
        'title': 'KES $displayAmount',
        'subtitle': 'Payment confirmed via ISPilo Chat',
        'badge': 'PAID',
        'amount': amount.replaceAll(',', ''),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Payment confirmation sent.')),
        );
      }
      return;
    }
    if (cardType == 'payment_confirmation') {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Payment marked as confirmed.')),
        );
      }
      return;
    }
    final rawUrl = (card['url'] ?? '').toString().trim();
    final explicitRoute = (card['in_app_route'] ?? '').toString().trim();
    final route = IspiloShareSheet.resolveInAppRoute(rawUrl, explicitRoute);
    if (route.isNotEmpty) {
      context.push(route);
      return;
    }
    if (rawUrl.isNotEmpty) {
      unawaited(openExternalShareUrl(rawUrl));
    }
  }

  void _showError(Object error) {
    var message = 'Could not complete that chat action.';
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['message'] != null) {
        message = data['message'].toString();
      }
    } else if (error is MediaUploadFailure) {
      message = error.message;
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

  String _formatClock(Object? raw) {
    final dt = DateTime.tryParse('${raw ?? ''}')?.toLocal();
    if (dt == null) return '';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _formatLastSeen(DateTime? dt) {
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 2) return 'Online';
    if (diff.inMinutes < 60) return 'Last seen ${diff.inMinutes}m ago';
    if (diff.inHours < 24) return 'Last seen ${diff.inHours}h ago';
    return 'Last seen ${diff.inDays}d ago';
  }

  static bool _isAudioUrl(String url) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
    return path.endsWith('.m4a') ||
        path.endsWith('.aac') ||
        path.endsWith('.mp3') ||
        path.endsWith('.ogg') ||
        path.endsWith('.wav') ||
        path.endsWith('.webm');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(connectivityStateProvider.select((s) => s.recoveryTick), (
      prev,
      next,
    ) {
      if (prev != null && next != prev) {
        _flushOutbox();
      }
    });
    final scheme = Theme.of(context).colorScheme;
    final myProfile = ref.watch(currentProfileProvider).asData?.value;
    final chatAsync = ref.watch(socialChatProvider(widget.recipientId));
    final loadedSession = chatAsync.asData?.value;
    final isSelf =
        (loadedSession?.isSelf ?? false) ||
        (myProfile != null &&
            myProfile.userId.isNotEmpty &&
            myProfile.userId == widget.recipientId);
    final myLabel = myProfile != null && myProfile.displayHandle.isNotEmpty
        ? myProfile.displayHandle
        : widget.recipientName;
    final headerHandle =
        (loadedSession != null && loadedSession.peerHandle.isNotEmpty)
        ? loadedSession.peerHandle
        : (isSelf && !widget.recipientName.startsWith('You (')
              ? 'You ($myLabel)'
              : widget.recipientName);
    final headerAvatar =
        (loadedSession != null && loadedSession.peerAvatar.isNotEmpty)
        ? loadedSession.peerAvatar
        : (widget.recipientAvatar.isNotEmpty
              ? widget.recipientAvatar
              : (isSelf ? (myProfile?.avatarUrl ?? '') : ''));
    final myAvatarUri = UrlAllowlist.parse(myProfile?.avatarUrl ?? '');
    final avatarUri = UrlAllowlist.parse(headerAvatar);
    final cleanInitial = headerHandle
        .replaceFirst('You (', '')
        .replaceFirst(')', '')
        .replaceFirst('@', '')
        .trim();
    final initialChar = cleanInitial.isEmpty
        ? '?'
        : cleanInitial[0].toUpperCase();
    final myInitial =
        (myProfile?.displayHandle.replaceFirst('@', '').trim() ?? '');
    final myInitialChar = myInitial.isEmpty ? 'Y' : myInitial[0].toUpperCase();

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/chats'),
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: scheme.primaryContainer,
              foregroundColor: scheme.onPrimaryContainer,
              child: avatarUri == null
                  ? Text(
                      initialChar,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    )
                  : SecureMediaAvatar(
                      url: avatarUri.toString(),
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
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          headerHandle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (!isSelf && loadedSession?.peerVerified == true) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.verified_rounded,
                          size: 16,
                          color: scheme.primary,
                        ),
                      ],
                    ],
                  ),
                  if (isSelf)
                    Text(
                      'Message yourself · Save personal notes',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    )
                  else if (_peerTyping)
                    Text(
                      'typing…',
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: scheme.primary),
                    )
                  else if (loadedSession != null &&
                      (loadedSession.peerOnline ||
                          loadedSession.peerLastSeenAt != null))
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (loadedSession.peerOnline) ...[
                          Container(
                            width: 7,
                            height: 7,
                            margin: const EdgeInsets.only(right: 5),
                            decoration: const BoxDecoration(
                              color: Colors.green,
                              shape: BoxShape.circle,
                            ),
                          ),
                          Text(
                            'Online',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: Colors.green.shade700,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ] else
                          Text(
                            _formatLastSeen(loadedSession.peerLastSeenAt),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (!isSelf) ...[
            IconButton(
              tooltip: 'Voice call (Coming soon)',
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Voice calls are coming soon!'),
                  ),
                );
              },
              icon: const Icon(Icons.call_outlined),
            ),
            IconButton(
              tooltip: 'Video call (Coming soon)',
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Video calls are coming soon!'),
                  ),
                );
              },
              icon: const Icon(Icons.videocam_outlined),
            ),
          ],
          IconButton(
            tooltip: _searchOpen ? 'Close search' : 'Search in chat',
            onPressed: () {
              setState(() {
                _searchOpen = !_searchOpen;
                if (!_searchOpen) {
                  _searchCtrl.clear();
                  _searchQuery = '';
                }
              });
            },
            icon: Icon(
              _searchOpen ? Icons.search_off_rounded : Icons.search_rounded,
            ),
          ),
          if (!isSelf)
            PopupMenuButton<String>(
              onSelected: (value) async {
                final convId = loadedSession?.conversationId ?? '';
                if (value == 'mute' && convId.isNotEmpty) {
                  final next = !(chatAsync.asData?.value.isMuted ?? _muted);
                  try {
                    await ref
                        .read(socialRepositoryProvider)
                        .setSocialMuted(convId, next);
                    if (mounted) {
                      ref
                          .read(socialChatProvider(widget.recipientId).notifier)
                          .setMuted(next);
                      setState(() => _muted = next);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            next ? 'Conversation muted.' : 'Conversation unmuted.',
                          ),
                        ),
                      );
                    }
                  } catch (e) {
                    if (mounted) _showError(e);
                  }
                } else if (value == 'archive' && convId.isNotEmpty) {
                  try {
                    await ref
                        .read(socialRepositoryProvider)
                        .setSocialArchived(convId, true);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Conversation archived.')),
                      );
                      context.pop();
                    }
                  } catch (e) {
                    if (mounted) _showError(e);
                  }
                } else if (value == 'block_user') {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      title: Text('Block $headerHandle?'),
                      content: const Text(
                        'They will no longer be able to send you messages.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dCtx, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(dCtx, true),
                          child: const Text('Block'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    try {
                      await ref
                          .read(socialRepositoryProvider)
                          .blockUser(widget.recipientId);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('User blocked.')),
                        );
                        context.pop();
                      }
                    } catch (e) {
                      if (mounted) _showError(e);
                    }
                  }
                } else if (value == 'disappearing' && convId.isNotEmpty) {
                  await _openDisappearingPicker(convId);
                } else if (value == 'media_gallery') {
                  final list =
                      chatAsync.asData?.value.messages ??
                      const <Map<String, dynamic>>[];
                  _openMediaGallerySheet(list);
                } else if (value == 'auto_reply') {
                  await _openAutoReplySheet();
                } else if (value == 'report_user') {
                  _reportTarget(
                    title: 'Report $headerHandle',
                    submit: (reason) => ref
                        .read(socialRepositoryProvider)
                        .reportUser(widget.recipientId, reason),
                    successText: 'User reported for moderation.',
                  );
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'mute',
                  child: Text(_muted ? 'Unmute chat' : 'Mute chat'),
                ),
                const PopupMenuItem(
                  value: 'archive',
                  child: Text('Archive chat'),
                ),
                PopupMenuItem(
                  value: 'disappearing',
                  child: Text(
                    'Disappearing (${_disappearingLabel(_disappearingTtl)})',
                  ),
                ),
                const PopupMenuItem(
                  value: 'media_gallery',
                  child: Text('Media, docs & links'),
                ),
                const PopupMenuItem(
                  value: 'auto_reply',
                  child: Text('Away / auto-reply'),
                ),
                const PopupMenuItem(
                  value: 'block_user',
                  child: Text('Block user'),
                ),
                const PopupMenuItem(
                  value: 'report_user',
                  child: Text('Report user'),
                ),
              ],
            ),
        ],
      ),
      body: ResponsivePageFrame(
        maxWidth: 820,
        child: chatAsync.when(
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
              if (!mounted) return;
              _startRealtime(session.conversationId);
              _syncSessionSettings(session);
              _syncIncomingMessages(session);
            });
            final qLower = _searchQuery.trim().toLowerCase();
            final messages = session.messages.where((m) {
              if (_searchFilter != 'all') {
                final atts = (m['attachment_urls'] is List)
                    ? (m['attachment_urls'] as List).map((e) => e.toString()).toList()
                    : const <String>[];
                final bRaw = '${m['body'] ?? ''}';
                final isMineMsg =
                    isSelf || m['sender_id']?.toString() != widget.recipientId;
                if (_searchFilter == 'media' &&
                    !atts.any((u) => !MediaViewer.isPdfUrl(u) && !_isAudioUrl(u))) {
                  return false;
                }
                if (_searchFilter == 'docs' &&
                    !atts.any((u) => MediaViewer.isPdfUrl(u))) {
                  return false;
                }
                if (_searchFilter == 'links' && !bRaw.contains('http')) {
                  return false;
                }
                if (_searchFilter == 'mine' && !isMineMsg) return false;
                if (_searchFilter == 'theirs' && isMineMsg) return false;
              }
              if (qLower.isEmpty) return true;
              final b = '${m['body'] ?? ''}'.toLowerCase();
              final card = m['shared_card'];
              final cardTitle = card is Map
                  ? '${card['title'] ?? ''} ${card['subtitle'] ?? ''}'.toLowerCase()
                  : '';
              return b.contains(qLower) || cardTitle.contains(qLower);
            }).toList(growable: false);
            return Column(
              children: [
                if (session.pinnedMessage != null)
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
                        Icon(
                          Icons.push_pin_rounded,
                          size: 16,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Pinned · ${session.pinnedMessage!.senderName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              Text(
                                session.pinnedMessage!.body,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Unpin message',
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              _togglePinMessage(session.conversationId, ''),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ],
                    ),
                  ),
                if (_searchOpen)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                      0,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextField(
                          controller: _searchCtrl,
                          autofocus: true,
                          onChanged: (v) => setState(() => _searchQuery = v),
                          decoration: InputDecoration(
                            hintText: 'Search messages in this chat…',
                            prefixIcon: const Icon(Icons.search_rounded),
                            isDense: true,
                            suffixText: qLower.isEmpty
                                ? null
                                : '${messages.length}',
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          height: 32,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              for (final f in const <(String, String)>[
                                ('all', 'All'),
                                ('media', 'Media'),
                                ('docs', 'Docs'),
                                ('links', 'Links'),
                                ('mine', 'Mine'),
                                ('theirs', 'Theirs'),
                              ])
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text(
                                      f.$2,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: _searchFilter == f.$1,
                                    visualDensity: VisualDensity.compact,
                                    onSelected: (_) =>
                                        setState(() => _searchFilter = f.$1),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                if (!isSelf && session.status == 'pending')
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      8,
                      AppSpacing.md,
                      8,
                    ),
                    color: scheme.secondaryContainer,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.mark_email_unread_outlined,
                              size: 18,
                              color: scheme.onSecondaryContainer,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                session.isRecipient
                                    ? '$headerHandle wants to message you. Replying more than twice will auto-accept this chat.'
                                    : 'Message request sent. You can keep sending while waiting for $headerHandle to accept.',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (session.isRecipient)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton(
                                  onPressed: () => _respondConversationRequest(
                                    session.conversationId,
                                    accept: false,
                                  ),
                                  child: const Text('Decline'),
                                ),
                                const SizedBox(width: 6),
                                FilledButton(
                                  onPressed: () => _respondConversationRequest(
                                    session.conversationId,
                                    accept: true,
                                  ),
                                  child: const Text('Accept'),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                if (!isSelf && _hasSuspiciousContent(messages))
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 8,
                    ),
                    color: scheme.errorContainer,
                    child: Row(
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 18,
                          color: scheme.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Safety tip: Never share your M-Pesa PIN, OTP, or password. Be cautious with unfamiliar links or urgent payment requests.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: scheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: (messages.isEmpty && _outboxItems.isEmpty)
                      ? Center(
                          child: Text(
                            qLower.isNotEmpty
                                ? 'No messages match "$_searchQuery".'
                                : (isSelf
                                      ? 'Save notes, photos, quotations, or posts to yourself.'
                                      : 'Start the conversation.'),
                          ),
                        )
                      : Stack(
                          children: [
                            ListView.builder(
                              controller: _scrollCtrl,
                              reverse: true,
                              padding: const EdgeInsets.all(AppSpacing.md),
                              itemCount: messages.length + _outboxItems.length,
                              itemBuilder: (_, index) {
                            if (index < _outboxItems.length) {
                              final pending =
                                  _outboxItems[_outboxItems.length - 1 - index];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Flexible(
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(16),
                                        onTap: _flushOutbox,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 13,
                                            vertical: 9,
                                          ),
                                          constraints: const BoxConstraints(
                                            maxWidth: 340,
                                          ),
                                          decoration: BoxDecoration(
                                            color: scheme.primaryContainer
                                                .withValues(alpha: 0.65),
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              if (pending.sharedCard != null)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        bottom: 4,
                                                      ),
                                                  child: Text(
                                                    pending.sharedCard!['title'] ?? 'Shared item',
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              if (pending.body.isNotEmpty)
                                                Text(pending.body),
                                              const SizedBox(height: 4),
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.schedule_rounded,
                                                    size: 13,
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    'Queued · Tap to retry',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color: scheme
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }
                            final msgIndex = index - _outboxItems.length;
                            final item =
                                messages[messages.length - 1 - msgIndex];
                            final msgId = item['id']?.toString() ?? '';
                            final isPinnedMsg =
                                session.pinnedMessage?.id == msgId &&
                                msgId.isNotEmpty;
                            final reactions = (item['reactions'] is List)
                                ? (item['reactions'] as List)
                                      .whereType<Map>()
                                      .map((e) => Map<String, dynamic>.from(e))
                                      .toList(growable: false)
                                : const <Map<String, dynamic>>[];
                            final mine =
                                isSelf ||
                                item['sender_id']?.toString() !=
                                    widget.recipientId;
                            final msgAvatarUri = mine
                                ? myAvatarUri
                                : UrlAllowlist.parse(
                                    (item['sender_avatar']?.toString() ?? '')
                                            .isNotEmpty
                                        ? item['sender_avatar'].toString()
                                        : headerAvatar,
                                  );
                            final attachments =
                                (item['attachment_urls'] is List)
                                ? (item['attachment_urls'] as List)
                                      .map((e) => e.toString())
                                      .where((s) => s.isNotEmpty)
                                      .toList(growable: false)
                                : const <String>[];
                            final sharedCard = item['shared_card'] is Map
                                ? Map<String, dynamic>.from(
                                    item['shared_card'] as Map,
                                  )
                                : null;
                            final replyToId =
                                item['reply_to_id']?.toString() ?? '';
                            final replySender =
                                item['reply_sender']?.toString() ?? '';
                            final replyBody =
                                item['reply_body']?.toString() ?? '';
                            final body = item['body']?.toString() ?? '';
                            final isForwarded = item['is_forwarded'] == true;
                            final fwUserId =
                                item['forwarded_from_user_id']?.toString() ??
                                '';
                            final fwHandle =
                                item['forwarded_from_handle']?.toString() ?? '';
                            final fwRole =
                                item['forwarded_from_role']?.toString() ?? '';
                            final fwTechId =
                                item['forwarded_from_technician_id']
                                    ?.toString() ??
                                '';
                            final fwCount =
                                (item['forward_count'] as num?)?.toInt() ?? 0;
                            final edited = item['edited_at'] != null;
                            final peerRead = item['peer_read'] == true;
                            final clock = _formatClock(item['created_at']);

                            final msgDate = DateTime.tryParse(
                              item['created_at']?.toString() ?? '',
                            );
                            final prevMsg = (messages.length - 1 - msgIndex) > 0
                                ? messages[messages.length - 2 - msgIndex]
                                : null;
                            final prevDate = prevMsg != null
                                ? DateTime.tryParse(
                                    prevMsg['created_at']?.toString() ?? '',
                                  )
                                : null;
                            final showDayHeader =
                                msgDate != null &&
                                (prevDate == null ||
                                    !_isSameCalendarDay(msgDate, prevDate));
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (showDayHeader)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                      ),
                                      child: Center(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: scheme
                                                .surfaceContainerHighest
                                                .withValues(alpha: 0.75),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            _formatDaySeparator(msgDate),
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  Row(
                                mainAxisAlignment: mine
                                    ? MainAxisAlignment.end
                                    : MainAxisAlignment.start,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (!mine) ...[
                                    CircleAvatar(
                                      radius: 13,
                                      backgroundColor: scheme.primaryContainer,
                                      foregroundColor:
                                          scheme.onPrimaryContainer,
                                      child: msgAvatarUri == null
                                          ? Text(
                                              initialChar,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            )
                                          : SecureMediaAvatar(
                                              url: msgAvatarUri.toString(),
                                              radius: 13,
                                              fallback: Text(
                                                initialChar,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  Flexible(
                                    child: Dismissible(
                                      key: ValueKey('swipe_${msgId}_$msgIndex'),
                                      direction: DismissDirection.startToEnd,
                                      confirmDismiss: (_) async {
                                        if (!_selectMode) {
                                          setState(() {
                                            _editingMessageId = null;
                                            _replyingTo = item;
                                          });
                                        }
                                        return false;
                                      },
                                      background: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Padding(
                                          padding: const EdgeInsets.only(left: 12),
                                          child: Icon(
                                            Icons.reply_rounded,
                                            color: scheme.primary,
                                          ),
                                        ),
                                      ),
                                      child: GestureDetector(
                                        onTap: (_selectMode && msgId.isNotEmpty)
                                            ? () => setState(() {
                                                if (_selectedMsgIds.contains(msgId)) {
                                                  _selectedMsgIds.remove(msgId);
                                                } else {
                                                  _selectedMsgIds.add(msgId);
                                                }
                                              })
                                            : null,
                                        onDoubleTap: msgId.isNotEmpty
                                            ? () => _toggleReaction(msgId, '❤️')
                                            : null,
                                      onLongPress: () => _showMessageActions(
                                        item,
                                        conversationId: session.conversationId,
                                        isPinnedMessage: isPinnedMsg,
                                        mine: mine,
                                        isSelf: isSelf,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 13,
                                          vertical: 9,
                                        ),
                                        constraints: const BoxConstraints(
                                          maxWidth: 340,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _selectedMsgIds.contains(msgId)
                                              ? scheme.primary.withValues(alpha: 0.25)
                                              : (mine
                                                  ? scheme.primaryContainer
                                                  : scheme.surfaceContainerHighest),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          border: _selectedMsgIds.contains(msgId)
                                              ? Border.all(
                                                  color: scheme.primary,
                                                  width: 1.5,
                                                )
                                              : null,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            if (isForwarded)
                                              ForwardedMessageBanner(
                                                fromUserId: fwUserId,
                                                fromHandle: fwHandle,
                                                fromRole: fwRole,
                                                fromTechId: fwTechId,
                                                forwardCount: fwCount,
                                              ),
                                            if (replyToId.isNotEmpty &&
                                                (replySender.isNotEmpty ||
                                                    replyBody.isNotEmpty)) ...[
                                              Container(
                                                width: double.infinity,
                                                margin: const EdgeInsets.only(
                                                  bottom: 6,
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 9,
                                                      vertical: 6,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: scheme.surface
                                                      .withValues(alpha: 0.65),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  border: Border(
                                                    left: BorderSide(
                                                      color: scheme.primary,
                                                      width: 3,
                                                    ),
                                                  ),
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    if (replySender.isNotEmpty)
                                                      Text(
                                                        replySender,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: scheme.primary,
                                                        ),
                                                      ),
                                                    if (replyBody.isNotEmpty)
                                                      Text(
                                                        replyBody,
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color: scheme
                                                              .onSurfaceVariant,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                            if (sharedCard != null) ...[
                                              _SharedChatPreviewCard(
                                                card: sharedCard,
                                                mine: mine,
                                                onTap: () => _openSharedCard(
                                                  sharedCard,
                                                  conversationId:
                                                      session.conversationId,
                                                  mine: mine,
                                                ),
                                              ),
                                              if (body.isNotEmpty ||
                                                  attachments.isNotEmpty)
                                                const SizedBox(height: 8),
                                            ],
                                            if (item['view_once'] == true) ...[
                                              InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                onTap:
                                                    (item['view_once_opened'] ==
                                                            true ||
                                                        mine)
                                                    ? null
                                                    : () =>
                                                          _openViewOnce(msgId),
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 8,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: scheme.surface
                                                        .withValues(alpha: 0.7),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Container(
                                                        width: 22,
                                                        height: 22,
                                                        alignment:
                                                            Alignment.center,
                                                        decoration: BoxDecoration(
                                                          shape:
                                                              BoxShape.circle,
                                                          border: Border.all(
                                                            color:
                                                                item['view_once_opened'] ==
                                                                    true
                                                                ? scheme
                                                                      .onSurfaceVariant
                                                                : scheme
                                                                      .primary,
                                                            width: 1.5,
                                                            style:
                                                                BorderStyle
                                                                    .solid,
                                                          ),
                                                        ),
                                                        child: Text(
                                                          item['view_once_opened'] ==
                                                                  true
                                                              ? '✓'
                                                              : '1',
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w900,
                                                            color:
                                                                item['view_once_opened'] ==
                                                                    true
                                                                ? scheme
                                                                      .onSurfaceVariant
                                                                : scheme
                                                                      .primary,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Text(
                                                        item['view_once_opened'] ==
                                                                true
                                                            ? 'Opened'
                                                            : (mine
                                                                  ? 'Photo · View once'
                                                                  : 'Photo · Tap to view once'),
                                                        style: TextStyle(
                                                          fontSize: 12.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          fontStyle:
                                                              item['view_once_opened'] ==
                                                                  true
                                                              ? FontStyle.italic
                                                              : FontStyle
                                                                    .normal,
                                                          color:
                                                              item['view_once_opened'] ==
                                                                  true
                                                              ? scheme
                                                                    .onSurfaceVariant
                                                              : scheme.primary,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                            ],
                                            if (attachments.isNotEmpty &&
                                                item['view_once'] != true) ...[
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 6,
                                                children: [
                                                  for (
                                                    var i = 0;
                                                    i < attachments.length;
                                                    i++
                                                  )
                                                    if (_isAudioUrl(
                                                      attachments[i],
                                                    ))
                                                      _SocialVoiceNotePlayer(
                                                        url: attachments[i],
                                                      )
                                                    else if (MediaViewer.isPdfUrl(
                                                      attachments[i],
                                                    ))
                                                      _SocialPdfAttachmentCard(
                                                        url: attachments[i],
                                                      )
                                                    else
                                                      GestureDetector(
                                                        onTap: () =>
                                                            MediaViewer.showPhoto(
                                                              context,
                                                              url:
                                                                  attachments[i],
                                                            ),
                                                        child: ClipRRect(
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                10,
                                                              ),
                                                          child: SizedBox(
                                                            width:
                                                                attachments
                                                                        .length ==
                                                                    1
                                                                ? 230
                                                                : 110,
                                                            height:
                                                                attachments
                                                                        .length ==
                                                                    1
                                                                ? 170
                                                                : 110,
                                                            child: SecureMediaImage(
                                                              url:
                                                                  attachments[i],
                                                              fit: BoxFit.cover,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                ],
                                              ),
                                              if (body.isNotEmpty)
                                                const SizedBox(height: 6),
                                            ],
                                            if (body.isNotEmpty)
                                              body.startsWith(_contactReqPrefix)
                                                  ? _buildContactRequestCard(
                                                      msgId: msgId,
                                                      body: body,
                                                      conversationId: session
                                                          .conversationId,
                                                      mine: mine,
                                                      scheme: scheme,
                                                      theme: Theme.of(context),
                                                    )
                                                  : Text(body),
                                            const SizedBox(height: 4),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (edited) ...[
                                                  Text(
                                                    'edited · ',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color: scheme
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                ],
                                                if (clock.isNotEmpty)
                                                  Text(
                                                    clock,
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color: scheme
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                if (mine) ...[
                                                  const SizedBox(width: 4),
                                                  Icon(
                                                    peerRead
                                                        ? Icons.done_all_rounded
                                                        : Icons.check_rounded,
                                                    size: 13,
                                                    color: peerRead
                                                        ? scheme.primary
                                                        : scheme
                                                              .onSurfaceVariant,
                                                  ),
                                                ],
                                              ],
                                            ),
                                            if (reactions.isNotEmpty) ...[
                                              const SizedBox(height: 6),
                                              Wrap(
                                                spacing: 4,
                                                runSpacing: 4,
                                                children: [
                                                  for (final r in reactions)
                                                    InkWell(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            999,
                                                          ),
                                                      onTap: () =>
                                                          _toggleReaction(
                                                            msgId,
                                                            '${r['emoji'] ?? ''}',
                                                          ),
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 7,
                                                              vertical: 2,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: r['me'] == true
                                                              ? scheme.primary
                                                                    .withValues(
                                                                      alpha:
                                                                          0.18,
                                                                    )
                                                              : scheme.surface
                                                                    .withValues(
                                                                      alpha:
                                                                          0.75,
                                                                    ),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                999,
                                                              ),
                                                          border: Border.all(
                                                            color:
                                                                r['me'] == true
                                                                ? scheme.primary
                                                                : scheme
                                                                      .outlineVariant,
                                                          ),
                                                        ),
                                                        child: Text(
                                                          '${r['emoji']} ${r['count']}',
                                                          style:
                                                              const TextStyle(
                                                                fontSize: 11,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  ),
                                  if (!mine && attachments.isNotEmpty)
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Forward media',
                                      onPressed: () =>
                                          _forwardMessage(item, isSelf: isSelf),
                                      icon: Icon(
                                        Icons.shortcut_rounded,
                                        size: 17,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  if (mine) ...[
                                    const SizedBox(width: 8),
                                    CircleAvatar(
                                      radius: 13,
                                      backgroundColor:
                                          scheme.secondaryContainer,
                                      foregroundColor:
                                          scheme.onSecondaryContainer,
                                      child: msgAvatarUri == null
                                          ? Text(
                                              myInitialChar,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            )
                                          : SecureMediaAvatar(
                                              url: msgAvatarUri.toString(),
                                              radius: 13,
                                              fallback: Text(
                                                myInitialChar,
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
                            ],
                          ),
                        );
                          },
                        ),
                            if (_showScrollToBottom)
                              Positioned(
                                right: 14,
                                bottom: 14,
                                child: FloatingActionButton.small(
                                  heroTag: 'chat_scroll_bottom',
                                  onPressed: _scrollToBottom,
                                  child: Badge(
                                    isLabelVisible: _unreadBelow > 0,
                                    label: Text('$_unreadBelow'),
                                    child: const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
                if (_uploadProgress != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sm,
                      4,
                      AppSpacing.sm,
                      0,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: LinearProgressIndicator(
                            value: _uploadProgress! > 0
                                ? _uploadProgress
                                : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${((_uploadProgress ?? 0) * 100).round()}%',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cancel upload',
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            _uploadCancelToken?.cancel('Upload cancelled');
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ],
                    ),
                  ),
                if (!_recording &&
                    _editingMessageId == null &&
                    !isSelf &&
                    _message.text.isEmpty)
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                      ),
                      children: [
                        for (final qr in const [
                          'On my way',
                          'Please share your location',
                          'What is the total cost?',
                          'Received, thank you!',
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                qr,
                                style: const TextStyle(fontSize: 11),
                              ),
                              onPressed: () {
                                setState(() {
                                  _message.text = qr;
                                  _message.selection = TextSelection.collapsed(
                                    offset: qr.length,
                                  );
                                });
                                _scheduleDraftSave(qr);
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                if (_peerTyping)
                  const SizedBox.shrink(),
                if (_selectMode)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 6,
                    ),
                    color: scheme.primaryContainer,
                    child: Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              setState(() => _selectedMsgIds.clear()),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${_selectedMsgIds.length} selected',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Forward selected',
                          onPressed: () {
                            final selected = messages
                                .where(
                                  (m) => _selectedMsgIds.contains(
                                    m['id']?.toString() ?? '',
                                  ),
                                )
                                .toList(growable: false);
                            setState(() => _selectedMsgIds.clear());
                            _forwardMessages(selected, isSelf: isSelf);
                          },
                          icon: const Icon(Icons.shortcut_rounded, size: 18),
                        ),
                        IconButton(
                          tooltip: 'Copy selected',
                          onPressed: () {
                            final lines = <String>[];
                            for (final m in messages) {
                              if (_selectedMsgIds.contains(
                                m['id']?.toString() ?? '',
                              )) {
                                final t = m['body']?.toString() ?? '';
                                if (t.isNotEmpty) lines.add(t);
                              }
                            }
                            if (lines.isNotEmpty) {
                              Clipboard.setData(
                                ClipboardData(text: lines.join('\n')),
                              );
                            }
                            setState(() => _selectedMsgIds.clear());
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Selected messages copied.'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 18),
                        ),
                        IconButton(
                          tooltip: 'Share selected',
                          onPressed: () {
                            final selected = messages
                                .where(
                                  (m) => _selectedMsgIds.contains(
                                    m['id']?.toString() ?? '',
                                  ),
                                )
                                .toList(growable: false);
                            setState(() => _selectedMsgIds.clear());
                            _shareMessages(selected);
                          },
                          icon: const Icon(Icons.ios_share_rounded, size: 18),
                        ),
                        IconButton(
                          tooltip: 'Delete selected for me',
                          onPressed: () async {
                            final ids = List<String>.from(_selectedMsgIds);
                            setState(() => _selectedMsgIds.clear());
                            for (final id in ids) {
                              try {
                                await ref
                                    .read(socialRepositoryProvider)
                                    .deleteSocialMessage(id, forMe: true);
                              } catch (_) {}
                            }
                            await ref
                                .read(
                                  socialChatProvider(widget.recipientId)
                                      .notifier,
                                )
                                .refreshMessages();
                          },
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: scheme.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_replyingTo != null || _editingMessageId != null)
                  Container(
                    margin: const EdgeInsets.fromLTRB(
                      AppSpacing.sm,
                      4,
                      AppSpacing.sm,
                      0,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _editingMessageId != null
                              ? Icons.edit_outlined
                              : Icons.reply_rounded,
                          size: 18,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _editingMessageId != null
                                ? 'Editing message'
                                : 'Replying to ${_replyingTo!['sender_name'] ?? 'message'}: ${_replyingTo!['body'] ?? 'Attachment'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            setState(() {
                              _replyingTo = null;
                              if (_editingMessageId != null) {
                                _editingMessageId = null;
                                _message.clear();
                              }
                            });
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ],
                    ),
                  ),
                if (_pendingFiles.isNotEmpty)
                  SizedBox(
                    height: 68,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 6,
                      ),
                      scrollDirection: Axis.horizontal,
                      itemCount: _pendingFiles.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, idx) {
                        final f = _pendingFiles[idx];
                        return Chip(
                          avatar: const Icon(Icons.image_outlined, size: 16),
                          label: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 120),
                            child: Text(
                              f.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          onDeleted: _sending
                              ? null
                              : () =>
                                    setState(() => _pendingFiles.removeAt(idx)),
                        );
                      },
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
                    child: _recording
                        ? GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragUpdate: (details) {
                              if (!_recording) return;
                              setState(() {
                                _recordingSlideDx =
                                    (_recordingSlideDx + details.delta.dx).clamp(
                                      -160.0,
                                      0.0,
                                    );
                              });
                            },
                            onHorizontalDragEnd: (_) {
                              if (!_recording) return;
                              final shouldCancel = _recordingSlideDx <= -90;
                              setState(() => _recordingSlideDx = 0);
                              if (shouldCancel) _cancelVoiceRecording();
                            },
                            child: Transform.translate(
                              offset: Offset(_recordingSlideDx, 0),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: (_recordingSlideDx <= -90
                                      ? scheme.errorContainer
                                      : scheme.errorContainer.withValues(
                                          alpha: 0.45,
                                        )),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.mic_rounded,
                                      color: scheme.error,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Recording voice note ? ${_recordingElapsed.inMinutes}:${(_recordingElapsed.inSeconds % 60).toString().padLeft(2, '0')}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            _recordingSlideDx <= -90
                                                ? 'Release to cancel recording'
                                                : 'Slide left to cancel',
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: _recordingSlideDx <= -90
                                                  ? scheme.error
                                                  : scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: _cancelVoiceRecording,
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton.icon(
                                      onPressed: () => _toggleVoiceRecording(
                                        session.conversationId,
                                      ),
                                      icon: const Icon(
                                        Icons.send_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Send'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        : Row(
                            children: [
                              if (_editingMessageId == null)
                                IconButton(
                                  tooltip:
                                      'Attach photo, location, or quotation',
                                  onPressed: _sending
                                      ? null
                                      : () => _openRichAttachmentSheet(
                                          session.conversationId,
                                        ),
                                  icon: const Icon(
                                    Icons.add_circle_outline_rounded,
                                  ),
                                ),
                              if (_editingMessageId == null &&
                                  _pendingFiles.isNotEmpty)
                                IconButton(
                                  tooltip: _viewOnce
                                      ? 'View-once ON'
                                      : 'Send as view-once media',
                                  onPressed: () =>
                                      setState(() => _viewOnce = !_viewOnce),
                                  icon: Icon(
                                    _viewOnce
                                        ? Icons.looks_one_rounded
                                        : Icons.looks_one_outlined,
                                    color: _viewOnce ? scheme.primary : null,
                                  ),
                                ),
                              if (_editingMessageId == null)
                                IconButton(
                                  tooltip: 'Emoji',
                                  onPressed: _sending ? null : _openEmojiPicker,
                                  icon: const Icon(
                                    Icons.sentiment_satisfied_alt_outlined,
                                  ),
                                ),
                              Expanded(
                                child: TextField(
                                  controller: _message,
                                  focusNode: _messageFocus,
                                  minLines: 1,
                                  maxLines: 4,
                                  onChanged: (value) {
                                    setState(() {});
                                    _scheduleDraftSave(value);
                                    _realtime?.sendTyping(
                                      value.trim().isNotEmpty,
                                    );
                                    _selfTypingTimer?.cancel();
                                    if (value.trim().isNotEmpty) {
                                      _selfTypingTimer = Timer(
                                        const Duration(seconds: 2),
                                        () => _realtime?.sendTyping(false),
                                      );
                                    }
                                  },
                                  decoration: InputDecoration(
                                    hintText: isSelf
                                        ? 'Write a note to yourself…'
                                        : 'Write a message',
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              if (_editingMessageId == null &&
                                  _message.text.trim().isEmpty &&
                                  _pendingFiles.isEmpty)
                                IconButton(
                                  tooltip: 'Record voice note',
                                  onPressed: _sending
                                      ? null
                                      : () => _toggleVoiceRecording(
                                          session.conversationId,
                                        ),
                                  icon: const Icon(Icons.mic_none_rounded),
                                )
                              else
                                IconButton(
                                  onPressed: _sending
                                      ? null
                                      : () => _send(session.conversationId),
                                  icon: _sending
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Icon(
                                          _editingMessageId != null
                                              ? Icons.check_rounded
                                              : Icons.send,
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
    );
  }
}

class _SharedChatPreviewCard extends StatelessWidget {
  const _SharedChatPreviewCard({
    required this.card,
    required this.onTap,
    this.mine = false,
  });

  final Map<String, dynamic> card;
  final VoidCallback onTap;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final cardType = '${card['card_type'] ?? 'link'}'.trim().toLowerCase();
    final category = '${card['category'] ?? 'ISPILO LINK'}'.trim();
    final title = '${card['title'] ?? 'Shared item'}'.trim();
    final subtitle = '${card['subtitle'] ?? ''}'.trim();
    final badge = '${card['badge'] ?? ''}'.trim();
    final iconData = switch (cardType) {
      'location' => Icons.location_on_rounded,
      'quotation' => Icons.request_quote_rounded,
      'contact' => Icons.contact_phone_rounded,
      'job_status' => Icons.build_circle_rounded,
      'payment_request' || 'payment_confirmation' => Icons.payments_rounded,
      _ => Icons.open_in_new_rounded,
    };
    final actionLabel = switch (cardType) {
      'location' =>
        (('${card['url'] ?? ''}').trim().isNotEmpty
            ? 'Open in Maps →'
            : 'Location Pin'),
      'quotation' => 'View Quotation →',
      'contact' => 'Copy phone number →',
      'job_status' => 'View status details →',
      'payment_request' => mine
          ? 'Waiting for payment confirmation'
          : 'Confirm payment →',
      'payment_confirmation' => 'Payment confirmed',
      _ => 'Tap to open in ISPilo →',
    };
    final previewUri = UrlAllowlist.parse(
      '${card['preview_image_url'] ?? ''}'.trim(),
    );
    final previewIsVideo =
        '${card['preview_is_video'] ?? ''}'.toLowerCase() == 'true';
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(iconData, size: 15, color: scheme.primary),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    category.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (badge.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badge,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
              ],
            ),
            if (previewUri != null || previewIsVideo) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (previewUri != null)
                        SecureMediaImage(
                          url: previewUri.toString(),
                          fit: BoxFit.cover,
                          error: ColoredBox(
                            color: scheme.surfaceContainerHighest,
                            child: const Center(
                              child: Icon(Icons.image_not_supported_outlined),
                            ),
                          ),
                        )
                      else
                        ColoredBox(
                          color: scheme.surfaceContainerHighest,
                          child: const Center(
                            child: Icon(Icons.videocam_outlined, size: 30),
                          ),
                        ),
                      if (previewIsVideo)
                        const Center(
                          child: CircleAvatar(
                            radius: 18,
                            backgroundColor: Colors.black54,
                            child: Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 4),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              actionLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SocialVoiceNotePlayer extends ConsumerStatefulWidget {
  const _SocialVoiceNotePlayer({required this.url});

  final String url;

  @override
  ConsumerState<_SocialVoiceNotePlayer> createState() =>
      _SocialVoiceNotePlayerState();
}

class _SocialVoiceNotePlayerState
    extends ConsumerState<_SocialVoiceNotePlayer> {
  final _player = AudioPlayer();
  bool _loading = false;
  bool _loaded = false;
  double _speed = 1.0;

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  String _fmtDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _cycleSpeed() async {
    final next = _speed == 1.0 ? 1.5 : (_speed == 1.5 ? 2.0 : 1.0);
    setState(() => _speed = next);
    if (_loaded) {
      await _player.setSpeed(next);
    }
  }

  Future<void> _toggle() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      if (_player.playing) {
        await _player.pause();
      } else {
        if (!_loaded) {
          final uri = Uri.tryParse(widget.url);
          if (uri == null) return;
          final resolved = await ref
              .read(mediaTicketManagerProvider)
              .resolve(uri);
          await _player.setUrl(resolved.toString());
          await _player.setSpeed(_speed);
          _loaded = true;
        }
        await _player.play();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not play voice note.')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return StreamBuilder<PlayerState>(
      stream: _player.playerStateStream,
      builder: (_, snap) {
        final playing = snap.data?.playing == true;
        return Container(
          constraints: const BoxConstraints(minWidth: 210, maxWidth: 260),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: _toggle,
                icon: _loading
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
              ),
              Expanded(
                child: StreamBuilder<Duration>(
                  stream: _player.positionStream,
                  builder: (_, posSnap) {
                    final total = _player.duration ?? Duration.zero;
                    final pos = posSnap.data ?? Duration.zero;
                    final maxMs = total.inMilliseconds > 0
                        ? total.inMilliseconds.toDouble()
                        : 1.0;
                    final curMs = pos.inMilliseconds
                        .clamp(0, maxMs.toInt())
                        .toDouble();
                    final progress = maxMs > 0 ? curMs / maxMs : 0.0;
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        _SocialVoiceWaveform(progress: progress),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 2.5,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 5,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 10,
                            ),
                          ),
                          child: SizedBox(
                            height: 24,
                            child: Slider(
                              value: curMs,
                              max: maxMs,
                              onChanged: _loaded
                                  ? (v) => _player.seek(
                                      Duration(milliseconds: v.round()),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            _loaded && total.inMilliseconds > 0
                                ? '${_fmtDuration(pos)} / ${_fmtDuration(total)}'
                                : 'Voice note',
                            style: const TextStyle(fontSize: 10),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  minimumSize: const Size(34, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _cycleSpeed,
                child: Text(
                  '${_speed == _speed.roundToDouble() ? _speed.toInt() : _speed}x',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SocialVoiceWaveform extends StatelessWidget {
  const _SocialVoiceWaveform({
    required this.progress,
  }) : height = 20;

  final double progress;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SocialVoiceWaveformPainter(
          progress: progress.clamp(0.0, 1.0),
          activeColor: scheme.primary,
          inactiveColor: scheme.outlineVariant,
        ),
      ),
    );
  }
}

class _SocialVoiceWaveformPainter extends CustomPainter {
  const _SocialVoiceWaveformPainter({
    required this.progress,
    required this.activeColor,
    required this.inactiveColor,
  });

  final double progress;
  final Color activeColor;
  final Color inactiveColor;

  @override
  void paint(Canvas canvas, Size size) {
    const count = 32;
    final slot = size.width / count;
    final barWidth = slot * 0.52;
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final factor = 0.25 + (((i * 7) % 11) / 11.0) * 0.75;
      final barHeight = size.height * factor;
      final rect = Rect.fromCenter(
        center: Offset(slot * (i + 0.5), size.height / 2),
        width: barWidth,
        height: barHeight,
      );
      paint.color = (i + 0.5) / count <= progress
          ? activeColor
          : inactiveColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(barWidth / 2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SocialVoiceWaveformPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.inactiveColor != inactiveColor;
  }
}

class _SocialPdfAttachmentCard extends ConsumerStatefulWidget {
  const _SocialPdfAttachmentCard({required this.url});

  final String url;

  @override
  ConsumerState<_SocialPdfAttachmentCard> createState() =>
      _SocialPdfAttachmentCardState();
}

class _SocialPdfAttachmentCardState
    extends ConsumerState<_SocialPdfAttachmentCard> {
  bool _downloading = false;

  Future<void> _download() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      final path = await MediaViewer.downloadMedia(ref, url: widget.url);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            path != null && path.isNotEmpty
                ? 'Saved PDF to $path'
                : 'PDF download started.',
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not download PDF.')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final seg =
        Uri.tryParse(widget.url)?.pathSegments.lastOrNull ?? 'Document.pdf';
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _download,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.picture_as_pdf_rounded, color: scheme.error, size: 22),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                seg,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 8),
            _downloading
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_rounded, size: 18),
          ],
        ),
      ),
    );
  }
}
