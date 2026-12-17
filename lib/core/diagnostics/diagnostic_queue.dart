import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../security/log_redactor.dart';

/// Minimal local diagnostic record. It intentionally excludes query strings,
/// response bodies, request bodies, headers, identities, and raw error text.
class DiagnosticEvent {
  const DiagnosticEvent({
    required this.occurredAt,
    required this.kind,
    required this.method,
    required this.route,
    required this.requestId,
    this.statusCode,
  });

  final DateTime occurredAt;
  final String kind;
  final String method;
  final String route;
  final String? requestId;
  final int? statusCode;

  Map<String, Object?> toJson() => {
    'occurred_at': occurredAt.toUtc().toIso8601String(),
    'kind': kind,
    'method': method,
    'route': route,
    'request_id': requestId,
    'status_code': statusCode,
  };

  factory DiagnosticEvent.fromJson(Map<String, dynamic> json) {
    return DiagnosticEvent(
      occurredAt:
          DateTime.tryParse(json['occurred_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      kind: json['kind'] is String ? json['kind'] as String : 'request_failed',
      method: json['method'] is String ? json['method'] as String : 'GET',
      route: json['route'] is String ? json['route'] as String : '/',
      requestId: json['request_id'] is String
          ? json['request_id'] as String
          : null,
      statusCode: json['status_code'] is num
          ? (json['status_code'] as num).toInt()
          : null,
    );
  }
}

/// A bounded queue for sanitized events. R2 delivery must be implemented only
/// through an existing API-issued signed destination; no bucket credentials or
/// guessed upload endpoints belong in Flutter.
class DiagnosticQueue {
  DiagnosticQueue(this._preferences);

  static const _storageKey = 'diagnostics.pending.v1';
  static const _maxEvents = 60;
  static const _maxAge = Duration(days: 7);

  final SharedPreferences _preferences;

  Future<void> recordNetworkFailure(DioException error) async {
    try {
      final status = error.response?.statusCode;
      final isTransportFailure = error.response == null;
      if (!isTransportFailure && (status == null || status < 500)) return;

      final current = await readPending();
      final event = DiagnosticEvent(
        occurredAt: DateTime.now().toUtc(),
        kind: isTransportFailure ? 'network_unavailable' : 'server_unavailable',
        method: error.requestOptions.method.toUpperCase(),
        route: _routeTemplate(error.requestOptions.uri.path),
        requestId: _safeRequestId(
          error.requestOptions.headers['X-Request-Id']?.toString(),
        ),
        statusCode: status,
      );
      final next = <DiagnosticEvent>[
        ...current.where(
          (item) => DateTime.now().difference(item.occurredAt) < _maxAge,
        ),
        event,
      ];
      final bounded = next.length <= _maxEvents
          ? next
          : next.sublist(next.length - _maxEvents);
      await _preferences.setString(
        _storageKey,
        jsonEncode(bounded.map((item) => item.toJson()).toList()),
      );
    } on Object {
      // Diagnostics must never turn a user request into a second failure.
    }
  }

  Future<List<DiagnosticEvent>> readPending() async {
    final raw = _preferences.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final cutoff = DateTime.now().toUtc().subtract(_maxAge);
      return decoded
          .whereType<Map>()
          .map(
            (item) => DiagnosticEvent.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((item) => item.occurredAt.isAfter(cutoff))
          .toList(growable: false);
    } on Object {
      return const [];
    }
  }

  Future<void> clearPending() => _preferences.remove(_storageKey);

  static String _routeTemplate(String path) =>
      LogRedactor.path(Uri.parse(path));

  static String? _safeRequestId(String? value) {
    if (value == null || value.length > 64) return null;
    return RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(value) ? value : null;
  }
}
