import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

class PendingChatMessage {
  const PendingChatMessage({
    required this.id,
    required this.jobId,
    required this.body,
    required this.attachments,
  });
  final String id;
  final String jobId;
  final String body;
  final List<String> attachments;
  Map<String, dynamic> toJson() => {
    'id': id,
    'job_id': jobId,
    'body': body,
    'attachments': attachments,
  };
  factory PendingChatMessage.fromJson(Map<String, dynamic> json) =>
      PendingChatMessage(
        id: json['id']?.toString() ?? '',
        jobId: json['job_id']?.toString() ?? '',
        body: json['body']?.toString() ?? '',
        attachments: json['attachments'] is List
            ? (json['attachments'] as List).map((e) => e.toString()).toList()
            : const [],
      );
}

class ChatOutbox {
  ChatOutbox({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  static const _key = 'chat.pending_outbox';
  final FlutterSecureStorage _storage;

  Future<List<PendingChatMessage>> read() async {
    try {
      final raw = await _storage.read(key: _key);
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => PendingChatMessage.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.id.isNotEmpty)
          .toList();
    } on Object {
      return const [];
    }
  }

  Future<PendingChatMessage> add(
    String jobId,
    String body,
    List<String> attachments,
  ) async {
    final item = PendingChatMessage(
      id: const Uuid().v4(),
      jobId: jobId,
      body: body,
      attachments: attachments,
    );
    final items = [...await read(), item];
    await _write(items);
    return item;
  }

  Future<void> remove(String id) async =>
      _write((await read()).where((e) => e.id != id).toList());
  Future<void> _write(List<PendingChatMessage> items) => _storage.write(
    key: _key,
    value: jsonEncode(items.map((e) => e.toJson()).toList()),
  );
}
