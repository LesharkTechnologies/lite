import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_providers.dart';

class SupportChatThread {
  const SupportChatThread({
    required this.id,
    required this.userId,
    required this.userPhone,
    required this.userName,
    required this.status,
    required this.lastMessage,
    required this.lastSenderRole,
    required this.userUnreadCount,
    required this.adminUnreadCount,
    this.updatedAt,
  });

  final String id;
  final String userId;
  final String userPhone;
  final String userName;
  final String status;
  final String lastMessage;
  final String lastSenderRole;
  final int userUnreadCount;
  final int adminUnreadCount;
  final DateTime? updatedAt;

  factory SupportChatThread.fromJson(Map<String, dynamic> json) =>
      SupportChatThread(
        id: '${json['id'] ?? ''}',
        userId: '${json['user_id'] ?? ''}',
        userPhone: '${json['user_phone'] ?? ''}',
        userName: '${json['user_name'] ?? 'User'}',
        status: '${json['status'] ?? 'open'}',
        lastMessage: '${json['last_message'] ?? ''}',
        lastSenderRole: '${json['last_sender_role'] ?? 'user'}',
        userUnreadCount: (json['user_unread_count'] as num?)?.toInt() ?? 0,
        adminUnreadCount: (json['admin_unread_count'] as num?)?.toInt() ?? 0,
        updatedAt: DateTime.tryParse('${json['updated_at'] ?? ''}'),
      );
}

class SupportChatMessage {
  const SupportChatMessage({
    required this.id,
    required this.threadId,
    required this.senderId,
    required this.senderRole,
    required this.senderLabel,
    required this.body,
    required this.isAutoReply,
    required this.intent,
    required this.createdAt,
  });

  final String id;
  final String threadId;
  final String senderId;
  final String senderRole;
  final String senderLabel;
  final String body;
  final bool isAutoReply;
  final String intent;
  final DateTime createdAt;

  bool get isFromAgent => senderRole == 'agent' || senderRole == 'admin';

  factory SupportChatMessage.fromJson(Map<String, dynamic> json) =>
      SupportChatMessage(
        id: '${json['id'] ?? ''}',
        threadId: '${json['thread_id'] ?? ''}',
        senderId: '${json['sender_id'] ?? ''}',
        senderRole: '${json['sender_role'] ?? 'user'}',
        senderLabel: '${json['sender_label'] ?? 'Agent'}',
        body: '${json['body'] ?? ''}',
        isAutoReply: json['is_auto_reply'] == true,
        intent: '${json['intent'] ?? ''}',
        createdAt:
            DateTime.tryParse('${json['created_at'] ?? ''}') ?? DateTime.now(),
      );
}

class SupportChatSnapshot {
  const SupportChatSnapshot({
    required this.thread,
    required this.messages,
    required this.adminPhone,
  });

  final SupportChatThread thread;
  final List<SupportChatMessage> messages;
  final String adminPhone;
}

class AdminDirectChatItem {
  const AdminDirectChatItem({
    required this.conversationId,
    required this.peerId,
    required this.peerName,
    required this.peerPhone,
    required this.peerRole,
    required this.lastMessage,
    this.updatedAt,
  });

  final String conversationId;
  final String peerId;
  final String peerName;
  final String peerPhone;
  final String peerRole;
  final String lastMessage;
  final DateTime? updatedAt;

  factory AdminDirectChatItem.fromJson(Map<String, dynamic> json) =>
      AdminDirectChatItem(
        conversationId: '${json['conversation_id'] ?? ''}',
        peerId: '${json['peer_id'] ?? ''}',
        peerName: '${json['peer_name'] ?? 'User'}',
        peerPhone: '${json['peer_phone'] ?? ''}',
        peerRole: '${json['peer_role'] ?? 'customer'}',
        lastMessage: '${json['last_message'] ?? ''}',
        updatedAt: DateTime.tryParse('${json['updated_at'] ?? ''}'),
      );
}

class SupportAutoResponse {
  const SupportAutoResponse({
    required this.id,
    required this.intent,
    required this.triggerKeywords,
    required this.responseTemplate,
    required this.isActive,
  });

  final String id;
  final String intent;
  final List<String> triggerKeywords;
  final String responseTemplate;
  final bool isActive;

  factory SupportAutoResponse.fromJson(Map<String, dynamic> json) =>
      SupportAutoResponse(
        id: '${json['id'] ?? ''}',
        intent: '${json['intent'] ?? 'faq'}',
        triggerKeywords: (json['trigger_keywords'] as List<dynamic>? ?? const [])
            .map((e) => '$e')
            .toList(growable: false),
        responseTemplate: '${json['response_template'] ?? ''}',
        isActive: json['is_active'] != false,
      );
}

class SupportChatRepository {
  SupportChatRepository(this._dio);

  final Dio _dio;

