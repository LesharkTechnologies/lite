import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/config/api_config.dart';
import '../chat/data/realtime_ticket.dart';
import '../chat/data/socket_connector.dart';

/// WebSocket events are hints. REST refetch is authoritative and catches events
/// missed while disconnected or when another API instance handles a write.
class StackAnswerLive with WidgetsBindingObserver {
  StackAnswerLive(this._dio, this.questionID, this.onAnswer) {
    WidgetsBinding.instance.addObserver(this);
  }

  final Dio _dio;
  final String questionID;
  final void Function() onAnswer;
  final RealtimeBackoff _backoff = RealtimeBackoff();
  WebSocketChannel? _socket;
  StreamSubscription<Object?>? _subscription;
  Timer? _reconnect;
  bool _connecting = false;
  bool _closed = false;
  bool _paused = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_closed) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _paused = true;
      _reconnect?.cancel();
    } else if (state == AppLifecycleState.resumed && _paused) {
      _paused = false;
      if (_socket == null && !_connecting) {
        _backoff.reset();
        unawaited(connect());
      }
    }
  }

  Future<void> connect() async {
    if (_closed || _paused || _socket != null || _connecting) return;
    _connecting = true;
    try {
      final ticketResult = await requestRealtimeTicketResult(_dio);
      if (_closed || _paused) return;
      if (ticketResult.unauthorized) return;
      final ticket = ticketResult.ticket;
      if (ticket == null) {
        _scheduleReconnect();
        return;
      }
      final uri = ApiConfig.websocketUri(
        '/stack/questions/${Uri.encodeComponent(questionID)}/answers/socket',
      ).replace(queryParameters: {'ticket': ticket});
      final socket = connectAuthenticatedSocket(uri, ticket);
      _socket = socket;
      _subscription = socket.stream.listen(
        (raw) {
          _backoff.reset();
          try {
            final event = jsonDecode(raw.toString());
            if (event is Map &&
                event['event'] == 'answer_created' &&
                (event['data'] as Map?)?['question_id'] == questionID) {
              onAnswer();
            }
          } on FormatException {
            // Ignore malformed messages; REST still provides the source of truth.
          }
        },
        onDone: _onDone,
        onError: (_) => _disconnected(),
      );
      onAnswer(); // Recover any event between initial REST load and subscription.
    } on Object {
      _disconnected();
    } finally {
      _connecting = false;
    }
  }

  void _onDone() {
    final code = _socket?.closeCode;
    if (code == 1008 || code == 4401) {
      _subscription?.cancel();
      _subscription = null;
      _socket = null;
      return;
    }
    _disconnected();
  }

  void _disconnected() {
    _subscription?.cancel();
    _subscription = null;
    _socket = null;
    if (_closed || _paused) return;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_closed || _paused) return;
    _reconnect?.cancel();
    _reconnect = Timer(_backoff.nextDelay(), connect);
  }

  Future<void> close() async {
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    _reconnect?.cancel();
    await _subscription?.cancel();
    await _socket?.sink.close();
  }
}
