import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../network/media_url_policy.dart';
import 'media_local_store.dart';

final MediaLocalStore storeInstance = _IoMediaLocalStore();

class _IoMediaLocalStore implements MediaLocalStore {
  static const int _maxEphemeralBytes = 250 * 1024 * 1024; // 250 MB
  static const int _maxMemoryImageBytes = 24 * 1024 * 1024; // 24 MB

  final Dio _dio = Dio(
    BaseOptions(
      followRedirects: false,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(minutes: 3),
    ),
  );

  final Map<String, Future<String?>> _inFlightDownloads = {};
  final LinkedHashMap<String, Uint8List> _memCache = LinkedHashMap();
  int _memBytes = 0;

  String _cacheKey(String canonicalUrl) {
    final parsed = MediaUrlPolicy.parse(canonicalUrl);
    final identity = parsed?.objectKey ?? canonicalUrl;
    var hash = 0xcbf29ce484222325;
    for (final code in identity.codeUnits) {
      hash ^= code;
      hash = (hash * 0x100000001b3) & 0x7fffffffffffffff;
    }
    final hex = hash.toRadixString(16).padLeft(16, '0');
    final ext = _safeExt(identity);
    return '$hex$ext';
  }

  String _safeExt(String pathOrUrl) {
    final lower = pathOrUrl.split('?').first.toLowerCase();
    for (final ext in const [
      '.mp4',
      '.mov',
      '.webm',
      '.m4v',
      '.jpg',
      '.jpeg',
      '.png',
      '.webp',
      '.pdf',
      '.m4a',
      '.aac',
      '.mp3',
    ]) {
      if (lower.endsWith(ext)) return ext;
    }
    return '.bin';
  }

