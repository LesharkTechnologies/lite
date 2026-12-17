import 'package:flutter/foundation.dart';

/// Public runtime configuration. Only `API_BASE_URL` is shipped; secrets stay on
/// the server.
abstract final class ApiConfig {
  static const String _rawBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://lite.ispilo.co.ke/api/v1',
  );

  static const String publicBaseUrl = String.fromEnvironment(
    'PUBLIC_BASE_URL',
    defaultValue: 'https://ispilo.co.ke',
  );

  static String get baseUrl {
    final uri = Uri.tryParse(_rawBaseUrl);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw StateError('API_BASE_URL is not a valid API origin');
    }
    if (uri.scheme == 'https') return _rawBaseUrl;
    if (!kReleaseMode && _isLoopback(uri.host)) return _rawBaseUrl;
    throw StateError('Release builds require an HTTPS API_BASE_URL');
  }

  static String get host => Uri.parse(baseUrl).host;

  static Uri websocketUri(String apiPath) {
    final api = Uri.parse(baseUrl);
    return api.replace(
      scheme: api.scheme == 'https' ? 'wss' : 'ws',
      path: '${api.path}${apiPath.startsWith('/') ? apiPath : '/$apiPath'}',
      query: null,
    );
  }

  static bool _isLoopback(String host) {
    return host == 'localhost' || host == '127.0.0.1' || host == '10.0.2.2';
  }
}
