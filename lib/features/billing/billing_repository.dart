import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';

String _text(Map json, String key) =>
    json[key] is String ? (json[key] as String).trim() : '';
double _number(Map json, String key) =>
    json[key] is num ? (json[key] as num).toDouble() : 0;
List<String> _strings(Map json, String key) => json[key] is List
    ? (json[key] as List)
          .map((value) => value.toString().trim())
          .where((value) => value.isNotEmpty)
          .toList(growable: false)
    : const [];

class BillingSystem {
  BillingSystem.fromJson(Map json)
    : id = _text(json, 'id'),
      ownerId = _text(json, 'owner_id'),
      name = _text(json, 'name'),
      logoUrl = _text(json, 'logo_url'),
      description = _text(json, 'description'),
      company = _text(json, 'owner_company'),
      ownerPhone = _text(json, 'owner_phone'),
      phone = _text(json, 'support_phone'),
      whatsapp = _text(json, 'support_whatsapp'),
      email = _text(json, 'support_email'),
      hours = _text(json, 'support_hours'),
      website = _text(json, 'website_url'),
      loginUrl = _text(json, 'login_url'),
      referralUrl = _text(json, 'referral_url'),
      providerId = _text(json, 'provider_id'),
      providerName = _text(json, 'provider_name'),
      documentationUrl = _text(json, 'documentation_url'),
      pricingUrl = _text(json, 'pricing_url'),
      verificationStatus = _text(json, 'ownership_verification_status'),
      protectionStatus = _text(json, 'protection_status'),
      features = _strings(json, 'supported_features'),
      platforms = _strings(json, 'supported_platforms'),
      screenshotUrls = _strings(json, 'screenshot_urls'),
      verified = _text(json, 'ownership_verification_status') == 'verified',
      protected = _text(json, 'protection_status') == 'active',
      adoptionCount = _number(json, 'adoption_count').toInt(),
      likes = _number(json, 'likes').toInt(),
      dislikes = _number(json, 'dislikes').toInt(),
      rating = _number(json, 'average_rating'),
      reviews = _number(json, 'review_count').toInt();
  final String id,
      ownerId,
      name,
      logoUrl,
      description,
      company,
      ownerPhone,
      phone,
      whatsapp,
      email,
      hours,
      website,
      loginUrl;
  final String referralUrl;
  final String providerId,
      providerName,
      documentationUrl,
      pricingUrl,
      verificationStatus,
      protectionStatus;
  final List<String> features, platforms, screenshotUrls;
  final bool verified, protected;
  final int adoptionCount, likes, dislikes;
  final double rating;
  final int reviews;
}

class BillingPrice {
  BillingPrice.fromJson(Map json)
    : service = _text(json, 'service_type'),
      period = _text(json, 'billing_period'),
      currency = _text(json, 'currency'),
      notes = _text(json, 'notes'),
      amount = json['amount'] is num
          ? (json['amount'] as num).toDouble()
          : null,
      setupFee = _number(json, 'setup_fee'),
      subscriberLimit = json['subscriber_limit'] is num
          ? (json['subscriber_limit'] as num).toInt()
          : null,
      extraSubscriberCost = json['extra_subscriber_cost'] is num
          ? (json['extra_subscriber_cost'] as num).toDouble()
          : null,
      transactionFeePercent = json['transaction_fee_percent'] is num
          ? (json['transaction_fee_percent'] as num).toDouble()
          : null,
      available = json['available'] == true;
  final String service, period, currency, notes;
  final double? amount;
  final double setupFee;
  final int? subscriberLimit;
  final double? extraSubscriberCost, transactionFeePercent;
  final bool available;
}

class BillingReview {
  BillingReview.fromJson(Map json)
    : id = _text(json, 'id'),
      name = _text(json, 'reviewer_name'),
      comment = _text(json, 'comment'),
      reply = _text(json, 'owner_reply'),
      photoUrls = _strings(json, 'photo_urls'),
      rating = _number(json, 'average_score');
  final String id, name, comment, reply;
  final List<String> photoUrls;
  final double rating;
}

class BillingPage {
  const BillingPage(this.items, this.total);
  final List<BillingSystem> items;
  final int total;
}

class BillingUnavailable implements Exception {
  const BillingUnavailable([this.message = 'Billing service is unavailable.']);
  final String message;
}

class BillingPermission {
  BillingPermission.fromJson(Map json)
    : providerId = _text(json, 'provider_id'),
      role = _text(json, 'role'),
      canView = json['can_view'] == true,
      canEdit = json['can_edit'] == true,
      canManageMembers = json['can_manage_members'] == true,
      canTransfer = json['can_transfer'] == true;
  final String providerId, role;
  final bool canView, canEdit, canManageMembers, canTransfer;
}

class ProviderAccessItem {
  ProviderAccessItem.fromJson(Map json)
    : providerId = _text(json, 'provider_id'),
      providerName = _text(json, 'provider_name'),
      role = _text(json, 'role'),
      productCount = _number(json, 'product_count').toInt();
  final String providerId, providerName, role;
  final int productCount;
}

