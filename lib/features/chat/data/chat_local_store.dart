import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'job_chat_repository.dart';

/// Persistent local store for chat messages and conversation summaries.
///
/// Messages are cached per `jobId` in chronological order (oldest -> newest) so
/// reopening a chat shows local history immediately and only fetches newer
/// messages (or 3-day older batches on scroll when not already cached).
class ChatLocalStore {
  static const _msgPrefix = 'ispilo_chat_msgs_v1_';
  static const _convKey = 'ispilo_chat_convs_v1';
  static const _maxStoredMessagesPerChat = 400;

  static String _msgKey(String jobId) => '$_msgPrefix${jobId.trim()}';

  Future<List<JobChatMessage>> readMessages(String jobId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_msgKey(jobId));
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final list = decoded
          .whereType<Map>()
          .map((m) => JobChatMessage.fromJson(Map<String, dynamic>.from(m)))
          .where((m) => m.id.isNotEmpty)
          .toList(growable: false);
      return _sortChronological(list);
    } catch (_) {
      return const [];
    }
  }

  Future<List<JobChatMessage>> mergeMessages(
    String jobId,
    List<JobChatMessage> incoming,
  ) async {
    final existing = await readMessages(jobId);
    if (incoming.isEmpty) return existing;

    final byId = <String, JobChatMessage>{
      for (final msg in existing) msg.id: msg,
    };
    for (final msg in incoming) {
      if (msg.id.isEmpty) continue;
      byId[msg.id] = msg;
    }

    var merged = _sortChronological(byId.values.toList(growable: false));
    if (merged.length > _maxStoredMessagesPerChat) {
      merged = merged.sublist(merged.length - _maxStoredMessagesPerChat);
    }
    await _writeMessages(jobId, merged);
    return merged;
  }

  Future<void> removeMessages(String jobId, List<String> messageIds) async {
    if (messageIds.isEmpty) return;
    final removeSet = messageIds.toSet();
    final existing = await readMessages(jobId);
    final filtered = existing
        .where((m) => !removeSet.contains(m.id))
        .toList(growable: false);
    await _writeMessages(jobId, filtered);
  }

  Future<void> _writeMessages(
    String jobId,
    List<JobChatMessage> messages,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(
        messages.map((m) => m.toJson()).toList(growable: false),
      );
      await prefs.setString(_msgKey(jobId), encoded);
    } catch (_) {
      // Non-fatal local storage write failure.
    }
  }

  Future<List<ChatConversation>> readConversations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_convKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => ChatConversation.fromJson(Map<String, dynamic>.from(m)))
          .where((c) => c.jobId.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveConversations(List<ChatConversation> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(
        items.map((c) => c.toJson()).toList(growable: false),
      );
      await prefs.setString(_convKey, encoded);
    } catch (_) {
      // Non-fatal.
    }
  }

  Future<void> clearAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys().toList(growable: false)) {
        if (key == _convKey || key.startsWith(_msgPrefix)) {
          await prefs.remove(key);
        }
      }
    } catch (_) {}
  }

  List<JobChatMessage> _sortChronological(List<JobChatMessage> list) {
    final copy = List<JobChatMessage>.from(list);
    copy.sort((a, b) {
      final at = a.createdAt;
      final bt = b.createdAt;
      if (at == null && bt == null) return a.id.compareTo(b.id);
      if (at == null) return -1;
      if (bt == null) return 1;
      final cmp = at.compareTo(bt);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });
    return copy;
  }
}
