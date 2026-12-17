import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_providers.dart';

class ServiceabilityResult {
  const ServiceabilityResult({
    required this.serviceable,
    required this.providerCount,
    required this.providers,
    required this.message,
  });

  final bool serviceable;
  final int providerCount;
  final List<Map<String, dynamic>> providers;
  final String message;

  factory ServiceabilityResult.fromJson(Map<String, dynamic> json) {
    final list = (json['providers'] ?? json['isps'] ?? json['matches']);
    final items = list is List
        ? list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
    final serviceable = json['serviceable'] == true ||
        json['covered'] == true ||
        items.isNotEmpty;
    return ServiceabilityResult(
      serviceable: serviceable,
      providerCount: (json['provider_count'] as num?)?.toInt() ?? items.length,
      providers: items,
      message: (json['message'] ??
              (serviceable
                  ? 'Providers are available in this area.'
                  : 'No active coverage listed yet. Join the waitlist to get notified.'))
          .toString(),
    );
  }
}

class GeoServiceabilityRepository {
  GeoServiceabilityRepository(this._dio);

  final Dio _dio;

  Future<ServiceabilityResult> checkServiceability({
    required String county,
    String? town,
    String? estate,
  }) async {
    final res = await _dio.get<Object?>(
      '/serviceability',
      queryParameters: {
        'county': county,
        if (town != null && town.isNotEmpty) 'town': town,
        if (estate != null && estate.isNotEmpty) 'estate': estate,
      },
    );
    return ServiceabilityResult.fromJson(_unwrapMap(res.data));
  }

  Future<void> joinWaitlist({
    required String county,
    String? town,
    String? estate,
    String? notes,
  }) async {
    await _dio.post<Object?>(
      '/serviceability/waitlist',
      data: {
        'county': county,
        if (town != null && town.isNotEmpty) 'town': town,
        if (estate != null && estate.isNotEmpty) 'estate': estate,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      },
    );
  }

  Future<List<Map<String, dynamic>>> nearbyIsps({
    required double lat,
    required double lng,
    double radiusKm = 15,
  }) async {
    final res = await _dio.get<Object?>(
      '/geo/nearby/isps',
      queryParameters: {'lat': lat, 'lng': lng, 'radius_km': radiusKm},
    );
    return _unwrapList(res.data);
  }

  Future<List<Map<String, dynamic>>> nearbyTechnicians({
    required double lat,
    required double lng,
    double radiusKm = 15,
  }) async {
    final res = await _dio.get<Object?>(
      '/geo/nearby/technicians',
      queryParameters: {'lat': lat, 'lng': lng, 'radius_km': radiusKm},
    );
    return _unwrapList(res.data);
  }

  Future<List<Map<String, dynamic>>> coverageMap({String? county}) async {
    final res = await _dio.get<Object?>(
      '/geo/coverage-map',
      queryParameters: {
        if (county != null && county.isNotEmpty) 'county': county,
      },
    );
    return _unwrapList(res.data);
  }

  Future<List<Map<String, dynamic>>> searchLocations(String query) async {
    final res = await _dio.get<Object?>(
      '/geo/locations/search',
      queryParameters: {'q': query},
    );
    return _unwrapList(res.data);
  }
}

final geoServiceabilityRepositoryProvider =
    Provider<GeoServiceabilityRepository>((ref) {
  return GeoServiceabilityRepository(ref.watch(safeDioProvider));
});

Map<String, dynamic> _unwrapMap(Object? raw) {
  if (raw is Map) {
    final data = raw['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    return Map<String, dynamic>.from(raw);
  }
  return const {};
}

List<Map<String, dynamic>> _unwrapList(Object? raw) {
  if (raw is List) {
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
  if (raw is Map) {
    final inner = raw['data'] ?? raw['items'] ?? raw['locations'];
    if (inner is List) {
      return inner
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
  }
  return const [];
}