  Future<Directory> _dirFor(MediaStorageTier tier) async {
    final base = tier == MediaStorageTier.permanentChat
        ? await getApplicationDocumentsDirectory()
        : await getTemporaryDirectory();
    final folder = tier == MediaStorageTier.permanentChat
        ? 'ispilo_chat_media'
        : 'ispilo_media_cache';
    final dir = Directory('${base.path}${Platform.pathSeparator}$folder');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _fileFor(String canonicalUrl, MediaStorageTier tier) async {
    final dir = await _dirFor(tier);
    final name = _cacheKey(canonicalUrl);
    return File('${dir.path}${Platform.pathSeparator}$name');
  }

  @override
  Future<String?> getLocalFilePath(
    String canonicalUrl, {
    required MediaStorageTier tier,
  }) async {
    try {
      final file = await _fileFor(canonicalUrl, tier);
      if (await file.exists()) {
        final len = await file.length();
        if (len > 0) {
          // Touch mtime for LRU eviction on ephemeral cache.
          if (tier == MediaStorageTier.ephemeralCache) {
            unawaited(file.setLastModified(DateTime.now()).catchError((_) => file));
          }
          return file.path;
        }
      }
    } catch (_) {
      // Ignore filesystem errors and fall back to network.
    }
    return null;
  }

  @override
  Future<Uint8List?> getCachedBytes(
    String canonicalUrl, {
    required MediaStorageTier tier,
  }) async {
    final memKey = '${tier.name}|${_cacheKey(canonicalUrl)}';
    final mem = _memCache.remove(memKey);
    if (mem != null) {
      _memCache[memKey] = mem;
      return mem;
    }
    final path = await getLocalFilePath(canonicalUrl, tier: tier);
    if (path == null) return null;
    try {
      final bytes = await File(path).readAsBytes();
      if (bytes.isEmpty) return null;
      _putMem(memKey, bytes);
      return bytes;
    } catch (_) {
      return null;
    }
  }

  void _putMem(String memKey, Uint8List bytes) {
    if (bytes.length > 6 * 1024 * 1024) return;
    final old = _memCache.remove(memKey);
    if (old != null) _memBytes -= old.length;
    _memCache[memKey] = bytes;
    _memBytes += bytes.length;
    while (_memBytes > _maxMemoryImageBytes && _memCache.isNotEmpty) {
      final firstKey = _memCache.keys.first;
      final removed = _memCache.remove(firstKey);
      if (removed != null) _memBytes -= removed.length;
    }
  }

  @override
  Future<void> saveBytes(
    String canonicalUrl,
    Uint8List bytes, {
    required MediaStorageTier tier,
  }) async {
    if (bytes.isEmpty) return;
    final memKey = '${tier.name}|${_cacheKey(canonicalUrl)}';
    _putMem(memKey, bytes);
    try {
      final target = await _fileFor(canonicalUrl, tier);
      final tmp = File('${target.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      if (await target.exists()) {
        await target.delete();
      }
      await tmp.rename(target.path);
      if (tier == MediaStorageTier.ephemeralCache) {
        unawaited(_enforceEphemeralCap());
      }
    } catch (_) {
      // Non-fatal cache write failure.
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
  }) async {
    final existing = await getLocalFilePath(canonicalUrl, tier: tier);
    if (existing != null) {
      final len = await File(existing).length();
      onProgress?.call(
        MediaTransferProgress(transferredBytes: len, totalBytes: len),
      );
      return existing;
    }

    final flightKey = '${tier.name}|${_cacheKey(canonicalUrl)}';
    final pending = _inFlightDownloads[flightKey];
    if (pending != null) return pending;

    final future = _downloadResumable(
      canonicalUrl,
      resolvedUri,
      tier: tier,
      onProgress: onProgress,
      cancelToken: cancelToken,
      dio: dio ?? _dio,
    );
    _inFlightDownloads[flightKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightDownloads[flightKey], future)) {
        _inFlightDownloads.remove(flightKey);
      }
    }
  }

  Future<String?> _downloadResumable(
    String canonicalUrl,
    Uri resolvedUri, {
    required MediaStorageTier tier,
    void Function(MediaTransferProgress progress)? onProgress,
    CancelToken? cancelToken,
    required Dio dio,
    bool retriedRange = false,
  }) async {
    final target = await _fileFor(canonicalUrl, tier);
    final partFile = File('${target.path}.part');
    var existingBytes = 0;
    if (await partFile.exists()) {
      existingBytes = await partFile.length();
    }

    final headers = <String, String>{};
    if (existingBytes > 0) {
      headers['Range'] = 'bytes=$existingBytes-';
    }

    Response<ResponseBody> response;
    try {
      response = await dio.getUri<ResponseBody>(
        resolvedUri,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: false,
          headers: headers,
          validateStatus: (status) =>
              status == 200 || status == 206 || status == 416,
        ),
      );
    } on DioException {
      rethrow;
    }

    if (response.statusCode == 416 && !retriedRange) {
      if (await partFile.exists()) await partFile.delete();
      return _downloadResumable(
        canonicalUrl,
        resolvedUri,
        tier: tier,
        onProgress: onProgress,
        cancelToken: cancelToken,
        dio: dio,
        retriedRange: true,
      );
    }

    final isPartial = response.statusCode == 206 && existingBytes > 0;
    if (!isPartial && existingBytes > 0) {
      existingBytes = 0;
    }

    var totalBytes = 0;
    if (isPartial) {
      final contentRange = response.headers.value('content-range') ?? '';
      final match = RegExp(r'/(\d+)$').firstMatch(contentRange);
      if (match != null) {
        totalBytes = int.tryParse(match.group(1)!) ?? 0;
      }
    }
    if (totalBytes <= 0) {
      final contentLen =
          int.tryParse(response.headers.value('content-length') ?? '') ?? 0;
      if (contentLen > 0) {
        totalBytes = existingBytes + contentLen;
      }
    }

    var transferred = existingBytes;
    onProgress?.call(
      MediaTransferProgress(
        transferredBytes: transferred,
        totalBytes: totalBytes,
      ),
    );

    final sink = partFile.openWrite(
      mode: isPartial ? FileMode.append : FileMode.write,
    );
    try {
      final body = response.data;
      if (body == null) {
        throw const FileSystemException('Empty media stream');
      }
      await for (final chunk in body.stream) {
        sink.add(chunk);
        transferred += chunk.length;
        onProgress?.call(
          MediaTransferProgress(
            transferredBytes: transferred,
            totalBytes: totalBytes,
          ),
        );
      }
      await sink.flush();
      await sink.close();
    } catch (e) {
      await sink.close();
      rethrow;
    }

    if (await partFile.exists() && await partFile.length() > 0) {
      if (await target.exists()) await target.delete();
      await partFile.rename(target.path);
      if (tier == MediaStorageTier.ephemeralCache) {
        unawaited(_enforceEphemeralCap());
      }
      final finalLen = await target.length();
      onProgress?.call(
        MediaTransferProgress(
          transferredBytes: finalLen,
          totalBytes: finalLen,
        ),
      );
      return target.path;
    }
    return null;
  }

  Future<void> _enforceEphemeralCap() async {
    try {
      final dir = await _dirFor(MediaStorageTier.ephemeralCache);
      final entities = await dir.list().toList();
      final files = <File>[];
      var total = 0;
      for (final entity in entities) {
        if (entity is File && !entity.path.endsWith('.part')) {
          files.add(entity);
          total += await entity.length();
        }
      }
      if (total <= _maxEphemeralBytes) return;
      final stats = await Future.wait(
        files.map((f) async => (file: f, stat: await f.stat())),
      );
      stats.sort((a, b) => a.stat.modified.compareTo(b.stat.modified));
      for (final entry in stats) {
        if (total <= (_maxEphemeralBytes * 0.8).round()) break;
        total -= entry.stat.size;
        await entry.file.delete().catchError((_) => entry.file);
      }
    } catch (_) {
      // Ignore cleanup errors.
    }
  }

  @override
  Future<void> clearEphemeralCache() async {
    _memCache.clear();
    _memBytes = 0;
    try {
      final dir = await _dirFor(MediaStorageTier.ephemeralCache);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }
}
