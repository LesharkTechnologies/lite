import 'dart:collection';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../network/media_url_policy.dart';
import 'media_local_store.dart';

final MediaLocalStore storeInstance = _WebMediaLocalStore();

class _WebMediaLocalStore implements MediaLocalStore {
  static const int _maxEphemeralMemBytes = 32 * 1024 * 1024;
  static const int _maxChatMemBytes = 48 * 1024 * 1024;

  static const int _maxUnplayableEntries = 200;
  static const Duration _unplayableCooldown = Duration(minutes: 15);

  final LinkedHashMap<String, Uint8List> _ephemeral = LinkedHashMap();
  final LinkedHashMap<String, Uint8List> _chat = LinkedHashMap();
  final LinkedHashMap<String, DateTime> _unplayableUntil = LinkedHashMap();
  int _ephemeralBytes = 0;
  int _chatBytes = 0;

  String _key(String canonicalUrl) {
    final parsed = MediaUrlPolicy.parse(canonicalUrl);
    return parsed?.objectKey ?? canonicalUrl;
  }

  @override
  Future<String?> getLocalFilePath(
    String canonicalUrl, {
    required MediaStorageTier tier,
  }) async => null;

  @override
  Future<Uint8List?> getCachedBytes(
    String canonicalUrl, {
    required MediaStorageTier tier,
  }) async {
    final key = _key(canonicalUrl);
    final map = tier == MediaStorageTier.permanentChat ? _chat : _ephemeral;
    final found = map.remove(key);
    if (found != null) map[key] = found;
    return found;
  }

  @override
  Future<void> saveBytes(
    String canonicalUrl,
    Uint8List bytes, {
    required MediaStorageTier tier,
  }) async {
    if (bytes.isEmpty || bytes.length > 8 * 1024 * 1024) return;
    final key = _key(canonicalUrl);
    if (tier == MediaStorageTier.permanentChat) {
      final old = _chat.remove(key);
      if (old != null) _chatBytes -= old.length;
      _chat[key] = bytes;
      _chatBytes += bytes.length;
      while (_chatBytes > _maxChatMemBytes && _chat.isNotEmpty) {
        final removed = _chat.remove(_chat.keys.first);
        if (removed != null) _chatBytes -= removed.length;
      }
    } else {
      final old = _ephemeral.remove(key);
      if (old != null) _ephemeralBytes -= old.length;
      _ephemeral[key] = bytes;
      _ephemeralBytes += bytes.length;
      while (_ephemeralBytes > _maxEphemeralMemBytes && _ephemeral.isNotEmpty) {
        final removed = _ephemeral.remove(_ephemeral.keys.first);
        if (removed != null) _ephemeralBytes -= removed.length;
      }
    }
  }

  @override
  Future<String?> downloadToFile(
    String canonicalUrl,
    Uri resolvedUri, {
    required MediaStorageTier tier,
    void Function(MediaTransferProgress progress)? onProgress,
    CancelToken? cancelToken,
    Dio? dio,
  }) async => null;

  @override
  Future<void> invalidate(
    String canonicalUrl, {
    MediaStorageTier? tier,
    bool markUnplayable = false,
  }) async {
    final key = _key(canonicalUrl);
    if (markUnplayable) {
      _unplayableUntil.remove(key);
      _unplayableUntil[key] = DateTime.now().toUtc().add(_unplayableCooldown);
      while (_unplayableUntil.length > _maxUnplayableEntries) {
        _unplayableUntil.remove(_unplayableUntil.keys.first);
      }
    }
    if (tier == null || tier == MediaStorageTier.ephemeralCache) {
      final removed = _ephemeral.remove(key);
      if (removed != null) _ephemeralBytes -= removed.length;
    }
    if (tier == null || tier == MediaStorageTier.permanentChat) {
      final removed = _chat.remove(key);
      if (removed != null) _chatBytes -= removed.length;
    }
  }

  @override
  bool isMarkedUnplayable(String canonicalUrl) {
    final key = _key(canonicalUrl);
    final until = _unplayableUntil[key];
    if (until == null) return false;
    if (!until.isAfter(DateTime.now().toUtc())) {
      _unplayableUntil.remove(key);
      return false;
    }
    return true;
  }

  @override
  Future<void> clearEphemeralCache() async {
    _ephemeral.clear();
    _ephemeralBytes = 0;
    _unplayableUntil.clear();
  }
}
