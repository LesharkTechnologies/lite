import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ispilo_lite/app/app_providers.dart';
import 'package:ispilo_lite/core/preferences/app_preferences.dart';
import 'package:ispilo_lite/core/security/secure_token_store.dart';
import 'package:ispilo_lite/features/auth/providers.dart';
import 'package:ispilo_lite/features/discovery/data/customer_with_jobs_card.dart';
import 'package:ispilo_lite/features/discovery/data/discovery_repository.dart';
import 'package:ispilo_lite/features/discovery/data/platform_summary.dart';
import 'package:ispilo_lite/features/discovery/marketplace_screen.dart';
import 'package:ispilo_lite/features/discovery/providers.dart';
import 'package:ispilo_lite/features/mall/data/mall_models.dart';
import 'package:ispilo_lite/features/mall/data/mall_repository.dart';
import 'package:ispilo_lite/features/mall/mall_shell_screen.dart';
import 'package:ispilo_lite/features/mall/providers.dart';
import 'package:ispilo_lite/features/mall/widgets/mall_inline_ad_card.dart';
import 'package:ispilo_lite/widgets/entity_card.dart';

class _EmptyTokenStore implements TokenStore {
  @override
  Future<TokenPair?> read() async => null;

  @override
  Future<void> write(TokenPair tokens) async {}

  @override
  Future<void> clear() async {}
}

class _FakeMallRepository extends MallRepository {
  _FakeMallRepository({this.fallbackDiscovery, this.storefront})
    : super(tokens: _EmptyTokenStore(), dio: Dio());

  final MallDiscoverySnapshot? fallbackDiscovery;
  final MallShopStorefront? storefront;
  int fetchDiscoveryCalls = 0;
  int impressionCalls = 0;
  int clickCalls = 0;
  String? requestedShopSlug;

  @override
  Future<MallDiscoverySnapshot> fetchDiscovery({
    String? countyCode,
    String? townCode,
    String? randomSeed,
  }) async {
    fetchDiscoveryCalls++;
    return fallbackDiscovery ??
        const MallDiscoverySnapshot(categories: [], shops: [], listings: []);
  }

  @override
  Future<MallShopStorefront> fetchShopStorefront(
    String shopSlug, {
    String? shelfId,
  }) async {
    requestedShopSlug = shopSlug;
    final value = storefront;
    if (value == null) throw StateError('No storefront configured');
    return value;
  }

  @override
  Future<void> recordSponsorshipImpression(String sponsorshipId) async {
    impressionCalls++;
  }

  @override
  Future<void> recordSponsorshipClick(String sponsorshipId) async {
    clickCalls++;
  }
}

const _shop = MallShopSummary(
  id: '11111111-1111-1111-1111-111111111111',
  shopNumber: 'ILO-SHOP-2',
  slug: 'fallback-fiber',
  name: 'Fallback Fiber Shop',
  description: 'Networking gear.',
  shopType: 'retail',
  countyName: 'Nairobi',
  townName: 'Westlands',
  totalListings: 1,
  inStockListings: 1,
  averageRating: 4.6,
  reviewCount: 4,
  followerCount: 8,
);

const _listing = MallListingSummary(
  id: 'listing-2',
  shopId: '11111111-1111-1111-1111-111111111111',
  shopName: 'Fallback Fiber Shop',
  shopSlug: 'fallback-fiber',
  title: 'Outdoor WiFi Bridge',
  description: 'Long range wireless bridge.',
  condition: 'new',
  priceMinor: 1250000,
  brandName: 'Ubiquiti',
  productSize: 'LiteBeam',
  quantity: 2,
  countyName: 'Nairobi',
  townName: 'Westlands',
);

const _storefront = MallShopStorefront(shop: _shop, products: [_listing]);

const _fallbackSnapshot = MallDiscoverySnapshot(
  categories: [],
  shops: [_shop],
  listings: [_listing],
);

