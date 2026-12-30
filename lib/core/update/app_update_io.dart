import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import 'app_update_models.dart';

const _channel = MethodChannel('ke.co.ispilo.lite/app_update');

Future<LocalAppVersion> readLocalAppVersionImpl() async {
  if (!Platform.isAndroid) {
    return const LocalAppVersion(
      versionName: '0.1.0',
      versionCode: 1,
      platform: 'desktop',
    );
  }
  try {
    final data = await _channel.invokeMapMethod<String, Object?>('getVersion');
    final name = data?['versionName'] as String? ?? '0.1.0';
    final code = (data?['versionCode'] as num?)?.toInt() ?? 1;
    return LocalAppVersion(
      versionName: name,
      versionCode: code,
      platform: 'android',
    );
  } on PlatformException {
    return const LocalAppVersion(
      versionName: '0.1.0',
      versionCode: 1,
      platform: 'android',
    );
  }
}

Future<String> downloadAndInstallAppImpl({
  required String url,
  required String versionName,
  DownloadProgress? onProgress,
}) async {
  if (!Platform.isAndroid) {
    throw const AppUpdateFailure('In-app updates are available on Android.');
  }
  final cacheDir = await _channel.invokeMethod<String>('getCacheDir');
  if (cacheDir == null || cacheDir.isEmpty) {
    throw const AppUpdateFailure('Could not prepare storage for the update.');
  }
  final safeVersion = versionName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '-');
  final directory = Directory('$cacheDir/updates');
  if (!await directory.exists()) {
    await directory.create(recursive: true);
  }
  final path = '${directory.path}/ispilo-$safeVersion.apk';
  final target = File(path);
  if (await target.exists()) {
    await target.delete();
  }
  final dio = Dio(
    BaseOptions(
      followRedirects: true,
      receiveTimeout: const Duration(minutes: 15),
      connectTimeout: const Duration(seconds: 30),
    ),
  );
  try {
    await dio.download(
      url,
      path,
      deleteOnError: true,
      onReceiveProgress: (received, total) => onProgress?.call(received, total),
    );
  } on DioException {
    throw const AppUpdateFailure(
      'The update could not be downloaded. Check your connection and try again.',
    );
  }
  if (!await target.exists() || await target.length() == 0) {
    throw const AppUpdateFailure('The downloaded update file is empty.');
  }
  try {
    await _channel.invokeMethod<void>('installApk', {'path': path});
  } on PlatformException catch (error) {
    throw AppUpdateFailure(
      error.message?.trim().isNotEmpty == true
          ? error.message!.trim()
          : 'Allow Ispilo to install unknown apps, then try again.',
    );
  }
  return path;
}

Future<PickedReleaseFile?> pickReleaseFileImpl() async {
  if (!Platform.isAndroid) return null;
  try {
    final path = await _channel.invokeMethod<String>('pickApk');
    if (path == null || path.trim().isEmpty) return null;
    final name = path.split(RegExp(r'[\\/]')).last;
    return PickedReleaseFile(name: name, path: path);
  } on PlatformException catch (error) {
    throw AppUpdateFailure(error.message ?? 'Could not open the file picker.');
  }
}

Future<void> openAppDownloadImpl(String url) async {
  throw const AppUpdateFailure('Open the download link in a browser.');
}
