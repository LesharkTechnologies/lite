import 'package:dio/dio.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.read,
    required this.createdAt,
    required this.data,
  });

  final String id;
  final String type;
  final String title;
  final String message;
  final bool read;
  final DateTime? createdAt;
  final Map<String, dynamic> data;

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    final readAt = json['read_at'];
    final createdAt = json['created_at'];
    final rawData = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map)
        : const <String, dynamic>{};
    var msg = text('message');
    if (msg.isEmpty ||
        msg == 'You have a new message about your job.') {
      final realBody = (rawData['body'] ??
              rawData['preview'] ??
              rawData['message_body'] ??
              '')
          .toString()
          .trim();
      if (realBody.isNotEmpty) msg = realBody;
    }
    return AppNotification(
      id: text('id'),
      type: text('type'),
      title: text('title').isEmpty ? 'Ispilo update' : text('title'),
      message: msg,
      read: readAt is String && readAt.isNotEmpty,
      createdAt: createdAt is String ? DateTime.tryParse(createdAt) : null,
      data: rawData,
    );
  }

  String get category {
    final explicit = data['category']?.toString().trim().toLowerCase() ?? '';
    if (explicit.isNotEmpty) return explicit;
    final kind = type.toLowerCase();
    if (kind.contains('chat') || kind.contains('message')) return 'messages';
    if (kind.contains('quotation')) return 'quotations';
    if (kind.contains('social') || kind.contains('stack')) return 'social';
    if (kind.contains('job') ||
        kind.contains('request') ||
        kind.contains('matched') ||
        kind.contains('technician')) {
      return 'jobs';
    }
    return 'system';
  }

  String? get destination {
    String value(String key) {
      final raw = data[key];
      return raw == null ? '' : raw.toString().trim();
    }

    String? route(String key, String prefix) {
      final id = value(key);
      if (id.isEmpty) return null;
      return '$prefix${Uri.encodeComponent(id)}';
    }

    final explicit = value('destination');
    if (explicit.startsWith('/') && !explicit.contains('://')) {
      return explicit;
    }

    final kind = type.toLowerCase().replaceAll('.', '_').replaceAll('-', '_');
    if (kind == 'stack_answer_created') {
      final question = value('question_id');
      final answer = value('answer_id');
      if (question.isNotEmpty && answer.isNotEmpty) {
        return '/stack/questions/${Uri.encodeComponent(question)}/answers/${Uri.encodeComponent(answer)}';
      }
      return route('question_id', '/stack/questions/');
    }
    if (kind.contains('quotation')) {
      return route('quotation_id', '/quotations/') ??
          route('job_id', '/jobs/') ??
          route('job_request_id', '/jobs/');
    }
    if (kind.contains('service_request') || kind.contains('matched')) {
      return route('request_id', '/requests/');
    }
    if (kind.contains('claim') ||
        kind.contains('dispute') ||
        kind.contains('ownership_transfer') ||
        kind.contains('fraud')) {
      return '/billing-claims';
    }
    if (kind.contains('protection')) return '/provider-portal';
    if (kind.contains('support_report') || kind.contains('feedback')) {
      return '/support/reports';
    }
    if (kind.contains('billing')) {
      return kind.contains('protection')
          ? '/provider-portal'
          : '/billing-claims';
    }
    if (kind.contains('chat') || kind.contains('message')) {
      final socialConv = value('social_conversation_id');
      if (socialConv.isNotEmpty) {
        return '/social/chat/${Uri.encodeComponent(socialConv)}';
      }
      final convId = value('conversation_id');
      if (convId.isNotEmpty && value('job_request_id').isEmpty) {
        return '/social/chat/${Uri.encodeComponent(convId)}';
      }
      final job = value('job_request_id').isNotEmpty
          ? value('job_request_id')
          : (value('job_id').isNotEmpty ? value('job_id') : value('request_id'));
      if (job.isNotEmpty) {
        return '/jobs/${Uri.encodeComponent(job)}/chat';
      }
      return '/chats';
    }
    if (kind.contains('job') ||
        kind.contains('escrow') ||
        kind.contains('technician_arriving')) {
      return route('job_id', '/jobs/') ??
          route('job_request_id', '/jobs/') ??
          route('request_id', '/jobs/');
    }
    return null;
  }
}

class NotificationsUnavailable implements Exception {
  const NotificationsUnavailable();
}

class NotificationRepository {
  NotificationRepository(this._dio);

  final Dio _dio;

  Future<List<AppNotification>> list({bool unreadOnly = false}) async {
    try {
      final response = await _dio.get<Object?>(
        '/notifications',
        queryParameters: {'limit': 50, if (unreadOnly) 'unread': true},
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! List) throw const NotificationsUnavailable();
      return data
          .whereType<Map>()
          .map(
            (item) => AppNotification.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((item) => item.id.isNotEmpty)
          .toList(growable: false);
    } on DioException {
      throw const NotificationsUnavailable();
    }
  }

  Future<int> unreadCount() async {
    try {
      final response = await _dio.get<Object?>('/notifications/unread-count');
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      return data is Map && data['unread_count'] is num
          ? (data['unread_count'] as num).toInt()
          : 0;
    } on DioException {
      throw const NotificationsUnavailable();
    }
  }

  Future<void> markRead(String id) => _action(
    () => _dio.put<Object?>('/notifications/${Uri.encodeComponent(id)}/read'),
  );

  Future<void> markAllRead() =>
      _action(() => _dio.put<Object?>('/notifications/read-all'));

  Future<void> delete(String id) => _action(
    () => _dio.delete<Object?>('/notifications/${Uri.encodeComponent(id)}'),
  );

  Future<void> clearAll() =>
      _action(() => _dio.delete<Object?>('/notifications'));

  Future<void> _action(Future<Response<Object?>> Function() action) async {
    try {
      await action();
    } on DioException {
      throw const NotificationsUnavailable();
    }
  }
}
