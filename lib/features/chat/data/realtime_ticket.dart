import 'dart:math';

import 'package:dio/dio.dart';

class RealtimeTicketResult {
  const RealtimeTicketResult({this.ticket, this.unauthorized = false});

  final String? ticket;
  final bool unauthorized;
}

/// Requests a single-use 60-second WebSocket ticket.
///
/// When [scope] is supplied (`chat`, `social_chat`, `notifications`, `support`),
/// it is sent in the JSON body as documented by the vNext API.
Future<RealtimeTicketResult> requestRealtimeTicketResult(
  Dio dio, {
  String? scope,
}) async {
  try {
    final response = await dio.post<Object?>(
      '/realtime/socket-ticket',
      data: scope != null && scope.isNotEmpty ? {'scope': scope} : null,
    );
    final raw = response.data;
    final data = raw is Map ? raw['data'] : null;
    final ticket = data is Map ? data['ticket']?.toString().trim() : null;
    return RealtimeTicketResult(
      ticket: ticket == null || ticket.isEmpty ? null : ticket,
    );
  } on DioException catch (error) {
    final status = error.response?.statusCode;
    return RealtimeTicketResult(
      unauthorized: status == 401 || status == 403,
    );
  }
}

Future<String?> requestRealtimeTicket(Dio dio, {String? scope}) async {
  final result = await requestRealtimeTicketResult(dio, scope: scope);
  return result.ticket;
}

/// Shared bounded exponential backoff with jitter (`2s -> 4s -> 8s -> 16s -> 30s`).
class RealtimeBackoff {
  RealtimeBackoff({
    this.baseSeconds = 2,
    this.maxSeconds = 30,
  });

  final int baseSeconds;
  final int maxSeconds;
  final Random _rng = Random();
  int _attempt = 0;

  void reset() => _attempt = 0;

  Duration nextDelay() {
    final exp = baseSeconds * (1 << _attempt.clamp(0, 5));
    final capped = exp > maxSeconds ? maxSeconds : exp;
    final jitterMs = _rng.nextInt(750);
    _attempt = (_attempt + 1).clamp(0, 6);
    return Duration(seconds: capped, milliseconds: jitterMs);
  }
}
