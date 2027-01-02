import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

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

Future<PickedReleaseFile?> pickReleaseFileImpl() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.apk,.ipa,.zip';
  final completer = Completer<PickedReleaseFile?>();
  input.onChange.listen((_) {
    if (completer.isCompleted) return;
    final files = input.files;
    if (files == null || files.length == 0) {
      completer.complete(null);
      return;
    }
    final file = files.item(0);
    if (file == null) {
      completer.complete(null);
      return;
    }
    final reader = web.FileReader();
    reader.onLoadEnd.listen((_) {
      if (completer.isCompleted) return;
      final result = reader.result;
      if (result == null) {
        completer.complete(null);
        return;
      }
      final buffer = (result as JSArrayBuffer).toDart;
      completer.complete(
        PickedReleaseFile(
          name: file.name,
          bytes: Uint8List.view(buffer),
        ),
      );
    });
    const web.EventStreamProvider<web.ProgressEvent>(
      'error',
    ).forTarget(reader).listen((_) {
      if (!completer.isCompleted) {
        completer.completeError(
          const AppUpdateFailure('Could not read the selected release file.'),
        );
      }
    });
    reader.readAsArrayBuffer(file);
  });
  input.click();
  return completer.future;
}

Future<void> openAppDownloadImpl(String url) async {
  _windowOpen(url, '_blank');
}
