// ignore_for_file: depend_on_referenced_packages

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/core/cache/media_local_store.dart';
import 'package:ispilo_lite/features/mall/widgets/mall_cached_video_player.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'test_helpers/fake_video_player_platform.dart';

void main() {
  const uuid = '123e4567-e89b-12d3-a456-426614174000';
  const hashA = '11111111111111111111111111111111';
  const hashB = '22222222222222222222222222222222';
  const hashC = '33333333333333333333333333333333';

  final mallVideoA =
      'https://lite.ispilo.co.ke/media/ispilolite/mall/videos/$uuid/2026/12/$hashA.mp4';
  final mallVideoB =
      'https://lite.ispilo.co.ke/media/ispilolite/mall/videos/$uuid/2026/12/$hashB.mp4';
  final mallVideoC =
      'https://lite.ispilo.co.ke/media/ispilolite/mall/videos/$uuid/2026/12/$hashC.mp4';

  late VideoPlayerPlatform previousPlatform;
  late FakeVideoPlayerPlatform fakePlatform;
  late Directory tempRoot;
  late FakeAsyncDiskMediaLocalStore testStore;

  setUp(() async {
    previousPlatform = VideoPlayerPlatform.instance;
    fakePlatform = FakeVideoPlayerPlatform(
      defaultDuration: const Duration(seconds: 25),
    );
    VideoPlayerPlatform.instance = fakePlatform;

    tempRoot = Directory.systemTemp.createTempSync('ispilo_mall_player_test_');
    testStore = FakeAsyncDiskMediaLocalStore(
      tempRoot,
      downloadPayload: buildValidTestMp4Bytes(payloadBytes: 200),
    );
    MediaLocalStore.debugInstance = testStore;
  });

  tearDown(() async {
    MediaLocalStore.debugInstance = null;
    VideoPlayerPlatform.instance = previousPlatform;
    if (tempRoot.existsSync()) {
      tempRoot.deleteSync(recursive: true);
    }
  });

  Future<void> pumpMicrotasks(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
  }

  testWidgets(
    'successful local playback uses cached file and fires callbacks',
    (tester) async {
      await testStore.saveBytes(
        mallVideoA,
        buildValidTestMp4Bytes(payloadBytes: 180),
        tier: MediaStorageTier.ephemeralCache,
      );
      expect(
        await testStore.getLocalFilePath(
          mallVideoA,
          tier: MediaStorageTier.ephemeralCache,
        ),
        isNotNull,
      );

      Duration? readyDuration;
      var endedCalls = 0;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: MallCachedVideoPlayer(
                url: mallVideoA,
                maxDuration: const Duration(seconds: 15),
                onReady: (d) => readyDuration = d,
                onEnded: () => endedCalls++,
              ),
            ),
          ),
        ),
      );
      await pumpMicrotasks(tester);

      expect(fakePlatform.filePlayers.length, 1);
      expect(fakePlatform.networkPlayers, isEmpty);
      expect(testStore.downloadCalls, 0);
      expect(readyDuration, const Duration(seconds: 25));
      expect(find.byType(VideoPlayer), findsOneWidget);

      final player = fakePlatform.filePlayers.single;
      expect(player.isPlaying, isTrue);

      // Advance position past maxDuration cap (15s) and verify onEnded fires once.
      player.position = const Duration(seconds: 15);
      await tester.pump(const Duration(milliseconds: 150));
      player.position = const Duration(seconds: 16);
      await tester.pump(const Duration(milliseconds: 150));
      expect(endedCalls, 1);
    },
  );

  testWidgets(
    'falls back to network playback when local initialization fails, invalidating only the bad entry',
    (tester) async {
      final goodMp4 = buildValidTestMp4Bytes(payloadBytes: 192);
      await testStore.saveBytes(
        mallVideoA,
        goodMp4,
        tier: MediaStorageTier.ephemeralCache,
      );
      await testStore.saveBytes(
        mallVideoC,
        goodMp4,
        tier: MediaStorageTier.ephemeralCache,
      );
      final badLocalPath = await testStore.getLocalFilePath(
        mallVideoA,
        tier: MediaStorageTier.ephemeralCache,
      );
      final siblingPath = await testStore.getLocalFilePath(
        mallVideoC,
        tier: MediaStorageTier.ephemeralCache,
      );
      expect(badLocalPath, isNotNull);
      expect(siblingPath, isNotNull);

      fakePlatform.onInitialize = (instance, _) {
        if (instance.dataSource.sourceType == DataSourceType.file) {
          return PlatformException(
            code: 'VideoError',
            message: 'Unsupported local container track',
          );
        }
        return null;
      };

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(body: MallCachedVideoPlayer(url: mallVideoA)),
          ),
        ),
      );
      await pumpMicrotasks(tester);

      // 1. Failed local controller was disposed.
      expect(fakePlatform.filePlayers.length, 1);
      expect(fakePlatform.filePlayers.single.disposed, isTrue);

      // 2. Bad cached entry was removed, sibling cached entry remained intact.
      expect(File(badLocalPath!).existsSync(), isFalse);
      expect(File(siblingPath!).existsSync(), isTrue);

      // 3. Network playback succeeded without repeatedly re-downloading bad file.
      expect(fakePlatform.networkPlayers.length, 1);
      expect(fakePlatform.networkPlayers.single.isPlaying, isTrue);
      expect(testStore.isMarkedUnplayable(mallVideoA), isTrue);
      expect(testStore.downloadCalls, 0);
      expect(find.byType(VideoPlayer), findsOneWidget);
    },
  );

  testWidgets(
    'exposes manual retry when both local cached playback and network fallback fail',
    (tester) async {
      await testStore.saveBytes(
        mallVideoA,
        buildValidTestMp4Bytes(payloadBytes: 160),
        tier: MediaStorageTier.ephemeralCache,
      );
      fakePlatform.onInitialize = (_, _) => PlatformException(
        code: 'VideoError',
        message: 'Both local and network failed',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(body: MallCachedVideoPlayer(url: mallVideoA)),
          ),
        ),
      );
      await pumpMicrotasks(tester);

      expect(fakePlatform.filePlayers.length, 1);
      expect(fakePlatform.networkPlayers.length, 1);
      expect(fakePlatform.activePlayers, isEmpty);
      expect(find.text('Retry'), findsOneWidget);
    },
  );

  testWidgets(
    'recovers after mid-playback error and preserves position, volume, looping, and play state',
    (tester) async {
      testStore.downloadPayload = null;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: MallCachedVideoPlayer(
                url: mallVideoA,
                showControls: true,
                looping: true,
                isMuted: true,
              ),
            ),
          ),
        ),
      );
      await pumpMicrotasks(tester);

      final first = fakePlatform.networkPlayers.single;
      expect(first.isPlaying, isFalse);
      expect(first.isLooping, isTrue);
      expect(first.volume, 0.0);

      // User starts playback in showControls mode and unmutes.
      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();
      expect(first.isPlaying, isTrue);

      await tester.tap(find.byIcon(Icons.volume_off_outlined));
      await tester.pump();
      expect(first.volume, 1.0);

      // Advance playback to 9 seconds.
      first.position = const Duration(seconds: 9);
      await tester.pump(const Duration(milliseconds: 150));

      // Inject overlapping mid-playback decoder errors; only 1 recovery runs.
      fakePlatform.emitPlaybackError(first.playerId);
      fakePlatform.emitPlaybackError(first.playerId);
      await pumpMicrotasks(tester);

      expect(first.disposed, isTrue);
      expect(fakePlatform.networkPlayers.length, 2);

      final recovered = fakePlatform.networkPlayers.last;
      expect(recovered.disposed, isFalse);
      expect(recovered.isLooping, isTrue);
      expect(recovered.volume, 1.0);
      expect(recovered.seeks, contains(const Duration(seconds: 9)));
      expect(recovered.isPlaying, isTrue);
      expect(find.byType(VideoPlayer), findsOneWidget);
    },
  );

  testWidgets(
    'automatic retry is bounded to one retry per failure cycle and manual retry recovers',
    (tester) async {
      testStore.downloadPayload = null;
      var failNetworkInit = false;
      fakePlatform.onInitialize = (_, _) {
        if (failNetworkInit) {
          return PlatformException(
            code: 'VideoError',
            message: 'Network stream unavailable',
          );
        }
        return null;
      };

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(body: MallCachedVideoPlayer(url: mallVideoA)),
          ),
        ),
      );
      await pumpMicrotasks(tester);

      expect(fakePlatform.networkPlayers.length, 1);
      final initial = fakePlatform.networkPlayers.first;
      initial.position = const Duration(seconds: 6);
      await tester.pump(const Duration(milliseconds: 150));

      // Fail the automatic recovery attempt -> must stop at 1 automatic retry
      // and expose manual Retry UI.
      failNetworkInit = true;
      fakePlatform.emitPlaybackError(initial.playerId);
      await pumpMicrotasks(tester);

      expect(fakePlatform.networkPlayers.length, 2);
      expect(fakePlatform.activePlayers, isEmpty);
      expect(find.text('Retry'), findsOneWidget);

      // Restore network health and tap Manual Retry -> recreates controller,
      // restores saved 6s position, and plays.
      failNetworkInit = false;
      await tester.tap(find.text('Retry'));
      await pumpMicrotasks(tester);

      expect(fakePlatform.networkPlayers.length, 3);
      final afterManualRetry = fakePlatform.networkPlayers.last;
      expect(afterManualRetry.disposed, isFalse);
      expect(afterManualRetry.isPlaying, isTrue);
      expect(afterManualRetry.seeks, contains(const Duration(seconds: 6)));
      expect(find.text('Retry'), findsNothing);
      expect(find.byType(VideoPlayer), findsOneWidget);

      // Also verify boundedness when automatic recovery initializes but
      // immediately errors again before advancing healthy playback:
      fakePlatform.emitPlaybackError(afterManualRetry.playerId);
      await pumpMicrotasks(tester);
      expect(fakePlatform.networkPlayers.length, 4);

      final autoRecovered = fakePlatform.networkPlayers.last;
      // Second immediate error without 2s of healthy progress must NOT spawn a 5th player.
      fakePlatform.emitPlaybackError(autoRecovered.playerId);
      await pumpMicrotasks(tester);

      expect(fakePlatform.networkPlayers.length, 4);
      expect(fakePlatform.activePlayers, isEmpty);
      expect(find.text('Retry'), findsOneWidget);
    },
  );

  testWidgets(
    'URL replacement during pending initialization disposes stale controller safely',
    (tester) async {
      final firstInitCompleter = Completer<PlatformException?>();
      fakePlatform.onInitialize = (instance, index) {
        if (index == 0) {
          return firstInitCompleter.future;
        }
        return null;
      };

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(body: MallCachedVideoPlayer(url: mallVideoA)),
          ),
        ),
      );
      await tester.pump();
      expect(fakePlatform.networkPlayers.length, 1);

      // Replace URL while video A initialization is still in-flight.
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(body: MallCachedVideoPlayer(url: mallVideoB)),
          ),
        ),
      );
      await pumpMicrotasks(tester);

      expect(fakePlatform.networkPlayers.length, 2);
      final playerA = fakePlatform.networkPlayers[0];
      final playerB = fakePlatform.networkPlayers[1];
      expect(playerB.initialized, isTrue);
      expect(playerB.isPlaying, isTrue);
      expect(playerB.dataSource.uri, contains(hashB));

      // Now let stale video A complete initialization; it must be disposed
      // immediately and never replace active player B.
      firstInitCompleter.complete(null);
      await pumpMicrotasks(tester);

      expect(playerA.disposed, isTrue);
      expect(playerB.disposed, isFalse);
      expect(fakePlatform.activePlayers, [playerB]);
    },
  );

  testWidgets('controller disposal occurs cleanly on widget unmount', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: MallCachedVideoPlayer(url: mallVideoA)),
        ),
      ),
    );
    await pumpMicrotasks(tester);
    expect(fakePlatform.activePlayers.length, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await pumpMicrotasks(tester);

    expect(fakePlatform.activePlayers, isEmpty);
    expect(fakePlatform.createdPlayers.every((p) => p.disposed), isTrue);

    // Unmounting while initialization is still pending also disposes cleanly.
    final pendingInit = Completer<PlatformException?>();
    fakePlatform.onInitialize = (_, _) => pendingInit.future;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: MallCachedVideoPlayer(url: mallVideoB)),
        ),
      ),
    );
    await tester.pump();
    expect(fakePlatform.createdPlayers.length, 2);

    await tester.pumpWidget(const SizedBox.shrink());
    pendingInit.complete(null);
    await pumpMicrotasks(tester);

    expect(fakePlatform.activePlayers, isEmpty);
    expect(fakePlatform.createdPlayers.every((p) => p.disposed), isTrue);
  });
}
