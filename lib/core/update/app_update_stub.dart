import 'app_update_models.dart';

Future<LocalAppVersion> readLocalAppVersionImpl() async =>
    const LocalAppVersion(
      versionName: '0.1.0',
      versionCode: 1,
      platform: 'unknown',
    );

Future<String> downloadAndInstallAppImpl({
  required String url,
  required String versionName,
  DownloadProgress? onProgress,
}) async {
  throw const AppUpdateFailure(
    'In-app updates are available on Android. Open the download link instead.',
  );
}

Future<PickedReleaseFile?> pickReleaseFileImpl() async => null;

Future<void> openAppDownloadImpl(String url) async {
  throw const AppUpdateFailure('Open the download link in a browser.');
}
