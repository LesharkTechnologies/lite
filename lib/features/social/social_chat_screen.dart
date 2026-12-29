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
  });
  final String recipientId;
  final String recipientName;
  final String recipientAvatar;
  @override
  ConsumerState<SocialChatScreen> createState() => _SocialChatScreenState();
}

class _SocialChatScreenState extends ConsumerState<SocialChatScreen> {
  static const _quickReactions = ['👍', '❤️', '🔥', '😂', '🙏', '👏'];

  final _message = TextEditingController();
  final _searchCtrl = TextEditingController();
  final _outbox = SocialChatOutbox();
  final AudioRecorder _recorder = AudioRecorder();
  final List<XFile> _pendingFiles = [];
  List<PendingSocialMessage> _outboxItems = const [];
  Timer? _poller;
  SocialChatRealtime? _realtime;
  StreamSubscription<ChatRealtimeEvent>? _liveSubscription;
  Timer? _typingTimer;
  Timer? _selfTypingTimer;
  Timer? _recordingTimer;
  String? _realtimeStartedFor;
  bool _sending = false;
  bool _flushingOutbox = false;
  bool _recording = false;
  Duration _recordingElapsed = Duration.zero;
  bool _peerTyping = false;
  bool _searchOpen = false;
  String _searchQuery = '';
  Map<String, dynamic>? _replyingTo;
  String? _editingMessageId;

