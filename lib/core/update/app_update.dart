import 'app_update_stub.dart'
    if (dart.library.io) 'app_update_io.dart'
    if (dart.library.js_interop) 'app_update_web.dart';

import 'app_update_models.dart';

Future<LocalAppVersion> readLocalAppVersion() => readLocalAppVersionImpl();

Future<String> downloadAndInstallApp({
  required String url,
  required String versionName,
  DownloadProgress? onProgress,
}) => downloadAndInstallAppImpl(
  url: url,
  versionName: versionName,
  onProgress: onProgress,
);

Future<PickedReleaseFile?> pickReleaseFile() => pickReleaseFileImpl();

Future<void> openAppDownload(String url) => openAppDownloadImpl(url);
