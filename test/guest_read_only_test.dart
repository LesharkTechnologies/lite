import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ispilo_lite/app/app_providers.dart';
import 'package:ispilo_lite/core/preferences/app_preferences.dart';
import 'package:ispilo_lite/core/security/secure_token_store.dart';
import 'package:ispilo_lite/features/auth/providers.dart';
import 'package:ispilo_lite/features/home/widgets/home_discovery_sections.dart';
import 'package:ispilo_lite/features/mall/data/mall_models.dart';
import 'package:ispilo_lite/features/mall/data/mall_repository.dart';
import 'package:ispilo_lite/features/mall/mall_product_detail_screen.dart';
import 'package:ispilo_lite/features/mall/mall_shell_screen.dart';
import 'package:ispilo_lite/features/mall/mall_shop_storefront_screen.dart';
import 'package:ispilo_lite/features/mall/providers.dart';
import 'package:ispilo_lite/features/showcase/data/showcase_post_model.dart';
import 'package:ispilo_lite/features/showcase/widgets/showcase_post_card.dart';
import 'package:ispilo_lite/features/social/social_user_search_screen.dart';
import 'package:ispilo_lite/features/stack/stack_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shop = MallShopSummary(
  id: 'shop-1',
  shopNumber: 'ILO-SHOP-1',
  slug: 'machakos-fiber',
  name: 'Machakos Fiber Hub',
  description: 'Routers, fibre and networking gear.',
  shopType: 'retail',
  countyName: 'Machakos',
  townName: 'Machakos',
  totalListings: 1,
  inStockListings: 1,
  averageRating: 4.5,
  reviewCount: 3,
  followerCount: 12,
);

const _listing = MallListingSummary(
  id: 'listing-1',
  shopId: 'shop-1',
  shopName: 'Machakos Fiber Hub',
  shopSlug: 'machakos-fiber',
  title: 'MikroTik RB5009UG+S+IN',
  description: 'Nine-port rack router for fibre and hotspot deployments.',
  condition: 'new',
  priceMinor: 3250000,
  brandName: 'MikroTik',
  productSize: 'RB5009',
  quantity: 3,
  countyName: 'Machakos',
  townName: 'Machakos',
);

const _detail = MallListingDetail(
  listing: _listing,
  shop: _shop,
  competingOffers: [],
);

const _storefront = MallShopStorefront(shop: _shop, products: [_listing]);

MallDiscoverySnapshot _snapshot() => const MallDiscoverySnapshot(
  categories: [],
  shops: [_shop],
  listings: [_listing],
);

class _EmptyTokenStore implements TokenStore {
  @override
  Future<TokenPair?> read() async => null;

  @override
  Future<void> write(TokenPair tokens) async {}

  @override
  Future<void> clear() async {}
}

class _RecordingMallRepository extends MallRepository {
  _RecordingMallRepository() : super(tokens: _EmptyTokenStore(), dio: Dio());

  int listingClicks = 0;
  int sponsorshipClicks = 0;
  int cartAdds = 0;
  int wishlistAdds = 0;
  int follows = 0;
  int shopChats = 0;
  int quoteRequests = 0;

  int get writeCalls =>
      listingClicks +
      sponsorshipClicks +
      cartAdds +
      wishlistAdds +
      follows +
      shopChats +
      quoteRequests;

  @override
  Future<MallListingDetail> fetchListingDetail(String listingId) async =>
      _detail;

  @override
  Future<List<MallListingSummary>> fetchYouMayAlsoLike(
    String listingId, {
    int limit = 10,
  }) async => const [];

  @override
  Future<List<MallListingSummary>> fetchPeopleAlsoViewed(
    String listingId, {
    int limit = 10,
  }) async => const [];

  @override
  Future<MallShopStorefront> fetchShopStorefront(
    String shopSlug, {
    String? shelfId,
  }) async => _storefront;

  @override
  Future<void> recordListingClick(String listingId) async {
    listingClicks++;
  }

