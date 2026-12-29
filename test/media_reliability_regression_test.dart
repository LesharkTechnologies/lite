// ignore_for_file: depend_on_referenced_packages

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/app/app_providers.dart';
import 'package:ispilo_lite/core/cache/media_local_store.dart';
import 'package:ispilo_lite/core/network/media_ticket_manager.dart';
import 'package:ispilo_lite/core/security/auth_session_coordinator.dart';
import 'package:ispilo_lite/core/security/secure_token_store.dart';
import 'package:ispilo_lite/features/auth/providers.dart';
import 'package:ispilo_lite/features/mall/data/mall_models.dart';
import 'package:ispilo_lite/features/mall/data/mall_repository.dart';
import 'package:ispilo_lite/features/mall/mall_product_detail_screen.dart';
import 'package:ispilo_lite/features/mall/providers.dart';
import 'package:ispilo_lite/features/mall/widgets/mall_cached_video_player.dart';
import 'package:ispilo_lite/features/mall/widgets/mall_story_viewer_screen.dart';
import 'package:ispilo_lite/features/social/data/social_repository.dart';
import 'package:ispilo_lite/features/social/social_video_pool.dart';
import 'package:ispilo_lite/features/social/social_video_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'test_helpers/fake_video_player_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const uuid = '123e4567-e89b-12d3-a456-426614174000';
  const storyHash = '44444444444444444444444444444444';
  const demoHash = '55555555555555555555555555555555';
  const socialHash = '66666666666666666666666666666666';

  final mallStoryVideoUrl =
      'https://lite.ispilo.co.ke/media/ispilolite/mall/videos/$uuid/2026/12/$storyHash.mp4';
  final mallDemoVideoUrl =
      'https://lite.ispilo.co.ke/media/ispilolite/mall/videos/$uuid/2026/12/$demoHash.mp4';
  final socialObjectKey =
      'ispilolite/social/videos/$uuid/2026/12/$socialHash.mp4';
  final socialVideoUrl = 'https://lite.ispilo.co.ke/media/$socialObjectKey';

  late VideoPlayerPlatform previousPlatform;
  late FakeVideoPlayerPlatform fakePlatform;
  late Directory tempRoot;
  late FakeAsyncDiskMediaLocalStore testStore;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    previousPlatform = VideoPlayerPlatform.instance;
    fakePlatform = FakeVideoPlayerPlatform(
      defaultDuration: const Duration(seconds: 18),
    );
    VideoPlayerPlatform.instance = fakePlatform;

    tempRoot = Directory.systemTemp.createTempSync('ispilo_media_reg_test_');
    testStore = FakeAsyncDiskMediaLocalStore(tempRoot);
    MediaLocalStore.debugInstance = testStore;
    await SocialVideoPool.instance.clearSession();
  });

  tearDown(() async {
    await SocialVideoPool.instance.clearSession();
    MediaLocalStore.debugInstance = null;
    VideoPlayerPlatform.instance = previousPlatform;
    if (tempRoot.existsSync()) {
      tempRoot.deleteSync(recursive: true);
    }
  });

  Future<void> pumpMicrotasks(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pump();
  }

  testWidgets(
    'Mall story video plays reliably and never requests media tickets',
    (tester) async {
      final ticketAdapter = _TicketTrackingAdapter(socialObjectKey);
      final ticketManager = MediaTicketManager(
        api: Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
          ..httpClientAdapter = ticketAdapter,
        sessions: AuthSessionCoordinator(_InMemoryTokenStore(null)),
      );
      addTearDown(ticketManager.dispose);

      final story = MallStory(
        id: 'story-1',
        shopId: 'shop-1',
        shopName: 'Nairobi Fiber Supplies',
        shopSlug: 'nairobi-fiber',
        listingTitle: 'GPON OLT 8-Port',
        caption: 'Fresh stock arrived today',
        mediaUrl: mallStoryVideoUrl,
        mediaKind: 'video',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            hasSessionProvider.overrideWith((ref) async => false),
            mediaTicketManagerProvider.overrideWithValue(ticketManager),
            mallRepositoryProvider.overrideWithValue(_StubMallRepository()),
          ],
          child: MaterialApp(home: MallStoryViewerScreen(stories: [story])),
        ),
      );
      await pumpMicrotasks(tester);

      expect(find.byType(MallCachedVideoPlayer), findsOneWidget);
      expect(find.byType(VideoPlayer), findsOneWidget);
      expect(fakePlatform.networkPlayers.length, 1);
      expect(fakePlatform.networkPlayers.single.isPlaying, isTrue);
      expect(
        Uri.parse(fakePlatform.networkPlayers.single.dataSource.uri!)
            .queryParameters
            .containsKey('mt'),
        isFalse,
      );
      expect(ticketAdapter.ticketCalls, 0);
    },
  );

  testWidgets(
    'Mall product demo video plays, recovers from playback failure, and never requests tickets',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ticketAdapter = _TicketTrackingAdapter(socialObjectKey);
      final ticketManager = MediaTicketManager(
        api: Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
          ..httpClientAdapter = ticketAdapter,
        sessions: AuthSessionCoordinator(_InMemoryTokenStore(null)),
      );
      addTearDown(ticketManager.dispose);

      final listing = MallListingSummary(
        id: 'listing-1',
        shopId: 'shop-1',
        shopName: 'Machakos Fiber Hub',
        shopSlug: 'machakos-fiber',
        title: 'Fusion Splicer AI-9',
        condition: 'new',
        priceMinor: 9500000,
        videoCount: 1,
        media: [
          MallListingMedia(
            mediaUploadId: 'vid-1',
            mediaUrl: mallDemoVideoUrl,
            mediaKind: 'video',
            position: 0,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            hasSessionProvider.overrideWith((ref) async => false),
            mediaTicketManagerProvider.overrideWithValue(ticketManager),
            mallRepositoryProvider.overrideWithValue(
              _StubMallRepository(
                detail: MallListingDetail(
                  listing: listing,
                  shop: const MallShopSummary(
                    id: 'shop-1',
                    shopNumber: 'ML-1001',
                    slug: 'machakos-fiber',
                    name: 'Machakos Fiber Hub',
                  ),
                  competingOffers: const [],
                ),
              ),
            ),
          ],
          child: MaterialApp(
            home: MallProductDetailScreen(initialListing: listing),
          ),
        ),
      );
      await pumpMicrotasks(tester);

      expect(find.text('Product Demo Video'), findsOneWidget);
      expect(find.byType(MallCachedVideoPlayer), findsOneWidget);
      expect(fakePlatform.networkPlayers.length, 1);

      final demoPlayer = fakePlatform.networkPlayers.single;
      expect(demoPlayer.isLooping, isTrue);
      expect(demoPlayer.isPlaying, isFalse);

      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();
      expect(demoPlayer.isPlaying, isTrue);

      demoPlayer.position = const Duration(seconds: 7);
      await tester.pump(const Duration(milliseconds: 150));

      // Trigger mid-playback failure; demo video auto-recovers at 7s playing.
      fakePlatform.emitPlaybackError(demoPlayer.playerId);
      await pumpMicrotasks(tester);

      expect(demoPlayer.disposed, isTrue);
      expect(fakePlatform.networkPlayers.length, 2);
      final recovered = fakePlatform.networkPlayers.last;
      expect(recovered.isPlaying, isTrue);
      expect(recovered.isLooping, isTrue);
      expect(recovered.seeks, contains(const Duration(seconds: 7)));
      expect(ticketAdapter.ticketCalls, 0);
    },
  );

  testWidgets(
    'Protected social video uses tickets, recovers boundedly restoring position/state, and avoids duplicate controllers',
    (tester) async {
      final ticketAdapter = _TicketTrackingAdapter(socialObjectKey);
      final ticketManager = MediaTicketManager(
        api: Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
          ..httpClientAdapter = ticketAdapter,
        sessions: AuthSessionCoordinator(
          _InMemoryTokenStore(
            const TokenPair(accessToken: 'jwt-access', refreshToken: 'jwt-ref'),
          ),
        ),
      );
      addTearDown(ticketManager.dispose);

      final socialMedia = SocialMedia(
        url: socialVideoUrl,
        type: 'video/mp4',
        width: 720,
        height: 1280,
        durationMs: 18000,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mediaTicketManagerProvider.overrideWithValue(ticketManager),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 360,
                height: 640,
                child: SocialVideoTile(
                  media: socialMedia,
                  surface: 'reels',
                  reel: true,
                  autoPlay: true,
                ),
              ),
            ),
          ),
        ),
      );
      await pumpMicrotasks(tester);

      // 1. Protected social video issued 1 ticket and attached ?mt= token.
      expect(ticketAdapter.ticketCalls, 1);
      expect(fakePlatform.networkPlayers.length, 1);
      final first = fakePlatform.networkPlayers.first;
      expect(
        Uri.parse(first.dataSource.uri!).queryParameters['mt'],
        hasLength(64),
      );
      expect(first.isPlaying, isTrue);

      // Advance position to 5 seconds.
      first.position = const Duration(seconds: 5);
      await tester.pump(const Duration(milliseconds: 150));

      // 2. Emit playback error on reel tile -> bounded auto-recovery restores
      // position (5s) and playing state without unnecessary ticket refresh.
      await testStore.invalidate(
        socialVideoUrl,
        tier: MediaStorageTier.ephemeralCache,
      );
      fakePlatform.emitPlaybackError(first.playerId);
      await pumpMicrotasks(tester);

      expect(first.disposed, isTrue);
      final recovered = fakePlatform.activePlayers.single;
      expect(recovered.isPlaying, isTrue);
      expect(recovered.seeks, contains(const Duration(seconds: 5)));
      expect(ticketAdapter.ticketCalls, 1);

      // 3. Second immediate error in same failure cycle stops auto-recovery
      // and exposes manual Retry UI.
      fakePlatform.emitPlaybackError(recovered.playerId);
      await pumpMicrotasks(tester);

      expect(find.text('Retry'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await SocialVideoPool.instance.clearSession();
      await tester.pump();
    },
  );

  test('SocialVideoPool deduplicates concurrent recovery and refreshes tickets only when required', () async {
    final ticketAdapter = _TicketTrackingAdapter(socialObjectKey);
    final ticketManager = MediaTicketManager(
      api: Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
        ..httpClientAdapter = ticketAdapter,
      sessions: AuthSessionCoordinator(
        _InMemoryTokenStore(
          const TokenPair(accessToken: 'jwt-access', refreshToken: 'jwt-ref'),
        ),
      ),
    );
    addTearDown(ticketManager.dispose);

    final uri = Uri.parse(socialVideoUrl);
    final initial = await SocialVideoPool.instance.acquire(
      uri,
      ticketManager,
      surface: 'dedup_surface',
    );
    expect(initial.value.isInitialized, isTrue);
    expect(ticketAdapter.ticketCalls, 1);

    // Concurrent recover() calls share a single replacement controller and
    // reuse the still-fresh cached ticket without re-issuing.
    final concurrent = await Future.wait([
      SocialVideoPool.instance.recover(
        uri,
        ticketManager,
        surface: 'dedup_surface',
        wantPlaying: true,
        muted: false,
      ),
      SocialVideoPool.instance.recover(
        uri,
        ticketManager,
        surface: 'dedup_surface',
        wantPlaying: true,
        muted: false,
      ),
    ]);
    expect(identical(concurrent[0], concurrent[1]), isTrue);
    expect(ticketAdapter.ticketCalls, 1);
    expect(fakePlatform.networkPlayers.length, 2);
    expect(fakePlatform.activePlayers.length, 1);

    // When a pooled controller's ticket is near expiry (within renewalMargin),
    // recover refreshes the ticket.
    ticketAdapter.expiresInSeconds = 15;
    ticketManager.invalidate(socialObjectKey);
    await SocialVideoPool.instance.acquire(
      uri,
      ticketManager,
      surface: 'expiring_surface',
    );
    expect(ticketAdapter.ticketCalls, 2);

    ticketAdapter.expiresInSeconds = 240;
    await SocialVideoPool.instance.recover(
      uri,
      ticketManager,
      surface: 'expiring_surface',
    );
    expect(ticketAdapter.ticketCalls, 3);
  });
}

