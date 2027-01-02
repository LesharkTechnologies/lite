import 'package:dio/dio.dart';

import '../../../core/config/mall_config.dart';
import '../../../core/security/secure_token_store.dart';
import 'mall_models.dart';

class MallRepository {
  MallRepository({
    required this.tokens,
    Future<String?> Function()? onRefreshAccessToken,
    Dio? dio,
  }) : _dio =
           dio ??
           Dio(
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
           ) {
    if (onRefreshAccessToken != null) {
      _dio.interceptors.add(
        InterceptorsWrapper(
          onError: (err, handler) async {
            if (err.response?.statusCode == 401 &&
                err.requestOptions.extra['mall_retried'] != true) {
              final freshToken = await onRefreshAccessToken();
              if (freshToken != null && freshToken.isNotEmpty) {
                err.requestOptions.extra['mall_retried'] = true;
                err.requestOptions.headers['Authorization'] =
                    'Bearer $freshToken';
                try {
                  final retryRes = await _dio.fetch<dynamic>(
                    err.requestOptions,
                  );
                  return handler.resolve(retryRes);
                } catch (_) {}
              }
            }
            handler.next(err);
          },
        ),
      );
    }
  }

  final TokenStore tokens;
  final Dio _dio;

  Future<MallDiscoverySnapshot> fetchDiscovery({
    String? countyCode,
    String? townCode,
    String? randomSeed,
  }) async {
    final seed = (randomSeed != null && randomSeed.isNotEmpty)
        ? randomSeed
        : DateTime.now().millisecondsSinceEpoch.toString();
    final locParams = <String, dynamic>{
      if (countyCode != null && countyCode.trim().isNotEmpty)
        'county': countyCode.trim(),
      if (townCode != null && townCode.trim().isNotEmpty)
        'town': townCode.trim(),
    };
    final results = await Future.wait<Response<dynamic>>([
      _dio.get<dynamic>('/categories'),
      _dio.get<dynamic>('/shops', queryParameters: {...locParams, 'limit': 20}),
      // Random products from random sellers (Just-for-You grid)
      _dio.get<dynamic>(
        '/listings',
        queryParameters: {
          ...locParams,
          'sort': 'randomized',
          'seed': seed,
          'limit': 24,
        },
      ),
      _dio.get<dynamic>('/sponsored', queryParameters: const {'limit': 8}),
      _dio.get<dynamic>('/trends'),
      _dio.get<dynamic>('/leaderboard'),
      _dio.get<dynamic>(
        '/locations',
        queryParameters: {
          if (countyCode != null && countyCode.trim().isNotEmpty)
            'county': countyCode.trim(),
        },
      ),
      _dio.get<dynamic>('/stories', queryParameters: const {'limit': 24}),
      // Recently uploaded across the whole system
      _dio.get<dynamic>(
        '/listings',
        queryParameters: {...locParams, 'sort': 'newest', 'limit': 12},
      ),
      // Highest views / popularity across the whole system
      _dio.get<dynamic>(
        '/listings',
        queryParameters: {...locParams, 'sort': 'popularity', 'limit': 12},
      ),
    ]);

    final categories = _mapList(
      results[0].data,
      'categories',
      MallCategory.fromJson,
    );
    final shops = _mapList(results[1].data, 'shops', MallShopSummary.fromJson);
    final listings = _mapList(
      results[2].data,
      'listings',
      MallListingSummary.fromJson,
    );
    final sponsored = _mapList(
      results[3].data,
      'sponsored',
      MallSponsoredItem.fromJson,
    );

    MallMarketTrends? trends;
    final trendsBody = results[4].data;
    if (trendsBody is Map<String, dynamic> &&
        trendsBody['trends'] is Map<String, dynamic>) {
      trends = MallMarketTrends.fromJson(
        trendsBody['trends'] as Map<String, dynamic>,
      );
    }

    final topCustomers = _mapList(
      results[5].data,
      'top_customers',
      MallTopCustomer.fromJson,
    );
    final locations = _mapList(
      results[6].data,
      'locations',
      MallLocation.fromJson,
    );
    final stories = _mapList(results[7].data, 'stories', MallStory.fromJson);
    final recentlyUploaded = _mapList(
      results[8].data,
      'listings',
      MallListingSummary.fromJson,
    );
    final mostViewed = _mapList(
      results[9].data,
      'listings',
      MallListingSummary.fromJson,
    );

    return MallDiscoverySnapshot(
      categories: categories,
      shops: shops,
      listings: listings,
      recentlyUploaded: recentlyUploaded,
      mostViewed: mostViewed,
      sponsored: sponsored,
      stories: stories,
      trends: trends,
      topCustomers: topCustomers,
      locations: locations,
    );
  }

  /// Loads an individual shop's complete customer storefront (products, shelves,
  /// license status, related stores, and verified reviews).
  Future<MallShopStorefront> fetchShopStorefront(
    String shopSlug, {
    String? shelfId,
  }) async {
    final results = await Future.wait<Response<dynamic>>([
      _dio.get<dynamic>('/shops/$shopSlug/storefront'),
      _dio.get<dynamic>(
        '/shops/$shopSlug/products',
        queryParameters: {
          if (shelfId != null && shelfId.isNotEmpty) 'shelf_id': shelfId,
          'limit': 40,
        },
      ),
      _dio.get<dynamic>('/shops/$shopSlug/related-stores'),
      _dio.get<dynamic>(
        '/shops/$shopSlug/reviews',
        queryParameters: const {'limit': 20},
      ),
    ]);

    final sfBody = results[0].data as Map<String, dynamic>? ?? const {};
    final sfData = sfBody['storefront'] is Map<String, dynamic>
        ? sfBody['storefront'] as Map<String, dynamic>
        : sfBody;
    final shop = MallShopSummary.fromJson(
      sfData['summary'] is Map<String, dynamic>
          ? sfData['summary'] as Map<String, dynamic>
          : (sfData['shop'] is Map<String, dynamic>
                ? sfData['shop'] as Map<String, dynamic>
                : sfData),
    );
    MallShopPlanStatus? planStatus;
    if (sfData['plan_status'] is Map<String, dynamic>) {
      planStatus = MallShopPlanStatus.fromJson(
        sfData['plan_status'] as Map<String, dynamic>,
      );
    }
    final shelves = _mapList(sfData, 'shelves', MallShelf.fromJson);
    final products = _mapList(
      results[1].data,
      'products',
      MallListingSummary.fromJson,
    );
    final relatedStores = _mapList(
      results[2].data,
      'related_stores',
      MallShopSummary.fromJson,
    );
    final reviews = _mapList(
      results[3].data,
      'reviews',
      MallShopReview.fromJson,
    );
    return MallShopStorefront(
      shop: shop,
      planStatus: planStatus,
      shelves: shelves,
      products: products,
      relatedStores: relatedStores,
      reviews: reviews,
    );
  }

