// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../network/media_url_policy.dart';
import 'media_local_store.dart';

final MediaLocalStore storeInstance = IoMediaLocalStore();

class _ParsedContentRange {
  const _ParsedContentRange({
    required this.start,
    required this.end,
    required this.total,
  });

  final int start;
  final int end;
  final int? total;

  int get span => end - start + 1;
}

class IoMediaLocalStore implements MediaLocalStore {
  IoMediaLocalStore({
    Dio? dio,
    Future<Directory> Function(MediaStorageTier tier)? directoryResolver,
    int maxEphemeralBytes = defaultMaxEphemeralBytes,
    int maxMemoryImageBytes = defaultMaxMemoryImageBytes,
    Duration unplayableCooldown = const Duration(minutes: 15),
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               followRedirects: false,
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(minutes: 3),
             ),
           ),
       _directoryResolver = directoryResolver,
       _maxEphemeralBytes = maxEphemeralBytes,
       _maxMemoryImageBytes = maxMemoryImageBytes,
       _unplayableCooldown = unplayableCooldown;

  static const int defaultMaxEphemeralBytes = 250 * 1024 * 1024; // 250 MB
  static const int defaultMaxMemoryImageBytes = 24 * 1024 * 1024; // 24 MB
  static const int _maxUnplayableEntries = 200;
  static const int _minValidVideoBytes = 24;
  static const int _maxBmffTopLevelBoxes = 4096;

  static const Set<String> _videoExtensions = {'.mp4', '.mov', '.webm', '.m4v'};

  static const Set<String> _validFirstBmffBoxes = {
    'ftyp',
    'styp',
    'moov',
    'mdat',
    'free',
    'skip',
    'wide',
    'pnot',
  };

  static final RegExp _contentRangePattern = RegExp(
    r'^bytes\s+(\d+)-(\d+)/(\d+|\*)$',
    caseSensitive: false,
  );

  final Dio _dio;
  final Future<Directory> Function(MediaStorageTier tier)? _directoryResolver;
  final int _maxEphemeralBytes;
  final int _maxMemoryImageBytes;
  final Duration _unplayableCooldown;

  final Map<String, Future<String?>> _inFlightDownloads = {};
  final Map<String, int> _keyEpochs = {};
  final LinkedHashMap<String, Uint8List> _memCache = LinkedHashMap();
  final LinkedHashMap<String, DateTime> _unplayableUntil = LinkedHashMap();
  int _memBytes = 0;

  String _identityFor(String canonicalUrl) {
    final parsed = MediaUrlPolicy.parse(canonicalUrl);
    return parsed?.objectKey ?? canonicalUrl;
  }

