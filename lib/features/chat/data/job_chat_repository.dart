import 'package:dio/dio.dart';

import 'chat_local_store.dart';

class JobChatMessage {
  const JobChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.body,
    required this.createdAt,
    required this.readAt,
    required this.attachmentUrls,
  });

  final String id;
  final String senderId;
  final String senderName;
  final String senderRole;
  final String body;
  final DateTime? createdAt;
  final DateTime? readAt;
  final List<String> attachmentUrls;

  factory JobChatMessage.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    DateTime? date(String key) =>
        json[key] is String ? DateTime.tryParse(json[key] as String) : null;
    return JobChatMessage(
      id: text('id'),
      senderId: text('sender_id'),
      senderName: text('sender_name'),
      senderRole: text('sender_role').toLowerCase(),
      body: text('body'),
      createdAt: date('created_at'),
      readAt: date('read_at'),
      attachmentUrls: json['attachment_urls'] is List
          ? (json['attachment_urls'] as List).whereType<String>().toList(
              growable: false,
            )
          : const [],
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'sender_id': senderId,
    'sender_name': senderName,
    'sender_role': senderRole,
    'body': body,
    if (createdAt != null) 'created_at': createdAt!.toUtc().toIso8601String(),
    if (readAt != null) 'read_at': readAt!.toUtc().toIso8601String(),
    'attachment_urls': attachmentUrls,
  };
}

class JobChatUnavailable implements Exception {
  const JobChatUnavailable();
}

class ChatConversation {
  const ChatConversation({
    required this.jobId,
    required this.title,
    required this.peerName,
    required this.peerAvatar,
    required this.lastMessage,
    required this.lastMessageAt,
    required this.lastSeenAt,
    required this.unreadCount,
    this.isPinned = false,
    this.conversationType = 'job',
    this.peerId = '',
    this.conversationStatus = '',
  });
  final String jobId;
  final String title;
  final String peerName;
  final String peerAvatar;
  final String lastMessage;
  final DateTime? lastMessageAt;
  final DateTime? lastSeenAt;
  final int unreadCount;
  final bool isPinned;
  final String conversationType;
  final String peerId;
  final String conversationStatus;

  factory ChatConversation.fromJson(Map<String, dynamic> json) {
    String text(String key) => json[key]?.toString().trim() ?? '';
    DateTime? date(String key) => DateTime.tryParse(text(key));
    return ChatConversation(
      jobId: text('job_request_id'),
      title: text('title'),
      peerName: text('peer_name'),
      peerAvatar: text('peer_avatar'),
      lastMessage: text('last_message'),
      lastMessageAt: date('last_message_at'),
      lastSeenAt: date('last_seen_at'),
      unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
      isPinned: json['is_pinned'] == true,
      conversationType: text('conversation_type').isEmpty
          ? 'job'
          : text('conversation_type'),
      peerId: text('peer_id'),
      conversationStatus: text('conversation_status'),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'job_request_id': jobId,
    'title': title,
    'peer_name': peerName,
    'peer_avatar': peerAvatar,
    'last_message': lastMessage,
    if (lastMessageAt != null)
      'last_message_at': lastMessageAt!.toUtc().toIso8601String(),
    if (lastSeenAt != null)
      'last_seen_at': lastSeenAt!.toUtc().toIso8601String(),
    'unread_count': unreadCount,
    'is_pinned': isPinned,
    'conversation_type': conversationType,
    'peer_id': peerId,
    'conversation_status': conversationStatus,
  };
}

class JobChatRepository {
  JobChatRepository(this._dio, {ChatLocalStore? localStore})
    : _localStore = localStore ?? ChatLocalStore();

  final Dio _dio;
  final ChatLocalStore _localStore;

  /// Returns cached local messages immediately merged with only the latest
  /// messages from the server ("retrieve from where he left") to avoid
  /// re-downloading months of history.
  Future<List<JobChatMessage>> list(String jobId) async {
    final cached = await _localStore.readMessages(jobId);
    final latestCachedAt = cached.isNotEmpty
        ? cached
              .map((m) => m.createdAt)
              .whereType<DateTime>()
              .fold<DateTime?>(
                null,
                (prev, dt) => prev == null || dt.isAfter(prev) ? dt : prev,
              )
        : null;
    try {
      final response = await _dio.get<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/messages',
        queryParameters: {
          'limit': 50,
          if (latestCachedAt != null)
            'since': latestCachedAt.toUtc().toIso8601String(),
        },
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! List) {
        if (cached.isNotEmpty) return cached;
        throw const JobChatUnavailable();
      }
      final incoming = data
          .whereType<Map>()
          .map(
            (item) => JobChatMessage.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((message) => message.id.isNotEmpty)
          .toList(growable: false);
      return await _localStore.mergeMessages(jobId, incoming);
    } on DioException {
      if (cached.isNotEmpty) return cached;
      throw const JobChatUnavailable();
    }
  }