  /// Records a product view/click so "Highest Views" and recommendations stay live.
  Future<void> recordListingClick(String listingId) async {
    try {
      await _dio.post<dynamic>('/listings/$listingId/click');
    } catch (_) {}
  }

  /// Records a sponsored ad click (best-effort, non-blocking).
  Future<void> recordSponsorshipClick(String sponsorshipId) async {
    if (sponsorshipId.trim().isEmpty) return;
    try {
      await _dio.post<dynamic>(
        '/sponsored/${Uri.encodeComponent(sponsorshipId)}/click',
      );
    } catch (_) {}
  }

  /// Records a sponsored ad impression (best-effort, non-blocking).
  Future<void> recordSponsorshipImpression(String sponsorshipId) async {
    if (sponsorshipId.trim().isEmpty) return;
    try {
      await _dio.post<dynamic>(
        '/sponsored/${Uri.encodeComponent(sponsorshipId)}/impression',
      );
    } catch (_) {}
  }

  /// Loads published products for a specific shop, optionally filtered by shelf.
  Future<List<MallListingSummary>> fetchShopProducts(
    String shopSlug, {
    String? shelfId,
    int limit = 40,
  }) async {
    final res = await _dio.get<dynamic>(
      '/shops/$shopSlug/products',
      queryParameters: {
        if (shelfId != null && shelfId.trim().isNotEmpty)
          'shelf_id': shelfId.trim(),
        'limit': limit,
      },
    );
    return _mapList(res.data, 'products', MallListingSummary.fromJson);
  }

  /// Fetches "You May Also Like" fallback-safe recommendations for a product.
  Future<List<MallListingSummary>> fetchYouMayAlsoLike(
    String listingId, {
    int limit = 10,
  }) async {
    final res = await _dio.get<dynamic>(
      '/listings/$listingId/you-may-also-like',
      queryParameters: {'limit': limit},
    );
    return _mapList(res.data, 'listings', MallListingSummary.fromJson);
  }

  /// Fetches "People Also Viewed" recommendations for a product.
  Future<List<MallListingSummary>> fetchPeopleAlsoViewed(
    String listingId, {
    int limit = 10,
  }) async {
    final res = await _dio.get<dynamic>(
      '/listings/$listingId/people-also-viewed',
      queryParameters: {'limit': limit},
    );
    return _mapList(res.data, 'listings', MallListingSummary.fromJson);
  }

  /// Fetches fairly rotated, per-client randomized sponsored ads for Social & Stack feeds.
  Future<List<MallSponsoredItem>> fetchSponsored({
    String slot = '',
    String viewerKey = '',
    int limit = 8,
  }) async {
    final res = await _dio.get<dynamic>(
      '/sponsored',
      queryParameters: {
        if (slot.trim().isNotEmpty) 'slot': slot.trim(),
        if (viewerKey.trim().isNotEmpty) 'viewer_key': viewerKey.trim(),
        'limit': limit,
      },
    );
    return _mapList(res.data, 'sponsored', MallSponsoredItem.fromJson);
  }

  /// Fast prefix autocomplete suggestions for the optimized search bar.
  Future<List<MallSearchSuggestion>> suggestSearch(String query) async {
    if (query.trim().length < 2) return const [];
    final res = await _dio.get<dynamic>(
      '/search/suggest',
      queryParameters: {'q': query.trim(), 'limit': 8},
    );
    return _mapList(res.data, 'suggestions', MallSearchSuggestion.fromJson);
  }

  /// Searches Mall products via Elasticsearch (`/api/v1/search`) with county/town, randomized & sorted modes.
  Future<MallSearchResult> searchListings({
    String query = '',
    String? categoryId,
    String sort = 'relevance',
    String? randomSeed,
    String? countyCode,
    String? townCode,
    String? condition,
    String? deliveryMode,
  }) async {
    final hasCategoryOnly =
        query.trim().isEmpty &&
        categoryId != null &&
        categoryId.trim().isNotEmpty;
    final res = await _dio.get<dynamic>(
      hasCategoryOnly ? '/listings' : '/search',
      queryParameters: {
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (categoryId != null && categoryId.trim().isNotEmpty)
          'category_id': categoryId.trim(),
        'sort': sort,
        if (randomSeed != null && randomSeed.isNotEmpty) 'seed': randomSeed,
        if (countyCode != null && countyCode.trim().isNotEmpty)
          'county': countyCode.trim(),
        if (townCode != null && townCode.trim().isNotEmpty)
          'town': townCode.trim(),
        if (condition != null && condition.isNotEmpty) 'condition': condition,
        if (deliveryMode != null && deliveryMode.isNotEmpty)
          'delivery_mode': deliveryMode,
        'limit': 30,
      },
    );
    final data = res.data is Map<String, dynamic>
        ? res.data as Map<String, dynamic>
        : const <String, dynamic>{};
    final items = _mapList(data, 'listings', MallListingSummary.fromJson);
    return MallSearchResult(
      listings: items,
      total: (data['total'] as num?)?.toInt() ?? items.length,
      engine:
          (data['engine'] ?? (hasCategoryOnly ? 'postgres' : 'elasticsearch'))
              .toString(),
    );
  }

  /// Elastic + fuzzy product search for "Looking For" gadget matching.
  /// Handles common typos and lookalike characters (e.g. `loo9` -> `l009`,
  /// `1`/`l`/`i`, `5`/`s`, `8`/`b`) by querying both the API search engine
  /// (Elasticsearch/Postgres) and local fuzzy-scoring candidates.
  Future<List<MallListingSummary>> fuzzySearchListings(
    String rawQuery, {
    List<MallListingSummary> localPool = const [],
    int limit = 12,
  }) async {
    final clean = rawQuery.trim();
    if (clean.length < 2) return const [];

    final variants = _elasticQueryVariants(clean);
    final seenIds = <String>{};
    final collected = <MallListingSummary>[];

    void addAll(Iterable<MallListingSummary> items) {
      for (final item in items) {
        if (item.id.isNotEmpty && seenIds.add(item.id)) {
          collected.add(item);
        }
      }
    }

    final apiFutures = <Future<MallSearchResult>>[
      for (final v in variants.take(3))
        searchListings(query: v).catchError(
          (_) => const MallSearchResult(
            listings: [],
            total: 0,
            engine: 'fallback',
          ),
        ),
    ];
    final results = await Future.wait(apiFutures);
    for (final res in results) {
      addAll(res.listings);
    }
    addAll(localPool);

    final queryTokens = _fuzzyTokens(clean);
    final scored = <({MallListingSummary item, int score})>[];
    for (final item in collected) {
      final score = _fuzzyMatchScore(queryTokens, clean, item);
      if (score > 0) {
        scored.add((item: item, score: score));
      }
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(limit).map((e) => e.item).toList(growable: false);
  }

  static String _normalizeConfusables(String input) {
    return input
        .toLowerCase()
        .replaceAll('o', '0')
        .replaceAll('i', '1')
        .replaceAll('l', '1')
        .replaceAll('s', '5')
        .replaceAll('b', '8');
  }

  static List<String> _elasticQueryVariants(String raw) {
    final out = <String>[raw];
    final lower = raw.toLowerCase();
    final oToZero = lower.replaceAllMapped(
      RegExp(r'(?<=[a-z0-9])o(?=[0-9o])|(?<=[0-9])o'),
      (_) => '0',
    );
    if (oToZero != lower && !out.contains(oToZero)) out.add(oToZero);

    final zeroToO = lower.replaceAll('0', 'o');
    if (zeroToO != lower && !out.contains(zeroToO)) out.add(zeroToO);

    final compact = lower.replaceAll(RegExp(r'[\s\-_]+'), '');
    if (compact != lower && !out.contains(compact)) out.add(compact);
    return out;
  }

  static List<String> _fuzzyTokens(String text) => text
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty)
      .toList(growable: false);