  Future<SupportChatSnapshot> loadMySupportChat() async {
    final res = await _dio.get<Map<String, dynamic>>('/support/chat');
    final data = res.data?['data'] as Map<String, dynamic>? ?? const {};
    final threadJson = data['thread'] as Map<String, dynamic>? ?? const {};
    final msgsRaw = data['messages'] as List<dynamic>? ?? const [];
    return SupportChatSnapshot(
      thread: SupportChatThread.fromJson(threadJson),
      messages: msgsRaw
          .whereType<Map>()
          .map((e) => SupportChatMessage.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false),
      adminPhone: '${data['admin_phone'] ?? ''}',
    );
  }

  Future<void> sendMessage(String body) async {
    await _dio.post<Object?>(
      '/support/chat/messages',
      data: {'body': body},
    );
  }

  Future<void> markRead() async {
    await _dio.post<Object?>('/support/chat/read');
  }

  Future<List<SupportChatThread>> adminListThreads() async {
    final res = await _dio.get<Map<String, dynamic>>('/admin/support/chats');
    final raw = res.data?['data'] as List<dynamic>? ?? const [];
    return raw
        .whereType<Map>()
        .map((e) => SupportChatThread.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<SupportChatSnapshot> adminGetThread(String threadId) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/admin/support/chats/${Uri.encodeComponent(threadId)}',
    );
    final data = res.data?['data'] as Map<String, dynamic>? ?? const {};
    final threadJson = data['thread'] as Map<String, dynamic>? ?? const {};
    final msgsRaw = data['messages'] as List<dynamic>? ?? const [];
    return SupportChatSnapshot(
      thread: SupportChatThread.fromJson(threadJson),
      messages: msgsRaw
          .whereType<Map>()
          .map((e) => SupportChatMessage.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false),
      adminPhone: '',
    );
  }

  Future<void> adminReply(String threadId, String body) async {
    await _dio.post<Object?>(
      '/admin/support/chats/${Uri.encodeComponent(threadId)}/messages',
      data: {'body': body},
    );
  }

  Future<List<AdminDirectChatItem>> adminListDirectChats() async {
    final res = await _dio.get<Map<String, dynamic>>('/admin/chats');
    final raw = res.data?['data'] as List<dynamic>? ?? const [];
    return raw
        .whereType<Map>()
        .map((e) => AdminDirectChatItem.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<({String userId, String name, String phone, String role})>
  adminOpenDirectChatByPhone(String phone) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/admin/chats/direct-phone',
      data: {'phone': phone},
    );
    final data = res.data?['data'] as Map<String, dynamic>? ?? const {};
    return (
      userId: '${data['user_id'] ?? ''}',
      name: '${data['name'] ?? 'User'}',
      phone: '${data['phone'] ?? phone}',
      role: '${data['role'] ?? 'customer'}',
    );
  }

  Future<List<SupportAutoResponse>> adminListAutoResponses() async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/admin/support/auto-responses',
    );
    final raw = res.data?['data'] as List<dynamic>? ?? const [];
    return raw
        .whereType<Map>()
        .map((e) => SupportAutoResponse.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<void> adminCreateAutoResponse({
    required List<String> keywords,
    required String responseTemplate,
    String intent = 'faq',
  }) async {
    await _dio.post<Object?>(
      '/admin/support/auto-responses',
      data: {
        'intent': intent,
        'trigger_keywords': keywords,
        'response_template': responseTemplate,
      },
    );
  }

  Future<void> adminDeleteAutoResponse(String id) async {
    await _dio.delete<Object?>(
      '/admin/support/auto-responses/${Uri.encodeComponent(id)}',
    );
  }
}

final supportChatRepositoryProvider = Provider<SupportChatRepository>(
  (ref) => SupportChatRepository(ref.watch(safeDioProvider)),
);

final mySupportChatProvider = FutureProvider.autoDispose<SupportChatSnapshot>(
  (ref) => ref.watch(supportChatRepositoryProvider).loadMySupportChat(),
);

final adminSupportThreadsProvider =
    FutureProvider.autoDispose<List<SupportChatThread>>(
      (ref) => ref.watch(supportChatRepositoryProvider).adminListThreads(),
    );

final adminSupportThreadDetailProvider = FutureProvider.autoDispose
    .family<SupportChatSnapshot, String>(
      (ref, threadId) =>
          ref.watch(supportChatRepositoryProvider).adminGetThread(threadId),
    );

final adminDirectChatsProvider =
    FutureProvider.autoDispose<List<AdminDirectChatItem>>(
      (ref) => ref.watch(supportChatRepositoryProvider).adminListDirectChats(),
    );

final adminAutoResponsesProvider =
    FutureProvider.autoDispose<List<SupportAutoResponse>>(
      (ref) =>
          ref.watch(supportChatRepositoryProvider).adminListAutoResponses(),
    );
