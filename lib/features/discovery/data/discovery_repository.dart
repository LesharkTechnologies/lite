import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'isp_card.dart';
import 'platform_summary.dart';

class IspDiscoverySnapshot {
  const IspDiscoverySnapshot({required this.cards, required this.isStale});

  final List<IspCard> cards;
  final bool isStale;
}

/// Safe boundary for the public ISP-card endpoint. Network/server messages are
/// intentionally not surfaced to widgets; diagnostics are handled separately.
class DiscoveryRepository {
  DiscoveryRepository(this._dio, this._preferences);

  static const _cacheKeyPrefix = 'cache.discovery.isps.v1';
  static const _freshness = Duration(minutes: 15);

  final Dio _dio;
  final SharedPreferences _preferences;

  Future<PlatformSummary> loadPlatformSummary({String? county}) async {
    try {
      final response = await _dio.get<Object?>(
        '/cards/overview',
        queryParameters: {
          'limit': 1,
          if (county != null && county.trim().isNotEmpty)
            'county': county.trim(),
        },
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is Map) {
        return PlatformSummary.fromJson(Map<String, dynamic>.from(data));
      }
      return PlatformSummary.empty;
    } catch (_) {
      return PlatformSummary.empty;
    }
  }

  Future<IspDiscoverySnapshot> loadIsps({String? county, int limit = 8}) async {
    try {
      final response = await _dio.get<Object?>(
        '/cards/isps',
        queryParameters: {
          'limit': limit.clamp(1, 100),
          if (county != null && county.trim().isNotEmpty)
            'county': county.trim(),
        },
      );
      final cards = _decodeCards(response.data);
      await _save(cards, county);
      return IspDiscoverySnapshot(cards: cards, isStale: false);
    } on Object {
      final cached = await _readCache(county);
      if (cached != null) {
        return IspDiscoverySnapshot(cards: cached, isStale: true);
      }
      throw const DiscoveryUnavailable();
    }
  }

  Future<IspDiscoverySnapshot> searchIsps(
    String query, {
    String? county,
  }) async {
    final term = query.trim();
    if (term.isEmpty) return loadIsps(county: county);
    try {
      final response = await _dio.get<Object?>(
        '/search/isps',
        queryParameters: {
          'q': term,
          'page_size': 20,
          'active': true,
          if (county != null && county.trim().isNotEmpty)
            'county': county.trim(),
        },
      );
      final envelope = response.data;
      final result = envelope is Map ? envelope['data'] : null;
      final items = result is Map ? result['items'] : null;
      return IspDiscoverySnapshot(cards: _decodeCards(items), isStale: false);
    } on Object {
      final cached = await _readCache(county);
      if (cached != null) {
        final normalized = term.toLowerCase();
        final filtered = cached
            .where((card) {
              return <String>[
                card.name,
                card.username,
                card.county,
                card.subCounty,
                card.town,
              ].any((value) => value.toLowerCase().contains(normalized));
            })
            .toList(growable: false);
        return IspDiscoverySnapshot(cards: filtered, isStale: true);
      }
      throw const DiscoveryUnavailable();
    }
  }

  List<IspCard> _decodeCards(Object? raw) {
    Object? data = raw;
    if (data is Map) data = data['data'];
    if (data is! List) throw const DiscoveryUnavailable();

    return data
        .whereType<Map>()
        .map((item) => IspCard.fromJson(Map<String, dynamic>.from(item)))
        .where((card) => card.id.isNotEmpty && card.isActive)
        .toList(growable: false);
  }

  Future<void> _save(List<IspCard> cards, String? county) async {
    final key = _cacheKey(county);
    await _preferences.setString(
      key,
      jsonEncode(cards.map(_toJson).toList(growable: false)),
    );
    await _preferences.setInt(
      '$key.saved_at',
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  Map<String, Object?> _toJson(IspCard card) => {
    'id': card.id,
    'display_name': card.name,
    'username': card.username,
    'icon_url': card.imageUrl,
    'rating': card.rating,
    'review_count': card.reviewCount,
    'county': card.county,
    'sub_county': card.subCounty,
    'town': card.town,
    'starting_price': card.startingPrice,
    'technicians_count': card.techniciansCount,
    'identity_status': card.identityStatus,
    'badge_label': card.badgeLabel,
    'is_active': card.isActive,
  };

  Future<List<IspCard>?> _readCache(String? county) async {
    final key = _cacheKey(county);
    final json = _preferences.getString(key);
    final savedAt = _preferences.getInt('$key.saved_at');
    if (json == null || savedAt == null) return null;

    try {
      final age = DateTime.now().difference(
        DateTime.fromMillisecondsSinceEpoch(savedAt),
      );
      if (age.isNegative || age > _freshness) return null;
      final decoded = jsonDecode(json);
      if (decoded is! List) return null;
      return decoded
          .whereType<Map>()
          .map((item) => IspCard.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false);
    } on Object {
      return null;
    }
  }

  String _cacheKey(String? county) {
    final scope = county
        ?.trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '-')
        .replaceAll(RegExp(r'[^a-z0-9-]'), '');
    return '$_cacheKeyPrefix.${scope == null || scope.isEmpty ? 'all' : scope}';
  }
}

class DiscoveryUnavailable implements Exception {
  const DiscoveryUnavailable();
}