  static int _fuzzyMatchScore(
    List<String> qTokens,
    String rawQuery,
    MallListingSummary item,
  ) {
    final haystack = '${item.title} ${item.shopName}'.toLowerCase();
    final hNorm = _normalizeConfusables(haystack);
    final qNorm = _normalizeConfusables(rawQuery);
    var score = 0;

    if (haystack.contains(rawQuery.toLowerCase())) score += 120;
    if (hNorm.contains(qNorm)) score += 95;

    final hTokens = _fuzzyTokens(haystack);
    for (final qt in qTokens) {
      final qtNorm = _normalizeConfusables(qt);
      var bestTokenScore = 0;
      for (final ht in hTokens) {
        final htNorm = _normalizeConfusables(ht);
        if (ht == qt) {
          bestTokenScore = bestTokenScore < 60 ? 60 : bestTokenScore;
        } else if (htNorm == qtNorm || htNorm.contains(qtNorm)) {
          bestTokenScore = bestTokenScore < 50 ? 50 : bestTokenScore;
        } else if (qt.length >= 3 && ht.length >= 3) {
          final dist = _levenshtein(qtNorm, htNorm);
          final maxDist = qt.length >= 5 ? 2 : 1;
          if (dist <= maxDist) {
            final s = 40 - dist * 12;
            if (s > bestTokenScore) bestTokenScore = s;
          }
        }
      }
      score += bestTokenScore;
    }
    return score;
  }

