import 'dart:io';

import 'package:flutter/services.dart';

const _channel = MethodChannel('ke.co.ispilo.lite/external_url');

Future<bool> openExternalUrlImpl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
    return false;
  }
  try {
    final launched = await _channel.invokeMethod<bool>('openUrl', {
      'url': uri.toString(),
    });
    if (launched == true) return true;
  } on MissingPluginException {
    // Fall through to desktop/clipboard fallback.
  } on PlatformException {
    // Fall through.
  }

  if (Platform.isWindows) {
    try {
      await Process.start('cmd', ['/c', 'start', '', uri.toString()]);
      return true;
    } catch (_) {}
  } else if (Platform.isMacOS) {
    try {
      await Process.start('open', [uri.toString()]);
      return true;
    } catch (_) {}
  } else if (Platform.isLinux) {
    try {
      await Process.start('xdg-open', [uri.toString()]);
      return true;
    } catch (_) {}
  }
  return false;
}
