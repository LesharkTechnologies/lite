import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

WebSocketChannel connectAuthenticatedSocket(Uri uri, String _) {
  return IOWebSocketChannel.connect(
    uri,
    connectTimeout: const Duration(seconds: 8),
    pingInterval: const Duration(seconds: 20),
  );
}
