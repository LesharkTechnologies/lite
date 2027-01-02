import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/app_providers.dart';
import '../../media/media_repository.dart';

const List<String> kChatRoomCategories = [
  'Project Teams',
  'ISP Support',
  'Networking',
  'Fiber Optics',
  'Learning and Education',
  'Software Development',
  'Community',
  'General Discussion',
];

const String kChatRoomDailyImageLimitCode = 'CHAT_ROOM_DAILY_IMAGE_LIMIT';
const String kChatRoomDailyImageLimitMsg =
    'You have hit your image upload limit for today.';

class ChatRoomImageLimitException implements Exception {
  const ChatRoomImageLimitException({
    required this.message,
    required this.limit,
    required this.used,
    required this.remaining,
    this.resetAt,
  });

  final String message;
  final int limit;
  final int used;
  final int remaining;
  final String? resetAt;

  @override
  String toString() => message;
}

class ChatRoom {
  const ChatRoom({
    required this.id,
    required this.name,
    required this.description,
    required this.imageUrl,
    required this.category,
    required this.visibility,
    required this.joinPolicy,
    required this.memberCount,
    this.status = 'active',
    this.myRole = '',
    this.myStatus = '',
    this.unreadCount = 0,
    this.isMuted = false,
    this.isPinned = false,
    this.isArchived = false,
    this.lastMessagePreview = '',
    this.lastActivity,
  });

  final String id;
  final String name;
  final String description;
  final String imageUrl;
  final String category;
  final String visibility;
  final String joinPolicy;
  final String status;
  final int memberCount;
  final String myRole;
  final String myStatus;
  final int unreadCount;
  final bool isMuted;
  final bool isPinned;
  final bool isArchived;
  final String lastMessagePreview;
  final DateTime? lastActivity;

  bool get isPublic => visibility == 'public';
  bool get isMember => myStatus == 'active';
  bool get isPending => myStatus == 'pending';
  bool get isAdmin => myRole == 'owner' || myRole == 'admin';
  bool get isOwner => myRole == 'owner';