  @override
  Future<void> recordSponsorshipClick(String sponsorshipId) async {
    sponsorshipClicks++;
  }

  @override
  Future<void> addToCart({required String listingId, int quantity = 1}) async {
    cartAdds++;
  }

  @override
  Future<void> addToWishlist(String listingId) async {
    wishlistAdds++;
  }

  @override
  Future<void> followShop(String shopSlug) async {
    follows++;
  }

  @override
  Future<String> openShopChat(String shopSlug) async {
    shopChats++;
    return 'conversation-1';
  }

  @override
  Future<String> openShopChatAndRequestQuote({
    required String shopSlug,
    required String listingId,
    required String productTitle,
  }) async {
    quoteRequests++;
    return 'conversation-1';
  }
}

void main() {
  testWidgets('guest home displays Mall products from discovery', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mallEnabledProvider.overrideWithValue(true),
          mallDiscoveryProvider.overrideWith((ref) async => _snapshot()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: HomeMallProductsRail(seed: 7)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Mall products (1)'), findsOneWidget);
    expect(find.text('MikroTik RB5009UG+S+IN'), findsOneWidget);
    expect(find.text('Machakos Fiber Hub'), findsOneWidget);
  });

  testWidgets('guest Mall shell shows products read-only and never tracks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _RecordingMallRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          hasSessionProvider.overrideWith((ref) async => false),
          mallEnabledProvider.overrideWithValue(true),
          mallDiscoveryProvider.overrideWith((ref) async => _snapshot()),
          mallRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: MallShellScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('MikroTik RB5009UG+S+IN'), findsOneWidget);
    expect(find.textContaining('Browsing products read-only'), findsOneWidget);
    expect(find.byTooltip('My Cart'), findsNothing);
    expect(find.text('My Shop'), findsNothing);
    expect(find.byIcon(Icons.add_rounded), findsNothing);

    await tester.tap(find.text('MikroTik RB5009UG+S+IN'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Read-only product view'), findsOneWidget);
    expect(find.textContaining('Read-only · Sign in to buy'), findsOneWidget);
    expect(find.text('Add to Cart'), findsNothing);
    expect(repo.writeCalls, 0);
  });

  testWidgets('guest product detail is read-only and gates the buy CTA', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _RecordingMallRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          hasSessionProvider.overrideWith((ref) async => false),
          mallRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: MallProductDetailScreen(initialListing: _listing),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Read-only product view'), findsOneWidget);
    expect(find.byTooltip('Save to Wishlist'), findsNothing);
    expect(find.byTooltip('Ask Seller for Quotation'), findsNothing);
    expect(find.text('Chat directly with seller'), findsNothing);
    expect(find.text('Add to Cart'), findsNothing);
    expect(find.textContaining('Read-only · Sign in to buy'), findsOneWidget);
    expect(repo.writeCalls, 0);

    await tester.tap(find.textContaining('Read-only · Sign in to buy'));
    await tester.pumpAndSettle();

    expect(find.text('Sign in to continue'), findsOneWidget);
    expect(
      find.text('Sign in to save, chat, or buy this product and return to it.'),
      findsOneWidget,
    );
    expect(repo.writeCalls, 0);
  });

  testWidgets('guest shop storefront is read-only and opens products', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _RecordingMallRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          hasSessionProvider.overrideWith((ref) async => false),
          mallRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: MallShopStorefrontScreen(
            shopSlug: 'machakos-fiber',
            shopName: 'Machakos Fiber Hub',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Machakos Fiber Hub'), findsWidgets);
    expect(find.textContaining('Read-only shop view'), findsOneWidget);
    expect(find.text('Follow Shop'), findsNothing);
    expect(find.text('Chat with Seller'), findsNothing);
    expect(find.text('+ Cart'), findsNothing);
    expect(find.text('MikroTik RB5009UG+S+IN'), findsOneWidget);

    await tester.tap(find.text('MikroTik RB5009UG+S+IN'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Read-only product view'), findsOneWidget);
    expect(find.text('Add to Cart'), findsNothing);
    expect(repo.writeCalls, 0);
  });

  testWidgets('guest showcase post shows comments read-only without writes', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 27, 10);
    final post = ShowcasePost(
      id: 'post-1',
      userId: 'user-1',
      authorRole: 'technician',
      authorName: 'Jane Wanjiku',
      authorUsername: 'janewanjiku',
      authorAvatar: '',
      title: 'Fibre termination',
      description: 'Completed a clean 12-port splice enclosure.',
      mediaUrls: const [],
      status: 'published',
      createdAt: now,
      updatedAt: now,
      likeCount: 4,
      commentCount: 1,
      hasLiked: false,
      comments: [
        PostComment(
          id: 'comment-1',
          postId: 'post-1',
          userId: 'user-2',
          authorName: 'Brian Otieno',
          authorUsername: 'briano',
          authorAvatar: '',
          content: 'Great work!',
          createdAt: now,
          updatedAt: now,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [hasSessionProvider.overrideWith((ref) async => false)],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ShowcasePostCard(post: post),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Like'), findsNothing);
    expect(find.text('View comments (read-only)'), findsOneWidget);

    await tester.tap(find.text('View comments (read-only)'));
    await tester.pumpAndSettle();

    expect(find.text('Great work!'), findsOneWidget);
    expect(find.text('Comments are read-only for guests.'), findsOneWidget);
    expect(find.text('Write a comment...'), findsNothing);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('guest social profile keeps chat behind sign-in', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [hasSessionProvider.overrideWith((ref) async => false)],
        child: const MaterialApp(
          home: SocialUserProfileScreen(
            userId: 'user-1',
            name: 'Jane Wanjiku',
            role: 'customer',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Start chat'), findsNothing);
    expect(find.text('Sign in to chat'), findsOneWidget);
    expect(find.textContaining('Read-only profile preview'), findsOneWidget);
  });

  testWidgets(
    'guest Stack discussion is read-only with no save/follow writes',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final preferences = await AppPreferences.load();
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final question = <String, dynamic>{
        'id': 'question-1',
        'title': 'PPPoE drops every five minutes',
        'body': 'Customer router reconnects repeatedly under load.',
        'author_id': 'author-1',
        'author_username': 'wanjiku_isp',
        'author_role': 'isp',
        'likes': 5,
        'dislikes': 1,
        'viewer_vote': 0,
        'bookmarked': false,
        'following': false,
        'comments': [
          {
            'id': 'comment-1',
            'body': 'Check MTU and signal margin first.',
            'author_id': 'author-2',
            'author_username': 'brian_tech',
          },
        ],
        'answers': [
          {
            'id': 'answer-1',
            'body': 'Inspect the fibre signal and PPPoE session logs.',
            'author_id': 'author-2',
            'author_username': 'brian_tech',
            'likes': 2,
            'dislikes': 0,
            'viewer_vote': 0,
            'comments': const [],
          },
        ],
        'answer_count': 1,
        'attachments': const [],
        'tags': const [],
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(preferences),
            hasSessionProvider.overrideWith((ref) async => false),
            stackQuestionProvider.overrideWith((ref, id) async => question),
          ],
          child: const MaterialApp(
            home: StackQuestionDetailScreen(questionID: 'question-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PPPoE drops every five minutes'), findsOneWidget);
      expect(find.text('Check MTU and signal margin first.'), findsOneWidget);
      expect(
        find.text(
          'Read-only discussion · Sign in to vote, save, follow, or reply.',
        ),
        findsOneWidget,
      );
      expect(find.text('Save'), findsNothing);
      expect(find.text('Follow'), findsNothing);
      expect(find.text('Add comment'), findsNothing);
      expect(find.text('Helpful'), findsNothing);
      expect(find.byTooltip('Rate discussion'), findsNothing);
      expect(
        tester
            .widget<ActionChip>(find.widgetWithText(ActionChip, '5 likes'))
            .onPressed,
        isNull,
      );
    },
  );
}
