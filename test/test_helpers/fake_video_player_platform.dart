// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ispilo_lite/core/cache/media_local_store.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Builds a structurally valid ISO BMFF MP4 buffer (`ftyp` + `moov` + `mdat`)
/// suitable for deterministic cache container validation tests.
Uint8List buildValidTestMp4Bytes({int payloadBytes = 128, int seed = 7}) {
  final ftyp = <int>[
    0x00, 0x00, 0x00, 0x14, // size = 20
    0x66, 0x74, 0x79, 0x70, // 'ftyp'
    0x69, 0x73, 0x6F, 0x6D, // major_brand = 'isom'
    0x00, 0x00, 0x02, 0x00, // minor_version
    0x69, 0x73, 0x6F, 0x6D, // compatible_brand = 'isom'
  ];
  final moov = <int>[
    0x00, 0x00, 0x00, 0x18, // size = 24
    0x6D, 0x6F, 0x6F, 0x76, // 'moov'
    0x00, 0x00, 0x00, 0x10, // child box size = 16
    0x6D, 0x76, 0x68, 0x64, // 'mvhd'
    0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x03, 0xE8,
  ];
  final mdatSize = 8 + payloadBytes;
  final mdatHeader = ByteData(8)
    ..setUint32(0, mdatSize, Endian.big)
    ..setUint8(4, 0x6D) // 'm'
    ..setUint8(5, 0x64) // 'd'
    ..setUint8(6, 0x61) // 'a'
    ..setUint8(7, 0x74); // 't'

  final out = BytesBuilder(copy: false)
    ..add(ftyp)
    ..add(moov)
    ..add(mdatHeader.buffer.asUint8List());
  final payload = Uint8List(payloadBytes);
  for (var i = 0; i < payloadBytes; i++) {
    payload[i] = (seed + i * 31) & 0xFF;
  }
  out.add(payload);
  return out.takeBytes();
}

class FakePlayerInstance {
  FakePlayerInstance({
    required this.playerId,
    required this.dataSource,
    required this.events,
    required this.duration,
    required this.size,
  });

  final int playerId;
  final DataSource dataSource;
  final StreamController<VideoEvent> events;
  final Duration duration;
  final Size size;

  bool initialized = false;
  bool disposed = false;
  bool isPlaying = false;
  bool isLooping = false;
  double volume = 1.0;
  double playbackSpeed = 1.0;
  Duration position = Duration.zero;
  int playCount = 0;
  int pauseCount = 0;
  final List<Duration> seeks = <Duration>[];
}

typedef FakePlayerInitRule = FutureOr<PlatformException?> Function(
  FakePlayerInstance instance,
  int creationIndex,
);

/// Programmable [VideoPlayerPlatform] fake driving real [VideoPlayerController]
/// instances end-to-end in widget and unit tests.
class FakeVideoPlayerPlatform extends VideoPlayerPlatform {
  FakeVideoPlayerPlatform({
    this.defaultDuration = const Duration(seconds: 20),
    this.defaultSize = const Size(1280, 720),
    this.onInitialize,
  });

  Duration defaultDuration;
  Size defaultSize;
  FakePlayerInitRule? onInitialize;

  int _nextId = 1;
  final List<FakePlayerInstance> createdPlayers = <FakePlayerInstance>[];
  final Map<int, FakePlayerInstance> _playersById = <int, FakePlayerInstance>{};
  bool mixWithOthers = false;

  List<FakePlayerInstance> get activePlayers =>
      createdPlayers.where((p) => !p.disposed).toList(growable: false);

  List<FakePlayerInstance> get filePlayers => createdPlayers
      .where((p) => p.dataSource.sourceType == DataSourceType.file)
      .toList(growable: false);

  List<FakePlayerInstance> get networkPlayers => createdPlayers
      .where((p) => p.dataSource.sourceType == DataSourceType.network)
      .toList(growable: false);

  FakePlayerInstance player(int playerId) => _playersById[playerId]!;

  @override
  Future<void> init() async {}

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {
    this.mixWithOthers = mixWithOthers;
  }

