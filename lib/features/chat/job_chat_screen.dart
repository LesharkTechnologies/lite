import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/cache/media_local_store.dart';
import '../../core/cache/video_file_controller.dart';
import '../../core/network/connectivity_service.dart';
import '../../core/security/input_validators.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/ispilo_share_sheet.dart';
import '../../widgets/media_viewer_sheet.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/system_state_view.dart';
import 'data/job_chat_repository.dart';
import 'data/chat_realtime.dart';
import 'data/chat_outbox.dart';
import 'providers.dart';
import 'widgets/forward_message_sheet.dart';
import '../media/media_repository.dart';
import '../media/widgets/secure_media_image.dart';
import '../../core/security/url_allowlist.dart';
import '../profile/providers.dart';
import '../../app/app_providers.dart';

class JobChatScreen extends ConsumerStatefulWidget {
  const JobChatScreen({
    super.key,
    required this.jobId,
    this.currentRole = 'customer',
  });

  final String jobId;
  final String currentRole;

  @override
  ConsumerState<JobChatScreen> createState() => _JobChatScreenState();
}

class _PendingChatMedia {
  _PendingChatMedia({required this.key, required this.file});

  final String key;
  final XFile file;
  bool uploading = false;
  CancelToken? cancelToken;
  String? error;
}

class _JobChatScreenState extends ConsumerState<JobChatScreen> {
  final _message = TextEditingController();
  final _messageFocus = FocusNode();
  final _scrollCtrl = ScrollController();
  bool _sending = false;
  String? _sendError;
  final List<String> _attachmentUrls = [];
  final List<_PendingChatMedia> _pendingMedia = [];
  Timer? _mediaRetryTimer;
  Timer? _draftTimer;
  bool _uploadCancelled = false;
  List<PendingChatMessage> _pendingOutbox = const [];
  bool _uploading = false;
  MediaTransferProgress? _uploadProgress;
  bool _recording = false;
  Duration _recordingElapsed = Duration.zero;
  Timer? _recordingTimer;
  double _recordingSlideDx = 0;
  String? _pendingVoicePath;
  AudioPlayer? _previewPlayer;
  bool _previewPlaying = false;
  Duration _previewPosition = Duration.zero;
  Duration _previewDuration = Duration.zero;
  double _previewSpeed = 1.0;
  StreamSubscription<Duration>? _previewPosSub;
  StreamSubscription<PlayerState>? _previewStateSub;
  bool _loadingOlderBatch = false;
  bool _hasMoreOlder = true;
  bool _showJumpToBottom = false;
  final AudioRecorder _recorder = AudioRecorder();
  ChatRealtime? _realtime;
  StreamSubscription<ChatRealtimeEvent>? _liveSubscription;
  Timer? _syncTimer;
  Timer? _peerTypingTimer;
  Timer? _peerRecordingTimer;
  Timer? _selfTypingTimer;
  DateTime? _lastTypingSentAt;
  String _myUserId = '';
  bool _peerTyping = false;
  bool _peerRecording = false;
  final Set<String> _selectedIds = <String>{};

  String get _draftKey => 'job_chat_draft_${widget.jobId}';