  factory ChatRoom.fromJson(Map<String, dynamic> j) => ChatRoom(
    id: (j['id'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    description: (j['description'] ?? '').toString(),
    imageUrl: (j['image_url'] ?? '').toString(),
    category: (j['category'] ?? 'General Discussion').toString(),
    visibility: (j['visibility'] ?? 'public').toString(),
    joinPolicy: (j['join_policy'] ?? 'open').toString(),
    status: (j['status'] ?? 'active').toString(),
    memberCount: (j['member_count'] as num?)?.toInt() ?? 0,
    myRole: (j['my_role'] ?? '').toString(),
    myStatus: (j['my_status'] ?? '').toString(),
    unreadCount: (j['unread_count'] as num?)?.toInt() ?? 0,
    isMuted: j['is_muted'] == true,
    isPinned: j['is_pinned'] == true,
    isArchived: j['is_archived'] == true,
    lastMessagePreview: (j['last_message_preview'] ?? '').toString(),
    lastActivity: DateTime.tryParse(
      (j['last_activity'] ?? j['created_at'] ?? '').toString(),
    ),
  );
}

class ChatRoomReaction {
  const ChatRoomReaction({
    required this.emoji,
    required this.count,
    required this.mine,
  });

  final String emoji;
  final int count;
  final bool mine;

  factory ChatRoomReaction.fromJson(Map<String, dynamic> j) => ChatRoomReaction(
    emoji: (j['emoji'] ?? '').toString(),
    count: (j['count'] as num?)?.toInt() ?? 0,
    mine: j['mine'] == true,
  );
}

class ChatRoomMessage {
  const ChatRoomMessage({
    required this.id,
    required this.roomId,
    required this.senderId,
    required this.senderName,
    required this.senderAvatar,
    required this.messageType,
    required this.content,
    required this.mediaUrl,
    required this.replyToMessageId,
    required this.replyToContent,
    required this.replyToSender,
    required this.isDeleted,
    required this.isEdited,
    required this.reactions,
    required this.createdAt,
  });

  final String id;
  final String roomId;
  final String senderId;
  final String senderName;
  final String senderAvatar;
  final String messageType;
  final String content;
  final String mediaUrl;
  final String replyToMessageId;
  final String replyToContent;
  final String replyToSender;
  final bool isDeleted;
  final bool isEdited;
  final List<ChatRoomReaction> reactions;
  final DateTime createdAt;

  bool get isImage => messageType == 'image';

  factory ChatRoomMessage.fromJson(Map<String, dynamic> j) {
    final rawReactions = j['reactions'];
    final reactions = rawReactions is List
        ? rawReactions
              .whereType<Map>()
              .map(
                (e) => ChatRoomReaction.fromJson(Map<String, dynamic>.from(e)),
              )
              .toList(growable: false)
        : const <ChatRoomReaction>[];
    return ChatRoomMessage(
      id: (j['id'] ?? '').toString(),
      roomId: (j['room_id'] ?? '').toString(),
      senderId: (j['sender_id'] ?? '').toString(),
      senderName: (j['sender_name'] ?? 'ISPilo Member').toString(),
      senderAvatar: (j['sender_avatar'] ?? '').toString(),
      messageType: (j['message_type'] ?? 'text').toString(),
      content: (j['content'] ?? '').toString(),
      mediaUrl: (j['media_url'] ?? '').toString(),
      replyToMessageId: (j['reply_to_message_id'] ?? '').toString(),
      replyToContent: (j['reply_to_content'] ?? '').toString(),
      replyToSender: (j['reply_to_sender'] ?? '').toString(),
      isDeleted: j['is_deleted'] == true,
      isEdited: j['is_edited'] == true,
      reactions: reactions,
      createdAt:
          DateTime.tryParse((j['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class ChatRoomMember {
  const ChatRoomMember({
    required this.userId,
    required this.role,
    required this.status,
    required this.name,
    required this.avatarUrl,
  });

  final String userId;
  final String role;
  final String status;
  final String name;
  final String avatarUrl;

  factory ChatRoomMember.fromJson(Map<String, dynamic> j) => ChatRoomMember(
    userId: (j['user_id'] ?? '').toString(),
    role: (j['role'] ?? 'member').toString(),
    status: (j['status'] ?? 'active').toString(),
    name: (j['name'] ?? 'ISPilo Member').toString(),
    avatarUrl: (j['avatar_url'] ?? '').toString(),
  );
}

class ChatRoomInvitation {
  const ChatRoomInvitation({
    required this.id,
    required this.usesCount,
    required this.isRevoked,
    this.token,
    this.inviteUrl,
    this.expiresAt,
    this.maxUses,
  });

  final String id;
  final String? token;
  final String? inviteUrl;
  final DateTime? expiresAt;
  final int? maxUses;
  final int usesCount;
  final bool isRevoked;

  factory ChatRoomInvitation.fromJson(Map<String, dynamic> j) =>
      ChatRoomInvitation(
        id: (j['id'] ?? '').toString(),
        token: j['token']?.toString(),
        inviteUrl: j['invite_url']?.toString(),
        expiresAt: j['expires_at'] != null
            ? DateTime.tryParse(j['expires_at'].toString())
            : null,
        maxUses: (j['max_uses'] as num?)?.toInt(),
        usesCount: (j['uses_count'] as num?)?.toInt() ?? 0,
        isRevoked: j['is_revoked'] == true,
      );
}

class ChatRoomInvitePreview {
  const ChatRoomInvitePreview({
    required this.roomId,
    required this.name,
    required this.description,
    required this.imageUrl,
    required this.category,
    required this.visibility,
    required this.memberCount,
    required this.isMember,
  });

  final String roomId;
  final String name;
  final String description;
  final String imageUrl;
  final String category;
  final String visibility;
  final int memberCount;
  final bool isMember;

  factory ChatRoomInvitePreview.fromJson(Map<String, dynamic> j) =>
      ChatRoomInvitePreview(
        roomId: (j['room_id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        imageUrl: (j['image_url'] ?? '').toString(),
        category: (j['category'] ?? 'General Discussion').toString(),
        visibility: (j['visibility'] ?? 'public').toString(),
        memberCount: (j['member_count'] as num?)?.toInt() ?? 0,
        isMember: j['is_member'] == true,
      );
}

class ChatRoomImageQuota {
  const ChatRoomImageQuota({
    required this.limit,
    required this.used,
    required this.remaining,
    required this.resetAt,
  });

  final int limit;
  final int used;
  final int remaining;
  final String resetAt;

  bool get exhausted => remaining <= 0;

  factory ChatRoomImageQuota.fromJson(Map<String, dynamic> j) =>
      ChatRoomImageQuota(
        limit: (j['limit'] as num?)?.toInt() ?? 7,
        used: (j['used'] as num?)?.toInt() ?? 0,
        remaining: (j['remaining'] as num?)?.toInt() ?? 7,
        resetAt: (j['reset_at'] ?? '').toString(),
      );
}

class ChatRoomsRepository {
  ChatRoomsRepository(this._dio, this._mediaRepo);

  final Dio _dio;
  final MediaRepository _mediaRepo;

  List<dynamic> _unwrapList(dynamic raw) {
    if (raw is Map && raw['data'] is List) return raw['data'] as List;
    if (raw is List) return raw;
    return const [];
  }

  Map<String, dynamic> _unwrapMap(dynamic raw) {
    if (raw is Map && raw['data'] is Map) {
      return Map<String, dynamic>.from(raw['data'] as Map);
    }
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const {};
  }

  Future<List<ChatRoom>> listMyRooms({
    String query = '',
    bool archived = false,
  }) async {
    final qp = <String, dynamic>{
      if (query.trim().isNotEmpty) 'q': query.trim(),
      if (archived) 'archived': '1',
    };
    final res = await _dio.get(
      '/rooms',
      queryParameters: qp.isEmpty ? null : qp,
    );
    return _unwrapList(res.data)
        .whereType<Map>()
        .map((e) => ChatRoom.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<List<ChatRoom>> discoverRooms({
    String query = '',
    String category = '',
    int page = 1,
    int limit = 20,
  }) async {
    final res = await _dio.get(
      '/rooms/discover',
      queryParameters: {
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (category.trim().isNotEmpty) 'category': category.trim(),
        'page': page,
        'limit': limit,
      },
    );
    return _unwrapList(res.data)
        .whereType<Map>()
        .map((e) => ChatRoom.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<ChatRoom> getRoom(String roomId) async {
    final res = await _dio.get('/rooms/$roomId');
    return ChatRoom.fromJson(_unwrapMap(res.data));
  }

  Future<ChatRoom> createRoom({
    required String name,
    String description = '',
    String imageUrl = '',
    String category = 'General Discussion',
    String visibility = 'public',
    String joinPolicy = 'open',
  }) async {
    final res = await _dio.post(
      '/rooms',
      data: {
        'name': name.trim(),
        'description': description.trim(),
        if (imageUrl.trim().isNotEmpty) 'image_url': imageUrl.trim(),
        'category': category,
        'visibility': visibility,
        'join_policy': joinPolicy,
      },
    );
    return ChatRoom.fromJson(_unwrapMap(res.data));
  }

  Future<void> archiveRoom(String roomId) async {
    await _dio.delete('/rooms/$roomId');
  }

  Future<void> updateRoom(
    String roomId, {
    String? name,
    String? description,
    String? imageUrl,
    String? category,
    String? visibility,
    String? joinPolicy,
  }) async {
    await _dio.patch(
      '/rooms/$roomId',
      data: {
        if (name != null) 'name': name.trim(),
        if (description != null) 'description': description.trim(),
        if (imageUrl != null) 'image_url': imageUrl.trim(),
        'category': ?category,
        'visibility': ?visibility,
        'join_policy': ?joinPolicy,
      },
    );
  }

  Future<void> setMuted(String roomId, bool muted) async {
    await _dio.put('/rooms/$roomId/mute', data: {'muted': muted});
  }

  Future<void> setPinned(String roomId, bool pinned) async {
    await _dio.put('/rooms/$roomId/pin', data: {'pinned': pinned});
  }

  Future<void> setArchived(String roomId, bool archived) async {
    await _dio.put('/rooms/$roomId/archive', data: {'archived': archived});
  }

  Future<List<ChatRoomMessage>> searchMessages(
    String roomId, {
    String query = '',
    String type = '',
    String senderId = '',
  }) async {
    final res = await _dio.get(
      '/rooms/$roomId/messages/search',
      queryParameters: {
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (type.trim().isNotEmpty) 'type': type.trim(),
        if (senderId.trim().isNotEmpty) 'sender_id': senderId.trim(),
      },
    );
    return _unwrapList(res.data)
        .whereType<Map>()
        .map((e) => ChatRoomMessage.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> backupRoom(String roomId) async {
    final res = await _dio.get('/rooms/$roomId/backup');
    return _unwrapMap(res.data);
  }

  Future<void> transferOwnership(String roomId, String newOwnerId) async {
    await _dio.post(
      '/rooms/$roomId/transfer-ownership',
      data: {'new_owner_id': newOwnerId},
    );
  }

  Future<String> joinRoom(String roomId) async {
    final res = await _dio.post('/rooms/$roomId/join');
    return (_unwrapMap(res.data)['status'] ?? 'active').toString();
  }

  Future<void> leaveRoom(String roomId) async {
    await _dio.post('/rooms/$roomId/leave');
  }

  Future<List<ChatRoomMember>> listMembers(String roomId) async {
    final res = await _dio.get('/rooms/$roomId/members');
    return _unwrapList(res.data)
        .whereType<Map>()
        .map((e) => ChatRoomMember.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<void> moderateMember(
    String roomId,
    String userId,
    String action,
  ) async {
    await _dio.post('/rooms/$roomId/members/$userId/$action');
  }

  Future<ChatRoomInvitation> createInvitation(
    String roomId, {
    int expiresInHours = 168,
    int? maxUses,
  }) async {
    final res = await _dio.post(
      '/rooms/$roomId/invitations',
      data: {
        'expires_in_hours': expiresInHours,
        if (maxUses != null && maxUses > 0) 'max_uses': maxUses,
      },
    );
    return ChatRoomInvitation.fromJson(_unwrapMap(res.data));
  }

  Future<List<ChatRoomInvitation>> listInvitations(String roomId) async {
    final res = await _dio.get('/rooms/$roomId/invitations');
    return _unwrapList(res.data)
        .whereType<Map>()
        .map((e) => ChatRoomInvitation.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<void> revokeInvitation(String roomId, String inviteId) async {
    await _dio.delete('/rooms/$roomId/invitations/$inviteId');
  }

  Future<ChatRoomInvitePreview> previewInvitation(String token) async {
    final res = await _dio.get('/rooms/invitations/$token');
    return ChatRoomInvitePreview.fromJson(_unwrapMap(res.data));
  }

  Future<String> joinByInvitation(String token) async {
    final res = await _dio.post('/rooms/invitations/$token/join');
    return (_unwrapMap(res.data)['room_id'] ?? '').toString();
  }

  Future<List<ChatRoomMessage>> listMessages(
    String roomId, {
    String? before,
    int limit = 50,
  }) async {
    final res = await _dio.get(
      '/rooms/$roomId/messages',
      queryParameters: {
        if (before != null && before.isNotEmpty) 'before': before,
        'limit': limit,
      },
    );
    return _unwrapList(res.data)
        .whereType<Map>()
        .map((e) => ChatRoomMessage.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<void> sendMessage(
    String roomId,
    String content, {
    String? replyToMessageId,
  }) async {
    await _dio.post(
      '/rooms/$roomId/messages',
      data: {
        'content': content.trim(),
        if (replyToMessageId != null && replyToMessageId.isNotEmpty)
          'reply_to_message_id': replyToMessageId,
      },
    );
  }

  Future<ChatRoomImageQuota> getImageQuota() async {
    final res = await _dio.get('/rooms/image-quota');
    final data = res.data is Map
        ? Map<String, dynamic>.from(res.data as Map)
        : const <String, dynamic>{};
    return ChatRoomImageQuota.fromJson(data);
  }

  Future<void> sendImageMessage({
    required String roomId,
    required XFile file,
    String caption = '',
    String? replyToMessageId,
  }) async {
    // Check quota first for instant UX; Go backend remains authoritative.
    final quota = await getImageQuota();
    if (quota.exhausted) {
      throw ChatRoomImageLimitException(
        message: kChatRoomDailyImageLimitMsg,
        limit: quota.limit,
        used: quota.used,
        remaining: 0,
        resetAt: quota.resetAt,
      );
    }

    final mediaUrl = await _mediaRepo.upload(file, MediaKind.chatRoomImage);

    try {
      await _dio.post(
        '/rooms/$roomId/images',
        data: {
          'media_url': mediaUrl,
          'content': caption.trim(),
          if (replyToMessageId != null && replyToMessageId.isNotEmpty)
            'reply_to_message_id': replyToMessageId,
        },
      );
    } on DioException catch (e) {
      final body = e.response?.data;
      if (e.response?.statusCode == 429 && body is Map) {
        throw ChatRoomImageLimitException(
          message: (body['message'] ?? kChatRoomDailyImageLimitMsg).toString(),
          limit: (body['limit'] as num?)?.toInt() ?? 7,
          used: (body['used'] as num?)?.toInt() ?? 7,
          remaining: (body['remaining'] as num?)?.toInt() ?? 0,
          resetAt: body['reset_at']?.toString(),
        );
      }
      rethrow;
    }
  }

  Future<void> editMessage(
    String roomId,
    String messageId,
    String content,
  ) async {
    await _dio.patch(
      '/rooms/$roomId/messages/$messageId',
      data: {'content': content.trim()},
    );
  }

  Future<void> deleteMessage(String roomId, String messageId) async {
    await _dio.delete('/rooms/$roomId/messages/$messageId');
  }

  Future<void> toggleReaction(
    String roomId,
    String messageId,
    String emoji,
    bool currentlyMine,
  ) async {
    if (currentlyMine) {
      await _dio.delete(
        '/rooms/$roomId/messages/$messageId/reactions',
        queryParameters: {'emoji': emoji},
      );
    } else {
      await _dio.post(
        '/rooms/$roomId/messages/$messageId/reactions',
        data: {'emoji': emoji},
      );
    }
  }

  Future<void> markRead(String roomId) async {
    await _dio.post('/rooms/$roomId/read');
  }

  Future<void> sendTyping(String roomId, bool isTyping) async {
    await _dio.post('/rooms/$roomId/typing', data: {'is_typing': isTyping});
  }

  Future<void> reportRoom(
    String roomId,
    String reason, {
    String? messageId,
  }) async {
    await _dio.post(
      '/rooms/$roomId/reports',
      data: {
        'reason': reason.trim(),
        if (messageId != null && messageId.isNotEmpty) 'message_id': messageId,
      },
    );
  }
}

final chatRoomsRepositoryProvider = Provider<ChatRoomsRepository>((ref) {
  return ChatRoomsRepository(
    ref.read(safeDioProvider),
    ref.read(mediaRepositoryProvider),
  );
});

final myChatRoomsProvider = FutureProvider.autoDispose
    .family<List<ChatRoom>, String>((ref, query) {
      return ref.read(chatRoomsRepositoryProvider).listMyRooms(query: query);
    });

final discoverChatRoomsProvider = FutureProvider.autoDispose
    .family<List<ChatRoom>, ({String query, String category})>((ref, params) {
      return ref
          .read(chatRoomsRepositoryProvider)
          .discoverRooms(query: params.query, category: params.category);
    });

final chatRoomImageQuotaProvider =
    FutureProvider.autoDispose<ChatRoomImageQuota>((ref) {
      return ref.read(chatRoomsRepositoryProvider).getImageQuota();
    });
