import 'dart:js_interop';

@JS('window.open')
external void _windowOpen(String url, String target);

Future<bool> openExternalUrlImpl(String url) async {
  try {
    _windowOpen(url, '_blank');
    return true;
  } catch (_) {
    return false;
  }
}