  @override
  void initState() {
    super.initState();
    _loadOutbox();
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
    _recordingTimer?.cancel();
    _recorder.dispose();
    _message.dispose();
    _searchCtrl.dispose();
    super.dispose();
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
            final opened = await repo.openSocialConversation(widget.recipientId);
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
        ctrl.refreshMessages();
      }
      if (event.type == 'social_chat_pinned') {
        ctrl.refreshSessionMetadata();
      }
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
      if (mounted) setState(() => _recording = false);
      if (path != null && path.isNotEmpty) {
        setState(() => _sending = true);
        try {
          final url = await ref.read(mediaRepositoryProvider).upload(
            XFile(path, mimeType: 'audio/mp4', name: 'voice-note.m4a'),
            MediaKind.chat,
          );
          await ref
              .read(socialRepositoryProvider)
              .sendSocialMessage(
                conversationId,
                '',
                attachmentUrls: [url],
                replyToId: _replyingTo?['id']?.toString(),
              );
          if (mounted) setState(() => _replyingTo = null);
          await ref
              .read(socialChatProvider(widget.recipientId).notifier)
              .refreshMessages();
        } catch (e) {
          if (mounted) _showError(e);
        } finally {
          if (mounted) setState(() => _sending = false);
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
      });
    }
  }

  bool _isNetworkFailure(Object error) {
    if (error is! DioException) return false;
    return error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.response == null;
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
    setState(() => _sending = true);
    final replyToId = _replyingTo?['id']?.toString();
    try {
      final uploadedUrls = <String>[];
      if (_pendingFiles.isNotEmpty) {
        final mediaRepo = ref.read(mediaRepositoryProvider);
        for (final file in _pendingFiles) {
          final url = await mediaRepo.upload(file, MediaKind.chat);
          uploadedUrls.add(url);
        }
      }
      await ref
          .read(socialRepositoryProvider)
          .sendSocialMessage(
            conversationId,
            body,
            attachmentUrls: uploadedUrls,
            replyToId: replyToId,
          );
      _message.clear();
      if (mounted) {
        setState(() {
          _pendingFiles.clear();
          _replyingTo = null;
        });
      }
      await ref
          .read(socialChatProvider(widget.recipientId).notifier)
          .refreshMessages();
    } catch (error) {
      if (_pendingFiles.isEmpty && _isNetworkFailure(error)) {
        await _outbox.enqueue(
          recipientId: widget.recipientId,
          conversationId: conversationId,
          body: body,
          replyToId: replyToId,
        );
        _message.clear();
        if (mounted) {
          setState(() => _replyingTo = null);
          await _loadOutbox();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Offline · Message queued and will send automatically.'),
              ),
            );
          }
        }
      } else if (mounted) {
        _showError(error);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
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

  Future<void> _deleteMessage(String messageId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Delete message?'),
        content: const Text('This message will be removed from the chat.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(socialRepositoryProvider).deleteSocialMessage(messageId);
      await ref
          .read(socialChatProvider(widget.recipientId).notifier)
          .refreshMessages();
    } catch (e) {
      if (mounted) _showError(e);
    }
  }

  void _forwardMessage(Map<String, dynamic> item, {required bool isSelf}) {
    final msgId = item['id']?.toString() ?? '';
    if (msgId.isEmpty) return;
    final body = item['body']?.toString() ?? '';
    final attachments = (item['attachment_urls'] is List)
        ? (item['attachment_urls'] as List).length
        : 0;
    final card = item['shared_card'];
    final preview = body.trim().isNotEmpty
        ? body.trim()
        : (card is Map ? '${card['title'] ?? 'Shared item'}' : '');
    ChatForwardSheet.show(
      context,
      sourceType: 'social',
      sourceMessageId: msgId,
      previewText: preview,
      attachmentCount: attachments,
      sourceIsSelf: isSelf,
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
            if (mine && msgId.isNotEmpty)
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: Theme.of(sheetCtx).colorScheme.error,
                ),
                title: Text(
                  'Delete message',
                  style: TextStyle(color: Theme.of(sheetCtx).colorScheme.error),
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _deleteMessage(msgId);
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

  void _openSharedCard(Map<String, dynamic> card) {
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
                  Text(
                    headerHandle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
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
              onSelected: (value) {
                if (value == 'report_user') {
                  _reportTarget(
                    title: 'Report $headerHandle',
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
              if (mounted) _startRealtime(session.conversationId);
            });
            final qLower = _searchQuery.trim().toLowerCase();
            final messages = qLower.isEmpty
                ? session.messages
                : session.messages
                      .where((m) {
                        final b = '${m['body'] ?? ''}'.toLowerCase();
                        final card = m['shared_card'];
                        final cardTitle = card is Map
                            ? '${card['title'] ?? ''} ${card['subtitle'] ?? ''}'
                                  .toLowerCase()
                            : '';
                        return b.contains(qLower) || cardTitle.contains(qLower);
                      })
                      .toList(growable: false);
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
                    child: TextField(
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
                      : ListView.builder(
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
                                                    '${pending.sharedCard!['title'] ?? 'Shared item'}',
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
                                                    color: scheme
                                                        .onSurfaceVariant,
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

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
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
                                    child: GestureDetector(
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
                                          color: mine
                                              ? scheme.primaryContainer
                                              : scheme.surfaceContainerHighest,
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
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
                                                onTap: () =>
                                                    _openSharedCard(sharedCard),
                                              ),
                                              if (body.isNotEmpty ||
                                                  attachments.isNotEmpty)
                                                const SizedBox(height: 8),
                                            ],
                                            if (attachments.isNotEmpty) ...[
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
                                                    else if (MediaViewer
                                                        .isPdfUrl(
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
                                                            child:
                                                                SecureMediaImage(
                                                                  url:
                                                                      attachments[i],
                                                                  fit: BoxFit
                                                                      .cover,
                                                                ),
                                                          ),
                                                        ),
                                                      ),
                                                ],
                                              ),
                                              if (body.isNotEmpty)
                                                const SizedBox(height: 6),
                                            ],
                                            if (body.isNotEmpty) Text(body),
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
                                                          style: const TextStyle(
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w700,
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
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.errorContainer.withValues(
                                alpha: 0.45,
                              ),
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
                                  child: Text(
                                    'Recording voice note · ${_recordingElapsed.inMinutes}:${(_recordingElapsed.inSeconds % 60).toString().padLeft(2, '0')}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: scheme.onSurface,
                                    ),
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
                                  icon: const Icon(Icons.send_rounded, size: 16),
                                  label: const Text('Send'),
                                ),
                              ],
                            ),
                          )
                        : Row(
                            children: [
                              if (_editingMessageId == null)
                                IconButton(
                                  tooltip: 'Attach photo, location, or quotation',
                                  onPressed: _sending
                                      ? null
                                      : () => _openRichAttachmentSheet(
                                          session.conversationId,
                                        ),
                                  icon: const Icon(
                                    Icons.add_circle_outline_rounded,
                                  ),
                                ),
                              Expanded(
                                child: TextField(
                                  controller: _message,
                                  minLines: 1,
                                  maxLines: 4,
                                  onChanged: (value) {
                                    setState(() {});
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
  const _SharedChatPreviewCard({required this.card, required this.onTap});

  final Map<String, dynamic> card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final cardType = '${card['card_type'] ?? 'link'}'.trim().toLowerCase();
    final category = '${card['category'] ?? 'ISPILO LINK'}'.trim();
    final title = '${card['title'] ?? 'Shared item'}'.trim();
    final subtitle = '${card['subtitle'] ?? ''}'.trim();
    final badge = '${card['badge'] ?? ''}'.trim();
    final isLocation = cardType == 'location';
    final isQuotation = cardType == 'quotation';
    final iconData = isLocation
        ? Icons.location_on_rounded
        : (isQuotation
              ? Icons.request_quote_rounded
              : Icons.open_in_new_rounded);
    final actionLabel = isLocation
        ? (('${card['url'] ?? ''}').trim().isNotEmpty
              ? 'Open in Maps →'
              : 'Location Pin')
        : (isQuotation ? 'View Quotation →' : 'Tap to open in ISPilo →');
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

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: 0.8),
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
              const SizedBox(width: 4),
              Text(
                'Voice note',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
      },
    );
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
    final seg = Uri.tryParse(widget.url)?.pathSegments.lastOrNull ?? 'Document.pdf';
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
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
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
