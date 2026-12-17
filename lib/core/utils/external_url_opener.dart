import 'external_url_opener_stub.dart'
    if (dart.library.js_interop) 'external_url_opener_web.dart'
    if (dart.library.io) 'external_url_opener_io.dart' as impl;

/// Opens an external HTTPS share URL (WhatsApp, Telegram, X, Instagram) in a
/// new browser tab on Web or via the native OS handler on mobile/desktop.
/// Returns `true` if a native/browser launcher was invoked.
Future<bool> openExternalShareUrl(String url) => impl.openExternalUrlImpl(url);