class ProviderAccess {
  ProviderAccess.fromJson(Map json)
    : hasAccess = json['has_access'] == true,
      providers = json['providers'] is List
          ? (json['providers'] as List)
                .whereType<Map>()
                .map(ProviderAccessItem.fromJson)
                .toList(growable: false)
          : const [];
  final bool hasAccess;
  final List<ProviderAccessItem> providers;
}

class BillingProviderProfile {
  BillingProviderProfile.fromJson(Map json)
    : id = _text(json, 'id'),
      legalName = _text(json, 'legal_name'),
      displayName = _text(json, 'display_name'),
      description = _text(json, 'description'),
      officialDomain = _text(json, 'official_domain'),
      supportPhone = _text(json, 'support_phone'),
      supportEmail = _text(json, 'support_email'),
      websiteUrl = _text(json, 'website_url'),
      logoUrl = _text(json, 'logo_url'),
      visibility = _text(json, 'visibility').isEmpty
          ? 'public'
          : _text(json, 'visibility');
  final String id,
      legalName,
      displayName,
      description,
      officialDomain,
      supportPhone,
      supportEmail,
      websiteUrl,
      logoUrl,
      visibility;
  Map<String, Object?> toJson() => {
    'legal_name': legalName,
    'display_name': displayName,
    'description': description,
    'official_domain': officialDomain,
    'support_phone': supportPhone,
    'support_email': supportEmail,
    'website_url': websiteUrl,
    'logo_url': logoUrl,
    'visibility': visibility,
  };
}

class BillingDirectoryMatch {
  BillingDirectoryMatch.fromJson(Map json)
    : kind = _text(json, 'kind'),
      reason = _text(json, 'match_reason'),
      system = json['billing_system'] is Map
          ? BillingSystem.fromJson(json['billing_system'] as Map)
          : null,
      provider = json['provider'] is Map
          ? BillingProviderProfile.fromJson(json['provider'] as Map)
          : null;
  final String kind, reason;
  final BillingSystem? system;
  final BillingProviderProfile? provider;
}

class BillingAnnouncement {
  BillingAnnouncement.fromJson(Map json)
    : id = _text(json, 'id'),
      title = _text(json, 'title'),
      body = _text(json, 'body'),
      visibility = _text(json, 'visibility');
  final String id, title, body, visibility;
}

class MyBillingSelection {
  MyBillingSelection.fromJson(Map json)
    : id = _text(json, 'id'),
      billingSystemId = _text(json, 'billing_system_id'),
      primary = json['is_primary'] == true,
      system = json['billing_system'] is Map
          ? BillingSystem.fromJson(json['billing_system'] as Map)
          : null;
  final String id, billingSystemId;
  final bool primary;
  final BillingSystem? system;
}

class BillingVote {
  BillingVote.fromJson(Map json)
    : likes = _number(json, 'likes').toInt(),
      dislikes = _number(json, 'dislikes').toInt(),
      userVote = _number(json, 'user_vote').toInt();
  final int likes, dislikes, userVote;
}

class BillingClaim {
  BillingClaim.fromJson(Map json)
    : id = _text(json, 'id'),
      systemId = _text(json, 'billing_system_id'),
      systemName = _text(json, 'billing_system_name'),
      claimantName = _text(json, 'claimant_name'),
      maskedPhone = _text(json, 'claimant_phone_masked'),
      status = _text(json, 'status'),
      reason = _text(json, 'claimant_reason'),
      decisionReason = _text(json, 'decision_reason'),
      version = _number(json, 'version').toInt(),
      evidence = json['evidence'] is List
          ? (json['evidence'] as List)
                .whereType<Map>()
                .map((item) => BillingEvidence.fromJson(item))
                .toList(growable: false)
          : const [],
      responses = json['responses'] is List
          ? (json['responses'] as List)
                .whereType<Map>()
                .map(BillingClaimResponse.fromJson)
                .toList(growable: false)
          : const [];
  final String id, systemId, systemName, claimantName, maskedPhone, status;
  final String reason, decisionReason;
  final int version;
  final List<BillingEvidence> evidence;
  final List<BillingClaimResponse> responses;
}

class BillingClaimResponse {
  BillingClaimResponse.fromJson(Map json)
    : type = _text(json, 'response_type'),
      reason = _text(json, 'reason'),
      mediaUrls = _strings(json, 'media_urls');
  final String type, reason;
  final List<String> mediaUrls;
}

class BillingEvidence {
  BillingEvidence.fromJson(Map json)
    : type = _text(json, 'evidence_type'),
      summary = _text(json, 'summary'),
      mediaUrls = _strings(json, 'media_urls');
  final String type, summary;
  final List<String> mediaUrls;
}

