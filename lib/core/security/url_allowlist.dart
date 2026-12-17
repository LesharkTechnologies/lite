/// Hosts the app is allowed to open or load.
///
/// Add a host here only when the product owns it. Never pass a URL from an API
/// response straight to `url_launcher` or a WebView.
abstract final class UrlAllowlist {
  static const Set<String> allowedHosts = {
    'lite.ispilo.co.ke',
    'ispilo.co.ke',
    'www.ispilo.co.ke',
    'quotations.ispilo.co.ke',
    'media.ispilo.co.ke',
  };

  static bool isAllowed(String raw) => parse(raw) != null;

  static Uri? parse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null) return null;
    if (uri.scheme != 'https') return null;
    if (uri.userInfo.isNotEmpty) return null;
    if (uri.host.isEmpty) return null;
    if (uri.hasPort) return null;
    final host = uri.host.toLowerCase();
    return allowedHosts.contains(host) ? uri : null;
  }
}