  static int _levenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 0; i < a.length; i++) {
      final curr = List<int>.filled(b.length + 1, 0);
      curr[0] = i + 1;
      for (var j = 0; j < b.length; j++) {
        final cost = a.codeUnitAt(i) == b.codeUnitAt(j) ? 0 : 1;
        curr[j + 1] = [
          curr[j] + 1,
          prev[j + 1] + 1,
          prev[j] + cost,
        ].reduce((x, y) => x < y ? x : y);
      }
      prev = curr;
    }
    return prev[b.length];
  }

  Future<MallListingDetail> fetchListingDetail(String listingId) async {
    final res = await _dio.get<dynamic>('/listings/$listingId');
    final data = res.data is Map<String, dynamic>
        ? res.data as Map<String, dynamic>
        : const <String, dynamic>{};
    return MallListingDetail.fromJson(data);
  }

  /// Fetches 12-month × year market price trends (highest, mean, lowest) by condition tier.
  Future<MallProductPriceHistory> fetchProductPriceHistory({
    required String catalogueProductId,
    int? year,
    String condition = 'all',
  }) async {
    final res = await _dio.get<dynamic>(
      '/catalogue/$catalogueProductId/price-history',
      queryParameters: {
        if (year != null && year > 0) 'year': year,
        if (condition.isNotEmpty) 'condition': condition,
      },
    );
    final data = res.data is Map<String, dynamic>
        ? res.data as Map<String, dynamic>
        : const <String, dynamic>{};
    return MallProductPriceHistory.fromJson(data);
  }

  Future<List<MallPlan>> fetchPlans() async {
    final res = await _dio.get<dynamic>('/plans');
    return _mapList(res.data, 'plans', MallPlan.fromJson);
  }

  Future<List<MallSponsorshipPlan>> fetchSponsorshipPlans() async {
    final res = await _dio.get<dynamic>('/sponsorship-plans');
    return _mapList(res.data, 'plans', MallSponsorshipPlan.fromJson);
  }

  Future<List<MallCartItem>> fetchCart() async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/cart',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'items', MallCartItem.fromJson);
  }

  Future<void> addToCart({required String listingId, int quantity = 1}) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/cart/items',
      data: {'listing_id': listingId, 'quantity': quantity},
      options: Options(headers: headers),
    );
  }

  Future<void> removeFromCart(String listingId) async {
    final headers = await _authHeaders();
    await _dio.delete<dynamic>(
      '/cart/items/$listingId',
      options: Options(headers: headers),
    );
  }

  Future<void> checkoutShopCart({
    required String shopId,
    String fulfillmentMode = 'offline',
    String promoCode = '',
  }) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/orders',
      data: {
        'shop_id': shopId,
        'fulfillment_mode': fulfillmentMode,
        if (promoCode.trim().isNotEmpty) 'promo_code': promoCode.trim().toUpperCase(),
      },
      options: Options(headers: headers),
    );
  }

  Future<void> addToWishlist(String listingId) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/wishlist',
      data: {'listing_id': listingId},
      options: Options(headers: headers),
    );
  }

  Future<void> followShop(String shopSlug) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/shops/$shopSlug/follow',
      options: Options(headers: headers),
    );
  }

  Future<String> openShopChat(String shopSlug) async {
    final headers = await _authHeaders();
    final convRes = await _dio.post<dynamic>(
      '/shops/$shopSlug/chat',
      options: Options(headers: headers),
    );
    final convData = convRes.data as Map<String, dynamic>?;
    final conv = convData?['conversation'] as Map<String, dynamic>?;
    final convId = (conv?['id'] ?? '').toString();
    if (convId.isEmpty) {
      throw StateError('Could not open shop conversation');
    }
    return convId;
  }

  Future<List<MallChatMessage>> fetchShopChatMessages(
    String conversationId,
  ) async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/chats/$conversationId/messages',
      queryParameters: const {'limit': 80},
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'messages', MallChatMessage.fromJson);
  }

  Future<MallChatMessage> sendShopChatMessage({
    required String conversationId,
    required String body,
    String? referencedListingId,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/chats/$conversationId/messages',
      data: {
        'body': body.trim(),
        if (referencedListingId != null && referencedListingId.isNotEmpty)
          'referenced_listing_id': referencedListingId,
      },
      options: Options(headers: headers),
    );
    final map = res.data as Map<String, dynamic>? ?? const {};
    final msg = map['message'] as Map<String, dynamic>? ?? map;
    return MallChatMessage.fromJson(msg);
  }

  Future<void> shareCartInShopChat(
    String conversationId, {
    String note = 'Shared my cart items for your shop — kindly confirm total.',
  }) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/chats/$conversationId/share-cart',
      data: {'note': note},
      options: Options(headers: headers),
    );
  }

  Future<void> requestQuotationInShopChat(
    String conversationId, {
    String note = 'Kindly send me an official quotation for these items.',
    List<String> taggedListingIds = const [],
  }) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/chats/$conversationId/request-quotation',
      data: {
        'note': note,
        if (taggedListingIds.isNotEmpty) 'tagged_listing_ids': taggedListingIds,
      },
      options: Options(headers: headers),
    );
  }

  Future<String> openShopChatAndRequestQuote({
    required String shopSlug,
    required String listingId,
    required String productTitle,
  }) async {
    final convId = await openShopChat(shopSlug);
    await requestQuotationInShopChat(
      convId,
      note: 'Good afternoon, kindly send a quotation for $productTitle.',
      taggedListingIds: listingId.isNotEmpty ? [listingId] : const [],
    );
    return convId;
  }

  Future<MallAccountProfile> fetchMyAccount() async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/me',
      options: Options(headers: headers),
    );
    final payload = res.data;
    if (payload is Map<String, dynamic>) {
      return MallAccountProfile.fromJson(payload);
    }
    return const MallAccountProfile();
  }

  Future<List<MallShopSummary>> fetchMyShops() async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/my/shops',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'shops', MallShopSummary.fromJson);
  }

  Future<MallShopSummary> createShop({
    required String name,
    String description = '',
    String shopType = 'retail',
    String publicPhone = '',
    String logoUrl = '',
    String ownerAvatarUrl = '',
    String? primaryCategoryId,
    String? primaryLocationId,
    double? latitude,
    double? longitude,
    String addressText = '',
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/shops',
      data: {
        'name': name.trim(),
        'description': description.trim(),
        'shop_type': shopType,
        if (publicPhone.trim().isNotEmpty) 'public_phone': publicPhone.trim(),
        if (logoUrl.trim().isNotEmpty) 'logo_url': logoUrl.trim(),
        if (ownerAvatarUrl.trim().isNotEmpty)
          'owner_avatar_url': ownerAvatarUrl.trim(),
        if (primaryCategoryId != null && primaryCategoryId.trim().isNotEmpty)
          'primary_category_id': primaryCategoryId.trim(),
        if (primaryLocationId != null && primaryLocationId.trim().isNotEmpty)
          'primary_location_id': primaryLocationId.trim(),
        'latitude': ?latitude,
        'longitude': ?longitude,
        if (addressText.trim().isNotEmpty) 'address_text': addressText.trim(),
      },
      options: Options(headers: headers),
    );
    final payload = res.data;
    if (payload is Map<String, dynamic> &&
        payload['shop'] is Map<String, dynamic>) {
      return MallShopSummary.fromJson(payload['shop'] as Map<String, dynamic>);
    }
    throw StateError('Unexpected createShop response');
  }

  Future<MallShopPlanStatus> fetchMyShopPlanStatus(String shopId) async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/my/shops/$shopId/plan-status',
      options: Options(headers: headers),
    );
    final payload = res.data;
    if (payload is Map<String, dynamic> &&
        payload['plan_status'] is Map<String, dynamic>) {
      return MallShopPlanStatus.fromJson(
        payload['plan_status'] as Map<String, dynamic>,
      );
    }
    return MallShopPlanStatus(shopId: shopId, shopSlug: '', status: 'none');
  }

  Future<Map<String, dynamic>> subscribeShop({
    required String shopId,
    required String planId,
    String provider = 'mpesa',
    String phone = '',
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/my/shops/$shopId/subscribe',
      data: {
        'plan_id': planId,
        'provider': provider,
        if (phone.trim().isNotEmpty) 'phone': phone.trim(),
      },
      options: Options(headers: headers),
    );
    return (res.data as Map<String, dynamic>?) ?? const {};
  }

  /// Requests a sponsored placement and triggers Palpluss M-Pesa STK Push when phone is provided.
  Future<MallSponsorshipCreateResult> createSponsorship({
    required String shopId,
    required String targetType, // shop | listing
    required String targetId,
    required String slot, // home_hero | flash_deals | category_top | search_boost | social_feed | stack_feed
    required String headline,
    required int bidMinor,
    String targetUrl = '',
    int durationDays = 7,
    String planId = '',
    String provider = 'mpesa',
    String phone = '',
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/my/shops/$shopId/sponsorships',
      data: {
        'target_type': targetType,
        'target_id': targetId,
        'slot': slot,
        'headline': headline.trim(),
        if (targetUrl.trim().isNotEmpty) 'target_url': targetUrl.trim(),
        'bid_minor': bidMinor,
        'duration_days': durationDays,
        if (planId.trim().isNotEmpty) 'plan_id': planId.trim(),
        'provider': provider,
        if (phone.trim().isNotEmpty) 'phone': phone.trim(),
      },
      options: Options(headers: headers),
    );
    return MallSponsorshipCreateResult.fromJson(
      (res.data as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<MallSponsorshipCreateResult> retrySponsorshipPayment({
    required String shopId,
    required String sponsorshipId,
    required String phone,
    String provider = 'mpesa',
    String idempotencyKey = '',
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/my/shops/$shopId/sponsorships/$sponsorshipId/retry',
      data: {
        'phone': phone.trim(),
        'provider': provider,
        if (idempotencyKey.trim().isNotEmpty)
          'idempotency_key': idempotencyKey.trim(),
      },
      options: Options(headers: headers),
    );
    return MallSponsorshipCreateResult.fromJson(
      (res.data as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<MallListingSummary> createListing({
    required String shopId,
    String? categoryId,
    required String title,
    required String description,
    required int priceMinor,
    int? compareAtPriceMinor,
    String brandName = '',
    String productSize = '',
    String condition = 'new',
    int quantity = 1,
    String deliveryMode = 'pickup_or_delivery',
    String warrantyText = '',
    List<MallListingMedia> media = const [],
    bool publish = true,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/my/shops/$shopId/listings',
      data: {
        if (categoryId != null && categoryId.trim().isNotEmpty)
          'category_id': categoryId.trim(),
        'title': title.trim(),
        'description': description.trim(),
        'price_minor': priceMinor,
        'compare_at_price_minor': ?compareAtPriceMinor,
        if (brandName.trim().isNotEmpty) 'brand_name': brandName.trim(),
        if (productSize.trim().isNotEmpty) 'product_size': productSize.trim(),
        'condition': condition,
        'quantity': quantity,
        'delivery_mode': deliveryMode,
        'warranty_text': warrantyText.trim(),
        'publish': publish,
        'media': [
          for (final m in media)
            {
              if (m.mediaUploadId.isNotEmpty)
                'media_upload_id': m.mediaUploadId,
              if (m.mediaUrl.isNotEmpty) 'media_url': m.mediaUrl,
              'media_kind': m.mediaKind,
              'position': m.position,
            },
        ],
      },
      options: Options(headers: headers),
    );
    final payload = res.data;
    if (payload is Map<String, dynamic> &&
        payload['listing'] is Map<String, dynamic>) {
      return MallListingSummary.fromJson(
        payload['listing'] as Map<String, dynamic>,
      );
    }
    throw StateError('Unexpected createListing response');
  }

  // --- Buyer Hub: Wishlist, Following, Requests, Orders, Reviews, Quotes, Calculator ---

  Future<List<MallWishlistItem>> fetchWishlist() async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/wishlist',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'items', MallWishlistItem.fromJson);
  }

  Future<void> removeFromWishlist(String listingId) async {
    final headers = await _authHeaders();
    await _dio.delete<dynamic>(
      '/wishlist/$listingId',
      options: Options(headers: headers),
    );
  }

  Future<MallFollowingFeed> fetchFollowingFeed() async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/my/following-feed',
      options: Options(headers: headers),
    );
    final data = res.data;
    if (data is Map<String, dynamic>) {
      return MallFollowingFeed.fromJson(data);
    }
    return const MallFollowingFeed();
  }

  Future<List<MallBuyerRequest>> fetchMyRequests() async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/my/requests',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'requests', MallBuyerRequest.fromJson);
  }

  Future<List<MallBuyerRequest>> fetchPublicGadgetRequests({
    String query = '',
    int limit = 40,
  }) async {
    try {
      Map<String, String>? headers;
      try {
        headers = await _authHeaders();
      } catch (_) {}
      final res = await _dio.get<dynamic>(
        '/requests',
        queryParameters: {
          'limit': limit,
          if (query.trim().isNotEmpty) 'q': query.trim(),
        },
        options: headers != null ? Options(headers: headers) : null,
      );
      return _mapList(res.data, 'requests', MallBuyerRequest.fromJson);
    } catch (_) {
      try {
        return await fetchMyRequests();
      } catch (_) {
        return const [];
      }
    }
  }

  Future<({MallBuyerRequest? request, MallRequestSuggestions suggestions})>
  createBuyerRequest({
    required String locationId,
    required String title,
    String description = '',
    int? maxBudgetMinor,
    String coverage = 'nationwide',
    String fulfillment = 'either',
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/requests',
      data: {
        'location_id': locationId,
        'coverage': coverage,
        'fulfillment': fulfillment,
        'title': title.trim(),
        'description': description.trim(),
        'maximum_budget_minor': ?maxBudgetMinor,
        'budget_basis': 'total',
      },
      options: Options(headers: headers),
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    final req = data['request'] is Map<String, dynamic>
        ? MallBuyerRequest.fromJson(data['request'] as Map<String, dynamic>)
        : null;
    final sugg = data['suggestions'] is Map<String, dynamic>
        ? MallRequestSuggestions.fromJson(
            data['suggestions'] as Map<String, dynamic>,
          )
        : const MallRequestSuggestions();
    return (request: req, suggestions: sugg);
  }

  Future<MallRequestSuggestions> fetchRequestSuggestions(
    String requestId,
  ) async {
    final res = await _dio.get<dynamic>('/requests/$requestId/suggestions');
    final data = res.data as Map<String, dynamic>? ?? const {};
    if (data['suggestions'] is Map<String, dynamic>) {
      return MallRequestSuggestions.fromJson(
        data['suggestions'] as Map<String, dynamic>,
      );
    }
    return const MallRequestSuggestions();
  }

  Future<void> cancelBuyerRequest(String requestId) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/requests/$requestId/cancel',
      options: Options(headers: headers),
    );
  }

  Future<List<MallOrderSummary>> fetchMyOrders() async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/my/orders',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'orders', MallOrderSummary.fromJson);
  }

  Future<MallOrderTrackingTimeline> fetchOrderTracking(String orderId) async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/orders/$orderId/tracking',
      options: Options(headers: headers),
    );
    final data = res.data;
    if (data is Map<String, dynamic>) {
      return MallOrderTrackingTimeline.fromJson(data);
    }
    return MallOrderTrackingTimeline(orderId: orderId);
  }

  Future<void> requestOrderTracking(
    String orderId, {
    String note = 'Kindly update delivery progress for my order.',
  }) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/orders/$orderId/request-tracking',
      data: {'note': note},
      options: Options(headers: headers),
    );
  }

  Future<List<MallPendingReview>> fetchPendingReviews() async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/my/pending-reviews',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'pending_reviews', MallPendingReview.fromJson);
  }

  Future<void> createShopReview({
    required String shopSlug,
    String? orderId,
    String? listingId,
    required int rating,
    int deliveryTimeScore = 5,
    int returnPolicyScore = 5,
    int qualityScore = 5,
    String body = '',
    List<String> mediaUploadIds = const [],
  }) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/shops/$shopSlug/reviews',
      data: {
        'order_id': ?orderId,
        'listing_id': ?listingId,
        'rating': rating,
        'delivery_time_score': deliveryTimeScore,
        'return_policy_score': returnPolicyScore,
        'quality_score': qualityScore,
        'body': body.trim(),
        if (mediaUploadIds.isNotEmpty) 'media_upload_ids': mediaUploadIds,
      },
      options: Options(headers: headers),
    );
  }

  Future<List<MallCustomerQuotation>> fetchMyQuotations() async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/my/quotations',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'quotations', MallCustomerQuotation.fromJson);
  }

  Future<MallCalculatorResult> estimateCalculator({
    required String title,
    required List<Map<String, dynamic>> items,
    bool save = false,
  }) async {
    Map<String, String>? headers;
    try {
      headers = await _authHeaders();
    } catch (_) {}
    final res = await _dio.post<dynamic>(
      '/calculator/estimate',
      data: {'title': title.trim(), 'items': items, 'save': save},
      options: headers != null ? Options(headers: headers) : null,
    );
    final data = res.data;
    if (data is Map<String, dynamic>) {
      return MallCalculatorResult.fromJson(data);
    }
    return const MallCalculatorResult();
  }

  // --- Seller Ops: Manage Products, Inbox & Quotes, Shelves, Stories, Analytics, Staff ---

  Future<void> updateListingPrice({
    required String shopId,
    required String listingId,
    required int priceMinor,
  }) async {
    final headers = await _authHeaders();
    await _dio.patch<dynamic>(
      '/my/shops/$shopId/listings/$listingId',
      data: {'price_minor': priceMinor},
      options: Options(headers: headers),
    );
  }

  Future<void> updateListingStock({
    required String shopId,
    required String listingId,
    required int piecesLeft,
  }) async {
    final headers = await _authHeaders();
    await _dio.patch<dynamic>(
      '/my/shops/$shopId/listings/$listingId/stock',
      data: {'pieces_left': piecesLeft},
      options: Options(headers: headers),
    );
  }

  Future<void> markListingSold({
    required String shopId,
    required String listingId,
  }) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/my/shops/$shopId/listings/$listingId/mark-sold',
      options: Options(headers: headers),
    );
  }

  Future<void> deleteListing({
    required String shopId,
    required String listingId,
  }) async {
    final headers = await _authHeaders();
    await _dio.delete<dynamic>(
      '/my/shops/$shopId/listings/$listingId',
      options: Options(headers: headers),
    );
  }

  Future<List<MallChatThreadSummary>> fetchMyShopChats() async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/chats',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'conversations', MallChatThreadSummary.fromJson);
  }

  Future<void> sendChatPriceQuote({
    required String conversationId,
    required String shortcutText,
    int deliveryFeeMinor = 0,
    bool insertToPriceTable = true,
  }) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/chats/$conversationId/quote',
      data: {
        'shortcut_text': shortcutText.trim(),
        'delivery_fee_minor': deliveryFeeMinor,
        'insert_to_price_table': insertToPriceTable,
      },
      options: Options(headers: headers),
    );
  }

  Future<MallShelf> createShelf({
    required String shopId,
    required String title,
    String description = '',
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/my/shops/$shopId/shelves',
      data: {'title': title.trim(), 'description': description.trim()},
      options: Options(headers: headers),
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    final shelf = data['shelf'] as Map<String, dynamic>? ?? data;
    return MallShelf.fromJson(shelf);
  }

  Future<MallStory> createShopStory({
    required String shopId,
    String mediaUploadId = '',
    String mediaUrl = '',
    String mediaKind = 'image',
    int? durationSeconds,
    String ownerAvatarUrl = '',
    String? listingId,
    String caption = '',
  }) async {
    final headers = await _authHeaders();
    final payload = <String, dynamic>{
      'caption': caption.trim(),
      'media_kind': mediaKind.trim().toLowerCase() == 'video'
          ? 'video'
          : 'image',
    };
    if (durationSeconds != null) {
      payload['duration_seconds'] = durationSeconds;
    }
    if (ownerAvatarUrl.trim().isNotEmpty) {
      payload['owner_avatar_url'] = ownerAvatarUrl.trim();
    }
    if (mediaUploadId.trim().isNotEmpty) {
      payload['media_upload_id'] = mediaUploadId.trim();
    }
    if (mediaUrl.trim().isNotEmpty) {
      payload['media_url'] = mediaUrl.trim();
    }
    if (listingId != null && listingId.trim().isNotEmpty) {
      payload['listing_id'] = listingId.trim();
    }
    final res = await _dio.post<dynamic>(
      '/my/shops/$shopId/stories',
      data: payload,
      options: Options(headers: headers),
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    final st = data['story'] as Map<String, dynamic>? ?? data;
    return MallStory.fromJson(st);
  }

  Future<MallSellerAnalytics> fetchSellerAnalytics(String shopId) async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/my/shops/$shopId/analytics',
      options: Options(headers: headers),
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    final an = data['analytics'] as Map<String, dynamic>? ?? data;
    return MallSellerAnalytics.fromJson(an);
  }

  Future<List<MallShopMember>> fetchShopMembers(String shopId) async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/my/shops/$shopId/members',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'members', MallShopMember.fromJson);
  }

  Future<void> inviteShopMember({
    required String shopId,
    required String identityUserId,
    required String memberRole,
  }) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/my/shops/$shopId/members',
      data: {
        'identity_user_id': identityUserId.trim(),
        'member_role': memberRole,
      },
      options: Options(headers: headers),
    );
  }

  Future<void> revokeShopMember({
    required String shopId,
    required String targetUserId,
  }) async {
    final headers = await _authHeaders();
    await _dio.delete<dynamic>(
      '/my/shops/$shopId/members/$targetUserId',
      options: Options(headers: headers),
    );
  }

  /// Paginated active 24h stories fetch for auto-loading more pages in the viewer.
  Future<List<MallStory>> fetchActiveStories({
    String? shopId,
    int limit = 24,
    int offset = 0,
  }) async {
    final res = await _dio.get<dynamic>(
      '/stories',
      queryParameters: {
        if (shopId != null && shopId.trim().isNotEmpty)
          'shop_id': shopId.trim(),
        'limit': limit,
        'offset': offset,
      },
    );
    return _mapList(res.data, 'stories', MallStory.fromJson);
  }

  /// Updates an existing shop's details, logo, phone, address, or GPS coordinates.
  Future<MallShopSummary> updateShop({
    required String shopId,
    String? name,
    String? description,
    String? publicPhone,
    String? addressText,
    double? latitude,
    double? longitude,
    String? logoUrl,
    String? ownerAvatarUrl,
  }) async {
    final headers = await _authHeaders();
    final data = <String, dynamic>{};
    if (name != null) data['name'] = name.trim();
    if (description != null) data['description'] = description.trim();
    if (publicPhone != null) data['public_phone'] = publicPhone.trim();
    if (addressText != null) data['address_text'] = addressText.trim();
    if (latitude != null) data['latitude'] = latitude;
    if (longitude != null) data['longitude'] = longitude;
    if (logoUrl != null && logoUrl.trim().isNotEmpty) {
      data['logo_url'] = logoUrl.trim();
    }
    if (ownerAvatarUrl != null && ownerAvatarUrl.trim().isNotEmpty) {
      data['owner_avatar_url'] = ownerAvatarUrl.trim();
    }
    final res = await _dio.patch<dynamic>(
      '/my/shops/$shopId',
      data: data,
      options: Options(headers: headers),
    );
    final payload = res.data;
    if (payload is Map<String, dynamic> &&
        payload['shop'] is Map<String, dynamic>) {
      return MallShopSummary.fromJson(payload['shop'] as Map<String, dynamic>);
    }
    return MallShopSummary.fromJson(
      (payload as Map<String, dynamic>?) ?? const {},
    );
  }

  // --- Admin Mall Console APIs ---

  Future<void> adminFlagShop({
    required String shopId,
    required String reason,
  }) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/admin/shops/$shopId/flag',
      data: {'reason': reason.trim()},
      options: Options(headers: headers),
    );
  }

  Future<void> adminUnflagShop({
    required String shopId,
    String reason = '',
  }) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/admin/shops/$shopId/unflag',
      data: {'reason': reason.trim()},
      options: Options(headers: headers),
    );
  }

  Future<void> adminFlagListing({
    required String listingId,
    required String reason,
  }) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/admin/listings/$listingId/flag',
      data: {'reason': reason.trim()},
      options: Options(headers: headers),
    );
  }

  Future<void> adminUnflagListing({
    required String listingId,
    String reason = '',
  }) async {
    final headers = await _authHeaders();
    await _dio.post<dynamic>(
      '/admin/listings/$listingId/unflag',
      data: {'reason': reason.trim()},
      options: Options(headers: headers),
    );
  }

  Future<void> adminUpdateShopExpiry({
    required String shopId,
    required DateTime endsAt,
    DateTime? graceEndsAt,
  }) async {
    final headers = await _authHeaders();
    await _dio.patch<dynamic>(
      '/admin/shops/$shopId/expiry',
      data: {
        'ends_at': endsAt.toUtc().toIso8601String(),
        if (graceEndsAt != null)
          'grace_ends_at': graceEndsAt.toUtc().toIso8601String(),
      },
      options: Options(headers: headers),
    );
  }

  Future<void> adminUpdateShelfExpiry({
    required String shelfId,
    required DateTime expiresAt,
    DateTime? graceEndsAt,
  }) async {
    final headers = await _authHeaders();
    await _dio.patch<dynamic>(
      '/admin/shelves/$shelfId/expiry',
      data: {
        'expires_at': expiresAt.toUtc().toIso8601String(),
        if (graceEndsAt != null)
          'grace_ends_at': graceEndsAt.toUtc().toIso8601String(),
      },
      options: Options(headers: headers),
    );
  }

  Future<MallPlan> adminCreatePlan({
    required String code,
    required String displayName,
    required int priceMinor,
    String durationUnit = 'month',
    int durationCount = 1,
    int graceDays = 7,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/admin/plans',
      data: {
        'code': code.trim(),
        'version': 1,
        'display_name': displayName.trim(),
        'currency': 'KES',
        'price_minor': priceMinor,
        'duration_unit': durationUnit,
        'duration_count': durationCount,
        'grace_days': graceDays,
        'features': const <String, dynamic>{},
        'active': true,
      },
      options: Options(headers: headers),
    );
    final payload = res.data as Map<String, dynamic>? ?? const {};
    return MallPlan.fromJson(
      (payload['plan'] as Map<String, dynamic>?) ?? payload,
    );
  }

  Future<void> adminUpdatePlan({
    required String planId,
    String? displayName,
    int? priceMinor,
    bool? active,
  }) async {
    final headers = await _authHeaders();
    await _dio.patch<dynamic>(
      '/admin/plans/$planId',
      data: {
        if (displayName != null) 'display_name': displayName.trim(),
        'price_minor': ?priceMinor,
        'active': ?active,
      },
      options: Options(headers: headers),
    );
  }

  Future<List<MallSponsorshipPlan>> adminListSponsorshipPlans() async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/admin/sponsorship-plans',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'plans', MallSponsorshipPlan.fromJson);
  }

  Future<MallSponsorshipPlan> adminCreateSponsorshipPlan({
    required String displayName,
    required int durationDays,
    required int priceMinor,
    String code = '',
    bool active = true,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/admin/sponsorship-plans',
      data: {
        if (code.trim().isNotEmpty) 'code': code.trim(),
        'display_name': displayName.trim(),
        'duration_days': durationDays,
        'price_minor': priceMinor,
        'currency': 'KES',
        'active': active,
      },
      options: Options(headers: headers),
    );
    final payload = res.data as Map<String, dynamic>? ?? const {};
    return MallSponsorshipPlan.fromJson(
      (payload['plan'] as Map<String, dynamic>?) ?? payload,
    );
  }

  Future<MallSponsorshipPlan> adminUpdateSponsorshipPlan({
    required String planId,
    String? displayName,
    int? durationDays,
    int? priceMinor,
    bool? active,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.patch<dynamic>(
      '/admin/sponsorship-plans/$planId',
      data: {
        if (displayName != null) 'display_name': displayName.trim(),
        'duration_days': ?durationDays,
        'price_minor': ?priceMinor,
        'active': ?active,
      },
      options: Options(headers: headers),
    );
    final payload = res.data as Map<String, dynamic>? ?? const {};
    return MallSponsorshipPlan.fromJson(
      (payload['plan'] as Map<String, dynamic>?) ?? payload,
    );
  }

  Future<List<MallSponsoredItem>> adminListSponsorships({
    String state = '',
    String slot = '',
    String shopId = '',
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/admin/sponsorships',
      queryParameters: {
        if (state.trim().isNotEmpty) 'state': state.trim(),
        if (slot.trim().isNotEmpty) 'slot': slot.trim(),
        if (shopId.trim().isNotEmpty) 'shop_id': shopId.trim(),
        'limit': 100,
      },
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'sponsorships', MallSponsoredItem.fromJson);
  }

  Future<MallSponsoredItem> adminApproveSponsorship(
    String sponsorshipId,
  ) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/admin/sponsorships/$sponsorshipId/approve',
      options: Options(headers: headers),
    );
    final payload = res.data as Map<String, dynamic>? ?? const {};
    return MallSponsoredItem.fromJson(
      (payload['sponsorship'] as Map<String, dynamic>?) ?? payload,
    );
  }

  Future<MallSponsoredItem> adminUpdateSponsorship({
    required String sponsorshipId,
    String? headline,
    String? targetUrl,
    String? slot,
    String? state,
    DateTime? startsAt,
    DateTime? endsAt,
    int? durationDays,
    String? adminNote,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.patch<dynamic>(
      '/admin/sponsorships/$sponsorshipId',
      data: {
        if (headline != null) 'headline': headline.trim(),
        if (targetUrl != null) 'target_url': targetUrl.trim(),
        'slot': ?slot,
        'state': ?state,
        'starts_at': ?startsAt?.toUtc().toIso8601String(),
        'ends_at': ?endsAt?.toUtc().toIso8601String(),
        'duration_days': ?durationDays,
        if (adminNote != null) 'admin_note': adminNote.trim(),
      },
      options: Options(headers: headers),
    );
    final payload = res.data as Map<String, dynamic>? ?? const {};
    return MallSponsoredItem.fromJson(
      (payload['sponsorship'] as Map<String, dynamic>?) ?? payload,
    );
  }

  Future<void> adminResolveDispute({
    required String disputeId,
    required String state,
    required String resolutionNote,
  }) async {
    final headers = await _authHeaders();
    await _dio.patch<dynamic>(
      '/admin/disputes/$disputeId/resolve',
      data: {'state': state, 'resolution_note': resolutionNote.trim()},
      options: Options(headers: headers),
    );
  }

  Future<Map<String, dynamic>> adminRunMaintenance(String action) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/admin/maintenance/$action',
      options: Options(headers: headers),
    );
    return (res.data as Map<String, dynamic>?) ?? const {};
  }

  Future<Map<String, String>> _authHeaders() async {
    final pair = await tokens.read();
    if (pair == null || !pair.hasAccessToken) {
      throw StateError('Sign in to ISPilo to manage Mall stalls');
    }
    return {'Authorization': 'Bearer ${pair.accessToken}'};
  }

  List<T> _mapList<T>(
    dynamic data,
    String key,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    if (data is! Map<String, dynamic>) return <T>[];
    final raw = data[key];
    if (raw is! List) return <T>[];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(fromJson)
        .toList(growable: false);
  }

  // --- Modern Commerce: Bulk Tiers, Product Q&A, Promos, Delivery Zones, Proof ---

  Future<List<MallBulkTier>> fetchBulkTiers(String listingId) async {
    final res = await _dio.get<dynamic>('/listings/$listingId/bulk-tiers');
    return _mapList(res.data, 'tiers', MallBulkTier.fromJson);
  }

  Future<List<MallBulkTier>> replaceBulkTiers({
    required String shopId,
    required String listingId,
    required List<({int minQty, int unitPriceMinor})> tiers,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.put<dynamic>(
      '/my/shops/$shopId/listings/$listingId/bulk-tiers',
      data: {
        'tiers': [
          for (final t in tiers)
            {'min_qty': t.minQty, 'unit_price_minor': t.unitPriceMinor},
        ],
      },
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'tiers', MallBulkTier.fromJson);
  }

  Future<List<MallListingQuestion>> fetchListingQuestions(
    String listingId,
  ) async {
    final res = await _dio.get<dynamic>('/listings/$listingId/questions');
    return _mapList(res.data, 'questions', MallListingQuestion.fromJson);
  }

  Future<MallListingQuestion> askListingQuestion({
    required String listingId,
    required String askerName,
    required String question,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/listings/$listingId/questions',
      data: {'asker_name': askerName.trim(), 'question': question.trim()},
      options: Options(headers: headers),
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    return MallListingQuestion.fromJson(
      data['question'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<MallListingQuestion> answerListingQuestion({
    required String shopId,
    required String questionId,
    required String answer,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/my/shops/$shopId/questions/$questionId/answer',
      data: {'answer': answer.trim()},
      options: Options(headers: headers),
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    return MallListingQuestion.fromJson(
      data['question'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<List<MallShopPromo>> fetchMyShopPromos(String shopId) async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/my/shops/$shopId/promos',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'promos', MallShopPromo.fromJson);
  }

  Future<MallShopPromo> createShopPromo({
    required String shopId,
    required String code,
    required String discountType,
    required int discountValue,
    int minOrderMinor = 0,
    int maxUses = 0,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/my/shops/$shopId/promos',
      data: {
        'code': code.trim().toUpperCase(),
        'discount_type': discountType,
        'discount_value': discountValue,
        'min_order_minor': minOrderMinor,
        'max_uses': maxUses,
      },
      options: Options(headers: headers),
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    return MallShopPromo.fromJson(
      data['promo'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<void> deleteShopPromo({
    required String shopId,
    required String promoId,
  }) async {
    final headers = await _authHeaders();
    await _dio.delete<dynamic>(
      '/my/shops/$shopId/promos/$promoId',
      options: Options(headers: headers),
    );
  }

  Future<MallPromoValidation> validateShopPromo({
    required String shopSlug,
    required String code,
    required int subtotalMinor,
  }) async {
    final res = await _dio.post<dynamic>(
      '/shops/$shopSlug/promos/validate',
      data: {'code': code.trim().toUpperCase(), 'subtotal_minor': subtotalMinor},
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    return MallPromoValidation.fromJson(
      data['result'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<List<MallDeliveryZone>> fetchShopDeliveryZones(
    String shopSlugOrId,
  ) async {
    final res = await _dio.get<dynamic>('/shops/$shopSlugOrId/delivery-zones');
    return _mapList(res.data, 'zones', MallDeliveryZone.fromJson);
  }

  Future<MallDeliveryZone> createShopDeliveryZone({
    required String shopId,
    required String zoneName,
    String county = '',
    int feeMinor = 0,
    String etaText = '',
    bool isPickup = false,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/my/shops/$shopId/delivery-zones',
      data: {
        'zone_name': zoneName.trim(),
        'county': county.trim(),
        'fee_minor': feeMinor,
        'eta_text': etaText.trim(),
        'is_pickup': isPickup,
      },
      options: Options(headers: headers),
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    return MallDeliveryZone.fromJson(
      data['zone'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<void> deleteShopDeliveryZone({
    required String shopId,
    required String zoneId,
  }) async {
    final headers = await _authHeaders();
    await _dio.delete<dynamic>(
      '/my/shops/$shopId/delivery-zones/$zoneId',
      options: Options(headers: headers),
    );
  }

  Future<MallListingProof> fetchListingProof(String listingId) async {
    final res = await _dio.get<dynamic>('/listings/$listingId/proof');
    final data = res.data as Map<String, dynamic>? ?? const {};
    return MallListingProof.fromJson(
      data['proof'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<MallListingProof> updateListingProof({
    required String shopId,
    required String listingId,
    String proofPhotoUrl = '',
    String serialOrImei = '',
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.patch<dynamic>(
      '/my/shops/$shopId/listings/$listingId/proof',
      data: {
        'proof_photo_url': proofPhotoUrl.trim(),
        'serial_or_imei': serialOrImei.trim(),
      },
      options: Options(headers: headers),
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    return MallListingProof.fromJson(
      data['proof'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<List<MallShopQuestionItem>> fetchShopQuestions(String shopId) async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/my/shops/$shopId/questions',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'questions', MallShopQuestionItem.fromJson);
  }

  Future<MallOrderSummary> confirmOrderDelivery({
    required String orderId,
    required String pin,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/orders/$orderId/confirm-delivery',
      data: {'pin': pin.trim()},
      options: Options(headers: headers),
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    return MallOrderSummary.fromJson(
      data['order'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<List<MallSavedAlert>> fetchSavedAlerts() async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/my/alerts',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'alerts', MallSavedAlert.fromJson);
  }

  Future<MallSavedAlert> createSavedAlert({
    required String query,
    int maxPriceMinor = 0,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/my/alerts',
      data: {'query': query.trim(), 'max_price_minor': maxPriceMinor},
      options: Options(headers: headers),
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    return MallSavedAlert.fromJson(
      data['alert'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<void> deleteSavedAlert(String alertId) async {
    final headers = await _authHeaders();
    await _dio.delete<dynamic>(
      '/my/alerts/$alertId',
      options: Options(headers: headers),
    );
  }

  Future<List<MallSavedAlertMatch>> fetchSavedAlertMatches() async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/my/alerts/matches',
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'matches', MallSavedAlertMatch.fromJson);
  }

  Future<MallBulkCsvResult> bulkImportListingsCsv({
    required String shopId,
    required String csv,
  }) async {
    final headers = await _authHeaders();
    final res = await _dio.post<dynamic>(
      '/my/shops/$shopId/listings/bulk-csv',
      data: {'csv': csv},
      options: Options(headers: headers),
    );
    final data = res.data as Map<String, dynamic>? ?? const {};
    return MallBulkCsvResult.fromJson(
      data['result'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<List<MallOrderSummary>> adminListOrders({int limit = 200}) async {
    final headers = await _authHeaders();
    final res = await _dio.get<dynamic>(
      '/admin/orders',
      queryParameters: {'limit': limit},
      options: Options(headers: headers),
    );
    return _mapList(res.data, 'orders', MallOrderSummary.fromJson);
  }
}