  @override
  Future<void> setAllowBackgroundPlayback(bool allowBackgroundPlayback) async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = _nextId++;
    late final FakePlayerInstance instance;
    late final StreamController<VideoEvent> controller;
    final index = createdPlayers.length;
    controller = StreamController<VideoEvent>(
      onCancel: () => (Completer<void>()..complete()).future,
      onListen: () {
        scheduleMicrotask(() async {
          final rule = onInitialize;
          PlatformException? failure;
          if (rule != null) {
            failure = await rule(instance, index);
          }
          if (instance.disposed || controller.isClosed) return;
          if (failure != null) {
            controller.addError(failure);
            return;
          }
          instance.initialized = true;
          controller.add(
            VideoEvent(
              eventType: VideoEventType.initialized,
              duration: instance.duration,
              size: instance.size,
            ),
          );
        });
      },
    );
    instance = FakePlayerInstance(
      playerId: id,
      dataSource: options.dataSource,
      events: controller,
      duration: defaultDuration,
      size: defaultSize,
    );
    createdPlayers.add(instance);
    _playersById[id] = instance;
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    return _playersById[playerId]!.events.stream;
  }

  @override
  Future<void> dispose(int playerId) async {
    final instance = _playersById[playerId];
    if (instance == null || instance.disposed) return;
    instance.disposed = true;
    instance.isPlaying = false;
  }

  @override
  Future<void> setLooping(int playerId, bool looping) async {
    _playersById[playerId]?.isLooping = looping;
  }

  @override
  Future<void> play(int playerId) async {
    final p = _playersById[playerId];
    if (p == null || p.disposed) return;
    p.isPlaying = true;
    p.playCount++;
  }

  @override
  Future<void> pause(int playerId) async {
    final p = _playersById[playerId];
    if (p == null || p.disposed) return;
    p.isPlaying = false;
    p.pauseCount++;
  }

  @override
  Future<void> setVolume(int playerId, double volume) async {
    _playersById[playerId]?.volume = volume;
  }

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {
    _playersById[playerId]?.playbackSpeed = speed;
  }

  @override
  Future<void> seekTo(int playerId, Duration position) async {
    final p = _playersById[playerId];
    if (p == null || p.disposed) return;
    p.position = position;
    p.seeks.add(position);
  }

  @override
  Future<Duration> getPosition(int playerId) async {
    return _playersById[playerId]?.position ?? Duration.zero;
  }

  @override
  Widget buildViewWithOptions(VideoViewOptions options) {
    return SizedBox.expand(key: ValueKey('fake-video-${options.playerId}'));
  }

  /// Injects a post-initialization / mid-playback native player error.
  void emitPlaybackError(
    int playerId, {
    String code = 'VideoError',
    String message = 'MediaCodec decoder error',
  }) {
    final p = _playersById[playerId];
    if (p == null || p.disposed || p.events.isClosed) return;
    p.isPlaying = false;
    p.events.addError(PlatformException(code: code, message: message));
  }
}

/// Synchronous-I/O [MediaLocalStore] backed by real temp files on disk so
/// `createLocalVideoController` (`File.existsSync`) works inside Flutter's
/// `FakeAsync` (`testWidgets`) without stalling on real OS async I/O.
class FakeAsyncDiskMediaLocalStore implements MediaLocalStore {
  FakeAsyncDiskMediaLocalStore(this.rootDir, {this.downloadPayload});

  final Directory rootDir;
  Uint8List? downloadPayload;
  int downloadCalls = 0;

  final Set<String> _unplayable = <String>{};

  File _fileFor(String canonicalUrl, MediaStorageTier tier) {
    var hash = 0xcbf29ce484222325;
    for (final code in canonicalUrl.codeUnits) {
      hash ^= code;
      hash = (hash * 0x100000001b3) & 0x7fffffffffffffff;
    }
    final hex = hash.toRadixString(16).padLeft(16, '0');
    final dir = Directory(
      '${rootDir.path}${Platform.pathSeparator}${tier.name}',
    );
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return File('${dir.path}${Platform.pathSeparator}$hex.mp4');
  }

  @override
  bool isMarkedUnplayable(String canonicalUrl) =>
      _unplayable.contains(canonicalUrl);

  @override
  Future<String?> getLocalFilePath(
    String canonicalUrl, {
    required MediaStorageTier tier,
  }) async {
    if (isMarkedUnplayable(canonicalUrl)) return null;
    final file = _fileFor(canonicalUrl, tier);
    if (file.existsSync() && file.lengthSync() > 0) {
      return file.path;
    }
    return null;
  }

  @override
  Future<Uint8List?> getCachedBytes(
    String canonicalUrl, {
    required MediaStorageTier tier,
  }) async {
    if (isMarkedUnplayable(canonicalUrl)) return null;
    final file = _fileFor(canonicalUrl, tier);
    if (file.existsSync() && file.lengthSync() > 0) {
      return file.readAsBytesSync();
    }
    return null;
  }

  @override
  Future<void> saveBytes(
    String canonicalUrl,
    Uint8List bytes, {
    required MediaStorageTier tier,
  }) async {
    if (bytes.isEmpty) return;
    final file = _fileFor(canonicalUrl, tier);
    file.writeAsBytesSync(bytes, flush: true);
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
    if (existing != null) return existing;
    downloadCalls++;
    final payload = downloadPayload;
    if (payload == null || payload.isEmpty) return null;
    final file = _fileFor(canonicalUrl, tier);
    file.writeAsBytesSync(payload, flush: true);
    onProgress?.call(
      MediaTransferProgress(
        transferredBytes: payload.length,
        totalBytes: payload.length,
      ),
    );
    return file.path;
  }

  @override
  Future<void> invalidate(
    String canonicalUrl, {
    MediaStorageTier? tier,
    bool markUnplayable = false,
  }) async {
    if (markUnplayable) {
      _unplayable.add(canonicalUrl);
    }
    final tiers = tier != null
        ? <MediaStorageTier>[tier]
        : MediaStorageTier.values;
    for (final t in tiers) {
      final file = _fileFor(canonicalUrl, t);
      if (file.existsSync()) {
        file.deleteSync();
      }
    }
  }

  @override
  Future<void> clearEphemeralCache() async {
    _unplayable.clear();
    final dir = Directory(
      '${rootDir.path}${Platform.pathSeparator}${MediaStorageTier.ephemeralCache.name}',
    );
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  }
}
