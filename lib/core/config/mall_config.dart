import 'package:flutter/foundation.dart';

/// Feature gate and endpoint configuration for the embedded ISPilo Mall module.
///
/// Public product, shop, and story discovery is enabled by default so guests
/// and signed-in customers can browse the Mall. Disable explicitly during a
/// build with `--dart-define=ENABLE_MALL=false`; optionally set
/// `--dart-define=MALL_API_BASE_URL=https://mall.ispilo.co.ke/api/v1`.
abstract final class MallConfig {
  static const bool enabled = bool.fromEnvironment(
    'ENABLE_MALL',
    defaultValue: true,
  );

  static const String _rawBaseUrl = String.fromEnvironment(
    'MALL_API_BASE_URL',
    defaultValue: 'https://mall.ispilo.co.ke/api/v1',
  );

  static String get baseUrl {
    final uri = Uri.tryParse(_rawBaseUrl);
    if (uri == null ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw StateError('MALL_API_BASE_URL is not a valid API origin');
    }
    if (uri.scheme == 'https') return _rawBaseUrl;
    if (!kReleaseMode && _isLoopback(uri.host)) return _rawBaseUrl;
    throw StateError('Release builds require an HTTPS MALL_API_BASE_URL');
  }

  static bool _isLoopback(String host) {
    return host == 'localhost' || host == '127.0.0.1' || host == '10.0.2.2';
  }
}