  /// Syncs an older 3-day batch of messages when the user scrolls up to the
  /// top of the conversation and those messages are not yet in local storage.
  Future<int> loadOlder3DayBatch(
    String jobId, {
    required DateTime before,
  }) async {
    final existing = await _localStore.readMessages(jobId);
    final existingIds = existing.map((m) => m.id).toSet();
    final batchStart = before.toUtc().subtract(const Duration(days: 3));
    try {
      final response = await _dio.get<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/messages',
        queryParameters: {
          'limit': 50,
          'before': before.toUtc().toIso8601String(),
          'after': batchStart.toIso8601String(),
        },
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! List) return 0;
      final incoming = data
          .whereType<Map>()
          .map(
            (item) => JobChatMessage.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((m) => m.id.isNotEmpty && m.createdAt != null && m.createdAt!.isBefore(before))
          .toList(growable: false);
      final added = incoming.where((m) => !existingIds.contains(m.id)).length;
      if (added > 0) {
        await _localStore.mergeMessages(jobId, incoming);
      }
      return added;
    } on DioException {
      return 0;
    }
  }

  Future<void> send(
    String jobId,
    String body, {
    List<String> attachmentUrls = const [],
    String? clientMessageId,
  }) async {
    try {
      await _dio.post<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/messages',
        data: {
          'body': body.trim(),
          'attachment_urls': attachmentUrls,
          'client_message_id': ?clientMessageId,
        },
      );
    } on DioException {
      throw const JobChatUnavailable();
    }
  }

  Future<void> markRead(String jobId) async {
    try {
      await _dio.post<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/messages/read',
      );
    } on DioException {
      throw const JobChatUnavailable();
    }
  }

  Future<void> deleteMessage(String messageId, {String scope = 'me'}) async {
    try {
      await _dio.delete<Object?>(
        '/chat/messages/${Uri.encodeComponent(messageId)}',
        queryParameters: {'scope': scope},
      );
    } on DioException {
      throw const JobChatUnavailable();
    }
  }

  Future<void> deleteMessages(
    List<String> messageIds, {
    String scope = 'me',
  }) async {
    if (messageIds.isEmpty) return;
    try {
      await _dio.post<Object?>(
        '/chat/messages/delete',
        data: {'message_ids': messageIds, 'scope': scope},
      );
    } on DioException {
      throw const JobChatUnavailable();
    }
  }

  Future<void> deleteConversations(List<String> jobIds) async {
    if (jobIds.isEmpty) return;
    try {
      await _dio.post<Object?>(
        '/my/conversations/delete',
        data: {'job_ids': jobIds},
      );
    } on DioException {
      throw const JobChatUnavailable();
    }
  }

  Future<void> setPinned(String jobId, bool pinned) async {
    try {
      await _dio.put<Object?>(
        '/my/conversations/${Uri.encodeComponent(jobId)}/pin',
        data: {'pinned': pinned},
      );
    } on DioException {
      throw const JobChatUnavailable();
    }
  }

  Future<List<ChatConversation>> conversations({String query = ''}) async {
    final isUnfiltered = query.trim().isEmpty;
    try {
      final response = await _dio.get<Object?>(
        '/my/conversations',
        queryParameters: {
          'limit': 50,
          if (!isUnfiltered) 'q': query.trim(),
        },
      );
      final raw = response.data;
      final data = raw is Map ? raw['data'] : null;
      if (data is! List) throw const JobChatUnavailable();
      final items = data
          .whereType<Map>()
          .map(
            (item) =>
                ChatConversation.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((item) => item.jobId.isNotEmpty)
          .toList(growable: false);
      if (isUnfiltered) {
        await _localStore.saveConversations(items);
      }
      return items;
    } on DioException {
      if (isUnfiltered) {
        final cached = await _localStore.readConversations();
        if (cached.isNotEmpty) return cached;
      }
      throw const JobChatUnavailable();
    }
  }
}
