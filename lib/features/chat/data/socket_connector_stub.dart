import 'package:web_socket_channel/web_socket_channel.dart';

WebSocketChannel connectAuthenticatedSocket(Uri uri, String _) {
  // Authentication is carried by the short-lived, single-use ticket already
  // embedded in the URI. Long-lived access tokens are never put in the URL.
  return WebSocketChannel.connect(uri);
}
