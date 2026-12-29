import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class PendingSocialMessage {
  const PendingSocialMessage({
    required this.id,
    required this.recipientId,
    required this.conversationId,
    required this.body,
    this.attachmentUrls = const [],
    this.replyToId,
    this.sharedCard,
    required this.createdAt,
  });

  final String id;
  final String recipientId;
  final String conversationId;
  final String body;
  final List<String> attachmentUrls;
  final String? replyToId;
  final Map<String, String>? sharedCard;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'recipient_id': recipientId,
    'conversation_id': conversationId,
    'body': body,
    'attachment_urls': attachmentUrls,
    if (replyToId != null && replyToId!.isNotEmpty) 'reply_to_id': replyToId,
    if (sharedCard != null && sharedCard!.isNotEmpty) 'shared_card': sharedCard,
    'created_at': createdAt.toUtc().toIso8601String(),
  };

  factory PendingSocialMessage.fromJson(Map<String, dynamic> json) {
    final rawCard = json['shared_card'];
    Map<String, String>? parsedCard;
    if (rawCard is Map) {
      parsedCard = rawCard.map(
        (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
      );
    }
    return PendingSocialMessage(
      id: json['id']?.toString() ?? '',
      recipientId: json['recipient_id']?.toString() ?? '',
      conversationId: json['conversation_id']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      attachmentUrls: json['attachment_urls'] is List
          ? (json['attachment_urls'] as List).map((e) => e.toString()).toList()
          : const [],
      replyToId: json['reply_to_id']?.toString(),
      sharedCard: parsedCard,
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

class SocialChatOutbox {
  static const _storageKey = 'social_chat.pending_outbox.v1';

  Future<List<PendingSocialMessage>> readAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map(
            (e) => PendingSocialMessage.fromJson(Map<String, dynamic>.from(e)),
          )
          .where((e) => e.id.isNotEmpty && e.recipientId.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<List<PendingSocialMessage>> readForRecipient(
    String recipientId,
  ) async {
    final all = await readAll();
    return all
        .where((e) => e.recipientId == recipientId)
        .toList(growable: false);
  }

  Future<PendingSocialMessage> enqueue({
    required String recipientId,
    required String conversationId,
    required String body,
    List<String> attachmentUrls = const [],
    String? replyToId,
    Map<String, String>? sharedCard,
  }) async {
    final item = PendingSocialMessage(
      id: const Uuid().v4(),
      recipientId: recipientId,
      conversationId: conversationId,
      body: body,
      attachmentUrls: attachmentUrls,
      replyToId: replyToId,
      sharedCard: sharedCard,
      createdAt: DateTime.now().toUtc(),
    );
    final items = [...await readAll(), item];
    await _write(items);
    return item;
  }

  Future<void> remove(String id) async {
    final items = (await readAll()).where((e) => e.id != id).toList();
    await _write(items);
  }

  Future<void> _write(List<PendingSocialMessage> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(items.map((e) => e.toJson()).toList(growable: false)),
    );
  }
}
