import 'package:dio/dio.dart';

import 'chat_local_store.dart';

class JobChatMessage {
  const JobChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    this.senderAvatar = '',
    required this.senderRole,
    required this.body,
    required this.createdAt,
    required this.readAt,
    required this.attachmentUrls,
    this.isForwarded = false,
    this.forwardedFromUserId = '',
    this.forwardedFromHandle = '',
    this.forwardedFromRole = '',
    this.forwardedFromTechId = '',
    this.forwardCount = 0,
  });

  final String id;
  final String senderId;
  final String senderName;
  final String senderAvatar;
  final String senderRole;
  final String body;
  final DateTime? createdAt;
  final DateTime? readAt;
  final List<String> attachmentUrls;
  final bool isForwarded;
  final String forwardedFromUserId;
  final String forwardedFromHandle;
  final String forwardedFromRole;
  final String forwardedFromTechId;
  final int forwardCount;

  factory JobChatMessage.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    DateTime? date(String key) =>
        json[key] is String ? DateTime.tryParse(json[key] as String) : null;
    return JobChatMessage(
      id: text('id'),
      senderId: text('sender_id'),
      senderName: text('sender_name'),
      senderAvatar: text('sender_avatar'),
      senderRole: text('sender_role').toLowerCase(),
      body: text('body'),
      createdAt: date('created_at'),
      readAt: date('read_at'),
      attachmentUrls: json['attachment_urls'] is List
          ? (json['attachment_urls'] as List).whereType<String>().toList(
              growable: false,
            )
          : const [],
      isForwarded: json['is_forwarded'] == true,
      forwardedFromUserId: text('forwarded_from_user_id'),
      forwardedFromHandle: text('forwarded_from_handle'),
      forwardedFromRole: text('forwarded_from_role').toLowerCase(),
      forwardedFromTechId: text('forwarded_from_technician_id'),
      forwardCount: (json['forward_count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'sender_id': senderId,
    'sender_name': senderName,
    if (senderAvatar.isNotEmpty) 'sender_avatar': senderAvatar,
    'sender_role': senderRole,
    'body': body,
    if (createdAt != null) 'created_at': createdAt!.toUtc().toIso8601String(),
    if (readAt != null) 'read_at': readAt!.toUtc().toIso8601String(),
    'attachment_urls': attachmentUrls,
    if (isForwarded) 'is_forwarded': true,
    if (forwardedFromUserId.isNotEmpty)
      'forwarded_from_user_id': forwardedFromUserId,
    if (forwardedFromHandle.isNotEmpty)
      'forwarded_from_handle': forwardedFromHandle,
    if (forwardedFromRole.isNotEmpty)
      'forwarded_from_role': forwardedFromRole,
    if (forwardedFromTechId.isNotEmpty)
      'forwarded_from_technician_id': forwardedFromTechId,
    if (forwardCount > 0) 'forward_count': forwardCount,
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
    this.isMuted = false,
    this.conversationType = 'job',
    this.peerId = '',
    this.conversationStatus = '',
    this.shopSlug = '',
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
  final bool isMuted;
  final String conversationType;
  final String peerId;
  final String conversationStatus;
  final String shopSlug;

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
      isMuted: json['is_muted'] == true,
      conversationType: text('conversation_type').isEmpty
          ? 'job'
          : text('conversation_type'),
      peerId: text('peer_id'),
      conversationStatus: text('conversation_status'),
      shopSlug: text('shop_slug'),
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
    if (isMuted) 'is_muted': true,
    'conversation_type': conversationType,
    'peer_id': peerId,
    'conversation_status': conversationStatus,
    if (shopSlug.isNotEmpty) 'shop_slug': shopSlug,
  };
}

class JobChatRepository {
  JobChatRepository(this._dio, {ChatLocalStore? localStore})
    : _localStore = localStore ?? ChatLocalStore();

  final Dio _dio;
  final ChatLocalStore _localStore;

  /// Always fetches live messages from the server (only media assets are cached).
  Future<List<JobChatMessage>> list(String jobId) async {
    try {
      final response = await _dio.get<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/messages',
        queryParameters: const {'limit': 100},
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! List) {
        throw const JobChatUnavailable();
      }
      final incoming = data
          .whereType<Map>()
          .map(
            (item) => JobChatMessage.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((message) => message.id.isNotEmpty)
          .toList(growable: false);
      incoming.sort((a, b) {
        final at = a.createdAt;
        final bt = b.createdAt;
        if (at == null && bt == null) return a.id.compareTo(b.id);
        if (at == null) return -1;
        if (bt == null) return 1;
        return at.compareTo(bt);
      });
      return incoming;
    } on DioException {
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
      return data
          .whereType<Map>()
          .map(
            (item) =>
                ChatConversation.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((item) => item.jobId.isNotEmpty)
          .toList(growable: false);
    } on DioException {
      throw const JobChatUnavailable();
    }
  }
}
