import 'dart:typed_data';

class LocalAppVersion {
  const LocalAppVersion({
    required this.versionName,
    required this.versionCode,
    required this.platform,
  });

  final String versionName;
  final int versionCode;
  final String platform;

  String get label => versionName.isEmpty ? 'Unknown' : versionName;
}

class AppUpdateFailure implements Exception {
  const AppUpdateFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

typedef DownloadProgress = void Function(int received, int total);

class PickedReleaseFile {
  const PickedReleaseFile({
    required this.name,
    this.path,
    this.bytes,
  });

  final String name;
  final String? path;
  final Uint8List? bytes;
}