void main() {
  test(
    'CustomerWithJobsCard parses public fields and builds username card',
    () {
      final card = CustomerWithJobsCard.fromJson({
        'customer_id': 'customer-1',
        'name': 'Brian Otieno',
        'username': '@brian_otieno',
        'primary_name': 'Brian O.',
        'identity_status': 'verified',
        'badge_label': 'Verified customer',
        'icon_url': 'https://media.ispilo.co.ke/avatar.jpg',
        'county': 'Nairobi',
        'town': 'Westlands',
        'active_jobs_count': 2,
        'latest_job_title': 'Install fibre to third floor',
        'latest_job_service': 'fibre_installation',
        'latest_job_budget': 4500.5,
        'latest_job_date': '2026-12-20T10:00:00Z',
        'isp_id': 'isp-1',
        'isp_name': 'Nairobi Fiber',
      });

      expect(card.customerId, 'customer-1');
      expect(card.publicName, '@brian_otieno');
      expect(card.verified, isTrue);
      expect(card.location, 'Westlands, Nairobi');
      expect(card.latestJobLabel, 'Install fibre to third floor');
      expect(card.activeJobsCount, 2);
      expect(card.latestJobBudget, 4500.5);
      expect(card.latestJobDate, isNotNull);
      expect(card.ispName, 'Nairobi Fiber');

      final entity = card.toEntityCard();
      expect(entity.kind, EntityKind.customer);
      expect(entity.id, 'customer-1');
      expect(entity.title, '@brian_otieno');
      expect(entity.verified, isTrue);
      expect(entity.meta, ['Westlands, Nairobi']);
      expect(
        entity.chips,
        containsAll(<String>[
          '2 active jobs',
          'Install fibre to third floor',
          'Nairobi Fiber',
        ]),
      );
      expect(entity.price?.amount, 4500.5);
      expect(entity.availability?.label, '2 open requests');
      expect(entity.imageUrl, 'https://media.ispilo.co.ke/avatar.jpg');

      final fallback = CustomerWithJobsCard.fromJson({
        'id': 'customer-2',
        'primary_name': 'Primary Only',
        'name': 'Legal Name',
        'active_jobs_count': 0,
      });
      expect(fallback.publicName, 'Primary Only');
      expect(fallback.toEntityCard().availability, isNull);
    },
  );

  testWidgets('kind=customer_with_jobs routes to customer cards read-only', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final preferences = await AppPreferences.load();
    var ispLoads = 0;
    final customer = CustomerWithJobsCard.fromJson({
      'customer_id': 'customer-1',
      'name': 'Brian Otieno',
      'username': 'brian_otieno',
      'identity_status': 'verified',
      'badge_label': 'Verified customer',
      'county': 'Nairobi',
      'town': 'Westlands',
      'active_jobs_count': 2,
      'latest_job_title': 'Install fibre to third floor',
      'latest_job_budget': 4500,
      'isp_name': 'Nairobi Fiber',
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(preferences),
          hasSessionProvider.overrideWith((ref) async => false),
          platformSummaryProvider(null)
              .overrideWith((ref) async => PlatformSummary.empty),
          allIspsProvider(null).overrideWith((ref) async {
            ispLoads++;
            const snapshot = IspDiscoverySnapshot(cards: [], isStale: false);
            return snapshot;
          }),
          allCustomersWithJobsProvider(null)
              .overrideWith((ref) async => [customer]),
        ],
        child: const MaterialApp(
          home: MarketplaceScreen(initialKind: 'customer_with_jobs'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(ispLoads, 0);
    expect(find.text('@brian_otieno'), findsOneWidget);
    expect(find.text('2 active jobs'), findsOneWidget);
    expect(find.text('Install fibre to third floor'), findsOneWidget);
    expect(find.text('Legal Name'), findsNothing);

    await tester.tap(find.text('@brian_otieno'));
    await tester.pumpAndSettle();

    expect(find.text('Latest request'), findsOneWidget);
    expect(find.text('View public profile'), findsOneWidget);
    expect(
      find.text(
        'Public customer preview only. Sign in to contact or apply for open jobs.',
      ),
      findsOneWidget,
    );
    expect(find.text('Contact customer'), findsNothing);
    expect(find.text('Apply for job'), findsNothing);
  });

  testWidgets('inline ad target_url wins over target type and tracks once', (
    tester,
  ) async {
    final repo = _FakeMallRepository();
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: MallInlineAdCard(
              ad: MallSponsoredItem(
                id: 'sponsor-1',
                targetType: 'shop',
                targetId: 'shop-1',
                targetUrl: '/exact-promo',
                slot: 'social_feed',
                headline: 'Exact URL promo',
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/exact-promo',
          builder: (_, _) => const Scaffold(
            body: Center(child: Text('Exact promo destination')),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          hasSessionProvider.overrideWith((ref) async => true),
          mallRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(repo.impressionCalls, 1);
    expect(repo.clickCalls, 0);

    await tester.tap(find.text('Exact URL promo'));
    await tester.pumpAndSettle();

    expect(repo.clickCalls, 1);
    expect(repo.fetchDiscoveryCalls, 0);
    expect(find.text('Exact promo destination'), findsOneWidget);
  });

  testWidgets('inline shop ad retries fresh discovery for exact shop', (
    tester,
  ) async {
    final repo = _FakeMallRepository(
      fallbackDiscovery: _fallbackSnapshot,
      storefront: _storefront,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          hasSessionProvider.overrideWith((ref) async => false),
          mallDiscoveryProvider.overrideWith(
            (ref) async => const MallDiscoverySnapshot(
              categories: [],
              shops: [],
              listings: [],
            ),
          ),
          mallRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: MallInlineAdCard(
              ad: MallSponsoredItem(
                id: 'sponsor-2',
                targetType: 'shop',
                targetId: '11111111-1111-1111-1111-111111111111',
                slot: 'stack_feed',
                headline: 'Shop fallback promo',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Shop fallback promo'));
    await tester.pumpAndSettle();

    expect(repo.fetchDiscoveryCalls, 1);
    expect(repo.requestedShopSlug, 'fallback-fiber');
    expect(repo.clickCalls, 0);
    expect(repo.impressionCalls, 0);
    expect(find.text('Fallback Fiber Shop'), findsWidgets);
  });

  testWidgets('MallShell sponsored card opens exact local target URL', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _FakeMallRepository();
    const snapshot = MallDiscoverySnapshot(
      categories: [],
      shops: [],
      listings: [],
      sponsored: [
        MallSponsoredItem(
          id: 'sponsor-3',
          targetType: 'shop',
          targetId: 'shop-1',
          targetUrl: '/shell-promo',
          slot: 'home_hero',
          headline: 'Shell local promo',
        ),
      ],
    );
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (_, _) => const MallShellScreen()),
        GoRoute(
          path: '/shell-promo',
          builder: (_, _) => const Scaffold(
            body: Center(child: Text('Shell exact destination')),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mallEnabledProvider.overrideWithValue(true),
          hasSessionProvider.overrideWith((ref) async => false),
          mallDiscoveryProvider.overrideWith((ref) async => snapshot),
          mallRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Shell local promo').first);
    await tester.pumpAndSettle();

    expect(repo.clickCalls, 0);
    expect(repo.impressionCalls, 0);
    expect(repo.fetchDiscoveryCalls, 0);
    expect(find.text('Shell exact destination'), findsOneWidget);
  });
}
