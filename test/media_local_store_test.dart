import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/core/cache/media_local_store.dart';
import 'package:ispilo_lite/core/cache/media_local_store_io.dart';

import 'test_helpers/fake_video_player_platform.dart';

void main() {
  const uuid = '123e4567-e89b-12d3-a456-426614174000';
  const hashA = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  const hashB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
  const hashC = 'cccccccccccccccccccccccccccccccc';

  final videoUrlA =
      'https://lite.ispilo.co.ke/media/ispilolite/mall/videos/$uuid/2026/12/$hashA.mp4';
  final videoUrlB =
      'https://lite.ispilo.co.ke/media/ispilolite/mall/videos/$uuid/2026/12/$hashB.mp4';
  final videoUrlC =
      'https://lite.ispilo.co.ke/media/ispilolite/mall/videos/$uuid/2026/12/$hashC.mp4';

  late Directory tempRoot;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp(
      'ispilo_media_cache_test_',
    );
  });

  tearDown(() async {
    MediaLocalStore.debugInstance = null;
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  IoMediaLocalStore createStore({
    required HttpClientAdapter adapter,
    int maxEphemeralBytes = IoMediaLocalStore.defaultMaxEphemeralBytes,
  }) {
    final dio = Dio()..httpClientAdapter = adapter;
    return IoMediaLocalStore(
      dio: dio,
      maxEphemeralBytes: maxEphemeralBytes,
      directoryResolver: (tier) async {
        final sub = tier == MediaStorageTier.permanentChat ? 'chat' : 'cache';
        return Directory('${tempRoot.path}${Platform.pathSeparator}$sub');
      },
    );
  }

  test('complete valid video download is cached and promoted', () async {
    final validMp4 = buildValidTestMp4Bytes(payloadBytes: 256);
    final adapter = _ScriptedStreamAdapter([
      (_) => _StreamReply.bytes(
        validMp4,
        statusCode: 200,
        headers: {
          Headers.contentTypeHeader: ['video/mp4'],
          Headers.contentLengthHeader: ['${validMp4.length}'],
        },
      ),
    ]);
    final store = createStore(adapter: adapter);
    final progresses = <MediaTransferProgress>[];

    final path = await store.downloadToFile(
      videoUrlA,
      Uri.parse(videoUrlA),
      tier: MediaStorageTier.ephemeralCache,
      onProgress: progresses.add,
    );

    expect(path, isNotNull);
    expect(await File(path!).readAsBytes(), validMp4);
    expect(await File('$path.part').exists(), isFalse);
    expect(
      await store.getLocalFilePath(
        videoUrlA,
        tier: MediaStorageTier.ephemeralCache,
      ),
      path,
    );
    expect(progresses.last.percent, 100);
    expect(adapter.requests.length, 1);
  });

  test(
    'incomplete download is never promoted and non-video files are rejected',
    () async {
      final validMp4 = buildValidTestMp4Bytes(payloadBytes: 300);
      final truncatedPrefix = Uint8List.sublistView(validMp4, 0, 96);

      final adapter = _ScriptedStreamAdapter([
        // 1. Stream closes early before declared Content-Length.
        (_) => _StreamReply.bytes(
          truncatedPrefix,
          statusCode: 200,
          headers: {
            Headers.contentTypeHeader: ['video/mp4'],
            Headers.contentLengthHeader: ['${validMp4.length}'],
          },
        ),
        // 2. HTML error body masquerading as HTTP 200 for videoB.
        (_) {
          final html = utf8.encode('<html><body>502 Bad Gateway</body></html>');
          return _StreamReply.bytes(
            Uint8List.fromList(html),
            statusCode: 200,
            headers: {
              Headers.contentTypeHeader: ['video/mp4'],
              Headers.contentLengthHeader: ['${html.length}'],
            },
          );
        },
      ]);
      final store = createStore(adapter: adapter);

      final truncatedResult = await store.downloadToFile(
        videoUrlA,
        Uri.parse(videoUrlA),
        tier: MediaStorageTier.ephemeralCache,
      );
      expect(truncatedResult, isNull);
      expect(
        await store.getLocalFilePath(
          videoUrlA,
          tier: MediaStorageTier.ephemeralCache,
        ),
        isNull,
      );

      // Interrupted valid prefix remains only as a .part file for resumption.
      final cacheDir = Directory(
        '${tempRoot.path}${Platform.pathSeparator}cache',
      );
      final entities = await cacheDir.list().toList();
      expect(entities.whereType<File>().length, 1);
      expect(entities.single.path.endsWith('.part'), isTrue);

      // Corrupt non-video payload is neither promoted nor kept as .part.
      final corruptResult = await store.downloadToFile(
        videoUrlB,
        Uri.parse(videoUrlB),
        tier: MediaStorageTier.ephemeralCache,
      );
      expect(corruptResult, isNull);
      expect(
        await store.getLocalFilePath(
          videoUrlB,
          tier: MediaStorageTier.ephemeralCache,
        ),
        isNull,
      );
      final afterCorrupt = await cacheDir.list().toList();
      expect(afterCorrupt.length, 1);

      // Even if a non-empty corrupt file already exists on disk at a completed
      // cache path, getLocalFilePath rejects and removes it.
      final validThenCorrupted = createStore(
        adapter: _ScriptedStreamAdapter([
          (_) => _StreamReply.bytes(
            validMp4,
            statusCode: 200,
            headers: {
              Headers.contentTypeHeader: ['video/mp4'],
              Headers.contentLengthHeader: ['${validMp4.length}'],
            },
          ),
        ]),
      );
      final goodPath = await validThenCorrupted.downloadToFile(
        videoUrlC,
        Uri.parse(videoUrlC),
        tier: MediaStorageTier.ephemeralCache,
      );
      expect(goodPath, isNotNull);
      await File(goodPath!).writeAsBytes(
        utf8.encode('not-a-valid-video-payload-at-all'),
        flush: true,
      );
      expect(
        await validThenCorrupted.getLocalFilePath(
          videoUrlC,
          tier: MediaStorageTier.ephemeralCache,
        ),
        isNull,
      );
      expect(await File(goodPath).exists(), isFalse);
    },
  );

  test(
    'interrupted download preserves .part and resumes via Content-Range',
    () async {
      final fullMp4 = buildValidTestMp4Bytes(payloadBytes: 400, seed: 19);
      const splitOffset = 120;
      final firstHalf = Uint8List.sublistView(fullMp4, 0, splitOffset);
      final secondHalf = Uint8List.sublistView(fullMp4, splitOffset);

      final adapter = _ScriptedStreamAdapter([
        // Attempt 1: emits first 120 bytes then throws mid-stream IO error.
        (_) => _StreamReply(
          statusCode: 200,
          headers: {
            Headers.contentTypeHeader: ['video/mp4'],
            Headers.contentLengthHeader: ['${fullMp4.length}'],
          },
          stream: () async* {
            yield firstHalf;
            throw DioException.connectionError(
              requestOptions: RequestOptions(path: videoUrlA),
              reason: 'Simulated network drop',
            );
          }(),
        ),
        // Attempt 2: honours Range header with 206 Partial Content.
        (options) {
          expect(options.headers['Range'], 'bytes=$splitOffset-');
          return _StreamReply.bytes(
            secondHalf,
            statusCode: 206,
            headers: {
              Headers.contentTypeHeader: ['video/mp4'],
              Headers.contentLengthHeader: ['${secondHalf.length}'],
              'content-range': [
                'bytes $splitOffset-${fullMp4.length - 1}/${fullMp4.length}',
              ],
            },
          );
        },
      ]);

      final store = createStore(adapter: adapter);

      await expectLater(
        store.downloadToFile(
          videoUrlA,
          Uri.parse(videoUrlA),
          tier: MediaStorageTier.ephemeralCache,
        ),
        throwsA(isA<DioException>()),
      );
      expect(
        await store.getLocalFilePath(
          videoUrlA,
          tier: MediaStorageTier.ephemeralCache,
        ),
        isNull,
      );

      final resumedPath = await store.downloadToFile(
        videoUrlA,
        Uri.parse(videoUrlA),
        tier: MediaStorageTier.ephemeralCache,
      );
      expect(resumedPath, isNotNull);
      expect(await File(resumedPath!).readAsBytes(), fullMp4);
      expect(await File('$resumedPath.part').exists(), isFalse);
      expect(adapter.requests.length, 2);
    },
  );

  test(
    'invalid range responses are handled safely without corrupting cache',
    () async {
      final fullMp4 = buildValidTestMp4Bytes(payloadBytes: 240, seed: 42);
      const splitOffset = 80;
      final prefix = Uint8List.sublistView(fullMp4, 0, splitOffset);

      // Case A: Server responds with mismatched Content-Range start offset on 206,
      // store discards bad .part and retries cleanly without Range (200 OK).
      final recoverAdapter = _ScriptedStreamAdapter([
        (_) => _StreamReply.bytes(
          prefix,
          statusCode: 200,
          headers: {
            Headers.contentTypeHeader: ['video/mp4'],
            Headers.contentLengthHeader: ['${fullMp4.length}'],
          },
        ),
        (options) {
          expect(options.headers['Range'], 'bytes=$splitOffset-');
          // Broken range response starting at 0 instead of 80!
          return _StreamReply.bytes(
            fullMp4,
            statusCode: 206,
            headers: {
              Headers.contentTypeHeader: ['video/mp4'],
              Headers.contentLengthHeader: ['${fullMp4.length}'],
              'content-range': [
                'bytes 0-${fullMp4.length - 1}/${fullMp4.length}',
              ],
            },
          );
        },
        (options) {
          expect(options.headers.containsKey('Range'), isFalse);
          return _StreamReply.bytes(
            fullMp4,
            statusCode: 200,
            headers: {
              Headers.contentTypeHeader: ['video/mp4'],
              Headers.contentLengthHeader: ['${fullMp4.length}'],
            },
          );
        },
      ]);
      final storeA = createStore(adapter: recoverAdapter);

      expect(
        await storeA.downloadToFile(
          videoUrlA,
          Uri.parse(videoUrlA),
          tier: MediaStorageTier.ephemeralCache,
        ),
        isNull,
      );
      final recoveredPath = await storeA.downloadToFile(
        videoUrlA,
        Uri.parse(videoUrlA),
        tier: MediaStorageTier.ephemeralCache,
      );
      expect(recoveredPath, isNotNull);
      expect(await File(recoveredPath!).readAsBytes(), fullMp4);
      expect(recoverAdapter.requests.length, 3);

      // Case B: Server persistently returns 206 with missing Content-Range;
      // download safely fails and never promotes any file into completed cache.
      final brokenAdapter = _ScriptedStreamAdapter([
        (_) => _StreamReply.bytes(
          prefix,
          statusCode: 200,
          headers: {
            Headers.contentTypeHeader: ['video/mp4'],
            Headers.contentLengthHeader: ['${fullMp4.length}'],
          },
        ),
        (_) => _StreamReply.bytes(
          prefix,
          statusCode: 206,
          headers: {
            Headers.contentTypeHeader: ['video/mp4'],
            Headers.contentLengthHeader: ['${prefix.length}'],
          },
        ),
        (_) => _StreamReply.bytes(
          prefix,
          statusCode: 206,
          headers: {
            Headers.contentTypeHeader: ['video/mp4'],
            Headers.contentLengthHeader: ['${prefix.length}'],
          },
        ),
      ]);
      final storeB = createStore(adapter: brokenAdapter);

      expect(
        await storeB.downloadToFile(
          videoUrlB,
          Uri.parse(videoUrlB),
          tier: MediaStorageTier.ephemeralCache,
        ),
        isNull,
      );
      expect(
        await storeB.downloadToFile(
          videoUrlB,
          Uri.parse(videoUrlB),
          tier: MediaStorageTier.ephemeralCache,
        ),
        isNull,
      );
      expect(
        await storeB.getLocalFilePath(
          videoUrlB,
          tier: MediaStorageTier.ephemeralCache,
        ),
        isNull,
      );
    },
  );

  test(
    'existing valid cache is reused without hitting the network again',
    () async {
      final validMp4 = buildValidTestMp4Bytes(payloadBytes: 180);
      final adapter = _ScriptedStreamAdapter([
        (_) => _StreamReply.bytes(
          validMp4,
          statusCode: 200,
          headers: {
            Headers.contentTypeHeader: ['video/mp4'],
            Headers.contentLengthHeader: ['${validMp4.length}'],
          },
        ),
      ]);
      final store = createStore(adapter: adapter);

      final firstPath = await store.downloadToFile(
        videoUrlA,
        Uri.parse(videoUrlA),
        tier: MediaStorageTier.ephemeralCache,
      );
      expect(firstPath, isNotNull);
      expect(adapter.requests.length, 1);

      MediaTransferProgress? cachedProgress;
      final secondPath = await store.downloadToFile(
        videoUrlA,
        Uri.parse(videoUrlA),
        tier: MediaStorageTier.ephemeralCache,
        onProgress: (p) => cachedProgress = p,
      );
      expect(secondPath, firstPath);
      expect(adapter.requests.length, 1);
      expect(cachedProgress?.transferredBytes, validMp4.length);
      expect(cachedProgress?.totalBytes, validMp4.length);
    },
  );

  test('failed download or single-entry invalidation does not corrupt another cached file', () async {
    final mp4A = buildValidTestMp4Bytes(payloadBytes: 200, seed: 11);
    final mp4B = buildValidTestMp4Bytes(payloadBytes: 220, seed: 29);

    final adapter = _ScriptedStreamAdapter([
      (_) => _StreamReply.bytes(
        mp4A,
        statusCode: 200,
        headers: {
          Headers.contentTypeHeader: ['video/mp4'],
          Headers.contentLengthHeader: ['${mp4A.length}'],
        },
      ),
      (_) => _StreamReply.bytes(
        mp4B,
        statusCode: 200,
        headers: {
          Headers.contentTypeHeader: ['video/mp4'],
          Headers.contentLengthHeader: ['${mp4B.length}'],
        },
      ),
      // Video C fails with overflowed bytes beyond declared Content-Length.
      (_) => _StreamReply.bytes(
        Uint8List.fromList([...mp4A, 1, 2, 3, 4]),
        statusCode: 200,
        headers: {
          Headers.contentTypeHeader: ['video/mp4'],
          Headers.contentLengthHeader: ['32'],
        },
      ),
    ]);
    final store = createStore(adapter: adapter);

    final pathA = await store.downloadToFile(
      videoUrlA,
      Uri.parse(videoUrlA),
      tier: MediaStorageTier.ephemeralCache,
    );
    final pathB = await store.downloadToFile(
      videoUrlB,
      Uri.parse(videoUrlB),
      tier: MediaStorageTier.ephemeralCache,
    );
    final pathC = await store.downloadToFile(
      videoUrlC,
      Uri.parse(videoUrlC),
      tier: MediaStorageTier.ephemeralCache,
    );

    expect(pathA, isNotNull);
    expect(pathB, isNotNull);
    expect(pathC, isNull);

    // Invalidate B with unplayable quarantine; A must remain intact & valid.
    await store.invalidate(
      videoUrlB,
      tier: MediaStorageTier.ephemeralCache,
      markUnplayable: true,
    );
    expect(store.isMarkedUnplayable(videoUrlB), isTrue);
    expect(
      await store.getLocalFilePath(
        videoUrlB,
        tier: MediaStorageTier.ephemeralCache,
      ),
      isNull,
    );
    // Quarantined URL does not re-download automatically.
    expect(
      await store.downloadToFile(
        videoUrlB,
        Uri.parse(videoUrlB),
        tier: MediaStorageTier.ephemeralCache,
      ),
      isNull,
    );
    expect(adapter.requests.length, 3);

    // Video A is completely untouched and matches original bytes.
    expect(
      await store.getLocalFilePath(
        videoUrlA,
        tier: MediaStorageTier.ephemeralCache,
      ),
      pathA,
    );
    expect(await File(pathA!).readAsBytes(), mp4A);
  });

  test(
    'enforces ephemeral LRU cap while keeping permanentChat untouched',
    () async {
      final mp4A = buildValidTestMp4Bytes(payloadBytes: 400, seed: 3);
      final mp4B = buildValidTestMp4Bytes(payloadBytes: 400, seed: 5);
      final mp4C = buildValidTestMp4Bytes(payloadBytes: 400, seed: 9);

      final adapter = _ScriptedStreamAdapter([
        for (final payload in [mp4A, mp4B, mp4C])
          (_) => _StreamReply.bytes(
            payload,
            statusCode: 200,
            headers: {
              Headers.contentTypeHeader: ['video/mp4'],
              Headers.contentLengthHeader: ['${payload.length}'],
            },
          ),
      ]);
      // Cap large enough for 1 ephemeral file (~452 bytes), evicting LRU A when C lands.
      final store = createStore(adapter: adapter, maxEphemeralBytes: 600);

      final pathA = await store.downloadToFile(
        videoUrlA,
        Uri.parse(videoUrlA),
        tier: MediaStorageTier.ephemeralCache,
      );
      expect(pathA, isNotNull);
      await File(
        pathA!,
      ).setLastModified(DateTime.now().subtract(const Duration(minutes: 10)));

      final chatPath = await store.downloadToFile(
        videoUrlB,
        Uri.parse(videoUrlB),
        tier: MediaStorageTier.permanentChat,
      );
      expect(chatPath, isNotNull);

      final pathC = await store.downloadToFile(
        videoUrlC,
        Uri.parse(videoUrlC),
        tier: MediaStorageTier.ephemeralCache,
      );
      expect(pathC, isNotNull);

      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(await File(pathA).exists(), isFalse);
      expect(
        await store.getLocalFilePath(
          videoUrlB,
          tier: MediaStorageTier.permanentChat,
        ),
        chatPath,
      );
      expect(
        await store.getLocalFilePath(
          videoUrlC,
          tier: MediaStorageTier.ephemeralCache,
        ),
        pathC,
      );
    },
  );
}

class _StreamReply {
  _StreamReply({
    required this.statusCode,
    required this.headers,
    required this.stream,
  });

  factory _StreamReply.bytes(
    Uint8List bytes, {
    required int statusCode,
    Map<String, List<String>> headers = const {},
  }) {
    return _StreamReply(
      statusCode: statusCode,
      headers: headers,
      stream: Stream<Uint8List>.value(bytes),
    );
  }

  final int statusCode;
  final Map<String, List<String>> headers;
  final Stream<Uint8List> stream;
}

class _ScriptedStreamAdapter implements HttpClientAdapter {
  _ScriptedStreamAdapter(this._steps);

  final List<_StreamReply Function(RequestOptions options)> _steps;
  final List<RequestOptions> requests = <RequestOptions>[];
  int _cursor = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (_cursor >= _steps.length) {
      throw StateError(
        'Unexpected HTTP request #${_cursor + 1} to ${options.uri}',
      );
    }
    final reply = _steps[_cursor++](options);
    return ResponseBody(reply.stream, reply.statusCode, headers: reply.headers);
  }

  @override
  void close({bool force = false}) {}
}