  String _cacheKey(String canonicalUrl) {
    final identity = _identityFor(canonicalUrl);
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

  bool _isVideoExtension(String ext) => _videoExtensions.contains(ext);

  Future<Directory> _dirFor(MediaStorageTier tier) async {
    final customResolver = _directoryResolver;
    if (customResolver != null) {
      final dir = await customResolver(tier);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    }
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

  Future<void> _safeDelete(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort file cleanup.
    }
  }

  void _evictMemEntry(String memKey) {
    final removed = _memCache.remove(memKey);
    if (removed != null) {
      _memBytes -= removed.length;
    }
  }

  @override
  bool isMarkedUnplayable(String canonicalUrl) {
    final key = _cacheKey(canonicalUrl);
    final until = _unplayableUntil[key];
    if (until == null) return false;
    if (!until.isAfter(DateTime.now().toUtc())) {
      _unplayableUntil.remove(key);
      return false;
    }
    return true;
  }

  void _markUnplayableKey(String key) {
    _unplayableUntil.remove(key);
    _unplayableUntil[key] = DateTime.now().toUtc().add(_unplayableCooldown);
    while (_unplayableUntil.length > _maxUnplayableEntries) {
      _unplayableUntil.remove(_unplayableUntil.keys.first);
    }
  }

  @override
  Future<void> invalidate(
    String canonicalUrl, {
    MediaStorageTier? tier,
    bool markUnplayable = false,
  }) async {
    final key = _cacheKey(canonicalUrl);
    if (markUnplayable) {
      _markUnplayableKey(key);
    }
    final tiers = tier != null
        ? <MediaStorageTier>[tier]
        : MediaStorageTier.values;
    for (final t in tiers) {
      final flightKey = '${t.name}|$key';
      _keyEpochs[flightKey] = (_keyEpochs[flightKey] ?? 0) + 1;
      _evictMemEntry(flightKey);
      try {
        final target = await _fileFor(canonicalUrl, t);
        await _safeDelete(target);
        await _safeDelete(File('${target.path}.part'));
        await _safeDelete(File('${target.path}.tmp'));
      } catch (_) {
        // Ignore filesystem errors during best-effort invalidation.
      }
    }
  }

  @override
  Future<String?> getLocalFilePath(
    String canonicalUrl, {
    required MediaStorageTier tier,
  }) async {
    if (isMarkedUnplayable(canonicalUrl)) return null;
    try {
      final key = _cacheKey(canonicalUrl);
      final memKey = '${tier.name}|$key';
      final ext = _safeExt(_identityFor(canonicalUrl));
      final file = await _fileFor(canonicalUrl, tier);
      if (await file.exists()) {
        final len = await file.length();
        if (len <= 0) {
          _evictMemEntry(memKey);
          await _safeDelete(file);
          return null;
        }
        if (_isVideoExtension(ext)) {
          final valid = await _isValidCompletedVideoFile(file, ext);
          if (!valid) {
            _evictMemEntry(memKey);
            await _safeDelete(file);
            return null;
          }
        }
        // Touch mtime for LRU eviction on ephemeral cache.
        if (tier == MediaStorageTier.ephemeralCache) {
          unawaited(
            file.setLastModified(DateTime.now()).catchError((_) => file),
          );
        }
        return file.path;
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
    if (isMarkedUnplayable(canonicalUrl)) return null;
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
    final ext = _safeExt(_identityFor(canonicalUrl));
    if (_isVideoExtension(ext) && !_isValidCompletedVideoBytes(bytes, ext)) {
      return;
    }
    final memKey = '${tier.name}|${_cacheKey(canonicalUrl)}';
    _putMem(memKey, bytes);
    File? tmp;
    try {
      final target = await _fileFor(canonicalUrl, tier);
      tmp = File('${target.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      await _promoteStagingFile(tmp, target);
      if (tier == MediaStorageTier.ephemeralCache) {
        unawaited(_enforceEphemeralCap(protectedPath: target.path));
      }
    } catch (_) {
      if (tmp != null) {
        await _safeDelete(tmp);
      }
    }
  }

  Future<void> _promoteStagingFile(File staging, File target) async {
    try {
      await staging.rename(target.path);
    } on FileSystemException {
      if (await target.exists()) {
        await target.delete();
      }
      await staging.rename(target.path);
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
    if (isMarkedUnplayable(canonicalUrl)) return null;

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

    final startEpoch = _keyEpochs[flightKey] ?? 0;
    final future = _downloadResumable(
      canonicalUrl,
      resolvedUri,
      tier: tier,
      flightKey: flightKey,
      startEpoch: startEpoch,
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
    required String flightKey,
    required int startEpoch,
    void Function(MediaTransferProgress progress)? onProgress,
    CancelToken? cancelToken,
    required Dio dio,
    bool retriedRange = false,
  }) async {
    final ext = _safeExt(_identityFor(canonicalUrl));
    final isVideo = _isVideoExtension(ext);
    final target = await _fileFor(canonicalUrl, tier);
    final partFile = File('${target.path}.part');
    var existingBytes = 0;

    if (await partFile.exists()) {
      existingBytes = await partFile.length();
      if (existingBytes > 0 && isVideo) {
        if (existingBytes < 16 || !await _hasValidVideoPrefix(partFile, ext)) {
          await _safeDelete(partFile);
          existingBytes = 0;
        }
      }
    }

    final headers = <String, String>{};
    if (existingBytes > 0) {
      headers['Range'] = 'bytes=$existingBytes-';
    }

    final response = await dio.getUri<ResponseBody>(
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

    final statusCode = response.statusCode;
    if (statusCode == 416) {
      await _discardResponseStream(response);
      await _safeDelete(partFile);
      if (!retriedRange && existingBytes > 0) {
        return _downloadResumable(
          canonicalUrl,
          resolvedUri,
          tier: tier,
          flightKey: flightKey,
          startEpoch: startEpoch,
          onProgress: onProgress,
          cancelToken: cancelToken,
          dio: dio,
          retriedRange: true,
        );
      }
      return null;
    }

    if (statusCode != 200 && statusCode != 206) {
      await _discardResponseStream(response);
      return null;
    }

    if (isVideo && _isInvalidVideoContentType(response.headers)) {
      await _discardResponseStream(response);
      return null;
    }

    final rawContentLength = response.headers.value('content-length')?.trim();
    int? declaredContentLength;
    if (rawContentLength != null && rawContentLength.isNotEmpty) {
      declaredContentLength = int.tryParse(rawContentLength);
      if (declaredContentLength == null || declaredContentLength < 0) {
        await _discardResponseStream(response);
        return null;
      }
    }

    var isAppend = false;
    int? expectedResponseBytes;
    int? expectedTotalBytes;

    if (statusCode == 206) {
      final parsedRange = _parseContentRange(
        response.headers.value('content-range'),
      );
      final validRange =
          parsedRange != null &&
          parsedRange.start == existingBytes &&
          parsedRange.end >= parsedRange.start &&
          (parsedRange.total == null || parsedRange.total! > parsedRange.end) &&
          (declaredContentLength == null ||
              declaredContentLength == parsedRange.span);

      if (!validRange) {
        await _discardResponseStream(response);
        if (existingBytes > 0) {
          await _safeDelete(partFile);
          if (!retriedRange) {
            return _downloadResumable(
              canonicalUrl,
              resolvedUri,
              tier: tier,
              flightKey: flightKey,
              startEpoch: startEpoch,
              onProgress: onProgress,
              cancelToken: cancelToken,
              dio: dio,
              retriedRange: true,
            );
          }
        }
        return null;
      }

      isAppend = existingBytes > 0;
      expectedResponseBytes = parsedRange.span;
      expectedTotalBytes = parsedRange.total;
    } else {
      // 200 OK replaces any previous partial download from byte 0.
      existingBytes = 0;
      isAppend = false;
      if (declaredContentLength == 0) {
        await _discardResponseStream(response);
        await _safeDelete(partFile);
        return null;
      }
      expectedResponseBytes = declaredContentLength;
      expectedTotalBytes = declaredContentLength;
    }

    final body = response.data;
    if (body == null) {
      return null;
    }

    var receivedResponseBytes = 0;
    var transferred = existingBytes;
    final progressTotal = expectedTotalBytes ?? 0;
    onProgress?.call(
      MediaTransferProgress(
        transferredBytes: transferred,
        totalBytes: progressTotal,
      ),
    );

    final sink = partFile.openWrite(
      mode: isAppend ? FileMode.append : FileMode.write,
    );
    var overflowed = false;
    try {
      await for (final chunk in body.stream) {
        if (chunk.isEmpty) continue;
        final nextReceived = receivedResponseBytes + chunk.length;
        final nextTransferred = transferred + chunk.length;
        if ((expectedResponseBytes != null &&
                nextReceived > expectedResponseBytes) ||
            (expectedTotalBytes != null &&
                nextTransferred > expectedTotalBytes)) {
          overflowed = true;
          break;
        }
        sink.add(chunk);
        receivedResponseBytes = nextReceived;
        transferred = nextTransferred;
        onProgress?.call(
          MediaTransferProgress(
            transferredBytes: transferred,
            totalBytes: progressTotal,
          ),
        );
      }
      await sink.flush();
      await sink.close();
    } catch (e) {
      try {
        await sink.flush();
      } catch (_) {}
      try {
        await sink.close();
      } catch (_) {}
      await _sanitizeInterruptedPartFile(partFile, isVideo: isVideo, ext: ext);
      rethrow;
    }

    if (overflowed) {
      await _safeDelete(partFile);
      return null;
    }

    if (!await partFile.exists()) return null;
    final partLen = await partFile.length();
    if (receivedResponseBytes <= 0 ||
        partLen <= 0 ||
        partLen != existingBytes + receivedResponseBytes) {
      if (partLen <= 0) {
        await _safeDelete(partFile);
      }
      return null;
    }

    // Response ended before delivering declared Content-Length / range span:
    // keep valid partial prefix for resumption, never promote to cache.
    if (expectedResponseBytes != null &&
        receivedResponseBytes < expectedResponseBytes) {
      await _sanitizeInterruptedPartFile(partFile, isVideo: isVideo, ext: ext);
      return null;
    }

    // 206 without known total length ('*') or partial range slice smaller than
    // total resource size cannot be promoted to completed cache.
    if (statusCode == 206 && expectedTotalBytes == null) {
      await _sanitizeInterruptedPartFile(partFile, isVideo: isVideo, ext: ext);
      return null;
    }
    if (expectedTotalBytes != null) {
      if (partLen < expectedTotalBytes) {
        await _sanitizeInterruptedPartFile(
          partFile,
          isVideo: isVideo,
          ext: ext,
        );
        return null;
      }
      if (partLen > expectedTotalBytes) {
        await _safeDelete(partFile);
        return null;
      }
    }

    if (isVideo) {
      final validVideo = await _isValidCompletedVideoFile(partFile, ext);
      if (!validVideo) {
        // If transfer was chunked (unknown total length) and the file starts
        // with a valid video container prefix, preserve it for resumption;
        // otherwise delete the invalid file so it never poisons retries.
        final keepForResume =
            expectedTotalBytes == null &&
            partLen >= 16 &&
            await _hasValidVideoPrefix(partFile, ext);
        if (!keepForResume) {
          await _safeDelete(partFile);
        }
        return null;
      }
    }

    if ((_keyEpochs[flightKey] ?? 0) != startEpoch ||
        isMarkedUnplayable(canonicalUrl)) {
      await _safeDelete(partFile);
      return null;
    }

    await _promoteStagingFile(partFile, target);
    if (tier == MediaStorageTier.ephemeralCache) {
      unawaited(_enforceEphemeralCap(protectedPath: target.path));
    }
    final finalLen = await target.length();
    onProgress?.call(
      MediaTransferProgress(transferredBytes: finalLen, totalBytes: finalLen),
    );
    return target.path;
  }

  Future<void> _discardResponseStream(Response<ResponseBody> response) async {
    try {
      final stream = response.data?.stream;
      if (stream != null) {
        await stream.listen((_) {}).cancel();
      }
    } catch (_) {}
  }

  Future<void> _sanitizeInterruptedPartFile(
    File partFile, {
    required bool isVideo,
    required String ext,
  }) async {
    try {
      if (!await partFile.exists()) return;
      final len = await partFile.length();
      if (len <= 0) {
        await _safeDelete(partFile);
        return;
      }
      if (isVideo && (len < 16 || !await _hasValidVideoPrefix(partFile, ext))) {
        await _safeDelete(partFile);
      }
    } catch (_) {}
  }

  bool _isInvalidVideoContentType(Headers headers) {
    final ct = headers.value('content-type')?.toLowerCase().trim() ?? '';
    if (ct.isEmpty) return false;
    return ct.startsWith('text/') ||
        ct.contains('application/json') ||
        ct.contains('+json') ||
        ct.contains('xml') ||
        ct.contains('html');
  }

  _ParsedContentRange? _parseContentRange(String? headerValue) {
    if (headerValue == null) return null;
    final match = _contentRangePattern.firstMatch(headerValue.trim());
    if (match == null) return null;
    final start = int.tryParse(match.group(1)!);
    final end = int.tryParse(match.group(2)!);
    final totalGroup = match.group(3)!;
    final total = totalGroup == '*' ? null : int.tryParse(totalGroup);
    if (start == null || end == null) return null;
    if (totalGroup != '*' && (total == null || total <= 0)) return null;
    return _ParsedContentRange(start: start, end: end, total: total);
  }

  Future<bool> _hasValidVideoPrefix(File file, String ext) async {
    RandomAccessFile? raf;
    try {
      raf = await file.open(mode: FileMode.read);
      final len = await raf.length();
      if (len < 16) return false;
      final header = await raf.read(16);
      if (header.length < 16) return false;
      if (ext == '.webm') {
        return header[0] == 0x1A &&
            header[1] == 0x45 &&
            header[2] == 0xDF &&
            header[3] == 0xA3;
      }
      return _hasValidBmffFirstBoxHeader(header);
    } catch (_) {
      return false;
    } finally {
      try {
        await raf?.close();
      } catch (_) {}
    }
  }

  bool _hasValidBmffFirstBoxHeader(Uint8List header) {
    if (header.length < 8) return false;
    for (var i = 4; i < 8; i++) {
      final b = header[i];
      if (b < 0x20 || b > 0x7E) return false;
    }
    final type = String.fromCharCodes(header.sublist(4, 8));
    if (!_validFirstBmffBoxes.contains(type)) return false;
    final size32 = ByteData.sublistView(header, 0, 4).getUint32(0, Endian.big);
    if (size32 == 1) {
      if (header.length < 16) return false;
      final size64 = ByteData.sublistView(
        header,
        8,
        16,
      ).getUint64(0, Endian.big);
      return size64 >= 16;
    }
    return size32 == 0 || size32 >= 8;
  }

  Future<bool> _isValidCompletedVideoFile(File file, String ext) async {
    RandomAccessFile? raf;
    try {
      raf = await file.open(mode: FileMode.read);
      final length = await raf.length();
      if (length < _minValidVideoBytes) return false;

      if (ext == '.webm') {
        final probeLen = math.min(length, 4096);
        final head = await raf.read(probeLen);
        return _validateWebmHeaderAndLength(head, length);
      }

      var offset = 0;
      var boxCount = 0;
      var hasMoov = false;
      while (offset < length) {
        if (boxCount >= _maxBmffTopLevelBoxes) return false;
        final remaining = length - offset;
        if (remaining < 8) return false;

        await raf.setPosition(offset);
        final header = await raf.read(math.min(16, remaining));
        if (header.length < 8) return false;

        for (var i = 4; i < 8; i++) {
          final b = header[i];
          if (b < 0x20 || b > 0x7E) return false;
        }
        final type = String.fromCharCodes(header.sublist(4, 8));
        if (offset == 0 && !_validFirstBmffBoxes.contains(type)) {
          return false;
        }

        final size32 = ByteData.sublistView(
          header,
          0,
          4,
        ).getUint32(0, Endian.big);
        int boxSize;
        if (size32 == 1) {
          if (header.length < 16) return false;
          final hi = ByteData.sublistView(
            header,
            8,
            12,
          ).getUint32(0, Endian.big);
          final lo = ByteData.sublistView(
            header,
            12,
            16,
          ).getUint32(0, Endian.big);
          if (hi > 0x1FFFFF) return false;
          boxSize = (hi * 0x100000000) + lo;
          if (boxSize < 16) return false;
        } else if (size32 == 0) {
          boxSize = remaining;
        } else {
          if (size32 < 8) return false;
          boxSize = size32;
        }

        if ((type == 'ftyp' || type == 'styp') && boxSize < 12) {
          return false;
        }
        if (type == 'moov') {
          if (boxSize < 16) return false;
          hasMoov = true;
        }
        if (offset + boxSize > length) {
          return false;
        }
        offset += boxSize;
        boxCount++;
      }

      return offset == length && hasMoov;
    } catch (_) {
      return false;
    } finally {
      try {
        await raf?.close();
      } catch (_) {}
    }
  }

  bool _isValidCompletedVideoBytes(Uint8List bytes, String ext) {
    final length = bytes.length;
    if (length < _minValidVideoBytes) return false;
    if (ext == '.webm') {
      final probeLen = math.min(length, 4096);
      return _validateWebmHeaderAndLength(
        Uint8List.sublistView(bytes, 0, probeLen),
        length,
      );
    }

    var offset = 0;
    var boxCount = 0;
    var hasMoov = false;
    while (offset < length) {
      if (boxCount >= _maxBmffTopLevelBoxes) return false;
      final remaining = length - offset;
      if (remaining < 8) return false;
      for (var i = 4; i < 8; i++) {
        final b = bytes[offset + i];
        if (b < 0x20 || b > 0x7E) return false;
      }
      final type = String.fromCharCodes(bytes.sublist(offset + 4, offset + 8));
      if (offset == 0 && !_validFirstBmffBoxes.contains(type)) return false;

      final size32 = ByteData.sublistView(
        bytes,
        offset,
        offset + 4,
      ).getUint32(0, Endian.big);
      int boxSize;
      if (size32 == 1) {
        if (remaining < 16) return false;
        final hi = ByteData.sublistView(
          bytes,
          offset + 8,
          offset + 12,
        ).getUint32(0, Endian.big);
        final lo = ByteData.sublistView(
          bytes,
          offset + 12,
          offset + 16,
        ).getUint32(0, Endian.big);
        if (hi > 0x1FFFFF) return false;
        boxSize = (hi * 0x100000000) + lo;
        if (boxSize < 16) return false;
      } else if (size32 == 0) {
        boxSize = remaining;
      } else {
        if (size32 < 8) return false;
        boxSize = size32;
      }
      if ((type == 'ftyp' || type == 'styp') && boxSize < 12) return false;
      if (type == 'moov') {
        if (boxSize < 16) return false;
        hasMoov = true;
      }
      if (offset + boxSize > length) return false;
      offset += boxSize;
      boxCount++;
    }
    return offset == length && hasMoov;
  }

  bool _validateWebmHeaderAndLength(Uint8List head, int totalLength) {
    if (head.length < _minValidVideoBytes ||
        head[0] != 0x1A ||
        head[1] != 0x45 ||
        head[2] != 0xDF ||
        head[3] != 0xA3) {
      return false;
    }
    var segIdx = -1;
    for (var i = 4; i <= head.length - 5; i++) {
      if (head[i] == 0x18 &&
          head[i + 1] == 0x53 &&
          head[i + 2] == 0x80 &&
          head[i + 3] == 0x67) {
        segIdx = i;
        break;
      }
    }
    if (segIdx < 0) return false;

    final vintOffset = segIdx + 4;
    if (vintOffset >= head.length) return false;
    final first = head[vintOffset];
    if (first == 0) return false;

    var width = 1;
    var mask = 0x80;
    while ((first & mask) == 0 && width < 8) {
      width++;
      mask >>= 1;
    }
    if (vintOffset + width > head.length) return false;

    var value = first & (mask - 1);
    var allOnes = mask - 1;
    for (var i = 1; i < width; i++) {
      value = (value * 256) + head[vintOffset + i];
      allOnes = (allOnes * 256) + 0xFF;
    }
    // Unknown/streaming EBML segment size uses all-1 VINT data bits.
    if (value != allOnes) {
      final expectedEnd = vintOffset + width + value;
      if (expectedEnd > totalLength) return false;
    }
    return true;
  }

  Future<void> _enforceEphemeralCap({String? protectedPath}) async {
    try {
      final dir = await _dirFor(MediaStorageTier.ephemeralCache);
      final entities = await dir.list().toList();
      final files = <File>[];
      var total = 0;
      for (final entity in entities) {
        if (entity is File &&
            !entity.path.endsWith('.part') &&
            !entity.path.endsWith('.tmp')) {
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
        if (protectedPath != null && entry.file.path == protectedPath) {
          continue;
        }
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
    _unplayableUntil.clear();
    try {
      final dir = await _dirFor(MediaStorageTier.ephemeralCache);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }
}
