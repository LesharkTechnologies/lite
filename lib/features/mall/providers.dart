import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import '../../core/config/mall_config.dart';
import '../../core/network/auth_interceptor.dart';
import 'data/mall_models.dart';
import 'data/mall_repository.dart';

/// In-memory stale-while-revalidate cache so auto-refresh and pull-to-refresh
/// never blank out or break the Mall UI when the network blips.
class _MallResilientCache {
  final Map<String, MallDiscoverySnapshot> discovery = {};
  List<MallPlan>? plans;
  MallAccountProfile? myAccount;
  List<MallShopSummary>? myShops;
  final Map<String, MallShopPlanStatus> shopPlanStatus = {};
  final Map<String, MallShopStorefront> storefronts = {};
  final Map<String, List<MallListingSummary>> shelfProducts = {};
  final Map<String, List<MallSponsoredItem>> feedAds = {};
}

final _mallCache = _MallResilientCache();

/// Override in tests or staging toggles to exercise the Mall shell.
final mallEnabledProvider = Provider<bool>((ref) => MallConfig.enabled);

final mallGadgetRequestsProvider = FutureProvider.autoDispose
    .family<List<MallBuyerRequest>, String>((ref, query) async {
      return ref
          .watch(mallRepositoryProvider)
          .fetchPublicGadgetRequests(query: query);
    });

final mallRepositoryProvider = Provider<MallRepository>((ref) {
  final tokens = ref.watch(secureTokenStoreProvider);
  final sessions = ref.watch(authSessionCoordinatorProvider);
  final dio = Dio(
    BaseOptions(
      baseUrl: MallConfig.baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: const {
        'Accept': 'application/json',
        'Cache-Control': 'no-cache, no-store',
        'Pragma': 'no-cache',
      },
    ),
  );
  dio.interceptors.add(
    AuthInterceptor(
      dio: dio,
      tokens: tokens,
      sessions: sessions,
      refresh: ref.watch(authApiProvider).refresh,
      refresher: ref.watch(sessionTokenRefresherProvider),
      apiOrigin: Uri.parse(MallConfig.baseUrl),
    ),
  );
  ref.onDispose(dio.close);
  return MallRepository(tokens: tokens, dio: dio);
});

final mallDiscoveryProvider = FutureProvider.autoDispose<MallDiscoverySnapshot>(
  (ref) async {
    final county = ref.watch(selectedCountyProvider);
    final cacheKey = county?.trim().toLowerCase() ?? '_all_';
    try {
      final fresh = await ref
          .watch(mallRepositoryProvider)
          .fetchDiscovery(countyCode: county);
      _mallCache.discovery[cacheKey] = fresh;
      return fresh;
    } catch (_) {
      final cached = _mallCache.discovery[cacheKey];
      if (cached != null) return cached;
      rethrow;
    }
  },
);

final mallPlansProvider = FutureProvider.autoDispose<List<MallPlan>>((
  ref,
) async {
  try {
    final fresh = await ref.watch(mallRepositoryProvider).fetchPlans();
    _mallCache.plans = fresh;
    return fresh;
  } catch (_) {
    final cached = _mallCache.plans;
    if (cached != null) return cached;
    rethrow;
  }
});

final mallSponsorshipPlansProvider =
    FutureProvider.autoDispose<List<MallSponsorshipPlan>>((ref) async {
      return ref.watch(mallRepositoryProvider).fetchSponsorshipPlans();
    });

final mallAdminSponsorshipPlansProvider =
    FutureProvider.autoDispose<List<MallSponsorshipPlan>>((ref) async {
      return ref.watch(mallRepositoryProvider).adminListSponsorshipPlans();
    });

/// Admin sponsorship queue. Key format: `state|slot|shopId` (empty = all).
final mallAdminSponsorshipsProvider = FutureProvider.autoDispose
    .family<List<MallSponsoredItem>, String>((ref, key) async {
      final parts = key.split('|');
      final state = parts.isNotEmpty ? parts[0] : '';
      final slot = parts.length > 1 ? parts[1] : '';
      final shopId = parts.length > 2 ? parts[2] : '';
      return ref
          .watch(mallRepositoryProvider)
          .adminListSponsorships(state: state, slot: slot, shopId: shopId);
    });

final mallMyAccountProvider = FutureProvider.autoDispose<MallAccountProfile>((
  ref,
) async {
  try {
    final fresh = await ref.watch(mallRepositoryProvider).fetchMyAccount();
    _mallCache.myAccount = fresh;
    return fresh;
  } catch (_) {
    return _mallCache.myAccount ?? const MallAccountProfile(isSeller: false);
  }
});

final mallMyShopsProvider = FutureProvider.autoDispose<List<MallShopSummary>>((
  ref,
) async {
  try {
    final fresh = await ref.watch(mallRepositoryProvider).fetchMyShops();
    _mallCache.myShops = fresh;
    return fresh;
  } catch (_) {
    final cached = _mallCache.myShops;
    if (cached != null) return cached;
    rethrow;
  }
});

