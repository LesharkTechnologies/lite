import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../core/config/api_config.dart';
import 'realtime_ticket.dart';
import 'socket_connector.dart';

enum ChatSocketStatus { connecting, connected, reconnecting, disconnected }

class ChatRealtimeEvent {
  const ChatRealtimeEvent(this.type, this.data);
  final String type;
  final Map<String, dynamic> data;
}

/// Returns true when a realtime event was echoed back from the signed-in user.
///
/// Realtime topics broadcast to both participants, so typing indicators must
/// ignore events whose `user_id` matches the local user.
bool isRealtimeEventFromCurrentUser(
  Map<String, dynamic> data,
  String currentUserId,
) {
  final actorId = '${data['user_id'] ?? ''}'.trim();
  final me = currentUserId.trim();
  return actorId.isNotEmpty && me.isNotEmpty && actorId == me;
}

class _BaseRealtimeSocket with WidgetsBindingObserver {
  _BaseRealtimeSocket(this._dio, this._socketPath, {this.scope}) {
    WidgetsBinding.instance.addObserver(this);
  }

  final Dio _dio;
  final String _socketPath;
  final String? scope;
  final _events = StreamController<ChatRealtimeEvent>.broadcast();
  final ValueNotifier<ChatSocketStatus> status = ValueNotifier(
    ChatSocketStatus.disconnected,
  );
  final RealtimeBackoff _backoff = RealtimeBackoff();

  WebSocketChannel? _channel;
  StreamSubscription<Object?>? _subscription;
  Timer? _reconnect;
  Timer? _pingTimer;
  bool _connecting = false;
  bool _closed = false;
  bool _paused = false;

  Stream<ChatRealtimeEvent> get events => _events.stream;
  bool get isConnected => status.value == ChatSocketStatus.connected;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_closed) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _paused = true;
      _reconnect?.cancel();
      _pingTimer?.cancel();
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
    status.value = status.value == ChatSocketStatus.reconnecting
        ? ChatSocketStatus.reconnecting
        : ChatSocketStatus.connecting;
    try {
      final ticketResult = await requestRealtimeTicketResult(
        _dio,
        scope: scope,
      );
      if (_closed || _paused) return;
      if (ticketResult.unauthorized) {
        // Session was revoked or expired; stop reconnecting instead of hammering 401s.
        status.value = ChatSocketStatus.disconnected;
        return;
      }
      final ticket = ticketResult.ticket;
      if (ticket == null) {
        _scheduleReconnect();
        return;
      }
      final uri = ApiConfig.websocketUri(_socketPath)
          .replace(queryParameters: {'ticket': ticket});
      final channel = connectAuthenticatedSocket(uri, ticket);
      _channel = channel;
      _subscription = channel.stream.listen(
        _onData,
        onError: (_) => _disconnected(),
        onDone: _onDone,
        cancelOnError: true,
      );
      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(
        const Duration(seconds: 25),
        (_) => sendRaw({'type': 'ping'}),
      );
    } on Object {
      _disconnected();
    } finally {
      _connecting = false;
    }
  }

  @protected
  void sendRaw(Map<String, Object?> payload) {
    try {
      _channel?.sink.add(jsonEncode(payload));
    } on Object {
      // Ephemeral socket writes must never disrupt persisted REST messaging.
    }
  }

  void _onData(Object? raw) {
    try {
      final decoded = jsonDecode(raw.toString());
      if (decoded is! Map) return;
      final type = decoded['event']?.toString() ?? '';
      final data = decoded['data'] is Map
          ? Map<String, dynamic>.from(decoded['data'] as Map)
          : <String, dynamic>{};
      if (type == 'connected') {
        _backoff.reset();
        status.value = ChatSocketStatus.connected;
      } else if (type == 'ping') {
        sendRaw({'type': 'pong'});
      }
      if (type.isNotEmpty) _events.add(ChatRealtimeEvent(type, data));
    } on Object {
      // Ignore malformed live events; the next REST sync is authoritative.
    }
  }

  void _onDone() {
    final code = _channel?.closeCode;
    if (code == 1008 || code == 4401) {
      // Policy violation / revoked session — do not reconnect blindly.
      _pingTimer?.cancel();
      _pingTimer = null;
      _subscription?.cancel();
      _subscription = null;
      _channel = null;
      status.value = ChatSocketStatus.disconnected;
      return;
    }
    _disconnected();
  }

  void _disconnected() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _subscription?.cancel();
    _subscription = null;
    _channel = null;
    if (_closed || _paused) {
      status.value = ChatSocketStatus.disconnected;
      return;
    }
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_closed || _paused) return;
    status.value = ChatSocketStatus.reconnecting;
    _reconnect?.cancel();
    _reconnect = Timer(_backoff.nextDelay(), connect);
  }

  Future<void> close() async {
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    status.value = ChatSocketStatus.disconnected;
    _reconnect?.cancel();
    _pingTimer?.cancel();
    await _subscription?.cancel();
    await _channel?.sink.close();
    await _events.close();
    status.dispose();
  }
}

class ChatRealtime extends _BaseRealtimeSocket {
  ChatRealtime(Dio dio, String jobId)
    : super(
        dio,
        '/jobs/${Uri.encodeComponent(jobId)}/messages/socket',
        scope: 'chat',
      );

  void sendTyping(bool typing) {
    sendRaw({'type': typing ? 'typing' : 'stopped_typing'});
  }

  void sendRecording(bool recording) {
    sendRaw({'type': recording ? 'recording' : 'stopped_recording'});
  }

  void sendMarkRead() {
    sendRaw({'type': 'mark_read'});
  }
}

class SocialChatRealtime extends _BaseRealtimeSocket {
  SocialChatRealtime(Dio dio, String conversationId)
    : super(
        dio,
        '/social/conversations/${Uri.encodeComponent(conversationId)}/socket',
        scope: 'social_chat',
      );

  void sendTyping(bool typing) {
    sendRaw({'type': typing ? 'typing' : 'stopped_typing'});
  }
}

class UserChatRealtime extends _BaseRealtimeSocket {
  UserChatRealtime(Dio dio) : super(dio, '/chat/socket', scope: 'chat');
}

class SupportChatRealtime extends _BaseRealtimeSocket {
  SupportChatRealtime(Dio dio, String threadId)
    : super(
        dio,
        '/support/chat/${Uri.encodeComponent(threadId)}/socket',
        scope: 'support',
      );

  void sendTyping(bool typing) {
    sendRaw({'type': typing ? 'typing' : 'stopped_typing'});
  }

  void sendMarkRead() {
    sendRaw({'type': 'mark_read'});
  }
}

class ChatRoomRealtime extends _BaseRealtimeSocket {
  ChatRoomRealtime(Dio dio, String roomId)
    : super(
        dio,
        '/rooms/${Uri.encodeComponent(roomId)}/socket',
        scope: 'chat',
      );

  void sendTyping(bool typing) {
    sendRaw({'type': typing ? 'typing' : 'stopped_typing'});
  }

  void sendMarkRead() {
    sendRaw({'type': 'mark_read'});
  }
}
