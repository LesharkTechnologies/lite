import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'media_local_store_stub.dart'
    if (dart.library.io) 'media_local_store_io.dart'
    as impl;

enum MediaStorageTier {
  /// Bounded on-device cache for social posts/videos (auto-evicted by LRU).
  ephemeralCache,

  /// Permanent on-device storage for chat/message attachments so they never
  /// reload from R2 once downloaded.
  permanentChat,
}

class MediaTransferProgress {
  const MediaTransferProgress({
    required this.transferredBytes,
    required this.totalBytes,
  });

  final int transferredBytes;
  final int totalBytes;

  double get fraction {
    if (totalBytes <= 0) return 0;
    return (transferredBytes / totalBytes).clamp(0.0, 1.0);
  }

  int get percent => (fraction * 100).round().clamp(0, 100);

  double get transferredMb => transferredBytes / (1024 * 1024);

  double get totalMb => totalBytes > 0 ? totalBytes / (1024 * 1024) : 0;

  double get remainingMb {
    if (totalBytes <= 0) return 0;
    final rem = totalBytes - transferredBytes;
    return rem <= 0 ? 0 : rem / (1024 * 1024);
  }

  String formatLabel({bool isUpload = false}) {
    if (totalBytes <= 0) {
      return transferredBytes > 0
          ? '${transferredMb.toStringAsFixed(1)} MB'
          : (isUpload ? 'Preparing...' : 'Loading...');
    }
    final rem = remainingMb;
    if (rem <= 0.05 && percent >= 99) {
      return isUpload ? '100% • Finalizing...' : '100%';
    }
    return '$percent% • ${rem.toStringAsFixed(1)} MB left';
  }
}

abstract class MediaLocalStore {
  static MediaLocalStore? _debugInstance;

  static MediaLocalStore get instance => _debugInstance ?? impl.storeInstance;

  @visibleForTesting
  static set debugInstance(MediaLocalStore? store) {
    _debugInstance = store;
  }

  Future<String?> getLocalFilePath(
    String canonicalUrl, {
    required MediaStorageTier tier,
  });

  Future<Uint8List?> getCachedBytes(
    String canonicalUrl, {
    required MediaStorageTier tier,
  });

  Future<void> saveBytes(
    String canonicalUrl,
    Uint8List bytes, {
    required MediaStorageTier tier,
  });

  Future<String?> downloadToFile(
    String canonicalUrl,
    Uri resolvedUri, {
    required MediaStorageTier tier,
    void Function(MediaTransferProgress progress)? onProgress,
    CancelToken? cancelToken,
    Dio? dio,
  });

  /// Invalidates and removes a single cached entry (and any partial artifacts)
  /// without clearing unrelated cached files.
  ///
  /// When [markUnplayable] is `true`, automatic background caching for
  /// [canonicalUrl] is temporarily suppressed to avoid repeatedly downloading
  /// an unplayable remote file.
  Future<void> invalidate(
    String canonicalUrl, {
    MediaStorageTier? tier,
    bool markUnplayable = false,
  });

  /// Whether [canonicalUrl] is currently quarantined from automatic local
  /// caching after failing local playback initialization.
  bool isMarkedUnplayable(String canonicalUrl);

  Future<void> clearEphemeralCache();
}