class _InMemoryTokenStore implements TokenStore {
  _InMemoryTokenStore(this.value);
  TokenPair? value;

  @override
  Future<void> clear() async => value = null;

  @override
  Future<TokenPair?> read() async => value;

  @override
  Future<void> write(TokenPair tokens) async => value = tokens;
}

class _TicketTrackingAdapter implements HttpClientAdapter {
  _TicketTrackingAdapter(this.expectedKey);

  final String expectedKey;
  int ticketCalls = 0;
  int expiresInSeconds = 240;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    ticketCalls++;
    final tokenHex = ticketCalls.toRadixString(16).padLeft(64, 'a');
    return ResponseBody.fromString(
      jsonEncode({
        'success': true,
        'data': {
          'ticket': tokenHex,
          'key': expectedKey,
          'expires_at': DateTime.now()
              .toUtc()
              .add(Duration(seconds: expiresInSeconds))
              .toIso8601String(),
          'expires_in': expiresInSeconds,
        },
      }),
      201,
      headers: const {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _StubMallRepository extends MallRepository {
  _StubMallRepository({this.detail})
    : super(tokens: _InMemoryTokenStore(null), dio: Dio());

  final MallListingDetail? detail;

  @override
  Future<List<MallStory>> fetchActiveStories({
    String? shopId,
    int limit = 24,
    int offset = 0,
  }) async => const <MallStory>[];

  @override
  Future<MallListingDetail> fetchListingDetail(String listingId) async {
    if (detail != null) return detail!;
    throw UnimplementedError();
  }

  @override
  Future<List<MallListingSummary>> fetchPeopleAlsoViewed(
    String listingId, {
    int limit = 8,
  }) async => const <MallListingSummary>[];

  @override
  Future<List<MallListingSummary>> fetchYouMayAlsoLike(
    String listingId, {
    int limit = 8,
  }) async => const <MallListingSummary>[];
}