  @override
  void initState() {
    super.initState();
    _loadDraft();
    _messageFocus.addListener(() {
      if (!_messageFocus.hasFocus) _stopSelfTyping();
    });
    _scrollCtrl.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(jobChatRepositoryProvider)
          .markRead(widget.jobId)
          .catchError((_) {});
      _startRealtime();
      _loadOutbox();
      _flushOutbox();
    });
    _syncTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        ref.invalidate(jobChatMessagesProvider(widget.jobId));
        _flushOutbox();
      }
    });
    _mediaRetryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) _retryPendingMedia(failedOnly: true);
    });
  }

  Future<void> _startRealtime() async {
    if (_myUserId.isEmpty) {
      try {
        final profile = await ref.read(currentProfileProvider.future);
        _myUserId = profile.userId.trim();
      } catch (_) {}
    }
    if (!mounted) return;
    final realtime = ChatRealtime(ref.read(safeDioProvider), widget.jobId);
    _realtime = realtime;
    _liveSubscription = realtime.events.listen((event) {
      if (!mounted) return;
      final currentUserId = _myUserId.isNotEmpty
          ? _myUserId
          : ref.read(currentProfileProvider).asData?.value.userId.trim() ?? '';
      if (event.type == 'chat_message') {
        ref.invalidate(jobChatMessagesProvider(widget.jobId));
        final senderId = event.data['sender_id']?.toString();
        if (senderId != null &&
            (currentUserId.isEmpty || senderId != currentUserId)) {
          if (realtime.isConnected) {
            realtime.sendMarkRead();
          } else {
            ref
                .read(jobChatRepositoryProvider)
                .markRead(widget.jobId)
                .catchError((_) {});
          }
        }
      } else if (event.type == 'chat_read' || event.type == 'chat_deleted') {
        ref.invalidate(jobChatMessagesProvider(widget.jobId));
      } else if (event.type == 'typing') {
        if (isRealtimeEventFromCurrentUser(event.data, currentUserId)) return;
        setState(() => _peerTyping = true);
        _peerTypingTimer?.cancel();
        _peerTypingTimer = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _peerTyping = false);
        });
      } else if (event.type == 'stopped_typing') {
        if (isRealtimeEventFromCurrentUser(event.data, currentUserId)) return;
        _peerTypingTimer?.cancel();
        if (mounted) setState(() => _peerTyping = false);
      } else if (event.type == 'recording') {
        if (isRealtimeEventFromCurrentUser(event.data, currentUserId)) return;
        setState(() => _peerRecording = true);
        _peerRecordingTimer?.cancel();
        _peerRecordingTimer = Timer(const Duration(seconds: 6), () {
          if (mounted) setState(() => _peerRecording = false);
        });
      } else if (event.type == 'stopped_recording') {
        if (isRealtimeEventFromCurrentUser(event.data, currentUserId)) return;
        _peerRecordingTimer?.cancel();
        if (mounted) setState(() => _peerRecording = false);
      }
    });
    await realtime.connect();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final show = _scrollCtrl.offset > 260;
    if (show != _showJumpToBottom && mounted) {
      setState(() => _showJumpToBottom = show);
    }
    if (_scrollCtrl.position.pixels >=
            _scrollCtrl.position.maxScrollExtent - 80 &&
        !_loadingOlderBatch &&
        _hasMoreOlder) {
      _loadOlderBatch();
    }
  }

  Future<void> _loadOlderBatch() async {
    final current = ref
        .read(jobChatMessagesProvider(widget.jobId))
        .asData
        ?.value;
    if (current == null || current.isEmpty) return;
    final oldest = current
        .map((m) => m.createdAt)
        .whereType<DateTime>()
        .fold<DateTime?>(
          null,
          (prev, dt) => prev == null || dt.isBefore(prev) ? dt : prev,
        );
    if (oldest == null) return;
    setState(() => _loadingOlderBatch = true);
    try {
      final added = await ref
          .read(jobChatRepositoryProvider)
          .loadOlder3DayBatch(widget.jobId, before: oldest);
      if (!mounted) return;
      if (added > 0) {
        ref.invalidate(jobChatMessagesProvider(widget.jobId));
      } else {
        setState(() => _hasMoreOlder = false);
      }
    } finally {
      if (mounted) setState(() => _loadingOlderBatch = false);
    }
  }

  Future<void> _loadDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_draftKey) ?? '';
      if (!mounted || saved.isEmpty || _message.text.isNotEmpty) return;
      _message.text = saved;
      _message.selection = TextSelection.collapsed(offset: saved.length);
    } catch (_) {}
  }

  void _scheduleDraftSave(String value) {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 350), () {
      _persistDraft(value);
    });
  }

  Future<void> _persistDraft(String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final trimmed = value.trim();
      if (trimmed.isEmpty) {
        await prefs.remove(_draftKey);
      } else {
        await prefs.setString(_draftKey, trimmed);
      }
    } catch (_) {}
  }

  Future<void> _clearDraft() async {
    _draftTimer?.cancel();
    _draftTimer = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftKey);
    } catch (_) {}
  }

  void _stopSelfTyping() {
    _selfTypingTimer?.cancel();
    _selfTypingTimer = null;
    _lastTypingSentAt = null;
    _realtime?.sendTyping(false);
  }

  Future<void> _loadOutbox() async {
    final all = await ref.read(chatOutboxProvider).read();
    if (!mounted) return;
    setState(() {
      _pendingOutbox = all
          .where((item) => item.jobId == widget.jobId)
          .toList(growable: false);
    });
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    final draft = _message.text.trim();
    if (draft.isEmpty) {
      unawaited(_clearDraft());
    } else {
      unawaited(_persistDraft(draft));
    }
    for (final item in _pendingMedia) {
      item.cancelToken?.cancel('disposed');
    }
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    _messageFocus.dispose();
    _message.dispose();
    _syncTimer?.cancel();
    _mediaRetryTimer?.cancel();
    _peerTypingTimer?.cancel();
    _peerRecordingTimer?.cancel();
    _selfTypingTimer?.cancel();
    _recordingTimer?.cancel();
    _previewPosSub?.cancel();
    _previewStateSub?.cancel();
    _previewPlayer?.dispose();
    _liveSubscription?.cancel();
    _realtime?.close();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    _stopSelfTyping();
    if (_pendingMedia.isNotEmpty) {
      if (mounted) {
        setState(() {
          _sendError = 'Some media is still waiting to upload. Tap the red retry button.';
        });
      }
      await _retryPendingMedia(failedOnly: false);
      return;
    }
    if (_pendingVoicePath != null && _attachmentUrls.isEmpty) {
      await _sendPendingVoiceNote();
      if (_message.text.trim().isEmpty) return;
    }
    final validator = AppValidators.description(_message.text, max: 4000);
    if (validator != null ||
        (_message.text.trim().isEmpty && _attachmentUrls.isEmpty)) {
      setState(() => _sendError = validator);
      if (validator == null) {
        setState(() => _sendError = 'Write a message or add an image.');
      }
      return;
    }
    if (_sending) return;
    final body = _message.text.trim();
    final attachments = List<String>.unmodifiable(_attachmentUrls);
    setState(() {
      _sending = true;
      _sendError = null;
    });
    PendingChatMessage? pending;
    try {
      pending = await ref
          .read(chatOutboxProvider)
          .add(widget.jobId, body, attachments);
      if (!mounted) return;
      _message.clear();
      unawaited(_clearDraft());
      setState(() {
        _attachmentUrls.clear();
        _pendingOutbox = [..._pendingOutbox, pending!];
      });
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
      await ref
          .read(jobChatRepositoryProvider)
          .send(
            widget.jobId,
            body,
            attachmentUrls: attachments,
            clientMessageId: pending.id,
          );
      await ref.read(chatOutboxProvider).remove(pending.id);
      if (!mounted) return;
      setState(() {
        _pendingOutbox = _pendingOutbox
            .where((item) => item.id != pending!.id)
            .toList(growable: false);
      });
      ref.invalidate(jobChatMessagesProvider(widget.jobId));
    } on JobChatUnavailable {
      if (mounted) {
        setState(
          () => _sendError = pending == null
              ? 'Message could not be queued. Try again.'
              : 'Message queued and will send automatically when online.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _mediaKey(XFile file) =>
      '${file.path}|${file.name}|${file.mimeType ?? ''}';

  void _queueMedia(XFile file) {
    final key = _mediaKey(file);
    if (_pendingMedia.any((item) => item.key == key) ||
        _pendingMedia.length + _attachmentUrls.length >= 5) {
      return;
    }
    setState(() {
      _pendingMedia.add(_PendingChatMedia(key: key, file: file));
      _sendError = null;
    });
  }

  Future<void> _retryPendingMedia({required bool failedOnly}) async {
    if (_uploading) return;
    _uploadCancelled = false;
    final items = _pendingMedia
        .where((item) => !failedOnly || item.error != null)
        .toList(growable: false);
    for (final item in items) {
      if (!mounted || !_pendingMedia.contains(item) || _uploadCancelled) break;
      await _uploadPendingMedia(item);
    }
    _uploadCancelled = false;
  }

  bool _isUploadCancel(Object error, _PendingChatMedia item) {
    return _uploadCancelled ||
        (item.cancelToken?.isCancelled ?? false) ||
        (error is MediaUploadFailure &&
            error.message.toLowerCase().contains('cancel')) ||
        (error is DioException && error.type == DioExceptionType.cancel);
  }

  Future<void> _uploadPendingMedia(_PendingChatMedia item) async {
    if (_uploading || item.uploading) return;
    final cancelToken = CancelToken();
    setState(() {
      item.uploading = true;
      item.cancelToken = cancelToken;
      item.error = null;
      _uploading = true;
      _uploadCancelled = false;
      _uploadProgress = null;
    });
    try {
      final url = await ref
          .read(mediaRepositoryProvider)
          .upload(
            item.file,
            MediaKind.chat,
            cancelToken: cancelToken,
            onTransferProgress: (progress) {
              if (mounted) setState(() => _uploadProgress = progress);
            },
          );
      if (mounted && !_attachmentUrls.contains(url)) {
        setState(() {
          _attachmentUrls.add(url);
          _pendingMedia.remove(item);
        });
      }
    } on MediaUploadFailure catch (failure) {
      final cancelled = _isUploadCancel(failure, item);
      if (mounted) {
        setState(() {
          item.error = cancelled ? null : failure.message;
          _sendError = cancelled
              ? 'Upload cancelled. Tap upload to resume.'
              : 'Media upload failed. Tap the red retry button.';
        });
      }
    } on DioException catch (error) {
      final cancelled = _isUploadCancel(error, item);
      if (mounted) {
        setState(() {
          item.error = cancelled ? null : 'Upload failed. Check your connection.';
          _sendError = cancelled
              ? 'Upload cancelled. Tap upload to resume.'
              : 'Media upload failed. Tap the red retry button.';
        });
      }
    } finally {
      item.cancelToken = null;
      if (mounted) {
        setState(() {
          item.uploading = false;
          _uploading = false;
          _uploadProgress = null;
        });
      }
    }
  }

  Future<void> _flushOutbox() async {
    final outbox = ref.read(chatOutboxProvider);
    final pending = await outbox.read();
    for (final item in pending.where((item) => item.jobId == widget.jobId)) {
      try {
        await ref
            .read(jobChatRepositoryProvider)
            .send(
              item.jobId,
              item.body,
              attachmentUrls: item.attachments,
              clientMessageId: item.id,
            );
        await outbox.remove(item.id);
        if (mounted) {
          setState(() {
            _pendingOutbox = _pendingOutbox
                .where((entry) => entry.id != item.id)
                .toList(growable: false);
          });
          ref.invalidate(jobChatMessagesProvider(widget.jobId));
        }
      } on JobChatUnavailable {
        return;
      }
    }
  }

  bool _shouldShowDateDivider(DateTime? previous, DateTime? current) {
    if (current == null) return false;
    if (previous == null) return true;
    final p = previous.toLocal();
    final c = current.toLocal();
    return p.year != c.year || p.month != c.month || p.day != c.day;
  }

  bool _canDeleteForEveryone(JobChatMessage message, String? currentUserId) {
    if (currentUserId == null || message.senderId != currentUserId) {
      return false;
    }
    final created = message.createdAt;
    if (created == null) return false;
    return DateTime.now().difference(created) <= const Duration(minutes: 2);
  }

  Future<void> _confirmAndDeleteMessages(
    BuildContext context,
    List<JobChatMessage> targets, {
    required String? currentUserId,
  }) async {
    if (targets.isEmpty) return;
    final canEveryone = targets.every(
      (m) => _canDeleteForEveryone(m, currentUserId),
    );
    final scope = await showDialog<String>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Text(
          targets.length == 1
              ? 'Delete message?'
              : 'Delete ${targets.length} messages?',
        ),
        content: Text(
          canEveryone
              ? 'You can delete for everyone within 2 minutes of sending, or delete only for yourself.'
              : 'Messages older than 2 minutes or sent by others can only be deleted for you.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dCtx, 'me'),
            child: const Text('Delete for me'),
          ),
          if (canEveryone)
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, 'everyone'),
              child: const Text('Delete for everyone'),
            ),
        ],
      ),
    );
    if (scope == null || !mounted) return;
    try {
      await ref
          .read(jobChatRepositoryProvider)
          .deleteMessages(
            targets.map((m) => m.id).toList(growable: false),
            scope: scope,
          );
      if (mounted) {
        setState(() => _selectedIds.clear());
      }
      ref.invalidate(jobChatMessagesProvider(widget.jobId));
      ref.invalidate(chatConversationsProvider(''));
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not delete message(s). Please try again.'),
          ),
        );
      }
    }
  }

  Future<void> _copyMessages(List<JobChatMessage> messages) async {
    final text = messages
        .map((m) => m.body.trim())
        .where((m) => m.isNotEmpty)
        .join('\n\n');
    if (text.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No text to copy from selected messages.')),
        );
      }
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            messages.length == 1
                ? 'Message copied'
                : '${messages.length} messages copied',
          ),
        ),
      );
    }
  }

  void _forwardMessages(List<JobChatMessage> messages) {
    final forwardable = messages
        .where((m) => m.id.isNotEmpty && !m.id.startsWith('pending-'))
        .toList(growable: false);
    if (forwardable.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Wait for the message to finish sending before forwarding.'),
        ),
      );
      return;
    }
    final ids = forwardable.map((m) => m.id).toList(growable: false);
    final preview = forwardable
        .map((m) => m.body.trim())
        .where((m) => m.isNotEmpty)
        .take(2)
        .join(' · ');
    var attachments = 0;
    for (final m in forwardable) {
      attachments += m.attachmentUrls.length;
    }
    ChatForwardSheet.show(
      context,
      sourceType: 'job',
      sourceMessageId: ids.first,
      sourceMessageIds: ids,
      previewText: ids.length > 1
          ? '${ids.length} selected messages${preview.isEmpty ? '' : ' · $preview'}'
          : (preview.isEmpty ? 'Attachment' : preview),
      attachmentCount: attachments,
    );
  }

  void _shareMessages(List<JobChatMessage> messages) {
    final lines = messages
        .map((m) => m.body.trim())
        .where((m) => m.isNotEmpty)
        .toList(growable: false);
    if (lines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No text to share from selected messages.'),
        ),
      );
      return;
    }
    IspiloShareSheet.show(
      context,
      category: 'CHAT',
      title: 'Shared from ISPilo Job Chat',
      subtitle: '${messages.length} message${messages.length == 1 ? '' : 's'}',
      url: 'https://ispilo.co.ke',
      shareText: lines.join('\n\n'),
    );
  }

  Future<void> _showMessageActions(
    BuildContext context,
    JobChatMessage message, {
    required bool isMine,
    required String? currentUserId,
  }) async {
    final hasText = message.body.trim().isNotEmpty;
    final canEveryone = _canDeleteForEveryone(message, currentUserId);
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (message.id.isNotEmpty && !message.id.startsWith('pending-'))
              ListTile(
                leading: const Icon(Icons.shortcut_rounded),
                title: const Text('Forward'),
                subtitle: const Text('Reshare without re-uploading media'),
                onTap: () => Navigator.pop(sheetCtx, 'forward'),
              ),
            ListTile(
              leading: const Icon(Icons.checklist_rounded),
              title: const Text('Select messages'),
              onTap: () => Navigator.pop(sheetCtx, 'select'),
            ),
            if (hasText)
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copy message'),
                onTap: () => Navigator.pop(sheetCtx, 'copy'),
              ),
            if (hasText)
              ListTile(
                leading: const Icon(Icons.ios_share_rounded),
                title: const Text('Share message'),
                onTap: () => Navigator.pop(sheetCtx, 'share'),
              ),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: Theme.of(sheetCtx).colorScheme.error,
              ),
              title: Text(
                'Delete for me',
                style: TextStyle(color: Theme.of(sheetCtx).colorScheme.error),
              ),
              onTap: () => Navigator.pop(sheetCtx, 'delete_me'),
            ),
            if (isMine && canEveryone)
              ListTile(
                leading: Icon(
                  Icons.delete_forever_outlined,
                  color: Theme.of(sheetCtx).colorScheme.error,
                ),
                title: Text(
                  'Delete for everyone',
                  style: TextStyle(color: Theme.of(sheetCtx).colorScheme.error),
                ),
                onTap: () => Navigator.pop(sheetCtx, 'delete_everyone'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || !context.mounted || action == null) return;
    if (action == 'forward') {
      _forwardMessages([message]);
      return;
    }
    if (action == 'select') {
      setState(() => _selectedIds.add(message.id));
      return;
    }
    if (action == 'copy') {
      await _copyMessages([message]);
      return;
    }
    if (action == 'share') {
      _shareMessages([message]);
      return;
    }
    if ((action == 'delete_me' || action == 'delete_everyone') &&
        context.mounted) {
      final scope = action == 'delete_everyone' ? 'everyone' : 'me';
      try {
        await ref
            .read(jobChatRepositoryProvider)
            .deleteMessage(message.id, scope: scope);
        ref.invalidate(jobChatMessagesProvider(widget.jobId));
        ref.invalidate(chatConversationsProvider(''));
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not delete message. Please try again.'),
            ),
          );
        }
      }
    }
  }

  Future<void> _addAttachments() async {
    if (_uploading || _attachmentUrls.length + _pendingMedia.length >= 5) {
      return;
    }
    final files = await ImagePicker().pickMultiImage(
      imageQuality: 85,
      maxWidth: 1800,
    );
    if (files.isEmpty || !mounted) return;
    for (final file in files.take(
      5 - _attachmentUrls.length - _pendingMedia.length,
    )) {
      _queueMedia(file);
    }
    await _retryPendingMedia(failedOnly: false);
  }

  Future<void> _addVideo() async {
    if (_uploading || _attachmentUrls.length + _pendingMedia.length >= 5) {
      return;
    }
    final file = await ImagePicker().pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(minutes: 3),
    );
    if (file == null || !mounted) return;
    await _uploadFile(file);
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      _recordingTimer?.cancel();
      final path = await _recorder.stop();
      _realtime?.sendRecording(false);
      if (mounted) {
        setState(() {
          _recording = false;
          _recordingSlideDx = 0;
        });
      }
      if (path != null && path.isNotEmpty) {
        await _loadVoicePreview(path);
      }
      return;
    }
    if (!await _recorder.hasPermission()) {
      if (mounted) {
        setState(() => _sendError = 'Microphone permission is required.');
      }
      return;
    }
    await _discardVoicePreview();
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
        _sendError = null;
      });
    }
    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _recording) {
        setState(() => _recordingElapsed += const Duration(seconds: 1));
      }
    });
    _realtime?.sendRecording(true);
  }

  Future<void> _cancelRecording() async {
    _recordingTimer?.cancel();
    await _recorder.stop();
    _realtime?.sendRecording(false);
    if (mounted) {
      setState(() {
        _recording = false;
        _recordingElapsed = Duration.zero;
        _recordingSlideDx = 0;
      });
    }
  }

  Future<void> _cyclePreviewSpeed() async {
    final next = _previewSpeed == 1.0
        ? 1.5
        : (_previewSpeed == 1.5 ? 2.0 : 1.0);
    setState(() => _previewSpeed = next);
    await _previewPlayer?.setSpeed(next);
  }

  Future<void> _seekPreview(Duration position) async {
    final player = _previewPlayer;
    if (player == null) return;
    final maxMs = _previewDuration.inMilliseconds;
    if (maxMs <= 0) return;
    final clamped = position.inMilliseconds.clamp(0, maxMs);
    await player.seek(Duration(milliseconds: clamped));
  }

  Future<void> _loadVoicePreview(String path) async {
    _previewPosSub?.cancel();
    _previewStateSub?.cancel();
    await _previewPlayer?.dispose();
    final player = AudioPlayer();
    try {
      if (kIsWeb) {
        await player.setUrl(path);
      } else {
        await player.setFilePath(path);
      }
    } catch (_) {
      // Duration may still be inferred from _recordingElapsed if local decode differs.
    }
    _previewPosSub = player.positionStream.listen((pos) {
      if (mounted) setState(() => _previewPosition = pos);
    });
    _previewStateSub = player.playerStateStream.listen((state) {
      if (!mounted) return;
      final completed = state.processingState == ProcessingState.completed;
      if (completed) {
        player.seek(Duration.zero);
        player.pause();
      }
      setState(() => _previewPlaying = state.playing && !completed);
    });
    if (!mounted) {
      await player.dispose();
      return;
    }
    await player.setSpeed(1.0);
    setState(() {
      _pendingVoicePath = path;
      _previewPlayer = player;
      _previewPlaying = false;
      _previewPosition = Duration.zero;
      _previewDuration = player.duration ?? _recordingElapsed;
      _previewSpeed = 1.0;
    });
  }

  Future<void> _discardVoicePreview() async {
    _previewPosSub?.cancel();
    _previewStateSub?.cancel();
    await _previewPlayer?.dispose();
    _previewPlayer = null;
    if (mounted) {
      setState(() {
        _pendingVoicePath = null;
        _previewPlaying = false;
        _previewPosition = Duration.zero;
        _previewDuration = Duration.zero;
        _previewSpeed = 1.0;
      });
    }
  }

  Future<void> _sendPendingVoiceNote() async {
    final path = _pendingVoicePath;
    if (path == null || _uploading) return;
    await _previewPlayer?.pause();
    await _uploadFile(
      XFile(path, mimeType: 'audio/mp4', name: 'voice-note.m4a'),
    );
    if (!mounted) return;
    if (_attachmentUrls.isNotEmpty) {
      await _discardVoicePreview();
    }
  }

  String _fmtDuration(Duration d) {
    final mins = d.inMinutes;
    final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  double get _previewFraction {
    if (_previewDuration.inMilliseconds <= 0) return 0;
    return (_previewPosition.inMilliseconds / _previewDuration.inMilliseconds)
        .clamp(0.0, 1.0);
  }

  Future<void> _uploadFile(XFile file) async {
    _queueMedia(file);
    await _retryPendingMedia(failedOnly: false);
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(jobChatMessagesProvider(widget.jobId));
    final conversations = ref
        .watch(chatConversationsProvider(''))
        .asData
        ?.value;
    ChatConversation? currentConversation;
    if (conversations != null) {
      for (final item in conversations) {
        if (item.jobId == widget.jobId) {
          currentConversation = item;
          break;
        }
      }
    }
    final lastSeen = currentConversation?.lastSeenAt?.toLocal();
    final isConnected = _realtime?.isConnected ?? false;
    final presence = lastSeen == null
        ? (isConnected ? 'Online' : 'Offline')
        : DateTime.now().difference(lastSeen) < const Duration(minutes: 2)
        ? 'Online'
        : 'last seen ${DateFormat('d MMM, h:mm a').format(lastSeen)}';
    final statusText = _peerRecording
        ? 'recording…'
        : _peerTyping
        ? 'typing…'
        : presence;
    final isActiveStatus =
        _peerRecording || _peerTyping || presence == 'Online';
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final scheme = Theme.of(context).colorScheme;
    final myProfile = ref.watch(currentProfileProvider).asData?.value;
    final currentUserId = myProfile?.userId;
    final loadedMessages = messages.asData?.value ?? const <JobChatMessage>[];
    JobChatMessage? peerSampleMessage;
    for (final m in loadedMessages) {
      if (currentUserId == null || m.senderId != currentUserId) {
        peerSampleMessage = m;
        break;
      }
    }
    final peerTitle =
        (currentConversation != null && currentConversation.peerName.isNotEmpty)
        ? currentConversation.peerName
        : (peerSampleMessage != null && peerSampleMessage.senderName.isNotEmpty
              ? peerSampleMessage.senderName
              : (currentConversation != null &&
                        currentConversation.title.isNotEmpty
                    ? currentConversation.title
                    : 'Job messages'));
    final resolvedPeerAvatar =
        (currentConversation != null &&
            currentConversation.peerAvatar.isNotEmpty)
        ? currentConversation.peerAvatar
        : (peerSampleMessage?.senderAvatar ?? '');
    final selectedMessages = loadedMessages
        .where((m) => _selectedIds.contains(m.id))
        .toList(growable: false);
    final isSelecting = _selectedIds.isNotEmpty;

    return Scaffold(
      appBar: isSelecting
          ? AppBar(
              leading: IconButton(
                tooltip: 'Clear selection',
                onPressed: () => setState(() => _selectedIds.clear()),
                icon: const Icon(Icons.close_rounded),
              ),
              title: Text('${_selectedIds.length} selected'),
              actions: [
                IconButton(
                  tooltip: 'Copy selected',
                  onPressed: () {
                    final selected = List<JobChatMessage>.of(selectedMessages);
                    setState(() => _selectedIds.clear());
                    _copyMessages(selected);
                  },
                  icon: const Icon(Icons.copy_rounded),
                ),
                IconButton(
                  tooltip: 'Forward selected',
                  onPressed: () {
                    final selected = List<JobChatMessage>.of(selectedMessages);
                    setState(() => _selectedIds.clear());
                    _forwardMessages(selected);
                  },
                  icon: const Icon(Icons.shortcut_rounded),
                ),
                IconButton(
                  tooltip: 'Share selected',
                  onPressed: () {
                    final selected = List<JobChatMessage>.of(selectedMessages);
                    setState(() => _selectedIds.clear());
                    _shareMessages(selected);
                  },
                  icon: const Icon(Icons.ios_share_rounded),
                ),
                IconButton(
                  tooltip: 'Delete selected',
                  onPressed: () => _confirmAndDeleteMessages(
                    context,
                    selectedMessages,
                    currentUserId: currentUserId,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            )
          : AppBar(
              leading: const AppBackButton(fallback: '/?tab=requests'),
              titleSpacing: 0,
              title: Builder(
                builder: (context) {
                  final peerAvatarUri = UrlAllowlist.parse(resolvedPeerAvatar);
                  final cleanInitial = peerTitle.replaceFirst('@', '').trim();
                  final initialChar = cleanInitial.isEmpty
                      ? '?'
                      : cleanInitial[0].toUpperCase();
                  return Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: scheme.primaryContainer,
                        foregroundColor: scheme.onPrimaryContainer,
                        child: peerAvatarUri == null
                            ? Text(
                                initialChar,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              )
                            : SecureMediaAvatar(
                                url: peerAvatarUri.toString(),
                                radius: 18,
                                fallback: Text(
                                  initialChar,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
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
                              peerTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              statusText,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: isActiveStatus
                                        ? scheme.primary
                                        : null,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              actions: [
                IconButton(
                  tooltip: 'All chats',
                  onPressed: () => context.push('/chats'),
                  icon: const Icon(Icons.forum_outlined),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'delete_chat') {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (dCtx) => AlertDialog(
                          title: const Text('Delete this chat?'),
                          content: const Text(
                            'All messages in this chat will be removed for you. The other person will still see their copy.',
                          ),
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
                      if (ok == true && context.mounted) {
                        await ref
                            .read(jobChatRepositoryProvider)
                            .deleteConversations([widget.jobId]);
                        ref.invalidate(chatConversationsProvider(''));
                        ref.invalidate(jobChatMessagesProvider(widget.jobId));
                        if (context.mounted) Navigator.of(context).maybePop();
                      }
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'delete_chat',
                      child: Text('Delete chat'),
                    ),
                  ],
                ),
              ],
            ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            children: [
              Expanded(
                child: messages.when(
                  loading: () => const _ChatSkeleton(),
                  error: (_, _) => SystemStateView(
                    variant: SystemStateVariant.offline,
                    statusLabel: 'Chat unavailable',
                    title: 'We can’t load these messages',
                    body: 'Check your connection and try again.',
                    primaryLabel: 'Try again',
                    onPrimary: () =>
                        ref.invalidate(jobChatMessagesProvider(widget.jobId)),
                    secondaryLabel: 'Back to request',
                    onSecondary: () => context.canPop()
                        ? context.pop()
                        : context.go('/?tab=requests'),
                  ),
                  data: (items) {
                    if (items.isEmpty && _pendingOutbox.isEmpty) {
                      return const _EmptyChat();
                    }
                    final totalCount = items.length + _pendingOutbox.length;
                    return Stack(
                      children: [
                        RefreshIndicator(
                          onRefresh: () => ref.refresh(
                            jobChatMessagesProvider(widget.jobId).future,
                          ),
                          child: ListView.builder(
                            controller: _scrollCtrl,
                            reverse: true,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(
                              wide
                                  ? AppSpacing.screenTablet
                                  : AppSpacing.screen,
                              AppSpacing.lg,
                              wide
                                  ? AppSpacing.screenTablet
                                  : AppSpacing.screen,
                              AppSpacing.lg,
                            ),
                            itemCount: totalCount,
                            itemBuilder: (context, index) {
                              if (index < _pendingOutbox.length) {
                                final pending =
                                    _pendingOutbox[_pendingOutbox.length -
                                        1 -
                                        index];
                                return _PendingChatBubble(
                                  pending: pending,
                                  onRetry: _flushOutbox,
                                );
                              }
                              final msgIndex = index - _pendingOutbox.length;
                              final chronologicalIndex =
                                  items.length - 1 - msgIndex;
                              final message = items[chronologicalIndex];
                              final prevMessage = chronologicalIndex > 0
                                  ? items[chronologicalIndex - 1]
                                  : null;
                              final showDateHeader = _shouldShowDateDivider(
                                prevMessage?.createdAt,
                                message.createdAt,
                              );
                              final isMine = currentUserId != null
                                  ? message.senderId == currentUserId
                                  : message.senderRole == widget.currentRole;
                              final isSelected = _selectedIds.contains(
                                message.id,
                              );
                              final bubble = GestureDetector(
                                onTap: isSelecting
                                    ? () => setState(() {
                                        if (isSelected) {
                                          _selectedIds.remove(message.id);
                                        } else {
                                          _selectedIds.add(message.id);
                                        }
                                      })
                                    : null,
                                onLongPress: () {
                                  if (isSelecting) {
                                    setState(() {
                                      if (isSelected) {
                                        _selectedIds.remove(message.id);
                                      } else {
                                        _selectedIds.add(message.id);
                                      }
                                    });
                                  } else {
                                    _showMessageActions(
                                      context,
                                      message,
                                      isMine: isMine,
                                      currentUserId: currentUserId,
                                    );
                                  }
                                },
                                child: Container(
                                  decoration: isSelected
                                      ? BoxDecoration(
                                          color: scheme.primaryContainer
                                              .withValues(alpha: 0.35),
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.md,
                                          ),
                                        )
                                      : null,
                                  child: _ChatBubble(
                                    message: message,
                                    mine: isMine,
                                    peerFallbackAvatar: resolvedPeerAvatar,
                                    myAvatarUrl: myProfile?.avatarUrl ?? '',
                                    myHandle: myProfile?.displayHandle ?? 'Me',
                                  ),
                                ),
                              );
                              if (!showDateHeader ||
                                  message.createdAt == null) {
                                return bubble;
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _DateDivider(date: message.createdAt!),
                                  bubble,
                                ],
                              );
                            },
                          ),
                        ),
                        if (_showJumpToBottom)
                          Positioned(
                            right: AppSpacing.md,
                            bottom: AppSpacing.md,
                            child: FloatingActionButton.small(
                              tooltip: 'Jump to latest',
                              onPressed: () => _scrollCtrl.animateTo(
                                0,
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOut,
                              ),
                              child: const Icon(Icons.arrow_downward_rounded),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  wide ? AppSpacing.screenTablet : AppSpacing.screen,
                  AppSpacing.sm,
                  wide ? AppSpacing.screenTablet : AppSpacing.screen,
                  AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  border: Border(top: BorderSide(color: scheme.outlineVariant)),
                ),
                child: Column(
                  children: [
                    if (_sendError != null) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _sendError!,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.error),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                    ],
                    if (_attachmentUrls.isNotEmpty) ...[
                      SizedBox(
                        height: 74,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _attachmentUrls.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final url = _attachmentUrls[index];
                            return Stack(
                              children: [
                                _AttachmentThumbnail(url: url),
                                Positioned(
                                  right: 0,
                                  child: IconButton.filled(
                                    tooltip: 'Remove attachment',
                                    onPressed: () => setState(
                                      () => _attachmentUrls.remove(url),
                                    ),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 14,
                                    ),
                                    style: IconButton.styleFrom(
                                      minimumSize: const Size(28, 28),
                                      padding: EdgeInsets.zero,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (_pendingMedia.isNotEmpty) ...[
                      SizedBox(
                        height: 78,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _pendingMedia.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final item = _pendingMedia[index];
                            final failed = item.error != null;
                            return Stack(
                              children: [
                                Container(
                                  width: 72,
                                  height: 72,
                                  decoration: BoxDecoration(
                                    color: failed
                                        ? scheme.errorContainer
                                        : scheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    border: Border.all(
                                      color: failed
                                          ? scheme.error
                                          : scheme.outlineVariant,
                                    ),
                                  ),
                                  child: Icon(
                                    item.file.mimeType?.startsWith('video/') ==
                                            true
                                        ? Icons.videocam_outlined
                                        : Icons.image_outlined,
                                    color: failed
                                        ? scheme.error
                                        : scheme.onSurfaceVariant,
                                  ),
                                ),
                                if (item.uploading)
                                  Positioned(
                                    left: 0,
                                    top: 0,
                                    right: 0,
                                    bottom: 0,
                                    child: Center(
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        value:
                                            _uploadProgress?.totalBytes !=
                                                null &&
                                            _uploadProgress!.totalBytes > 0
                                            ? _uploadProgress!.fraction
                                            : null,
                                      ),
                                    ),
                                  ),
                                if (item.uploading)
                                  Positioned(
                                    right: 0,
                                    top: 0,
                                    child: IconButton.filled(
                                      tooltip: 'Cancel upload',
                                      onPressed: () {
                                        _uploadCancelled = true;
                                        item.cancelToken?.cancel(
                                          'Upload cancelled',
                                        );
                                      },
                                      style: IconButton.styleFrom(
                                        backgroundColor: scheme.error,
                                        foregroundColor: scheme.onError,
                                        minimumSize: const Size(26, 26),
                                        padding: EdgeInsets.zero,
                                      ),
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 14,
                                      ),
                                    ),
                                  ),
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: IconButton.filled(
                                    tooltip: failed
                                        ? 'Retry media upload'
                                        : 'Uploading media',
                                    onPressed: item.uploading
                                        ? null
                                        : () async {
                                            setState(() => item.error = null);
                                            await _uploadPendingMedia(item);
                                          },
                                    style: IconButton.styleFrom(
                                      backgroundColor: failed
                                          ? scheme.error
                                          : scheme.surface,
                                      foregroundColor: failed
                                          ? scheme.onError
                                          : scheme.primary,
                                      minimumSize: const Size(32, 32),
                                      padding: EdgeInsets.zero,
                                    ),
                                    icon: item.uploading
                                        ? const SizedBox.square(
                                            dimension: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : Icon(
                                            failed
                                                ? Icons.refresh_rounded
                                                : Icons.cloud_upload_outlined,
                                            size: 18,
                                          ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (_recording) ...[
                      GestureDetector(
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
                          if (shouldCancel) _cancelRecording();
                        },
                        child: Transform.translate(
                          offset: Offset(_recordingSlideDx, 0),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 8),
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
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              border: Border.all(
                                color: scheme.error.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.mic_rounded,
                                  color: scheme.error,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Recording ${_fmtDuration(_recordingElapsed)}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: scheme.error,
                                            ),
                                      ),
                                      Text(
                                        _recordingSlideDx <= -90
                                            ? 'Release to cancel recording'
                                            : 'Slide left to cancel · Noise cancellation active',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: _recordingSlideDx <= -90
                                                  ? scheme.error
                                                  : scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Discard recording',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: _cancelRecording,
                                  icon: const Icon(Icons.delete_outline_rounded),
                                ),
                                FilledButton.tonalIcon(
                                  onPressed: _toggleRecording,
                                  icon: const Icon(Icons.stop_rounded, size: 18),
                                  label: const Text('Preview'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ] else if (_pendingVoicePath != null) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                IconButton.filledTonal(
                                  tooltip: _previewPlaying
                                      ? 'Pause'
                                      : 'Play preview',
                                  style: IconButton.styleFrom(
                                    minimumSize: const Size(40, 40),
                                    padding: EdgeInsets.zero,
                                  ),
                                  onPressed: () {
                                    final p = _previewPlayer;
                                    if (p == null) return;
                                    if (_previewPlaying) {
                                      p.pause();
                                    } else {
                                      p.play();
                                    }
                                  },
                                  icon: Icon(
                                    _previewPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Voice note preview (local)',
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      Row(
                                        children: [
                                          Text(
                                            '${_fmtDuration(_previewPosition)} / ${_fmtDuration(_previewDuration)}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color:
                                                      scheme.onSurfaceVariant,
                                                ),
                                          ),
                                          const Spacer(),
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 6,
                                              ),
                                              minimumSize: const Size(34, 28),
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                            onPressed: _cyclePreviewSpeed,
                                            child: Text(
                                              '${_previewSpeed == _previewSpeed.roundToDouble() ? _previewSpeed.toInt() : _previewSpeed}x',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Delete voice note',
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(
                                    minWidth: 36,
                                    minHeight: 36,
                                  ),
                                  padding: EdgeInsets.zero,
                                  onPressed: _uploading
                                      ? null
                                      : _discardVoicePreview,
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    color: scheme.error,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    minimumSize: const Size(0, 34),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: _uploading || _sending
                                      ? null
                                      : () async {
                                          await _sendPendingVoiceNote();
                                          if (_attachmentUrls.isNotEmpty) {
                                            await _send();
                                          }
                                        },
                                  icon: const Icon(Icons.send_rounded, size: 15),
                                  label: const Text('Send'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            _VoiceWaveform(progress: _previewFraction),
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 2,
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
                                  value: _previewDuration.inMilliseconds > 0
                                      ? _previewPosition.inMilliseconds
                                            .clamp(
                                              0,
                                              _previewDuration.inMilliseconds,
                                            )
                                            .toDouble()
                                      : 0,
                                  max: _previewDuration.inMilliseconds > 0
                                      ? _previewDuration.inMilliseconds.toDouble()
                                      : 1,
                                  onChanged:
                                      _previewPlayer != null &&
                                          _previewDuration.inMilliseconds > 0
                                      ? (v) => _seekPreview(
                                          Duration(milliseconds: v.round()),
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_uploading && _uploadProgress != null) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            LinearProgressIndicator(
                              value: _uploadProgress!.totalBytes > 0
                                  ? _uploadProgress!.fraction
                                  : null,
                              minHeight: 3,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Uploading: ${_uploadProgress!.formatLabel(isUpload: true)}',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Add images',
                          onPressed: _sending || _uploading
                              ? null
                              : _addAttachments,
                          icon: _uploading
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.add_photo_alternate_outlined),
                        ),
                        IconButton(
                          tooltip: 'Add video',
                          onPressed: _sending || _uploading ? null : _addVideo,
                          icon: const Icon(Icons.video_library_outlined),
                        ),
                        IconButton(
                          tooltip: _recording
                              ? 'Stop voice note'
                              : 'Record voice note',
                          onPressed: _sending || _uploading
                              ? null
                              : _toggleRecording,
                          color: _recording ? scheme.error : null,
                          icon: Icon(
                            _recording
                                ? Icons.stop_circle_outlined
                                : Icons.mic_none_rounded,
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _message,
                            focusNode: _messageFocus,
                            minLines: 1,
                            maxLines: 5,
                            maxLength: 4000,
                            keyboardType: TextInputType.multiline,
                            textInputAction: TextInputAction.newline,
                            onChanged: (value) {
                              _scheduleDraftSave(value);
                              if (value.trim().isEmpty) {
                                _stopSelfTyping();
                              } else {
                                final now = DateTime.now();
                                if (_lastTypingSentAt == null ||
                                    now.difference(_lastTypingSentAt!) >=
                                        const Duration(milliseconds: 2500)) {
                                  _lastTypingSentAt = now;
                                  _realtime?.sendTyping(true);
                                }
                                _selfTypingTimer?.cancel();
                                _selfTypingTimer = Timer(
                                  const Duration(milliseconds: 2500),
                                  () {
                                    _lastTypingSentAt = null;
                                    _realtime?.sendTyping(false);
                                  },
                                );
                              }
                              if (_sendError != null) {
                                setState(() => _sendError = null);
                              }
                            },
                            decoration: const InputDecoration(
                              hintText: 'Write a message',
                              counterText: '',
                              prefixIcon: Icon(
                                Icons.chat_bubble_outline_rounded,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        IconButton.filled(
                          tooltip: 'Send message',
                          onPressed: _sending ? null : _send,
                          icon: _sending
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.send_rounded),
                        ),
                      ],
                    ),
                    Text(
                      'Text, images, PDF documents, short videos and voice notes are stored securely. Up to 5 attachments.',
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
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
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    required this.message,
    required this.mine,
    this.peerFallbackAvatar = '',
    this.myAvatarUrl = '',
    this.myHandle = 'Me',
  });

  final JobChatMessage message;
  final bool mine;
  final String peerFallbackAvatar;
  final String myAvatarUrl;
  final String myHandle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final background = mine ? scheme.primaryContainer : scheme.surface;
    final foreground = mine ? scheme.onPrimaryContainer : scheme.onSurface;
    final date = message.createdAt == null
        ? ''
        : DateFormat('h:mm a').format(message.createdAt!.toLocal());
    final rawAvatar = mine
        ? myAvatarUrl
        : (message.senderAvatar.isNotEmpty
              ? message.senderAvatar
              : peerFallbackAvatar);
    final avatarUri = UrlAllowlist.parse(rawAvatar);
    final rawLabel = mine ? myHandle : message.senderName;
    final cleanLabel = rawLabel.replaceFirst('@', '').trim();
    final initial = cleanLabel.isEmpty ? '?' : cleanLabel[0].toUpperCase();
    final avatarWidget = CircleAvatar(
      radius: 14,
      backgroundColor: mine
          ? scheme.secondaryContainer
          : scheme.primaryContainer,
      foregroundColor: mine
          ? scheme.onSecondaryContainer
          : scheme.onPrimaryContainer,
      child: avatarUri == null
          ? Text(
              initial,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
            )
          : SecureMediaAvatar(
              url: avatarUri.toString(),
              radius: 14,
              fallback: Text(
                initial,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        mainAxisAlignment: mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine) ...[avatarWidget, const SizedBox(width: 8)],
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.72,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(AppRadius.lg),
                    topRight: const Radius.circular(AppRadius.lg),
                    bottomLeft: Radius.circular(
                      mine ? AppRadius.lg : AppRadius.xs,
                    ),
                    bottomRight: Radius.circular(
                      mine ? AppRadius.xs : AppRadius.lg,
                    ),
                  ),
                  border: mine
                      ? null
                      : Border.all(color: scheme.outlineVariant),
                  boxShadow: [
                    BoxShadow(
                      color: scheme.shadow.withValues(alpha: 0.045),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (message.isForwarded)
                      ForwardedMessageBanner(
                        fromUserId: message.forwardedFromUserId,
                        fromHandle: message.forwardedFromHandle,
                        fromRole: message.forwardedFromRole,
                        fromTechId: message.forwardedFromTechId,
                        forwardCount: message.forwardCount,
                      ),
                    if (!mine && message.senderName.isNotEmpty) ...[
                      Text(
                        message.senderName,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                    ],
                    if (message.body.trim().isNotEmpty)
                      Text(
                        message.body,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: foreground,
                        ),
                      ),
                    if (message.attachmentUrls.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final raw in message.attachmentUrls)
                            if (UrlAllowlist.parse(raw) case final uri?)
                              _ChatAttachment(uri: uri),
                        ],
                      ),
                    ],
                    if (date.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          mine
                              ? '$date  ${message.readAt == null ? '✓' : '✓✓'}'
                              : date,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: mine
                                ? scheme.onPrimaryContainer
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (mine) ...[const SizedBox(width: 8), avatarWidget],
        ],
      ),
    );
  }
}

bool _isVideo(Uri uri) =>
    RegExp(r'\.(mp4|mov|webm)$', caseSensitive: false).hasMatch(uri.path);
bool _isAudio(Uri uri) => RegExp(
  r'\.(m4a|aac|mp3|ogg|wav)$',
  caseSensitive: false,
).hasMatch(uri.path);
bool _isPdf(Uri uri) =>
    RegExp(r'\.pdf$', caseSensitive: false).hasMatch(uri.path);

class _AttachmentThumbnail extends StatelessWidget {
  const _AttachmentThumbnail({required this.url});
  final String url;
  @override
  Widget build(BuildContext context) {
    final uri = UrlAllowlist.parse(url);
    if (uri == null) return const SizedBox.square(dimension: 74);
    if (_isVideo(uri) || _isAudio(uri) || _isPdf(uri)) {
      return Container(
        width: 74,
        height: 74,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
        child: Icon(
          _isPdf(uri)
              ? Icons.picture_as_pdf_outlined
              : (_isAudio(uri)
                    ? Icons.graphic_eq_rounded
                    : Icons.play_circle_outline_rounded),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SecureMediaImage(
        url: uri.toString(),
        width: 74,
        height: 74,
        fit: BoxFit.cover,
        storageTier: MediaStorageTier.permanentChat,
        showDownloadProgress: true,
      ),
    );
  }
}

class _ChatAttachment extends StatelessWidget {
  const _ChatAttachment({required this.uri});
  final Uri uri;
  @override
  Widget build(BuildContext context) {
    if (_isAudio(uri)) return _AudioAttachment(uri: uri);
    if (_isPdf(uri)) return _PdfAttachment(url: uri.toString());
    if (_isVideo(uri)) return _VideoAttachment(uri: uri);
    return InkWell(
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => Dialog.fullscreen(
          child: Stack(
            children: [
              Center(
                child: InteractiveViewer(
                  child: SecureMediaImage(
                    url: uri.toString(),
                    fit: BoxFit.contain,
                    storageTier: MediaStorageTier.permanentChat,
                    showDownloadProgress: true,
                  ),
                ),
              ),
              SafeArea(
                child: IconButton.filled(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ],
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SecureMediaImage(
          url: uri.toString(),
          width: 180,
          height: 130,
          fit: BoxFit.cover,
          storageTier: MediaStorageTier.permanentChat,
          showDownloadProgress: true,
          error: const SizedBox(
            width: 180,
            height: 100,
            child: Icon(Icons.broken_image_outlined),
          ),
        ),
      ),
    );
  }
}

class _PdfAttachment extends ConsumerStatefulWidget {
  const _PdfAttachment({required this.url});
  final String url;
  @override
  ConsumerState<_PdfAttachment> createState() => _PdfAttachmentState();
}

class _PdfAttachmentState extends ConsumerState<_PdfAttachment> {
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

class _VoiceWaveform extends StatelessWidget {
  const _VoiceWaveform({required this.progress, this.height = 22});

  final double progress;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _VoiceWaveformPainter(
          progress: progress.clamp(0.0, 1.0),
          activeColor: scheme.primary,
          inactiveColor: scheme.outlineVariant,
        ),
      ),
    );
  }
}

class _VoiceWaveformPainter extends CustomPainter {
  const _VoiceWaveformPainter({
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
  bool shouldRepaint(covariant _VoiceWaveformPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.inactiveColor != inactiveColor;
  }
}

class _AudioAttachment extends ConsumerStatefulWidget {
  const _AudioAttachment({required this.uri});
  final Uri uri;
  @override
  ConsumerState<_AudioAttachment> createState() => _AudioAttachmentState();
}

class _AudioAttachmentState extends ConsumerState<_AudioAttachment> {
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

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    final resolved = await ref
        .read(mediaTicketManagerProvider)
        .resolve(widget.uri);
    await _player.setUrl(resolved.toString());
    await _player.setSpeed(_speed);
    _loaded = true;
  }

  Future<void> _toggle() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      await _ensureLoaded();
      if (_player.playing) {
        await _player.pause();
      } else {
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

  Future<void> _cycleSpeed() async {
    final next = _speed == 1.0 ? 1.5 : (_speed == 1.5 ? 2.0 : 1.0);
    setState(() => _speed = next);
    if (_loaded) await _player.setSpeed(next);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return StreamBuilder<PlayerState>(
      stream: _player.playerStateStream,
      builder: (_, stateSnap) {
        final playing = stateSnap.data?.playing == true;
        return StreamBuilder<Duration>(
          stream: _player.positionStream,
          builder: (_, posSnap) {
            final total = _loaded
                ? (_player.duration ?? Duration.zero)
                : Duration.zero;
            final pos = posSnap.data ?? Duration.zero;
            final maxMs = total.inMilliseconds > 0
                ? total.inMilliseconds.toDouble()
                : 1.0;
            final curMs = pos.inMilliseconds
                .clamp(0, maxMs.toInt())
                .toDouble();
            final progress = maxMs > 0 ? curMs / maxMs : 0.0;
            return Container(
              constraints: const BoxConstraints(minWidth: 210, maxWidth: 260),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: _toggle,
                        icon: _loading
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                              ),
                      ),
                      Expanded(
                        child: _VoiceWaveform(progress: progress, height: 20),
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
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 5,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 10,
                      ),
                    ),
                    child: SizedBox(
                      height: 22,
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
                    child: Row(
                      children: [
                        Text(
                          _loaded && total.inMilliseconds > 0
                              ? '${_fmtDuration(pos)} / ${_fmtDuration(total)}'
                              : 'Voice message',
                          style: const TextStyle(fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _VideoAttachment extends ConsumerStatefulWidget {
  const _VideoAttachment({required this.uri});
  final Uri uri;
  @override
  ConsumerState<_VideoAttachment> createState() => _VideoAttachmentState();
}

class _VideoAttachmentState extends ConsumerState<_VideoAttachment> {
  VideoPlayerController? _controller;
  late Future<void> _ready;
  int _revision = -1;
  MediaTransferProgress? _downloadProgress;
  bool _failed = false;
  Timer? _retryTimer;

  @override
  void initState() {
    super.initState();
    _ready = _load();
    _retryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _failed && _controller == null) {
        setState(() => _ready = _load());
      }
    });
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _failed = false;
        _downloadProgress = null;
      });
    }
    final revision = ref.read(sessionRevisionProvider);
    final canonical = widget.uri.toString();
    try {
      // 1. Check permanent chat storage first to avoid re-fetching from R2.
      var localPath = await MediaLocalStore.instance.getLocalFilePath(
        canonical,
        tier: MediaStorageTier.permanentChat,
      );
      Uri? resolvedUri;
      if (localPath == null) {
        resolvedUri = await ref
            .read(mediaTicketManagerProvider)
            .resolve(widget.uri, forceRefresh: _controller != null);
        if (!mounted || revision != ref.read(sessionRevisionProvider)) return;
        localPath = await MediaLocalStore.instance.downloadToFile(
          canonical,
          resolvedUri,
          tier: MediaStorageTier.permanentChat,
          onProgress: (p) {
            if (mounted) setState(() => _downloadProgress = p);
          },
        );
      }
      if (!mounted || revision != ref.read(sessionRevisionProvider)) return;
      final replacement = localPath != null
          ? (createLocalVideoController(localPath) ??
                VideoPlayerController.networkUrl(
                  resolvedUri ??
                      await ref
                          .read(mediaTicketManagerProvider)
                          .resolve(widget.uri),
                ))
          : VideoPlayerController.networkUrl(
              resolvedUri ??
                  await ref
                      .read(mediaTicketManagerProvider)
                      .resolve(widget.uri),
            );
      await replacement.initialize();
      if (!mounted || revision != ref.read(sessionRevisionProvider)) {
        await replacement.dispose();
        return;
      }
      final old = _controller;
      _controller = replacement;
      _revision = revision;
      await old?.dispose();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final revision = ref.watch(sessionRevisionProvider);
    if (revision != _revision && _revision >= 0) {
      _ready = _load();
    }
    // Auto-resume partial video download when connectivity returns.
    ref.listen<ConnectivityState>(connectivityStateProvider, (prev, next) {
      final wasOffline = prev?.isOffline == true;
      final isOnline = !next.isOffline;
      if (wasOffline && isOnline && _failed && _controller == null) {
        setState(() {
          _ready = _load();
        });
      }
    });
    return FutureBuilder<void>(
      future: _ready,
      builder: (_, snapshot) => SizedBox(
        width: 220,
        height: 140,
        child: snapshot.connectionState != ConnectionState.done
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(
                      value:
                          _downloadProgress != null &&
                              _downloadProgress!.totalBytes > 0
                          ? _downloadProgress!.fraction
                          : null,
                      strokeWidth: 2.5,
                    ),
                    if (_downloadProgress != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _downloadProgress!.formatLabel(),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ],
                ),
              )
            : _controller == null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.videocam_off_outlined),
                    const SizedBox(height: 4),
                    IconButton.filled(
                      tooltip: 'Retry video download',
                      style: IconButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.error,
                        foregroundColor: Theme.of(context).colorScheme.onError,
                      ),
                      onPressed: () => setState(() {
                        _ready = _load();
                      }),
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
              )
            : Stack(
                alignment: Alignment.center,
                children: [
                  AspectRatio(
                    aspectRatio: _controller!.value.aspectRatio,
                    child: VideoPlayer(_controller!),
                  ),
                  IconButton.filled(
                    onPressed: () => setState(
                      () => _controller!.value.isPlaying
                          ? _controller!.pause()
                          : _controller!.play(),
                    ),
                    icon: Icon(
                      _controller!.value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ChatSkeleton extends StatelessWidget {
  const _ChatSkeleton();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(AppSpacing.screen),
    children: const [
      Align(
        alignment: Alignment.centerLeft,
        child: SkeletonBox(width: 220, height: 68, radius: AppRadius.lg),
      ),
      SizedBox(height: AppSpacing.md),
      Align(
        alignment: Alignment.centerRight,
        child: SkeletonBox(width: 250, height: 80, radius: AppRadius.lg),
      ),
    ],
  );
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.forum_outlined, color: scheme.onSurfaceVariant, size: 36),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Start the conversation',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Keep messages about this request in one place.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _DateDivider extends StatelessWidget {
  const _DateDivider({required this.date});
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final local = date.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final diff = today.difference(day).inDays;
    final label = diff == 0
        ? 'Today'
        : diff == 1
        ? 'Yesterday'
        : DateFormat('d MMM y').format(local);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _PendingChatBubble extends StatelessWidget {
  const _PendingChatBubble({required this.pending, required this.onRetry});
  final PendingChatMessage pending;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.76,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onRetry,
          child: Container(
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.7),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(AppRadius.lg),
                topRight: Radius.circular(AppRadius.lg),
                bottomLeft: Radius.circular(AppRadius.lg),
                bottomRight: Radius.circular(AppRadius.xs),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (pending.body.trim().isNotEmpty)
                  Text(
                    pending.body,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 13,
                      color: scheme.onPrimaryContainer,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Sending… tap to retry',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
