import 'dart:js_interop';

import 'app_update_models.dart';

@JS('window.open')
external void _windowOpen(String url, String target);

Future<LocalAppVersion> readLocalAppVersionImpl() async => LocalAppVersion(
  versionName: const String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '0.1.0',
  ),
  versionCode: const int.fromEnvironment('APP_VERSION_CODE', defaultValue: 1),
  platform: 'web',
);

Future<String> downloadAndInstallAppImpl({
  required String url,
  required String versionName,
  DownloadProgress? onProgress,
}) async {
  _windowOpen(url, '_blank');
  return url;
}

Future<String?> pickReleaseFileImpl() async => null;

Future<void> openAppDownloadImpl(String url) async {
  _windowOpen(url, '_blank');
}
