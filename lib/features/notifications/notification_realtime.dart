import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/config/api_config.dart';
import '../chat/data/realtime_ticket.dart';
import '../chat/data/socket_connector.dart';
import 'data/notification_repository.dart';

class NotificationRealtime with WidgetsBindingObserver {
  NotificationRealtime(this._dio) {
    WidgetsBinding.instance.addObserver(this);
  }

  final Dio _dio;
  final _items = StreamController<AppNotification>.broadcast();
  final RealtimeBackoff _backoff = RealtimeBackoff();
  WebSocketChannel? _channel;
  StreamSubscription<Object?>? _subscription;
  Timer? _reconnect;
  bool _connecting = false;
  bool _closed = false;
  bool _paused = false;

  Stream<AppNotification> get items => _items.stream;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_closed) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _paused = true;
      _reconnect?.cancel();
    } else if (state == AppLifecycleState.resumed && _paused) {
      _paused = false;
      if (_channel == null && !_connecting) {
        _backoff.reset();
        unawaited(connect());
      }
    }
  }

  Future<void> connect() async {
    if (_closed || _paused || _channel != null || _connecting) return;
    _connecting = true;
    try {
      final ticketResult = await requestRealtimeTicketResult(
        _dio,
        scope: 'notifications',
      );
      if (_closed || _paused) return;
      if (ticketResult.unauthorized) return;
      final ticket = ticketResult.ticket;
      if (ticket == null) {
        _scheduleReconnect();
        return;
      }
      final channel = connectAuthenticatedSocket(
        ApiConfig.websocketUri('/notifications/socket')
            .replace(queryParameters: {'ticket': ticket}),
        ticket,
      );
      _channel = channel;
      _subscription = channel.stream.listen(
        (raw) {
          _backoff.reset();
          try {
            final decoded = jsonDecode(raw.toString());
            if (decoded is Map && decoded['id'] != null) {
              _items.add(
                AppNotification.fromJson(Map<String, dynamic>.from(decoded)),
              );
            }
          } on Object {
            // Ignore keep-alives; REST polling remains authoritative.
          }
        },
        onError: (_) => _disconnected(),
        onDone: _onDone,
        cancelOnError: true,
      );
    } on Object {
      _disconnected();
    } finally {
      _connecting = false;
    }
  }

  void _onDone() {
    final code = _channel?.closeCode;
    if (code == 1008 || code == 4401) {
      _subscription?.cancel();
      _subscription = null;
      _channel = null;
      return;
    }
    _disconnected();
  }

  void _disconnected() {
    _subscription?.cancel();
    _subscription = null;
    _channel = null;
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
    await _channel?.sink.close();
    await _items.close();
  }
}