class BillingProtection {
  BillingProtection.fromJson(Map json)
    : id = _text(json, 'id'),
      systemId = _text(json, 'billing_system_id'),
      status = _text(json, 'status').isEmpty ? 'none' : _text(json, 'status'),
      activationType = _text(json, 'activation_type'),
      termCode = _text(json, 'term_code'),
      adminReason = _text(json, 'admin_reason'),
      startsAt = DateTime.tryParse(_text(json, 'starts_at')),
      expiresAt = DateTime.tryParse(_text(json, 'expires_at')),
      createdAt = DateTime.tryParse(_text(json, 'created_at'));
  final String id, systemId, status, activationType, termCode, adminReason;
  final DateTime? startsAt, expiresAt, createdAt;
}

class BillingNotificationPreference {
  BillingNotificationPreference.fromJson(Map json)
    : channel = _text(json, 'channel'),
      eventCategory = _text(json, 'event_category'),
      enabled = json['enabled'] == true,
      isMandatory = json['is_mandatory'] == true;

  Map<String, dynamic> toJson() => {
    'channel': channel,
    'event_category': eventCategory,
    'enabled': enabled,
  };

  final String channel;
  final String eventCategory;
  final bool enabled;
  final bool isMandatory;

  BillingNotificationPreference copyWith({bool? enabled}) {
    return BillingNotificationPreference.fromJson({
      'channel': channel,
      'event_category': eventCategory,
      'enabled': enabled ?? this.enabled,
      'is_mandatory': isMandatory,
    });
  }
}

class BillingDeliveryItem {
  BillingDeliveryItem.fromJson(Map json)
    : id = _text(json, 'id'),
      userId = _text(json, 'user_id'),
      channel = _text(json, 'channel').isEmpty ? 'sms' : _text(json, 'channel'),
      eventType = _text(json, 'event_type'),
      title = _text(json, 'title'),
      message = _text(json, 'message'),
      status = _text(json, 'status'),
      attempts = _number(json, 'attempts').toInt(),
      lastError = _text(json, 'last_error'),
      providerMessageId = _text(json, 'provider_message_id'),
      idempotencyKey = _text(json, 'idempotency_key'),
      availableAt = DateTime.tryParse(_text(json, 'available_at')),
      deliveredAt = DateTime.tryParse(_text(json, 'delivered_at')),
      createdAt = DateTime.tryParse(_text(json, 'created_at'));

  final String id, userId, channel, eventType, title, message, status;
  final int attempts;
  final String lastError, providerMessageId, idempotencyKey;
  final DateTime? availableAt, deliveredAt, createdAt;
}

class BillingDeliveryMetrics {
  BillingDeliveryMetrics.fromJson(Map json)
    : pendingCount = _number(json, 'pending_count').toInt(),
      deliveredCount = _number(json, 'delivered_count').toInt(),
      failedCount = _number(json, 'failed_count').toInt(),
      retryCount = _number(json, 'retry_count').toInt(),
      byChannel = json['by_channel'] is Map
          ? (json['by_channel'] as Map).map(
              (k, v) => MapEntry(k.toString(), (v is num ? v.toInt() : 0)),
            )
          : const {};

  final int pendingCount, deliveredCount, failedCount, retryCount;
  final Map<String, int> byChannel;
}

class BillingProtectionOrder {
  BillingProtectionOrder.fromJson(Map json)
    : id = _text(json, 'id'),
      billingSystemId = _text(json, 'billing_system_id'),
      requestedBy = _text(json, 'requested_by'),
      termCode = _text(json, 'term_code'),
      amountMinor = json['amount_minor'] is num
          ? (json['amount_minor'] as num).toInt()
          : 0,
      currency = _text(json, 'currency'),
      paymentStatus = _text(json, 'payment_status'),
      paymentProvider = _text(json, 'payment_provider'),
      paymentReference = _text(json, 'payment_reference'),
      paymentConfirmedAt = DateTime.tryParse(
        _text(json, 'payment_confirmed_at'),
      );
  final String id, billingSystemId, requestedBy, termCode, currency;
  final String paymentStatus, paymentProvider, paymentReference;
  final int amountMinor;
  final DateTime? paymentConfirmedAt;
}

class ProviderMember {
  ProviderMember.fromJson(Map json)
    : userId = _text(json, 'user_id'),
      name = _text(json, 'user_name'),
      email = _text(json, 'user_email'),
      role = _text(json, 'role'),
      status = _text(json, 'status');
  final String userId, name, email, role, status;
}

class BillingAuditActivity {
  BillingAuditActivity.fromJson(Map json)
    : action = _text(json, 'action'),
      reason = _text(json, 'reason'),
      targetType = _text(json, 'target_type'),
      createdAt = DateTime.tryParse(_text(json, 'created_at'));
  final String action, reason, targetType;
  final DateTime? createdAt;
}

class BillingRepository {
  const BillingRepository(this._dio);
  final Dio _dio;
  Object? _data(Object? raw) => raw is Map ? raw['data'] : null;

  Future<BillingPage> list({String query = '', int offset = 0}) async {
    try {
      final response = await _dio.get<Object?>(
        '/billing-systems',
        queryParameters: {'q': query.trim(), 'limit': 20, 'offset': offset},
      );
      final data = _data(response.data);
      final items = data is Map ? data['items'] : null;
      if (items is! List) throw const BillingUnavailable();
      return BillingPage(
        items
            .whereType<Map>()
            .map(BillingSystem.fromJson)
            .where((item) => item.id.isNotEmpty)
            .toList(),
        (data as Map)['total'] is num
            ? (data['total'] as num).toInt()
            : items.length,
      );
    } on DioException {
      throw const BillingUnavailable();
    }
  }



