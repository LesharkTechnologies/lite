class MallAccountProfile {
  const MallAccountProfile({
    this.isSeller = false,
    this.displayAlias = '',
    this.shops = const [],
  });

  final bool isSeller;
  final String displayAlias;
  final List<MallShopSummary> shops;

  factory MallAccountProfile.fromJson(Map<String, dynamic> json) {
    final acc = json['account'] is Map<String, dynamic>
        ? json['account'] as Map<String, dynamic>
        : json;
    final rawShops = json['shops'];
    final shops = rawShops is List
        ? rawShops
              .whereType<Map<String, dynamic>>()
              .map(MallShopSummary.fromJson)
              .toList(growable: false)
        : const <MallShopSummary>[];
    final flag = acc['is_seller'] == true || shops.isNotEmpty;
    return MallAccountProfile(
      isSeller: flag,
      displayAlias: (acc['display_alias'] ?? '').toString(),
      shops: shops,
    );
  }
}

class MallCategory {
  const MallCategory({
    required this.id,
    this.parentId,
    required this.slug,
    required this.name,
    this.description = '',
  });

  final String id;
  final String? parentId;
  final String slug;
  final String name;
  final String description;

  bool get isRoot => parentId == null || parentId!.isEmpty;

  factory MallCategory.fromJson(Map<String, dynamic> json) {
    final rawParent = json['parent_id']?.toString().trim();
    return MallCategory(
      id: (json['id'] ?? '').toString(),
      parentId: (rawParent == null || rawParent.isEmpty) ? null : rawParent,
      slug: (json['slug'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
    );
  }
}

class MallShopSummary {
  const MallShopSummary({
    required this.id,
    required this.shopNumber,
    required this.slug,
    required this.name,
    this.description = '',
    this.shopType = 'retail',
    this.shopState = 'draft',
    this.reviewState = 'draft',
    this.subscriptionState = 'none',
    this.publicPhone = '',
    this.logoUrl = '',
    this.ownerAvatarUrl = '',
    this.countyName = '',
    this.townName = '',
    this.addressText = '',
    this.latitude,
    this.longitude,
    this.memberRole,
    this.totalListings = 0,
    this.inStockListings = 0,
    this.minPriceMinor = 0,
    this.avgPriceMinor = 0,
    this.maxPriceMinor = 0,
    this.averageRating = 0,
    this.reviewCount = 0,
    this.followerCount = 0,
  });

  final String id;
  final String shopNumber;
  final String slug;
  final String name;
  final String description;
  final String shopType;
  final String shopState;
  final String reviewState;
  final String subscriptionState;
  final String publicPhone;
  final String logoUrl;
  final String ownerAvatarUrl;
  final String countyName;
  final String townName;
  final String addressText;
  final double? latitude;
  final double? longitude;
  final String? memberRole;

  bool get hasCoordinates => latitude != null && longitude != null;
  final int totalListings;
  final int inStockListings;
  final int minPriceMinor;
  final int avgPriceMinor;
  final int maxPriceMinor;
  final double averageRating;
  final int reviewCount;
  final int followerCount;

  factory MallShopSummary.fromJson(Map<String, dynamic> json) {
    final nested = json['shop'] is Map<String, dynamic>
        ? json['shop'] as Map<String, dynamic>
        : json;
    return MallShopSummary(
      id: (nested['id'] ?? '').toString(),
      shopNumber: (nested['shop_number'] ?? '').toString(),
      slug: (nested['slug'] ?? '').toString(),
      name: (nested['name'] ?? '').toString(),
      description: (nested['description'] ?? '').toString(),
      shopType: (nested['shop_type'] ?? 'retail').toString(),
      shopState: (nested['shop_state'] ?? 'draft').toString(),
      reviewState: (nested['review_state'] ?? 'draft').toString(),
      subscriptionState: (nested['subscription_state'] ?? 'none').toString(),
      publicPhone: (nested['public_phone'] ?? '').toString(),
      logoUrl: (nested['logo_url'] ?? '').toString(),
      ownerAvatarUrl: (nested['owner_avatar_url'] ?? '').toString(),
      countyName: (nested['county_name'] ?? '').toString(),
      townName: (nested['town_name'] ?? '').toString(),
      addressText: (nested['address_text'] ?? '').toString(),
      latitude: (nested['latitude'] as num?)?.toDouble(),
      longitude: (nested['longitude'] as num?)?.toDouble(),
      memberRole: (json['member_role'] ?? nested['member_role'])?.toString(),
      totalListings: (json['total_listings'] as num?)?.toInt() ?? 0,
      inStockListings: (json['in_stock_listings'] as num?)?.toInt() ?? 0,
      minPriceMinor: (json['min_price_minor'] as num?)?.toInt() ?? 0,
      avgPriceMinor: (json['avg_price_minor'] as num?)?.toInt() ?? 0,
      maxPriceMinor: (json['max_price_minor'] as num?)?.toInt() ?? 0,
      averageRating: (json['average_rating'] as num?)?.toDouble() ?? 0,
      reviewCount: (json['review_count'] as num?)?.toInt() ?? 0,
      followerCount: (json['follower_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class MallListingMedia {
  const MallListingMedia({
    this.mediaUploadId = '',
    this.mediaUrl = '',
    required this.mediaKind,
    required this.position,
  });

  final String mediaUploadId;
  final String mediaUrl;
  final String mediaKind; // image | video
  final int position;

  factory MallListingMedia.fromJson(Map<String, dynamic> json) {
    return MallListingMedia(
      mediaUploadId: (json['media_upload_id'] ?? '').toString(),
      mediaUrl: (json['media_url'] ?? '').toString(),
      mediaKind: (json['media_kind'] ?? 'image').toString(),
      position: (json['position'] as num?)?.toInt() ?? 0,
    );
  }
}

class MallListingSummary {
  const MallListingSummary({
    required this.id,
    required this.shopId,
    required this.title,
    required this.condition,
    required this.priceMinor,
    this.compareAtPriceMinor,
    this.shopName = '',
    this.shopSlug = '',
    this.shopLogoUrl = '',
    this.shopOwnerAvatarUrl = '',
    this.catalogueProductId,
    this.description = '',
    this.currency = 'KES',
    this.stockState = 'in_stock',
    this.deliveryMode = 'pickup_or_delivery',
    this.warrantyText = '',
    this.brandName = '',
    this.productSize = '',
    this.quantity = 1,
    this.clicksCount = 0,
    this.reviewsCount = 0,
    this.averageRating = 0,
    this.countyName = '',
    this.townName = '',
    this.sponsored = false,
    this.imageCount = 0,
    this.videoCount = 0,
    this.coverMediaUrl = '',
    this.media = const [],
  });

  final String id;
  final String shopId;
  final String shopName;
  final String shopSlug;
  final String shopLogoUrl;
  final String shopOwnerAvatarUrl;
  final String? catalogueProductId;
  final String title;
  final String description;
  final String condition;
  final int priceMinor;
  final int? compareAtPriceMinor;
  final String currency;
  final String stockState;
  final String deliveryMode;
  final String warrantyText;
  final String brandName;
  final String productSize;
  final int quantity;
  final int clicksCount;
  final int reviewsCount;
  final double averageRating;
  final String countyName;
  final String townName;
  final bool sponsored;
  final int imageCount;
  final int videoCount;
  final String coverMediaUrl;
  final List<MallListingMedia> media;

  String get primaryImageUrl {
    if (coverMediaUrl.trim().isNotEmpty) return coverMediaUrl.trim();
    for (final m in media) {
      if (m.mediaKind != 'video' && m.mediaUrl.trim().isNotEmpty) {
        return m.mediaUrl.trim();
      }
    }
    return '';
  }

  String get formattedPrice => formatMinorMoney(priceMinor, currency);

  String? get formattedCompareAtPrice =>
      compareAtPriceMinor != null && compareAtPriceMinor! > priceMinor
      ? formatMinorMoney(compareAtPriceMinor!, currency)
      : null;

  int? get discountPercent {
    if (compareAtPriceMinor == null || compareAtPriceMinor! <= priceMinor) {
      return null;
    }
    return (((compareAtPriceMinor! - priceMinor) / compareAtPriceMinor!) * 100)
        .round();
  }

  String get deliveryLabel {
    switch (deliveryMode) {
      case 'pickup':
        return 'Shop Pickup';
      case 'seller_delivery':
        return 'Seller Delivery';
      case 'courier':
        return 'Nationwide Courier';
      default:
        return 'Pickup / Delivery';
    }
  }

  factory MallListingSummary.fromJson(Map<String, dynamic> json) {
    final rawMedia = json['media'];
    final media = rawMedia is List
        ? rawMedia
              .whereType<Map<String, dynamic>>()
              .map(MallListingMedia.fromJson)
              .toList(growable: false)
        : const <MallListingMedia>[];
    return MallListingSummary(
      id: (json['id'] ?? '').toString(),
      shopId: (json['shop_id'] ?? '').toString(),
      shopName: (json['shop_name'] ?? '').toString(),
      shopSlug: (json['shop_slug'] ?? '').toString(),
      shopLogoUrl: (json['shop_logo_url'] ?? '').toString(),
      shopOwnerAvatarUrl: (json['shop_owner_avatar_url'] ?? '').toString(),
      catalogueProductId: json['catalogue_product_id']?.toString(),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      condition: (json['condition'] ?? 'new').toString(),
      priceMinor: (json['price_minor'] as num?)?.toInt() ?? 0,
      compareAtPriceMinor: (json['compare_at_price_minor'] as num?)?.toInt(),
      currency: (json['currency'] ?? 'KES').toString(),
      stockState: (json['stock_state'] ?? 'in_stock').toString(),
      deliveryMode: (json['delivery_mode'] ?? 'pickup_or_delivery').toString(),
      warrantyText: (json['warranty_text'] ?? '').toString(),
      brandName: (json['brand_name'] ?? '').toString(),
      productSize: (json['product_size'] ?? '').toString(),
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
      clicksCount: (json['clicks_count'] as num?)?.toInt() ?? 0,
      reviewsCount: (json['reviews_count'] as num?)?.toInt() ?? 0,
      averageRating: (json['average_rating'] as num?)?.toDouble() ?? 0,
      countyName: (json['county_name'] ?? '').toString(),
      townName: (json['town_name'] ?? '').toString(),
      sponsored: json['sponsored'] == true,
      imageCount: (json['image_count'] as num?)?.toInt() ?? 0,
      videoCount: (json['video_count'] as num?)?.toInt() ?? 0,
      coverMediaUrl: (json['cover_media_url'] ?? '').toString(),
      media: media,
    );
  }
}

class MallCompetingOffer {
  const MallCompetingOffer({
    required this.listingId,
    required this.shopName,
    required this.priceMinor,
    this.currency = 'KES',
    this.condition = 'new',
    this.deliveryMode = 'pickup_or_delivery',
    this.warrantyText = '',
  });

  final String listingId;
  final String shopName;
  final int priceMinor;
  final String currency;
  final String condition;
  final String deliveryMode;
  final String warrantyText;

  String get formattedPrice => formatMinorMoney(priceMinor, currency);

  factory MallCompetingOffer.fromJson(Map<String, dynamic> json) {
    return MallCompetingOffer(
      listingId: (json['listing_id'] ?? '').toString(),
      shopName: (json['shop_name'] ?? '').toString(),
      priceMinor: (json['price_minor'] as num?)?.toInt() ?? 0,
      currency: (json['currency'] ?? 'KES').toString(),
      condition: (json['condition'] ?? 'new').toString(),
      deliveryMode: (json['delivery_mode'] ?? 'pickup_or_delivery').toString(),
      warrantyText: (json['warranty_text'] ?? '').toString(),
    );
  }
}

class MallListingDetail {
  const MallListingDetail({
    required this.listing,
    required this.shop,
    required this.competingOffers,
  });

  final MallListingSummary listing;
  final MallShopSummary shop;
  final List<MallCompetingOffer> competingOffers;

  factory MallListingDetail.fromJson(Map<String, dynamic> json) {
    final offersRaw = json['competing_offers'];
    return MallListingDetail(
      listing: MallListingSummary.fromJson(
        (json['listing'] as Map<String, dynamic>?) ?? const {},
      ),
      shop: MallShopSummary.fromJson(
        (json['shop'] as Map<String, dynamic>?) ?? const {},
      ),
      competingOffers: offersRaw is List
          ? offersRaw
                .whereType<Map<String, dynamic>>()
                .map(MallCompetingOffer.fromJson)
                .toList(growable: false)
          : const [],
    );
  }
}

class MallPlan {
  const MallPlan({
    required this.id,
    required this.code,
    required this.displayName,
    required this.priceMinor,
    this.currency = 'KES',
    this.durationUnit = 'month',
    this.durationCount = 1,
  });

  final String id;
  final String code;
  final String displayName;
  final int priceMinor;
  final String currency;
  final String durationUnit;
  final int durationCount;

  String get formattedPrice =>
      '${formatMinorMoney(priceMinor, currency)} / $durationCount $durationUnit';

  factory MallPlan.fromJson(Map<String, dynamic> json) {
    return MallPlan(
      id: (json['id'] ?? '').toString(),
      code: (json['code'] ?? '').toString(),
      displayName: (json['display_name'] ?? '').toString(),
      priceMinor: (json['price_minor'] as num?)?.toInt() ?? 0,
      currency: (json['currency'] ?? 'KES').toString(),
      durationUnit: (json['duration_unit'] ?? 'month').toString(),
      durationCount: (json['duration_count'] as num?)?.toInt() ?? 1,
    );
  }
}

class MallSponsorshipPlan {
  const MallSponsorshipPlan({
    required this.id,
    required this.code,
    required this.displayName,
    required this.durationDays,
    required this.durationWeeks,
    required this.priceMinor,
    this.currency = 'KES',
    this.active = true,
  });

  final String id;
  final String code;
  final String displayName;
  final int durationDays;
  final int durationWeeks;
  final int priceMinor;
  final String currency;
  final bool active;

  String get formattedPrice => formatMinorMoney(priceMinor, currency);

  String get durationLabel =>
      '$durationWeeks ${durationWeeks == 1 ? 'week' : 'weeks'} Â· $durationDays days';

  factory MallSponsorshipPlan.fromJson(Map<String, dynamic> json) {
    final days = (json['duration_days'] as num?)?.toInt() ?? 7;
    final weeks =
        (json['duration_weeks'] as num?)?.toInt() ?? (days / 7).round();
    return MallSponsorshipPlan(
      id: (json['id'] ?? '').toString(),
      code: (json['code'] ?? '').toString(),
      displayName: (json['display_name'] ?? '').toString(),
      durationDays: days,
      durationWeeks: weeks < 1 ? 1 : weeks,
      priceMinor: (json['price_minor'] as num?)?.toInt() ?? 0,
      currency: (json['currency'] ?? 'KES').toString(),
      active: json['active'] != false,
    );
  }
}

class MallSponsoredItem {
  const MallSponsoredItem({
    required this.id,
    required this.targetType,
    required this.targetId,
    this.targetUrl = '',
    required this.slot,
    required this.headline,
    this.shopId = '',
    this.bidMinor = 0,
    this.currency = 'KES',
    this.planId = '',
    this.durationDays = 7,
    this.state = 'active',
    this.adminNote = '',
    this.paymentIntentId = '',
    this.paymentState = '',
    this.paymentReference = '',
    this.payerPhone = '',
    this.startsAt,
    this.endsAt,
    this.impressions = 0,
    this.clicks = 0,
  });

  final String id;
  final String targetType;
  final String targetId;
  final String targetUrl;
  final String slot;
  final String headline;
  final String shopId;
  final int bidMinor;
  final String currency;
  final String planId;
  final int durationDays;
  final String state;
  final String adminNote;
  final String paymentIntentId;
  final String paymentState;
  final String paymentReference;
  final String payerPhone;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final int impressions;
  final int clicks;

  bool get isActive => state == 'active';

  factory MallSponsoredItem.fromJson(Map<String, dynamic> json) {
    String text(String key) => (json[key] ?? '').toString();
    int number(String key) => (json[key] as num?)?.toInt() ?? 0;
    DateTime? date(String key) => DateTime.tryParse(text(key))?.toLocal();
    return MallSponsoredItem(
      id: text('id'),
      targetType: text('target_type').isEmpty ? 'listing' : text('target_type'),
      targetId: text('target_id'),
      targetUrl: text('target_url').isNotEmpty
          ? text('target_url')
          : text('destination_url'),
      slot: text('slot').isEmpty ? 'home_hero' : text('slot'),
      headline: text('headline').isEmpty ? 'Sponsored Deal' : text('headline'),
      shopId: text('shop_id'),
      bidMinor: number('bid_minor'),
      currency: text('currency').isEmpty ? 'KES' : text('currency'),
      planId: text('plan_id'),
      durationDays: number('duration_days') < 7 ? 7 : number('duration_days'),
      state: text('state').isEmpty ? 'active' : text('state'),
      adminNote: text('admin_note'),
      paymentIntentId: text('payment_intent_id'),
      paymentState: text('payment_state'),
      paymentReference: text('payment_reference'),
      payerPhone: text('payer_phone'),
      startsAt: date('starts_at'),
      endsAt: date('ends_at'),
      impressions: number('impressions'),
      clicks: number('clicks'),
    );
  }
}

class MallSponsorshipCreateResult {
  const MallSponsorshipCreateResult({
    required this.sponsorship,
    this.paymentIntentId = '',
    this.paymentState = '',
    this.providerReference = '',
    this.stkPushTriggered = false,
    this.providerTransactionId = '',
    this.providerCheckoutId = '',
    this.payerPhone = '',
    this.promptMessage = '',
    this.paymentError = '',
    this.retryAvailable = false,
  });

  final MallSponsoredItem sponsorship;
  final String paymentIntentId;
  final String paymentState;
  final String providerReference;
  final bool stkPushTriggered;
  final String providerTransactionId;
  final String providerCheckoutId;
  final String payerPhone;
  final String promptMessage;
  final String paymentError;
  final bool retryAvailable;

  factory MallSponsorshipCreateResult.fromJson(Map<String, dynamic> json) {
    final spMap = json['sponsorship'] is Map
        ? Map<String, dynamic>.from(json['sponsorship'] as Map)
        : <String, dynamic>{};
    final piMap = json['payment_intent'] is Map
        ? Map<String, dynamic>.from(json['payment_intent'] as Map)
        : <String, dynamic>{};
    String text(Map<String, dynamic> source, String key) =>
        (source[key] ?? '').toString();
    return MallSponsorshipCreateResult(
      sponsorship: MallSponsoredItem.fromJson(spMap),
      paymentIntentId: text(piMap, 'id'),
      paymentState: text(piMap, 'state'),
      providerReference: text(piMap, 'provider_reference'),
      stkPushTriggered: json['stk_push_triggered'] == true,
      providerTransactionId: text(json, 'provider_transaction_id'),
      providerCheckoutId: text(json, 'provider_checkout_id'),
      payerPhone: text(json, 'payer_phone'),
      promptMessage: text(json, 'prompt_message'),
      paymentError: text(json, 'payment_error'),
      retryAvailable: json['retry_available'] == true,
    );
  }
}

class MallCategoryTrend {
  const MallCategoryTrend({
    required this.categoryName,
    required this.listingCount,
    required this.minPriceMinor,
    required this.avgPriceMinor,
    required this.maxPriceMinor,
  });

  final String categoryName;
  final int listingCount;
  final int minPriceMinor;
  final int avgPriceMinor;
  final int maxPriceMinor;

  factory MallCategoryTrend.fromJson(Map<String, dynamic> json) {
    return MallCategoryTrend(
      categoryName: (json['category_name'] ?? '').toString(),
      listingCount: (json['listing_count'] as num?)?.toInt() ?? 0,
      minPriceMinor: (json['min_price_minor'] as num?)?.toInt() ?? 0,
      avgPriceMinor: (json['avg_price_minor'] as num?)?.toInt() ?? 0,
      maxPriceMinor: (json['max_price_minor'] as num?)?.toInt() ?? 0,
    );
  }
}

class MallMarketTrends {
  const MallMarketTrends({
    required this.activeShopsCount,
    required this.activeListingsCount,
    required this.openDemandCount,
    required this.trendingCategories,
    required this.topShops,
    required this.hotDeals,
  });

  final int activeShopsCount;
  final int activeListingsCount;
  final int openDemandCount;
  final List<MallCategoryTrend> trendingCategories;
  final List<MallShopSummary> topShops;
  final List<MallListingSummary> hotDeals;

  factory MallMarketTrends.fromJson(Map<String, dynamic> json) {
    final cats = json['trending_categories'];
    final shops = json['top_shops'];
    final deals = json['hot_deals'];
    return MallMarketTrends(
      activeShopsCount: (json['active_shops_count'] as num?)?.toInt() ?? 0,
      activeListingsCount:
          (json['active_listings_count'] as num?)?.toInt() ?? 0,
      openDemandCount: (json['open_demand_count'] as num?)?.toInt() ?? 0,
      trendingCategories: cats is List
          ? cats
                .whereType<Map<String, dynamic>>()
                .map(MallCategoryTrend.fromJson)
                .toList(growable: false)
          : const [],
      topShops: shops is List
          ? shops
                .whereType<Map<String, dynamic>>()
                .map(MallShopSummary.fromJson)
                .toList(growable: false)
          : const [],
      hotDeals: deals is List
          ? deals
                .whereType<Map<String, dynamic>>()
                .map(MallListingSummary.fromJson)
                .toList(growable: false)
          : const [],
    );
  }
}

class MallSearchResult {
  const MallSearchResult({
    required this.listings,
    required this.total,
    required this.engine,
  });

  final List<MallListingSummary> listings;
  final int total;
  final String engine;
}

class MallLocation {
  const MallLocation({
    required this.id,
    required this.countyCode,
    required this.countyName,
    this.townCode = '',
    this.townName = '',
  });

  final String id;
  final String countyCode;
  final String countyName;
  final String townCode;
  final String townName;

  factory MallLocation.fromJson(Map<String, dynamic> json) {
    return MallLocation(
      id: (json['id'] ?? '').toString(),
      countyCode: (json['county_code'] ?? '').toString(),
      countyName: (json['county_name'] ?? '').toString(),
      townCode: (json['town_code'] ?? '').toString(),
      townName: (json['town_name'] ?? '').toString(),
    );
  }
}

class MallShopPlanStatus {
  const MallShopPlanStatus({
    required this.shopId,
    required this.shopSlug,
    required this.status,
    this.flagged = false,
    this.flagReason = '',
    this.planValid = false,
    this.inGracePeriod = false,
    this.expired = false,
    this.publiclyVisible = false,
    this.planCode = '',
    this.planName = '',
    this.licenseFeeMinor = 50000,
    this.currency = 'KES',
    this.isTrial = false,
    this.maxVisibleProducts = 3,
    this.startsAt,
    this.endsAt,
    this.graceEndsAt,
    this.daysUntilExpiry = 0,
  });

  final String shopId;
  final String shopSlug;
  final String status; // active | grace | expired | none
  final bool flagged;
  final String flagReason;
  final bool planValid;
  final bool inGracePeriod;
  final bool expired;
  final bool publiclyVisible;
  final String planCode;
  final String planName;
  final int licenseFeeMinor;
  final String currency;
  final bool isTrial;
  final int maxVisibleProducts; // 0 = unlimited, 3 = unpaid free tier
  final DateTime? startsAt;
  final DateTime? endsAt;
  final DateTime? graceEndsAt;
  final int daysUntilExpiry;

  bool get valid => planValid;
  int get daysRemaining => daysUntilExpiry;
  bool get canPublishNewItems => planValid && !flagged;

  bool get canDisplayAllProducts =>
      !flagged && (planValid || inGracePeriod) && maxVisibleProducts == 0;

  String get formattedLicenseFee => isTrial || licenseFeeMinor <= 0
      ? 'Free (14-Day Trial)'
      : '${formatMinorMoney(licenseFeeMinor, currency)} / month';

  factory MallShopPlanStatus.fromJson(Map<String, dynamic> json) {
    final statusStr = (json['status'] ?? json['subscription_state'] ?? 'none')
        .toString()
        .toLowerCase();
    final valid = json['valid'] == true || json['plan_valid'] == true;
    final grace = json['in_grace_period'] == true || statusStr == 'grace';
    return MallShopPlanStatus(
      shopId: (json['shop_id'] ?? '').toString(),
      shopSlug: (json['shop_slug'] ?? '').toString(),
      status: statusStr,
      flagged: json['flagged'] == true,
      flagReason: (json['flag_reason'] ?? '').toString(),
      planValid: valid,
      inGracePeriod: grace,
      expired: json['expired'] == true || statusStr == 'expired',
      publiclyVisible: json['publicly_visible'] == true,
      planCode: (json['plan_code'] ?? '').toString(),
      planName: (json['plan_name'] ?? '').toString(),
      licenseFeeMinor:
          ((json['license_fee_minor'] ?? json['licence_fee_minor']) as num?)
              ?.toInt() ??
          50000,
      currency: (json['currency'] ?? 'KES').toString(),
      isTrial: json['is_trial'] == true,
      maxVisibleProducts:
          (json['max_visible_products'] as num?)?.toInt() ??
          (valid || grace ? 0 : 3),
      startsAt: json['starts_at'] is String
          ? DateTime.tryParse(json['starts_at'] as String)
          : null,
      endsAt: (json['expires_at'] ?? json['ends_at']) is String
          ? DateTime.tryParse((json['expires_at'] ?? json['ends_at']) as String)
          : null,
      graceEndsAt: json['grace_ends_at'] is String
          ? DateTime.tryParse(json['grace_ends_at'] as String)
          : null,
      daysUntilExpiry:
          ((json['days_remaining'] ?? json['days_until_expiry']) as num?)
              ?.toInt() ??
          0,
    );
  }
}

class MallChatMessage {
  const MallChatMessage({
    required this.id,
    required this.senderUserId,
    required this.senderRole,
    required this.messageType,
    required this.body,
    this.referencedListingId,
    this.quotedTotalMinor,
    this.deliveryFeeMinor,
    this.createdAt,
  });

  final String id;
  final String senderUserId;
  final String senderRole; // buyer | seller
  final String messageType; // text | product_reference | cart_share | price_quote | quotation_request
  final String body;
  final String? referencedListingId;
  final int? quotedTotalMinor;
  final int? deliveryFeeMinor;
  final DateTime? createdAt;

  factory MallChatMessage.fromJson(Map<String, dynamic> json) {
    return MallChatMessage(
      id: (json['id'] ?? '').toString(),
      senderUserId: (json['sender_user_id'] ?? '').toString(),
      senderRole: (json['sender_role'] ?? 'buyer').toString().toLowerCase(),
      messageType: (json['message_type'] ?? 'text').toString().toLowerCase(),
      body: (json['body'] ?? '').toString(),
      referencedListingId: json['referenced_listing_id']?.toString(),
      quotedTotalMinor: (json['quoted_total_minor'] as num?)?.toInt(),
      deliveryFeeMinor: (json['delivery_fee_minor'] as num?)?.toInt(),
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }
}

class MallStory {
  const MallStory({
    required this.id,
    required this.shopId,
    this.shopName = '',
    this.shopSlug = '',
    this.shopAvatarUrl = '',
    this.ownerAvatarUrl = '',
    this.listingId,
    this.listingTitle = '',
    this.caption = '',
    this.mediaUploadId,
    this.mediaUrl = '',
    this.mediaKind = 'image',
    this.durationSeconds = 5,
    this.publishedAt,
    this.expiresAt,
  });

  final String id;
  final String shopId;
  final String shopName;
  final String shopSlug;
  final String shopAvatarUrl;
  final String ownerAvatarUrl;
  final String? listingId;
  final String listingTitle;
  final String caption;
  final String? mediaUploadId;
  final String mediaUrl;
  final String mediaKind;
  final int durationSeconds;
  final DateTime? publishedAt;
  final DateTime? expiresAt;

  bool get isVideo =>
      mediaKind.toLowerCase() == 'video' || _hasVideoExtension(mediaUrl);

  static bool _hasVideoExtension(String rawUrl) {
    final path =
        Uri.tryParse(rawUrl)?.path.toLowerCase() ?? rawUrl.toLowerCase();
    return path.endsWith('.mp4') ||
        path.endsWith('.mov') ||
        path.endsWith('.webm') ||
        path.endsWith('.m4v');
  }

  factory MallStory.fromJson(Map<String, dynamic> json) {
    final rawKind = (json['media_kind'] ?? 'image').toString().toLowerCase();
    final rawDur = (json['duration_seconds'] as num?)?.toInt();
    return MallStory(
      id: (json['id'] ?? '').toString(),
      shopId: (json['shop_id'] ?? '').toString(),
      shopName: (json['shop_name'] ?? '').toString(),
      shopSlug: (json['shop_slug'] ?? '').toString(),
      shopAvatarUrl: (json['shop_avatar_url'] ?? '').toString(),
      ownerAvatarUrl: (json['owner_avatar_url'] ?? '').toString(),
      listingId: json['listing_id']?.toString(),
      listingTitle: (json['listing_title'] ?? '').toString(),
      caption: (json['caption'] ?? '').toString(),
      mediaUploadId: json['media_upload_id']?.toString(),
      mediaUrl: (json['media_url'] ?? '').toString(),
      mediaKind: rawKind == 'video' ? 'video' : 'image',
      durationSeconds: rawDur ?? (rawKind == 'video' ? 60 : 5),
      publishedAt: json['published_at'] is String
          ? DateTime.tryParse(json['published_at'] as String)
          : null,
      expiresAt: json['expires_at'] is String
          ? DateTime.tryParse(json['expires_at'] as String)
          : null,
    );
  }
}

class MallShelf {
  const MallShelf({
    required this.id,
    required this.title,
    this.description = '',
    this.state = 'active',
  });

  final String id;
  final String title;
  final String description;
  final String state;

  factory MallShelf.fromJson(Map<String, dynamic> json) {
    return MallShelf(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      state: (json['state'] ?? 'active').toString(),
    );
  }
}

class MallShopReview {
  const MallShopReview({
    required this.id,
    required this.rating,
    this.title = '',
    this.comment = '',
    this.onTimeDeliveryScore = 5,
    this.qualityScore = 5,
    this.createdAt,
  });

  final String id;
  final int rating;
  final String title;
  final String comment;
  final int onTimeDeliveryScore;
  final int qualityScore;
  final DateTime? createdAt;

  factory MallShopReview.fromJson(Map<String, dynamic> json) {
    return MallShopReview(
      id: (json['id'] ?? '').toString(),
      rating: (json['rating'] as num?)?.toInt() ?? 5,
      title: (json['title'] ?? '').toString(),
      comment: (json['comment'] ?? '').toString(),
      onTimeDeliveryScore:
          (json['on_time_delivery_score'] as num?)?.toInt() ?? 5,
      qualityScore: (json['quality_score'] as num?)?.toInt() ?? 5,
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }
}

class MallShopStorefront {
  const MallShopStorefront({
    required this.shop,
    this.planStatus,
    this.shelves = const [],
    this.products = const [],
    this.relatedStores = const [],
    this.reviews = const [],
  });

  final MallShopSummary shop;
  final MallShopPlanStatus? planStatus;
  final List<MallShelf> shelves;
  final List<MallListingSummary> products;
  final List<MallShopSummary> relatedStores;
  final List<MallShopReview> reviews;
}

class MallDiscoverySnapshot {
  const MallDiscoverySnapshot({
    required this.categories,
    required this.shops,
    required this.listings,
    this.recentlyUploaded = const [],
    this.mostViewed = const [],
    this.sponsored = const [],
    this.stories = const [],
    this.trends,
    this.topCustomers = const [],
    this.locations = const [],
  });

  final List<MallCategory> categories;
  final List<MallShopSummary> shops;
  final List<MallListingSummary> listings;
  final List<MallListingSummary> recentlyUploaded;
  final List<MallListingSummary> mostViewed;
  final List<MallSponsoredItem> sponsored;
  final List<MallStory> stories;
  final MallMarketTrends? trends;
  final List<MallTopCustomer> topCustomers;
  final List<MallLocation> locations;
}

class MallSearchSuggestion {
  const MallSearchSuggestion({
    required this.kind,
    required this.label,
    required this.reference,
    this.priceMinor,
  });

  final String kind;
  final String label;
  final String reference;
  final int? priceMinor;

  String get title => label;
  String get shopName => kind;
  String get formattedPrice =>
      priceMinor != null ? formatMinorMoney(priceMinor!, 'KES') : '';

  factory MallSearchSuggestion.fromJson(Map<String, dynamic> json) {
    return MallSearchSuggestion(
      kind: (json['kind'] ?? 'product').toString(),
      label: (json['label'] ?? '').toString(),
      reference: (json['reference'] ?? '').toString(),
      priceMinor: (json['price_minor'] as num?)?.toInt(),
    );
  }
}

class MallTopCustomer {
  const MallTopCustomer({
    required this.rank,
    required this.displayAlias,
    required this.ordersCount,
    required this.totalSpentMinor,
    this.currency = 'KES',
  });

  final int rank;
  final String displayAlias;
  final int ordersCount;
  final int totalSpentMinor;
  final String currency;

  String get formattedSpend => formatMinorMoney(totalSpentMinor, currency);

  factory MallTopCustomer.fromJson(Map<String, dynamic> json) {
    return MallTopCustomer(
      rank: (json['rank'] as num?)?.toInt() ?? 0,
      displayAlias: (json['display_alias'] ?? 'ISPilo Buyer').toString(),
      ordersCount: (json['orders_count'] as num?)?.toInt() ?? 0,
      totalSpentMinor: (json['total_spent_minor'] as num?)?.toInt() ?? 0,
      currency: (json['currency'] ?? 'KES').toString(),
    );
  }
}

class MallCartItem {
  const MallCartItem({
    required this.id,
    required this.listingId,
    required this.shopId,
    required this.shopName,
    required this.title,
    required this.priceMinor,
    required this.quantity,
    required this.lineTotal,
    this.currency = 'KES',
  });

  final String id;
  final String listingId;
  final String shopId;
  final String shopName;
  final String title;
  final int priceMinor;
  final int quantity;
  final int lineTotal;
  final String currency;

  factory MallCartItem.fromJson(Map<String, dynamic> json) {
    return MallCartItem(
      id: (json['id'] ?? '').toString(),
      listingId: (json['listing_id'] ?? '').toString(),
      shopId: (json['shop_id'] ?? '').toString(),
      shopName: (json['shop_name'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      priceMinor: (json['price_minor'] as num?)?.toInt() ?? 0,
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
      lineTotal: (json['line_total'] as num?)?.toInt() ?? 0,
      currency: (json['currency'] ?? 'KES').toString(),
    );
  }
}

String formatMinorMoney(int minor, [String currency = 'KES']) {
  if (minor % 100 == 0) {
    return '$currency ${minor ~/ 100}';
  }
  return '$currency ${(minor / 100.0).toStringAsFixed(2)}';
}

class MallMonthlyPricePoint {
  const MallMonthlyPricePoint({
    required this.month,
    required this.label,
    required this.sampleCount,
    required this.lowestPriceMinor,
    required this.meanPriceMinor,
    required this.highestPriceMinor,
  });

  final int month;
  final String label;
  final int sampleCount;
  final int lowestPriceMinor;
  final int meanPriceMinor;
  final int highestPriceMinor;

  factory MallMonthlyPricePoint.fromJson(Map<String, dynamic> json) {
    return MallMonthlyPricePoint(
      month: (json['month'] as num?)?.toInt() ?? 1,
      label: (json['label'] ?? '').toString(),
      sampleCount: (json['sample_count'] as num?)?.toInt() ?? 0,
      lowestPriceMinor: (json['lowest_price_minor'] as num?)?.toInt() ?? 0,
      meanPriceMinor: (json['mean_price_minor'] as num?)?.toInt() ?? 0,
      highestPriceMinor: (json['highest_price_minor'] as num?)?.toInt() ?? 0,
    );
  }
}

class MallConditionPriceSummary {
  const MallConditionPriceSummary({
    required this.conditionTier,
    required this.sampleCount,
    required this.lowestPriceMinor,
    required this.meanPriceMinor,
    required this.highestPriceMinor,
  });

  final String conditionTier;
  final int sampleCount;
  final int lowestPriceMinor;
  final int meanPriceMinor;
  final int highestPriceMinor;

  String get displayLabel {
    switch (conditionTier) {
      case 'brand_new':
        return 'Brand New';
      case 'refurbished':
        return 'Refurbished';
      case 'second_hand':
        return 'Second Hand';
      default:
        return conditionTier;
    }
  }

  factory MallConditionPriceSummary.fromJson(Map<String, dynamic> json) {
    return MallConditionPriceSummary(
      conditionTier: (json['condition_tier'] ?? 'brand_new').toString(),
      sampleCount: (json['sample_count'] as num?)?.toInt() ?? 0,
      lowestPriceMinor: (json['lowest_price_minor'] as num?)?.toInt() ?? 0,
      meanPriceMinor: (json['mean_price_minor'] as num?)?.toInt() ?? 0,
      highestPriceMinor: (json['highest_price_minor'] as num?)?.toInt() ?? 0,
    );
  }
}

class MallProductPriceHistory {
  const MallProductPriceHistory({
    required this.catalogueProductId,
    required this.year,
    required this.availableYears,
    required this.conditionTier,
    required this.currency,
    required this.byCondition,
    required this.months,
  });

  final String catalogueProductId;
  final int year;
  final List<int> availableYears;
  final String conditionTier;
  final String currency;
  final List<MallConditionPriceSummary> byCondition;
  final List<MallMonthlyPricePoint> months;

  factory MallProductPriceHistory.fromJson(Map<String, dynamic> json) {
    final yearsRaw = json['available_years'];
    final condRaw = json['by_condition'];
    final monthsRaw = json['months'];
    return MallProductPriceHistory(
      catalogueProductId: (json['catalogue_product_id'] ?? '').toString(),
      year: (json['year'] as num?)?.toInt() ?? DateTime.now().year,
      availableYears: yearsRaw is List
          ? yearsRaw.whereType<num>().map((e) => e.toInt()).toList()
          : [DateTime.now().year],
      conditionTier: (json['condition_tier'] ?? 'all').toString(),
      currency: (json['currency'] ?? 'KES').toString(),
      byCondition: condRaw is List
          ? condRaw
                .whereType<Map<String, dynamic>>()
                .map(MallConditionPriceSummary.fromJson)
                .toList(growable: false)
          : const [],
      months: monthsRaw is List
          ? monthsRaw
                .whereType<Map<String, dynamic>>()
                .map(MallMonthlyPricePoint.fromJson)
                .toList(growable: false)
          : const [],
    );
  }
}

class MallWishlistItem {
  const MallWishlistItem({
    required this.id,
    required this.listingId,
    required this.shopId,
    required this.shopName,
    required this.shopSlug,
    required this.title,
    required this.priceMinor,
    this.currency = 'KES',
    this.piecesLeft = 0,
    this.stockState = 'in_stock',
    this.deliveryMode = 'pickup_or_delivery',
    this.coverMediaUrl = '',
  });

  final String id;
  final String listingId;
  final String shopId;
  final String shopName;
  final String shopSlug;
  final String title;
  final int priceMinor;
  final String currency;
  final int piecesLeft;
  final String stockState;
  final String deliveryMode;
  final String coverMediaUrl;

  String get formattedPrice => formatMinorMoney(priceMinor, currency);

  factory MallWishlistItem.fromJson(Map<String, dynamic> json) {
    return MallWishlistItem(
      id: (json['id'] ?? '').toString(),
      listingId: (json['listing_id'] ?? '').toString(),
      shopId: (json['shop_id'] ?? '').toString(),
      shopName: (json['shop_name'] ?? '').toString(),
      shopSlug: (json['shop_slug'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      priceMinor: (json['price_minor'] as num?)?.toInt() ?? 0,
      currency: (json['currency'] ?? 'KES').toString(),
      piecesLeft: (json['pieces_left'] as num?)?.toInt() ?? 0,
      stockState: (json['stock_state'] ?? 'in_stock').toString(),
      deliveryMode: (json['delivery_mode'] ?? 'pickup_or_delivery').toString(),
      coverMediaUrl: (json['cover_media_url'] ?? '').toString(),
    );
  }
}

class MallFollowingFeed {
  const MallFollowingFeed({
    this.followedShopCount = 0,
    this.stories = const [],
    this.newArrivals = const [],
  });

  final int followedShopCount;
  final List<MallStory> stories;
  final List<MallListingSummary> newArrivals;

  factory MallFollowingFeed.fromJson(Map<String, dynamic> json) {
    final rawStories = json['stories'];
    final rawArrivals = json['new_arrivals'];
    return MallFollowingFeed(
      followedShopCount: (json['followed_shop_count'] as num?)?.toInt() ?? 0,
      stories: rawStories is List
          ? rawStories
                .whereType<Map<String, dynamic>>()
                .map(MallStory.fromJson)
                .toList(growable: false)
          : const [],
      newArrivals: rawArrivals is List
          ? rawArrivals
                .whereType<Map<String, dynamic>>()
                .map(MallListingSummary.fromJson)
                .toList(growable: false)
          : const [],
    );
  }
}

class MallBuyerRequest {
  const MallBuyerRequest({
    required this.id,
    required this.title,
    this.description = '',
    this.maxBudgetMinor,
    this.state = 'open',
    this.userId = '',
    this.buyerName = 'Buyer',
    this.locationName = '',
    this.createdAt,
    this.responseCount = 0,
    this.avgResponseMinutes,
    this.respondedAt,
  });

  final String id;
  final String title;
  final String description;
  final int? maxBudgetMinor;
  final String state;
  final String userId;
  final String buyerName;
  final String locationName;
  final DateTime? createdAt;
  final int responseCount;
  final int? avgResponseMinutes;
  final DateTime? respondedAt;

  String get postedTimelineLabel {
    final dt = createdAt;
    if (dt == null) return 'Recently posted';
    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inMinutes < 1) return 'Posted just now';
    if (diff.inMinutes < 60) return 'Posted ${diff.inMinutes}m ago';
    if (diff.inHours < 24) return 'Posted ${diff.inHours}h ago';
    if (diff.inDays < 7) return 'Posted ${diff.inDays}d ago';
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return 'Posted $y-$m-$d';
  }

  String? get formattedMaxBudget =>
      maxBudgetMinor != null ? formatMinorMoney(maxBudgetMinor!, 'KES') : null;

  factory MallBuyerRequest.fromJson(Map<String, dynamic> json) {
    final rawName =
        (json['buyer_name'] ??
                json['user_name'] ??
                json['requester_name'] ??
                '')
            .toString()
            .trim();
    return MallBuyerRequest(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      maxBudgetMinor: (json['maximum_budget_minor'] as num?)?.toInt(),
      state: (json['state'] ?? 'open').toString(),
      userId:
          (json['buyer_user_id'] ??
                  json['user_id'] ??
                  json['buyer_id'] ??
                  json['requester_id'] ??
                  json['identity_user_id'] ??
                  '')
              .toString()
              .trim(),
      buyerName: rawName.isNotEmpty ? rawName : 'Buyer',
      locationName:
          (json['location_name'] ?? json['town'] ?? json['county'] ?? '')
              .toString()
              .trim(),
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      responseCount:
          ((json['response_count'] ?? json['responses_count']) as num?)
              ?.toInt() ??
          0,
      avgResponseMinutes:
          (json['avg_response_minutes'] as num?)?.toInt(),
      respondedAt: json['responded_at'] is String
          ? DateTime.tryParse(json['responded_at'] as String)
          : null,
    );
  }
}

class MallRequestSuggestions {
  const MallRequestSuggestions({
    this.headline = '',
    this.popular = const [],
    this.lowestPrice = const [],
    this.suggestedForYou = const [],
    this.canCancel = true,
  });

  final String headline;
  final List<MallListingSummary> popular;
  final List<MallListingSummary> lowestPrice;
  final List<MallListingSummary> suggestedForYou;
  final bool canCancel;

  List<MallListingSummary> get allUnique {
    final seen = <String>{};
    final out = <MallListingSummary>[];
    for (final list in [suggestedForYou, lowestPrice, popular]) {
      for (final item in list) {
        if (item.id.isNotEmpty && seen.add(item.id)) out.add(item);
      }
    }
    return out;
  }

  factory MallRequestSuggestions.fromJson(Map<String, dynamic> json) {
    List<MallListingSummary> parseList(String key) {
      final raw = json[key];
      if (raw is! List) return const [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(MallListingSummary.fromJson)
          .toList(growable: false);
    }

    return MallRequestSuggestions(
      headline: (json['headline'] ?? '').toString(),
      popular: parseList('popular'),
      lowestPrice: parseList('lowest_price'),
      suggestedForYou: parseList('suggested_for_you'),
      canCancel: json['can_cancel'] != false,
    );
  }
}

class MallOrderSummary {
  const MallOrderSummary({
    required this.id,
    required this.shopId,
    this.shopName = '',
    this.shopSlug = '',
    required this.totalMinor,
    this.currency = 'KES',
    this.state = 'pending',
    this.promoCode = '',
    this.discountMinor = 0,
    this.deliveryPin = '',
    this.createdAt,
  });

  final String id;
  final String shopId;
  final String shopName;
  final String shopSlug;
  final int totalMinor;
  final String currency;
  final String state;
  final String promoCode;
  final int discountMinor;
  final String deliveryPin;
  final DateTime? createdAt;

  String get formattedTotal => formatMinorMoney(totalMinor, currency);

  factory MallOrderSummary.fromJson(Map<String, dynamic> json) {
    return MallOrderSummary(
      id: (json['id'] ?? '').toString(),
      shopId: (json['shop_id'] ?? '').toString(),
      shopName: (json['shop_name'] ?? '').toString(),
      shopSlug: (json['shop_slug'] ?? '').toString(),
      totalMinor: (json['total_minor'] as num?)?.toInt() ?? 0,
      currency: (json['currency'] ?? 'KES').toString(),
      state: (json['state'] ?? 'pending').toString(),
      promoCode: (json['promo_code'] ?? '').toString(),
      discountMinor: (json['discount_minor'] as num?)?.toInt() ?? 0,
      deliveryPin: (json['delivery_pin'] ?? '').toString(),
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }
}

class MallTrackingEvent {
  const MallTrackingEvent({
    required this.id,
    required this.stage,
    this.note = '',
    this.locationText = '',
    this.mediaCaption = '',
    this.createdAt,
  });

  final String id;
  final String stage;
  final String note;
  final String locationText;
  final String mediaCaption;
  final DateTime? createdAt;

  factory MallTrackingEvent.fromJson(Map<String, dynamic> json) {
    return MallTrackingEvent(
      id: (json['id'] ?? '').toString(),
      stage: (json['stage'] ?? 'processing').toString(),
      note: (json['note'] ?? '').toString(),
      locationText: (json['location_text'] ?? '').toString(),
      mediaCaption: (json['media_caption'] ?? '').toString(),
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }
}

class MallOrderTrackingTimeline {
  const MallOrderTrackingTimeline({
    required this.orderId,
    this.currentStage = 'processing',
    this.events = const [],
  });

  final String orderId;
  final String currentStage;
  final List<MallTrackingEvent> events;

  factory MallOrderTrackingTimeline.fromJson(Map<String, dynamic> json) {
    final raw = json['events'];
    return MallOrderTrackingTimeline(
      orderId: (json['order_id'] ?? '').toString(),
      currentStage: (json['current_stage'] ?? 'processing').toString(),
      events: raw is List
          ? raw
                .whereType<Map<String, dynamic>>()
                .map(MallTrackingEvent.fromJson)
                .toList(growable: false)
          : const [],
    );
  }
}

class MallPendingReview {
  const MallPendingReview({
    required this.orderId,
    required this.shopId,
    required this.shopName,
    required this.shopSlug,
    required this.totalMinor,
    this.currency = 'KES',
    this.deliveredAt,
  });

  final String orderId;
  final String shopId;
  final String shopName;
  final String shopSlug;
  final int totalMinor;
  final String currency;
  final DateTime? deliveredAt;

  String get formattedTotal => formatMinorMoney(totalMinor, currency);

  factory MallPendingReview.fromJson(Map<String, dynamic> json) {
    return MallPendingReview(
      orderId: (json['order_id'] ?? '').toString(),
      shopId: (json['shop_id'] ?? '').toString(),
      shopName: (json['shop_name'] ?? '').toString(),
      shopSlug: (json['shop_slug'] ?? '').toString(),
      totalMinor: (json['total_minor'] as num?)?.toInt() ?? 0,
      currency: (json['currency'] ?? 'KES').toString(),
      deliveredAt: json['delivered_at'] is String
          ? DateTime.tryParse(json['delivered_at'] as String)
          : null,
    );
  }
}

class MallCustomerQuotation {
  const MallCustomerQuotation({
    required this.id,
    required this.receiptNumber,
    required this.sellerName,
    this.customerName = '',
    this.subtotalMinor = 0,
    this.deliveryFeeMinor = 0,
    this.totalMinor = 0,
    this.currency = 'KES',
    this.state = 'sent',
    this.lines = const [],
    this.createdAt,
  });

  final String id;
  final String receiptNumber;
  final String sellerName;
  final String customerName;
  final int subtotalMinor;
  final int deliveryFeeMinor;
  final int totalMinor;
  final String currency;
  final String state;
  final List<Map<String, dynamic>> lines;
  final DateTime? createdAt;

  String get formattedTotal => formatMinorMoney(totalMinor, currency);
  String get formattedDeliveryFee =>
      formatMinorMoney(deliveryFeeMinor, currency);

  factory MallCustomerQuotation.fromJson(Map<String, dynamic> json) {
    final rawLines = json['lines'] ?? json['items'];
    return MallCustomerQuotation(
      id: (json['id'] ?? '').toString(),
      receiptNumber: (json['receipt_number'] ?? '').toString(),
      sellerName: (json['shop_name'] ?? json['seller_name'] ?? 'Mall Seller')
          .toString(),
      customerName: (json['customer_name'] ?? '').toString(),
      subtotalMinor: (json['subtotal_minor'] as num?)?.toInt() ?? 0,
      deliveryFeeMinor: (json['delivery_fee_minor'] as num?)?.toInt() ?? 0,
      totalMinor:
          ((json['grand_total_minor'] ?? json['total_minor']) as num?)
              ?.toInt() ??
          0,
      currency: (json['currency'] ?? 'KES').toString(),
      state: (json['state'] ?? 'sent').toString(),
      lines: rawLines is List
          ? rawLines
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList(growable: false)
          : const [],
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }
}

class MallCalculatorLine {
  const MallCalculatorLine({
    required this.title,
    required this.quantity,
    required this.unitMinMinor,
    required this.unitAvgMinor,
    required this.unitMaxMinor,
    required this.lineAvgMinor,
    this.sampleCount = 0,
  });

  final String title;
  final int quantity;
  final int unitMinMinor;
  final int unitAvgMinor;
  final int unitMaxMinor;
  final int lineAvgMinor;
  final int sampleCount;

  factory MallCalculatorLine.fromJson(Map<String, dynamic> json) {
    return MallCalculatorLine(
      title: (json['title'] ?? '').toString(),
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
      unitMinMinor: (json['unit_min_minor'] as num?)?.toInt() ?? 0,
      unitAvgMinor: (json['unit_avg_minor'] as num?)?.toInt() ?? 0,
      unitMaxMinor: (json['unit_max_minor'] as num?)?.toInt() ?? 0,
      lineAvgMinor: (json['line_avg_minor'] as num?)?.toInt() ?? 0,
      sampleCount: (json['sample_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class MallCalculatorResult {
  const MallCalculatorResult({
    this.title = '',
    this.currency = 'KES',
    this.totalItemsCount = 0,
    this.totalUnitsCount = 0,
    this.grandTotalMinMinor = 0,
    this.grandTotalAvgMinor = 0,
    this.grandTotalMaxMinor = 0,
    this.lines = const [],
  });

  final String title;
  final String currency;
  final int totalItemsCount;
  final int totalUnitsCount;
  final int grandTotalMinMinor;
  final int grandTotalAvgMinor;
  final int grandTotalMaxMinor;
  final List<MallCalculatorLine> lines;

  String get formattedMin => formatMinorMoney(grandTotalMinMinor, currency);
  String get formattedAvg => formatMinorMoney(grandTotalAvgMinor, currency);
  String get formattedMax => formatMinorMoney(grandTotalMaxMinor, currency);

  factory MallCalculatorResult.fromJson(Map<String, dynamic> json) {
    final raw = json['lines'];
    return MallCalculatorResult(
      title: (json['title'] ?? '').toString(),
      currency: (json['currency'] ?? 'KES').toString(),
      totalItemsCount: (json['total_items_count'] as num?)?.toInt() ?? 0,
      totalUnitsCount: (json['total_units_count'] as num?)?.toInt() ?? 0,
      grandTotalMinMinor: (json['grand_total_min_minor'] as num?)?.toInt() ?? 0,
      grandTotalAvgMinor: (json['grand_total_avg_minor'] as num?)?.toInt() ?? 0,
      grandTotalMaxMinor: (json['grand_total_max_minor'] as num?)?.toInt() ?? 0,
      lines: raw is List
          ? raw
                .whereType<Map<String, dynamic>>()
                .map(MallCalculatorLine.fromJson)
                .toList(growable: false)
          : const [],
    );
  }
}

class MallChatThreadSummary {
  const MallChatThreadSummary({
    required this.id,
    required this.shopId,
    this.shopName = '',
    this.shopSlug = '',
    this.buyerUserId = '',
    this.lastMessageAt,
  });

  final String id;
  final String shopId;
  final String shopName;
  final String shopSlug;
  final String buyerUserId;
  final DateTime? lastMessageAt;

  factory MallChatThreadSummary.fromJson(Map<String, dynamic> json) {
    return MallChatThreadSummary(
      id: (json['id'] ?? '').toString(),
      shopId: (json['shop_id'] ?? '').toString(),
      shopName: (json['shop_name'] ?? 'Shop Chat').toString(),
      shopSlug: (json['shop_slug'] ?? '').toString(),
      buyerUserId: (json['buyer_user_id'] ?? '').toString(),
      lastMessageAt: json['last_message_at'] is String
          ? DateTime.tryParse(json['last_message_at'] as String)
          : null,
    );
  }
}

class MallSellerAnalytics {
  const MallSellerAnalytics({
    this.totalListings = 0,
    this.totalProductClicks = 0,
    this.activeCartAdds = 0,
    this.totalChatThreads = 0,
    this.quotesSentCount = 0,
    this.totalOrders = 0,
    this.fulfilledOrders = 0,
    this.totalRevenueMinor = 0,
    this.followerCount = 0,
  });

  final int totalListings;
  final int totalProductClicks;
  final int activeCartAdds;
  final int totalChatThreads;
  final int quotesSentCount;
  final int totalOrders;
  final int fulfilledOrders;
  final int totalRevenueMinor;
  final int followerCount;

  String get formattedRevenue => formatMinorMoney(totalRevenueMinor, 'KES');

  factory MallSellerAnalytics.fromJson(Map<String, dynamic> json) {
    return MallSellerAnalytics(
      totalListings: (json['total_listings'] as num?)?.toInt() ?? 0,
      totalProductClicks: (json['total_product_clicks'] as num?)?.toInt() ?? 0,
      activeCartAdds: (json['active_cart_adds'] as num?)?.toInt() ?? 0,
      totalChatThreads: (json['total_chat_threads'] as num?)?.toInt() ?? 0,
      quotesSentCount: (json['quotes_sent_count'] as num?)?.toInt() ?? 0,
      totalOrders: (json['total_orders'] as num?)?.toInt() ?? 0,
      fulfilledOrders: (json['fulfilled_orders'] as num?)?.toInt() ?? 0,
      totalRevenueMinor: (json['total_revenue_minor'] as num?)?.toInt() ?? 0,
      followerCount: (json['follower_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class MallShopMember {
  const MallShopMember({
    required this.identityUserId,
    required this.memberRole,
    this.membershipState = 'active',
  });

  final String identityUserId;
  final String memberRole;
  final String membershipState;

  factory MallShopMember.fromJson(Map<String, dynamic> json) {
    return MallShopMember(
      identityUserId: (json['identity_user_id'] ?? '').toString(),
      memberRole: (json['member_role'] ?? 'attendant').toString(),
      membershipState: (json['membership_state'] ?? 'active').toString(),
    );
  }
}

class MallBulkTier {
  const MallBulkTier({
    required this.id,
    required this.listingId,
    required this.minQty,
    required this.unitPriceMinor,
  });

  final String id;
  final String listingId;
  final int minQty;
  final int unitPriceMinor;

  String get formattedUnitPrice => formatMinorMoney(unitPriceMinor, 'KES');

  factory MallBulkTier.fromJson(Map<String, dynamic> json) {
    return MallBulkTier(
      id: (json['id'] ?? '').toString(),
      listingId: (json['listing_id'] ?? '').toString(),
      minQty: (json['min_qty'] as num?)?.toInt() ?? 2,
      unitPriceMinor: (json['unit_price_minor'] as num?)?.toInt() ?? 0,
    );
  }
}

class MallListingQuestion {
  const MallListingQuestion({
    required this.id,
    required this.listingId,
    required this.shopId,
    required this.askerName,
    required this.question,
    this.answer = '',
    this.answeredAt,
    this.createdAt,
  });

  final String id;
  final String listingId;
  final String shopId;
  final String askerName;
  final String question;
  final String answer;
  final DateTime? answeredAt;
  final DateTime? createdAt;

  factory MallListingQuestion.fromJson(Map<String, dynamic> json) {
    return MallListingQuestion(
      id: (json['id'] ?? '').toString(),
      listingId: (json['listing_id'] ?? '').toString(),
      shopId: (json['shop_id'] ?? '').toString(),
      askerName: (json['asker_name'] ?? 'Buyer').toString(),
      question: (json['question'] ?? '').toString(),
      answer: (json['answer'] ?? '').toString(),
      answeredAt: json['answered_at'] is String
          ? DateTime.tryParse(json['answered_at'] as String)
          : null,
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }
}

class MallShopPromo {
  const MallShopPromo({
    required this.id,
    required this.shopId,
    required this.code,
    required this.discountType,
    required this.discountValue,
    this.minOrderMinor = 0,
    this.usesCount = 0,
    this.maxUses = 0,
    this.isActive = true,
  });

  final String id;
  final String shopId;
  final String code;
  final String discountType;
  final int discountValue;
  final int minOrderMinor;
  final int usesCount;
  final int maxUses;
  final bool isActive;

  String get discountLabel => discountType == 'percent'
      ? '$discountValue% OFF'
      : '${formatMinorMoney(discountValue, 'KES')} OFF';

  factory MallShopPromo.fromJson(Map<String, dynamic> json) {
    return MallShopPromo(
      id: (json['id'] ?? '').toString(),
      shopId: (json['shop_id'] ?? '').toString(),
      code: (json['code'] ?? '').toString(),
      discountType: (json['discount_type'] ?? 'percent').toString(),
      discountValue: (json['discount_value'] as num?)?.toInt() ?? 0,
      minOrderMinor: (json['min_order_minor'] as num?)?.toInt() ?? 0,
      usesCount: (json['uses_count'] as num?)?.toInt() ?? 0,
      maxUses: (json['max_uses'] as num?)?.toInt() ?? 0,
      isActive: json['is_active'] != false,
    );
  }
}

class MallPromoValidation {
  const MallPromoValidation({
    required this.valid,
    required this.code,
    required this.discountMinor,
    required this.finalSubtotalMinor,
    required this.message,
  });

  final bool valid;
  final String code;
  final int discountMinor;
  final int finalSubtotalMinor;
  final String message;

  factory MallPromoValidation.fromJson(Map<String, dynamic> json) {
    return MallPromoValidation(
      valid: json['valid'] == true,
      code: (json['code'] ?? '').toString(),
      discountMinor: (json['discount_minor'] as num?)?.toInt() ?? 0,
      finalSubtotalMinor: (json['final_subtotal_minor'] as num?)?.toInt() ?? 0,
      message: (json['message'] ?? '').toString(),
    );
  }
}

class MallDeliveryZone {
  const MallDeliveryZone({
    required this.id,
    required this.shopId,
    required this.zoneName,
    this.county = '',
    this.feeMinor = 0,
    this.etaText = '',
    this.isPickup = false,
  });

  final String id;
  final String shopId;
  final String zoneName;
  final String county;
  final int feeMinor;
  final String etaText;
  final bool isPickup;

  String get formattedFee =>
      feeMinor <= 0 ? 'Free' : formatMinorMoney(feeMinor, 'KES');

  factory MallDeliveryZone.fromJson(Map<String, dynamic> json) {
    return MallDeliveryZone(
      id: (json['id'] ?? '').toString(),
      shopId: (json['shop_id'] ?? '').toString(),
      zoneName: (json['zone_name'] ?? '').toString(),
      county: (json['county'] ?? '').toString(),
      feeMinor: (json['fee_minor'] as num?)?.toInt() ?? 0,
      etaText: (json['eta_text'] ?? '').toString(),
      isPickup: json['is_pickup'] == true,
    );
  }
}

class MallListingProof {
  const MallListingProof({
    required this.listingId,
    this.proofPhotoUrl = '',
    this.serialOrImei = '',
    this.isProofVerified = false,
  });

  final String listingId;
  final String proofPhotoUrl;
  final String serialOrImei;
  final bool isProofVerified;

  factory MallListingProof.fromJson(Map<String, dynamic> json) {
    return MallListingProof(
      listingId: (json['listing_id'] ?? '').toString(),
      proofPhotoUrl: (json['proof_photo_url'] ?? '').toString(),
      serialOrImei: (json['serial_or_imei'] ?? '').toString(),
      isProofVerified: json['is_proof_verified'] == true,
    );
  }
}

class MallShopQuestionItem extends MallListingQuestion {
  const MallShopQuestionItem({
    required super.id,
    required super.listingId,
    required super.shopId,
    required super.askerName,
    required super.question,
    super.answer = '',
    super.answeredAt,
    super.createdAt,
    this.listingTitle = 'Product',
  });

  final String listingTitle;

  factory MallShopQuestionItem.fromJson(Map<String, dynamic> json) {
    final base = MallListingQuestion.fromJson(json);
    return MallShopQuestionItem(
      id: base.id,
      listingId: base.listingId,
      shopId: base.shopId,
      askerName: base.askerName,
      question: base.question,
      answer: base.answer,
      answeredAt: base.answeredAt,
      createdAt: base.createdAt,
      listingTitle: (json['listing_title'] ?? 'Product').toString(),
    );
  }
}

class MallSavedAlert {
  const MallSavedAlert({
    required this.id,
    required this.query,
    this.maxPriceMinor = 0,
  });

  final String id;
  final String query;
  final int maxPriceMinor;

  factory MallSavedAlert.fromJson(Map<String, dynamic> json) {
    return MallSavedAlert(
      id: (json['id'] ?? '').toString(),
      query: (json['query'] ?? '').toString(),
      maxPriceMinor: (json['max_price_minor'] as num?)?.toInt() ?? 0,
    );
  }
}

class MallSavedAlertMatch {
  const MallSavedAlertMatch({
    required this.alertId,
    required this.alertQuery,
    required this.listingId,
    required this.title,
    required this.priceMinor,
    this.shopSlug = '',
    this.shopName = '',
  });

  final String alertId;
  final String alertQuery;
  final String listingId;
  final String title;
  final int priceMinor;
  final String shopSlug;
  final String shopName;

  String get formattedPrice => formatMinorMoney(priceMinor, 'KES');

  factory MallSavedAlertMatch.fromJson(Map<String, dynamic> json) {
    return MallSavedAlertMatch(
      alertId: (json['alert_id'] ?? '').toString(),
      alertQuery: (json['alert_query'] ?? '').toString(),
      listingId: (json['listing_id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      priceMinor: (json['price_minor'] as num?)?.toInt() ?? 0,
      shopSlug: (json['shop_slug'] ?? '').toString(),
      shopName: (json['shop_name'] ?? '').toString(),
    );
  }
}

class MallBulkCsvResult {
  const MallBulkCsvResult({
    required this.createdCount,
    this.errors = const [],
  });

  final int createdCount;
  final List<String> errors;

  factory MallBulkCsvResult.fromJson(Map<String, dynamic> json) {
    final rawErrs = json['errors'];
    return MallBulkCsvResult(
      createdCount: (json['created_count'] as num?)?.toInt() ?? 0,
      errors: rawErrs is List
          ? rawErrs.map((e) => e.toString()).toList(growable: false)
          : const [],
    );
  }
}