final mallShopPlanStatusProvider = FutureProvider.autoDispose
    .family<MallShopPlanStatus, String>((ref, shopId) async {
      try {
        final fresh = await ref
            .watch(mallRepositoryProvider)
            .fetchMyShopPlanStatus(shopId);
        _mallCache.shopPlanStatus[shopId] = fresh;
        return fresh;
      } catch (_) {
        final cached = _mallCache.shopPlanStatus[shopId];
        if (cached != null) return cached;
        rethrow;
      }
    });

final mallShopStorefrontProvider = FutureProvider.autoDispose
    .family<MallShopStorefront, String>((ref, shopSlug) async {
      try {
        final fresh = await ref
            .watch(mallRepositoryProvider)
            .fetchShopStorefront(shopSlug);
        _mallCache.storefronts[shopSlug] = fresh;
        return fresh;
      } catch (_) {
        final cached = _mallCache.storefronts[shopSlug];
        if (cached != null) return cached;
        rethrow;
      }
    });

final mallShopProductsByShelfProvider = FutureProvider.autoDispose
    .family<List<MallListingSummary>, ({String shopSlug, String? shelfId})>((
      ref,
      arg,
    ) async {
      final key = '${arg.shopSlug}|${arg.shelfId ?? '_all_'}';
      try {
        final fresh = await ref
            .watch(mallRepositoryProvider)
            .fetchShopProducts(arg.shopSlug, shelfId: arg.shelfId);
        _mallCache.shelfProducts[key] = fresh;
        return fresh;
      } catch (_) {
        final cached = _mallCache.shelfProducts[key];
        if (cached != null) return cached;
        rethrow;
      }
    });

/// Per-client randomized sponsored ads for inline placement in Social & Stack feeds.
/// Returns cached or empty list safely when Mall is disabled or unreachable.
final mallFeedAdsProvider = FutureProvider.autoDispose
    .family<List<MallSponsoredItem>, String>((ref, slot) async {
      if (!ref.watch(mallEnabledProvider)) return const [];
      try {
        final pair = await ref.read(secureTokenStoreProvider).read();
        final viewerKey = pair?.accessToken.isNotEmpty == true
            ? pair!.accessToken.hashCode.toString()
            : '';
        final items = await ref
            .read(mallRepositoryProvider)
            .fetchSponsored(slot: slot, viewerKey: viewerKey, limit: 8);
        if (items.isNotEmpty) {
          _mallCache.feedAds[slot] = items;
          return items;
        }
        final fallback = await ref
            .read(mallRepositoryProvider)
            .fetchSponsored(viewerKey: viewerKey, limit: 8);
        if (fallback.isNotEmpty) {
          _mallCache.feedAds[slot] = fallback;
        }
        return fallback;
      } catch (_) {
        return _mallCache.feedAds[slot] ?? const [];
      }
    });

class MallRecentlyViewedNotifier extends Notifier<List<MallListingSummary>> {
  @override
  List<MallListingSummary> build() => const [];

  void record(MallListingSummary item) {
    final next = [
      item,
      for (final existing in state)
        if (existing.id != item.id) existing,
    ];
    state = next.take(12).toList();
  }
}

final mallRecentlyViewedProvider =
    NotifierProvider<MallRecentlyViewedNotifier, List<MallListingSummary>>(
      MallRecentlyViewedNotifier.new,
    );

final mallListingBulkTiersProvider = FutureProvider.autoDispose
    .family<List<MallBulkTier>, String>((ref, listingId) {
      return ref.watch(mallRepositoryProvider).fetchBulkTiers(listingId);
    });

final mallListingQuestionsProvider = FutureProvider.autoDispose
    .family<List<MallListingQuestion>, String>((ref, listingId) {
      return ref.watch(mallRepositoryProvider).fetchListingQuestions(listingId);
    });

final mallListingProofProvider = FutureProvider.autoDispose
    .family<MallListingProof, String>((ref, listingId) {
      return ref.watch(mallRepositoryProvider).fetchListingProof(listingId);
    });

final mallShopDeliveryZonesProvider = FutureProvider.autoDispose
    .family<List<MallDeliveryZone>, String>((ref, shopSlugOrId) {
      return ref
          .watch(mallRepositoryProvider)
          .fetchShopDeliveryZones(shopSlugOrId);
    });

final mallShopPromosProvider = FutureProvider.autoDispose
    .family<List<MallShopPromo>, String>((ref, shopId) {
      return ref.watch(mallRepositoryProvider).fetchMyShopPromos(shopId);
    });

final mallShopQuestionsProvider = FutureProvider.autoDispose
    .family<List<MallShopQuestionItem>, String>((ref, shopId) {
      return ref.watch(mallRepositoryProvider).fetchShopQuestions(shopId);
    });

final mallSavedAlertsProvider =
    FutureProvider.autoDispose<List<MallSavedAlert>>((ref) {
      return ref.watch(mallRepositoryProvider).fetchSavedAlerts();
    });

final mallSavedAlertMatchesProvider =
    FutureProvider.autoDispose<List<MallSavedAlertMatch>>((ref) {
      return ref.watch(mallRepositoryProvider).fetchSavedAlertMatches();
    });