  Future<List<BillingDirectoryMatch>> directoryMatches({
    required String name,
    required String provider,
    required String website,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        '/billing-systems/matches',
        queryParameters: {
          'name': name.trim(),
          'provider': provider.trim(),
          'website': website.trim(),
        },
      );
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data.whereType<Map>().map(BillingDirectoryMatch.fromJson).toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<BillingSystem> get(String id) async {
    try {
      final response = await _dio.get<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}',
      );
      final data = _data(response.data);
      if (data is! Map) throw const BillingUnavailable();
      return BillingSystem.fromJson(data);
    } on DioException {
      throw const BillingUnavailable();
    }
  }

  Future<List<BillingSystem>> related(String id) async {
    try {
      final response = await _dio.get<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/related',
      );
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data.whereType<Map>().map(BillingSystem.fromJson).toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<BillingAnnouncement>> announcements(String id) async {
    try {
      final response = await _dio.get<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/announcements',
      );
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data.whereType<Map>().map(BillingAnnouncement.fromJson).toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> createAnnouncement(
    String id, {
    required String title,
    required String body,
    String visibility = 'public',
  }) async {
    try {
      await _dio.post<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/announcements',
        data: {
          'title': title.trim(),
          'body': body.trim(),
          'visibility': visibility,
        },
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<BillingPrice>> pricing(String id) async {
    try {
      final response = await _dio.get<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/pricing',
      );
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data.whereType<Map>().map(BillingPrice.fromJson).toList();
    } on DioException {
      throw const BillingUnavailable();
    }
  }

  Future<List<BillingReview>> reviews(String id) async {
    try {
      final response = await _dio.get<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/reviews',
        queryParameters: {'limit': 20},
      );
      final data = _data(response.data);
      final items = data is Map ? data['items'] : null;
      if (items is! List) throw const BillingUnavailable();
      return items.whereType<Map>().map(BillingReview.fromJson).toList();
    } on DioException {
      throw const BillingUnavailable();
    }
  }

  Future<BillingSystem> create({
    required String name,
    required String logoUrl,
    required String description,
    required String company,
    required String ownerPhone,
    required String supportPhone,
    required String whatsapp,
    required String email,
    required String hours,
    required String website,
    required String loginUrl,
    required String referralUrl,
    String providerId = '',
    String providerName = '',
    String documentationUrl = '',
    String pricingUrl = '',
    List<String> features = const [],
    List<String> platforms = const [],
    String relationship = 'contributor',
    List<String> screenshotUrls = const [],
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '/billing-systems',
        data: _writePayload(
          name: name,
          logoUrl: logoUrl,
          description: description,
          company: company,
          ownerPhone: ownerPhone,
          supportPhone: supportPhone,
          whatsapp: whatsapp,
          email: email,
          hours: hours,
          website: website,
          loginUrl: loginUrl,
          referralUrl: referralUrl,
          providerId: providerId,
          providerName: providerName,
          documentationUrl: documentationUrl,
          pricingUrl: pricingUrl,
          features: features,
          platforms: platforms,
          relationship: relationship,
          screenshotUrls: screenshotUrls,
        ),
      );
      final data = _data(response.data);
      if (data is! Map) throw const BillingUnavailable();
      return BillingSystem.fromJson(data);
    } on DioException {
      throw const BillingUnavailable();
    }
  }

  Future<void> update(
    String id, {
    required String name,
    required String logoUrl,
    required String description,
    required String company,
    required String ownerPhone,
    required String supportPhone,
    required String whatsapp,
    required String email,
    required String hours,
    required String website,
    required String loginUrl,
    required String referralUrl,
    String providerId = '',
    String providerName = '',
    String documentationUrl = '',
    String pricingUrl = '',
    List<String> features = const [],
    List<String> platforms = const [],
    List<String> screenshotUrls = const [],
  }) async {
    try {
      await _dio.put<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}',
        data: _writePayload(
          name: name,
          logoUrl: logoUrl,
          description: description,
          company: company,
          ownerPhone: ownerPhone,
          supportPhone: supportPhone,
          whatsapp: whatsapp,
          email: email,
          hours: hours,
          website: website,
          loginUrl: loginUrl,
          referralUrl: referralUrl,
          providerId: providerId,
          providerName: providerName,
          documentationUrl: documentationUrl,
          pricingUrl: pricingUrl,
          features: features,
          platforms: platforms,
          relationship: 'authorized_member',
          screenshotUrls: screenshotUrls,
        ),
      );
    } on DioException {
      throw const BillingUnavailable();
    }
  }



  Map<String, Object?> _writePayload({
    required String name,
    required String logoUrl,
    required String description,
    required String company,
    required String ownerPhone,
    required String supportPhone,
    required String whatsapp,
    required String email,
    required String hours,
    required String website,
    required String loginUrl,
    required String referralUrl,
    required String providerId,
    required String providerName,
    required String documentationUrl,
    required String pricingUrl,
    required List<String> features,
    required List<String> platforms,
    required String relationship,
    required List<String> screenshotUrls,
  }) => {
    'name': name.trim(),
    'logo_url': logoUrl.trim(),
    'description': description.trim(),
    'owner_company': company.trim(),
    'owner_phone': ownerPhone.trim(),
    'support_phone': supportPhone.trim(),
    'support_whatsapp': whatsapp.trim(),
    'support_email': email.trim(),
    'support_hours': hours.trim(),
    'website_url': website.trim(),
    'login_url': loginUrl.trim(),
    'referral_url': referralUrl.trim(),
    'provider_id': providerId.trim(),
    'provider_name': providerName.trim(),
    'documentation_url': documentationUrl.trim(),
    'pricing_url': pricingUrl.trim(),
    'supported_features': features,
    'supported_platforms': platforms,
    'relationship': relationship,
    'screenshot_urls': screenshotUrls,
  };

  Future<void> savePricing(String id, List<BillingPriceDraft> prices) async {
    try {
      await _dio.put<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/pricing',
        data: {
          'prices': prices
              .map((price) => price.toJson())
              .toList(growable: false),
        },
      );
    } on DioException {
      throw const BillingUnavailable();
    }
  }



  Future<void> createReview(
    String id, {
    required int reliability,
    required int easeOfUse,
    required int support,
    required int features,
    required int valueForMoney,
    required String comment,
    List<String> photoUrls = const [],
  }) async {
    try {
      await _dio.post<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/reviews',
        data: {
          'reliability': reliability,
          'ease_of_use': easeOfUse,
          'support': support,
          'features': features,
          'value_for_money': valueForMoney,
          'comment': comment.trim(),
          'photo_urls': photoUrls,
        },
      );
    } on DioException {
      throw const BillingUnavailable();
    }
  }

  Future<void> archiveSystem(String id) async {
    try {
      await _dio.post<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/archive',
      );
    } on DioException {
      throw const BillingUnavailable();
    }
  }

  Future<void> flagSystem(String id, String reason) async {
    try {
      await _dio.post<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/flags',
        data: {'reason': reason.trim()},
      );
    } on DioException {
      throw const BillingUnavailable();
    }
  }

  Future<void> replyReview(
    String systemId,
    String reviewId,
    String reply,
  ) async {
    try {
      await _dio.post<Object?>(
        '/billing-systems/${Uri.encodeComponent(systemId)}/reviews/${Uri.encodeComponent(reviewId)}/reply',
        data: {'reply': reply.trim()},
      );
    } on DioException {
      throw const BillingUnavailable();
    }
  }



  Future<List<MyBillingSelection>> myBillings() async {
    try {
      final response = await _dio.get<Object?>('/isp/me/billings');
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data.whereType<Map>().map(MyBillingSelection.fromJson).toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> addToMyBillings(String id) async {
    try {
      await _dio.post<Object?>(
        '/isp/me/billings',
        data: {'billing_system_id': id},
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> removeFromMyBillings(String id) async {
    try {
      await _dio.delete<Object?>('/isp/me/billings/${Uri.encodeComponent(id)}');
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> makePrimary(String id) async {
    try {
      await _dio.patch<Object?>(
        '/isp/me/billings/${Uri.encodeComponent(id)}/primary',
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<BillingVote> vote(String id, int value) async {
    try {
      final response = await _dio.post<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/votes',
        data: {'vote': value},
      );
      final data = _data(response.data);
      if (data is! Map) throw const BillingUnavailable();
      return BillingVote.fromJson(data);
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<BillingVote> myVote(String id) async {
    try {
      final response = await _dio.get<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/votes/me',
      );
      final data = _data(response.data);
      if (data is! Map) throw const BillingUnavailable();
      return BillingVote.fromJson(data);
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<BillingPermission> permissions(String id) async {
    try {
      final response = await _dio.get<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/my-permissions',
      );
      final data = _data(response.data);
      if (data is! Map) throw const BillingUnavailable();
      return BillingPermission.fromJson(data);
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<ProviderAccess> providerAccess() async {
    try {
      final response = await _dio.get<Object?>('/me/provider-access');
      final data = _data(response.data);
      if (data is! Map) throw const BillingUnavailable();
      return ProviderAccess.fromJson(data);
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<BillingSystem>> providerSystems() async {
    try {
      final response = await _dio.get<Object?>('/provider/me/billing-systems');
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data.whereType<Map>().map(BillingSystem.fromJson).toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<BillingProviderProfile> providerProfile(String id) async {
    try {
      final response = await _dio.get<Object?>(
        '/provider/${Uri.encodeComponent(id)}/profile',
      );
      final data = _data(response.data);
      if (data is! Map) throw const BillingUnavailable();
      return BillingProviderProfile.fromJson(data);
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> updateProviderProfile(BillingProviderProfile profile) async {
    try {
      await _dio.put<Object?>(
        '/billing-providers/${Uri.encodeComponent(profile.id)}',
        data: profile.toJson(),
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<ProviderMember>> providerMembers(String providerId) async {
    try {
      final response = await _dio.get<Object?>(
        '/provider/${Uri.encodeComponent(providerId)}/members',
      );
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data.whereType<Map>().map(ProviderMember.fromJson).toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<String> inviteMember(
    String providerId,
    String identifier,
    String role,
  ) async {
    try {
      final clean = identifier.trim();
      final isPhone = clean.startsWith('+') || RegExp(r'^[0-9\s()-]{9,}$').hasMatch(clean);
      final response = await _dio.post<Object?>(
        '/provider/${Uri.encodeComponent(providerId)}/invitations',
        data: {
          if (isPhone) 'phone': clean else 'email': clean,
          'role': role,
        },
      );
      final data = _data(response.data);
      return data is Map ? _text(data, 'invitation_token') : '';
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> acceptInvitation(String token) async {
    try {
      await _dio.post<Object?>(
        '/provider-invitations/${Uri.encodeComponent(token.trim())}/accept',
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> removeMember(String providerId, String userId) async {
    try {
      await _dio.delete<Object?>(
        '/provider/${Uri.encodeComponent(providerId)}/members/${Uri.encodeComponent(userId)}',
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<String> inviteProductMember(
    String systemId,
    String identifier,
    String role,
  ) async {
    try {
      final clean = identifier.trim();
      final isPhone = clean.startsWith('+') || RegExp(r'^[0-9\s()-]{9,}$').hasMatch(clean);
      final response = await _dio.post<Object?>(
        '/billing-systems/${Uri.encodeComponent(systemId)}/invitations',
        data: {
          if (isPhone) 'phone': clean else 'email': clean,
          'role': role,
        },
      );
      final data = _data(response.data);
      return data is Map ? _text(data, 'invitation_token') : '';
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> acceptProductInvitation(String token) async {
    try {
      await _dio.post<Object?>(
        '/billing-system-invitations/${Uri.encodeComponent(token.trim())}/accept',
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<BillingAuditActivity>> providerAuditActivity(
    String providerId,
  ) async {
    try {
      final response = await _dio.get<Object?>(
        '/provider/${Uri.encodeComponent(providerId)}/audit-activity',
      );
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data.whereType<Map>().map(BillingAuditActivity.fromJson).toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<BillingClaim> claimOwnership(
    String id, {
    required String claimantRole,
    required String company,
    required String domain,
    required String supportPhone,
    required String reason,
    required List<String> evidenceUrls,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/claims',
        data: {
          'claimant_role': claimantRole.trim(),
          'claimant_company': company.trim(),
          'official_domain': domain.trim(),
          'support_phone_e164': supportPhone.trim(),
          'reason': reason.trim(),
          'evidence': [
            if (evidenceUrls.isNotEmpty)
              {
                'evidence_type': 'authorization_documents',
                'summary': reason.trim(),
                'media_urls': evidenceUrls,
              },
          ],
        },
      );
      final data = _data(response.data);
      if (data is! Map) throw const BillingUnavailable();
      return BillingClaim.fromJson(data);
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<BillingClaim>> claims({bool received = false}) async {
    try {
      final response = await _dio.get<Object?>(
        received ? '/billing-claims/received' : '/billing-claims',
      );
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data.whereType<Map>().map(BillingClaim.fromJson).toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<BillingClaim> claim(String id, {bool admin = false}) async {
    try {
      final response = await _dio.get<Object?>(
        '${admin ? '/admin' : ''}/billing-claims/${Uri.encodeComponent(id)}',
      );
      final data = _data(response.data);
      if (data is! Map) throw const BillingUnavailable();
      return BillingClaim.fromJson(data);
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> respondToClaim(
    String id,
    String action,
    String reason, {
    List<String> mediaUrls = const <String>[],
  }) async {
    try {
      await _dio.post<Object?>(
        '/billing-claims/${Uri.encodeComponent(id)}/$action',
        data: {
          'reason': reason.trim(),
          'media_urls': mediaUrls
              .where((url) => url.trim().isNotEmpty)
              .toList(),
        },
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> requestClaimEvidence(String id, String reason) async {
    try {
      await _dio.post<Object?>(
        '/admin/billing-claims/${Uri.encodeComponent(id)}/request-evidence',
        data: {'reason': reason.trim()},
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<BillingClaim>> adminClaims() async {
    try {
      final response = await _dio.get<Object?>('/admin/billing-claims');
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data.whereType<Map>().map(BillingClaim.fromJson).toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> decideClaim(
    BillingClaim claim, {
    required String decision,
    required String reason,
    required String evidenceSummary,
    String protectionSelection = 'none',
    String termCode = '',
  }) async {
    try {
      await _dio.post<Object?>(
        '/admin/billing-claims/${Uri.encodeComponent(claim.id)}/decision',
        data: {
          'decision': decision,
          'reason': reason.trim(),
          'evidence_summary': evidenceSummary.trim(),
          'expected_version': claim.version,
          'protection_selection': protectionSelection,
          'term_code': termCode,
        },
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<BillingProtection> protection(String id) async {
    try {
      final response = await _dio.get<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/protection',
      );
      final data = _data(response.data);
      if (data is! Map) throw const BillingUnavailable();
      return BillingProtection.fromJson(data);
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> createProtectionOrder(String id, String term) async {
    try {
      await _dio.post<Object?>(
        '/billing-systems/${Uri.encodeComponent(id)}/protection-orders',
        data: {'term_code': term, 'payment_provider': 'mpesa'},
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<BillingProtectionOrder>> pendingProtectionOrders() async {
    try {
      final response = await _dio.get<Object?>(
        '/admin/billing-protections/pending',
      );
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data
          .whereType<Map>()
          .map(BillingProtectionOrder.fromJson)
          .where((order) => order.id.isNotEmpty)
          .toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> activatePaidProtection(
    BillingProtectionOrder order, {
    required String reason,
  }) async {
    try {
      await _dio.post<Object?>(
        '/admin/billing-protections/${Uri.encodeComponent(order.id)}/activate',
        data: {
          'billing_system_id': order.billingSystemId,
          'activation_type': 'paid',
          'term_code': order.termCode,
          'order_id': order.id,
          'admin_reason': reason.trim(),
        },
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<BillingNotificationPreference>> notificationPreferences() async {
    try {
      final response = await _dio.get<Object?>(
        '/my/billing-notifications/preferences',
      );
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data
          .whereType<Map>()
          .map(BillingNotificationPreference.fromJson)
          .toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> updateNotificationPreference(
    BillingNotificationPreference pref,
  ) async {
    try {
      await _dio.put<Object?>(
        '/my/billing-notifications/preferences',
        data: pref.toJson(),
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> updateNotificationPreferences(
    List<BillingNotificationPreference> prefs,
  ) async {
    try {
      await _dio.put<Object?>(
        '/my/billing-notifications/preferences',
        data: prefs.map((p) => p.toJson()).toList(),
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<BillingProtection>> listProtections({
    String? systemId,
    String? status,
  }) async {
    try {
      final query = <String, dynamic>{};
      if (systemId != null && systemId.isNotEmpty) {
        query['system_id'] = systemId;
      }
      if (status != null && status.isNotEmpty) {
        query['status'] = status;
      }
      final response = await _dio.get<Object?>(
        '/admin/billing-protections',
        queryParameters: query,
      );
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data
          .whereType<Map>()
          .map(BillingProtection.fromJson)
          .where((p) => p.id.isNotEmpty)
          .toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<BillingProtection>> systemProtections(String systemId) async {
    try {
      final response = await _dio.get<Object?>(
        '/billing-systems/${Uri.encodeComponent(systemId)}/protections',
      );
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data
          .whereType<Map>()
          .map(BillingProtection.fromJson)
          .where((p) => p.id.isNotEmpty)
          .toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<BillingDeliveryMetrics> deliveryMetrics() async {
    try {
      final response = await _dio.get<Object?>(
        '/admin/billing/notifications/metrics',
      );
      final data = _data(response.data);
      if (data is! Map) throw const BillingUnavailable();
      return BillingDeliveryMetrics.fromJson(data);
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<BillingDeliveryItem>> deliveryOutbox({
    String? channel,
    String? status,
  }) async {
    try {
      final query = <String, dynamic>{};
      if (channel != null && channel.isNotEmpty) {
        query['channel'] = channel;
      }
      if (status != null && status.isNotEmpty) {
        query['status'] = status;
      }
      final response = await _dio.get<Object?>(
        '/admin/billing/notifications/deliveries',
        queryParameters: query,
      );
      final data = _data(response.data);
      if (data is! List) throw const BillingUnavailable();
      return data
          .whereType<Map>()
          .map(BillingDeliveryItem.fromJson)
          .where((item) => item.id.isNotEmpty)
          .toList();
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> retryDelivery(String id) async {
    try {
      await _dio.post<Object?>(
        '/admin/billing/notifications/deliveries/${Uri.encodeComponent(id)}/retry',
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> changeProtectionStatus(
    String id, {
    required String status,
    required String reason,
  }) async {
    try {
      await _dio.post<Object?>(
        '/admin/billing-protections/${Uri.encodeComponent(id)}/$status',
        data: {'status': status, 'reason': reason.trim()},
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  BillingUnavailable _failure(DioException error) {
    final raw = error.response?.data;
    final message = raw is Map && raw['message'] is String
        ? (raw['message'] as String).trim()
        : '';
    return BillingUnavailable(
      message.isEmpty ? 'Billing action failed.' : message,
    );
  }
}

class BillingPriceDraft {
  const BillingPriceDraft({
    required this.service,
    required this.currency,
    required this.period,
    required this.amount,
    required this.setupFee,
    required this.available,
    this.notes = '',
  });

  final String service, currency, period, notes;
  final double? amount;
  final double setupFee;
  final bool available;

  Map<String, Object?> toJson() => {
    'service_type': service,
    'currency': currency,
    'billing_period': period,
    'amount': amount,
    'setup_fee': setupFee,
    'available': available,
    'notes': notes.trim(),
  };
}

final billingRepositoryProvider = Provider(
  (ref) => BillingRepository(ref.watch(safeDioProvider)),
);
final billingSystemsProvider = FutureProvider.autoDispose
    .family<BillingPage, ({String query, int offset})>(
      (ref, filter) => ref
          .watch(billingRepositoryProvider)
          .list(query: filter.query, offset: filter.offset),
    );
final billingSystemProvider = FutureProvider.autoDispose
    .family<BillingSystem, String>(
      (ref, id) => ref.watch(billingRepositoryProvider).get(id),
    );
final relatedBillingSystemsProvider = FutureProvider.autoDispose
    .family<List<BillingSystem>, String>(
      (ref, id) => ref.watch(billingRepositoryProvider).related(id),
    );
final billingAnnouncementsProvider = FutureProvider.autoDispose
    .family<List<BillingAnnouncement>, String>(
      (ref, id) => ref.watch(billingRepositoryProvider).announcements(id),
    );
final billingPricingProvider = FutureProvider.autoDispose
    .family<List<BillingPrice>, String>(
      (ref, id) => ref.watch(billingRepositoryProvider).pricing(id),
    );
final billingReviewsProvider = FutureProvider.autoDispose
    .family<List<BillingReview>, String>(
      (ref, id) => ref.watch(billingRepositoryProvider).reviews(id),
    );
final myBillingsProvider = FutureProvider.autoDispose<List<MyBillingSelection>>(
  (ref) => ref.watch(billingRepositoryProvider).myBillings(),
);
final billingPermissionProvider = FutureProvider.autoDispose
    .family<BillingPermission, String>(
      (ref, id) => ref.watch(billingRepositoryProvider).permissions(id),
    );
final billingVoteProvider = FutureProvider.autoDispose
    .family<BillingVote, String>(
      (ref, id) => ref.watch(billingRepositoryProvider).myVote(id),
    );
final providerAccessProvider = FutureProvider.autoDispose<ProviderAccess>(
  (ref) => ref.watch(billingRepositoryProvider).providerAccess(),
);
final providerSystemsProvider = FutureProvider.autoDispose<List<BillingSystem>>(
  (ref) => ref.watch(billingRepositoryProvider).providerSystems(),
);
final providerProfileProvider = FutureProvider.autoDispose
    .family<BillingProviderProfile, String>(
      (ref, id) => ref.watch(billingRepositoryProvider).providerProfile(id),
    );
final billingClaimsProvider = FutureProvider.autoDispose
    .family<List<BillingClaim>, bool>(
      (ref, received) =>
          ref.watch(billingRepositoryProvider).claims(received: received),
    );
final adminBillingClaimsProvider =
    FutureProvider.autoDispose<List<BillingClaim>>(
      (ref) => ref.watch(billingRepositoryProvider).adminClaims(),
    );
final pendingProtectionOrdersProvider =
    FutureProvider.autoDispose<List<BillingProtectionOrder>>(
      (ref) => ref.watch(billingRepositoryProvider).pendingProtectionOrders(),
    );
final billingProtectionProvider = FutureProvider.autoDispose
    .family<BillingProtection, String>(
      (ref, id) => ref.watch(billingRepositoryProvider).protection(id),
    );
final providerMembersProvider = FutureProvider.autoDispose
    .family<List<ProviderMember>, String>(
      (ref, id) => ref.watch(billingRepositoryProvider).providerMembers(id),
    );
final providerAuditActivityProvider = FutureProvider.autoDispose
    .family<List<BillingAuditActivity>, String>(
      (ref, id) =>
          ref.watch(billingRepositoryProvider).providerAuditActivity(id),
    );
final billingNotificationPreferencesProvider =
    FutureProvider.autoDispose<List<BillingNotificationPreference>>(
      (ref) => ref.watch(billingRepositoryProvider).notificationPreferences(),
    );
final adminBillingProtectionsProvider = FutureProvider.autoDispose
    .family<List<BillingProtection>, ({String systemId, String status})>(
      (ref, filter) => ref
          .watch(billingRepositoryProvider)
          .listProtections(systemId: filter.systemId, status: filter.status),
    );
final billingSystemProtectionsProvider = FutureProvider.autoDispose
    .family<List<BillingProtection>, String>(
      (ref, id) => ref.watch(billingRepositoryProvider).systemProtections(id),
    );
final adminDeliveryMetricsProvider =
    FutureProvider.autoDispose<BillingDeliveryMetrics>(
      (ref) => ref.watch(billingRepositoryProvider).deliveryMetrics(),
    );
final adminDeliveryOutboxProvider = FutureProvider.autoDispose
    .family<List<BillingDeliveryItem>, ({String channel, String status})>(
      (ref, filter) => ref
          .watch(billingRepositoryProvider)
          .deliveryOutbox(channel: filter.channel, status: filter.status),
    );
