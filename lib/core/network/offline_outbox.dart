import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

const _kOutboxStorageKey = 'ispilo_offline_outbox_v1';
const _kMaxOutboxItems = 50;
const _kMaxAttempts = 5;

class OfflineOutboxItem {
  const OfflineOutboxItem({
    required this.id,
    required this.method,
    required this.path,
    required this.idempotencyKey,
    required this.label,
    required this.createdAtIso,
    this.data,
    this.attempts = 0,
  });

  final String id;
  final String method;
  final String path;
  final String idempotencyKey;
  final String label;
  final String createdAtIso;
  final Object? data;
  final int attempts;

  OfflineOutboxItem copyWith({int? attempts}) => OfflineOutboxItem(
    id: id,
    method: method,
    path: path,
    idempotencyKey: idempotencyKey,
    label: label,
    createdAtIso: createdAtIso,
    data: data,
    attempts: attempts ?? this.attempts,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'method': method,
    'path': path,
    'idempotency_key': idempotencyKey,
    'label': label,
    'created_at': createdAtIso,
    'data': data,
    'attempts': attempts,
  };

  factory OfflineOutboxItem.fromJson(Map<String, dynamic> map) {
    return OfflineOutboxItem(
      id: map['id']?.toString() ?? const Uuid().v4(),
      method: map['method']?.toString() ?? 'POST',
      path: map['path']?.toString() ?? '',
      idempotencyKey:
          map['idempotency_key']?.toString() ?? const Uuid().v4(),
      label: map['label']?.toString() ?? 'Pending action',
      createdAtIso:
          map['created_at']?.toString() ?? DateTime.now().toIso8601String(),
      data: map['data'],
      attempts: (map['attempts'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Persistent offline outbox that queues chat messages and form submissions
/// when the device loses signal and replays them automatically once online.
abstract final class OfflineOutboxService {
  static bool _flushing = false;
  static void Function(int count)? _onCountChanged;

  static void attachListener(void Function(int count) onCountChanged) {
    _onCountChanged = onCountChanged;
  }

  /// Returns true if a failed request should be queued for automatic retry.
  static bool isQueueable(RequestOptions options) {
    if (options.extra['skip_offline_outbox'] == true) return false;
    final method = options.method.toUpperCase();
    if (method != 'POST' && method != 'PUT' && method != 'PATCH') {
      return false;
    }
    // Never queue multipart file uploads or auth/token calls.
    if (options.data is FormData) return false;
    final path = options.path.toLowerCase();
    if (path.contains('/auth/') ||
        path.contains('/login') ||
        path.contains('/register') ||
        path.contains('/socket-ticket')) {
      return false;
    }
    if (options.extra['queue_offline'] == true) return true;

    return path.contains('/messages') ||
        path.contains('/support/messages') ||
        path.contains('/requests') ||
        path.contains('/installations') ||
        path.contains('/briefings') ||
        path.contains('/social/posts') ||
        path.contains('/comments') ||
        path.contains('/stack/questions') ||
        path.contains('/answers');
  }

  static String _labelForPath(String path) {
    final p = path.toLowerCase();
    if (p.contains('/messages')) return 'Chat message';
    if (p.contains('/requests') || p.contains('/installations')) {
      return 'Service request';
    }
    if (p.contains('/briefings')) return 'ISP briefing';
    if (p.contains('/social/posts')) return 'Social post';
    if (p.contains('/stack/')) return 'Stack post';
    return 'Queued submission';
  }

  static Future<List<OfflineOutboxItem>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kOutboxStorageKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => OfflineOutboxItem.fromJson(Map<String, dynamic>.from(e)))
            .where((item) => item.path.isNotEmpty)
            .toList(growable: false);
      }
    } catch (_) {}
    return const [];
  }

  static Future<void> _saveAll(List<OfflineOutboxItem> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final trimmed = items.length > _kMaxOutboxItems
          ? items.sublist(items.length - _kMaxOutboxItems)
          : items;
      await prefs.setString(
        _kOutboxStorageKey,
        jsonEncode(trimmed.map((e) => e.toJson()).toList(growable: false)),
      );
      _onCountChanged?.call(trimmed.length);
    } catch (_) {}
  }

  static Future<int> pendingCount() async {
    final items = await loadAll();
    return items.length;
  }

  static Future<OfflineOutboxItem> enqueue(RequestOptions options) async {
    final items = (await loadAll()).toList();
    final key =
        options.headers['Idempotency-Key']?.toString().trim().isNotEmpty == true
        ? options.headers['Idempotency-Key'].toString().trim()
        : const Uuid().v4();
    // Deduplicate by idempotency key.
    final existing = items.where((e) => e.idempotencyKey == key).firstOrNull;
    if (existing != null) {
      _onCountChanged?.call(items.length);
      return existing;
    }

    final item = OfflineOutboxItem(
      id: const Uuid().v4(),
      method: options.method.toUpperCase(),
      path: options.path,
      idempotencyKey: key,
      label: _labelForPath(options.path),
      createdAtIso: DateTime.now().toIso8601String(),
      data: options.data,
    );
    items.add(item);
    await _saveAll(items);
    return item;
  }

  /// Replays queued mutations in FIFO order. Returns how many items succeeded.
  static Future<int> flush(Dio dio) async {
    if (_flushing) return 0;
    _flushing = true;
    var sent = 0;
    try {
      final items = (await loadAll()).toList();
      if (items.isEmpty) {
        _onCountChanged?.call(0);
        return 0;
      }
      final remaining = <OfflineOutboxItem>[];
      var stoppedOnOffline = false;

      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        if (stoppedOnOffline) {
          remaining.add(item);
          continue;
        }
        try {
          await dio.request<Object?>(
            item.path,
            data: item.data,
            options: Options(
              method: item.method,
              headers: {'Idempotency-Key': item.idempotencyKey},
              extra: const {'skip_offline_outbox': true},
            ),
          );
          sent++;
        } on DioException catch (e) {
          final status = e.response?.statusCode ?? 0;
          final isOfflineErr =
              e.type == DioExceptionType.connectionError ||
              e.type == DioExceptionType.connectionTimeout ||
              e.type == DioExceptionType.sendTimeout ||
              e.type == DioExceptionType.receiveTimeout;
          if (isOfflineErr) {
            stoppedOnOffline = true;
            remaining.add(item);
          } else if (status >= 400 && status < 500 && status != 408 && status != 429) {
            // Permanent client error: drop so it doesn't poison the queue.
          } else if (item.attempts + 1 < _kMaxAttempts) {
            remaining.add(item.copyWith(attempts: item.attempts + 1));
          }
        } catch (_) {
          if (item.attempts + 1 < _kMaxAttempts) {
            remaining.add(item.copyWith(attempts: item.attempts + 1));
          }
        }
      }

      await _saveAll(remaining);
      return sent;
    } finally {
      _flushing = false;
    }
  }
}
