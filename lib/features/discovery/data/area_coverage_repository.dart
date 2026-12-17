import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_providers.dart';

class AreaCoveragePackage {
  const AreaCoveragePackage({
    required this.id,
    required this.name,
    required this.category,
    required this.speed,
    required this.speedMbps,
    required this.price,
    required this.billingCycle,
  });

  final String id;
  final String name;
  final String category;
  final String speed;
  final double speedMbps;
  final double price;
  final String billingCycle;

  bool get isBusiness => category.toLowerCase() == 'business';

  factory AreaCoveragePackage.fromJson(Map<String, dynamic> json) {
    final rawSpeed = json['speed_value'];
    final unit = (json['speed_unit'] ?? '').toString().toLowerCase();
    var speedMbps = rawSpeed is num
        ? rawSpeed.toDouble()
        : double.tryParse(rawSpeed?.toString() ?? '') ?? 0;
    if (unit.contains('gbps')) speedMbps *= 1000;
    if (unit.contains('kbps')) speedMbps /= 1000;
    final rawPrice = json['price'] ?? json['effective_price'] ?? 0;
    return AreaCoveragePackage(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Internet plan').toString(),
      category: (json['category'] ?? '').toString(),
      speed: (json['speed'] ?? '').toString(),
      speedMbps: speedMbps,
      price: rawPrice is num
          ? rawPrice.toDouble()
          : double.tryParse(rawPrice.toString()) ?? 0,
      billingCycle: (json['billing_cycle'] ?? '').toString(),
    );
  }
}

class AreaCoverageIsp {
  const AreaCoverageIsp({
    required this.id,
    required this.name,
    required this.rating,
    required this.reviewCount,
    required this.serviceability,
    required this.estimatedDays,
    required this.fromPrice,
    required this.packages,
  });

  final String id;
  final String name;
  final double rating;
  final int reviewCount;
  final String serviceability;
  final int estimatedDays;
  final double fromPrice;
  final List<AreaCoveragePackage> packages;

  bool get covered {
    final value = serviceability.trim().toLowerCase();
    return value == 'serviceable' ||
        value == 'likely_serviceable' ||
        value == 'covered' ||
        value == 'available' ||
        value == 'yes';
  }

  String get coverageLabel {
    final value = serviceability.trim().toLowerCase();
    return switch (value) {
      '' => 'Coverage listed',
      'serviceable' => 'Serviceable',
      'likely_serviceable' => 'Likely serviceable',
      'survey_required' => 'Survey required',
      'not_serviceable' => 'Not serviceable',
      _ => value.replaceAll('_', ' '),
    };
  }

  factory AreaCoverageIsp.fromJson(Map<String, dynamic> json) {
    final rating = json['rating'];
    final fromPrice = json['from_price'];
    final rawPackages = json['packages'];
    return AreaCoverageIsp(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Internet provider').toString(),
      rating: rating is num ? rating.toDouble() : 0,
      reviewCount: json['review_count'] is num
          ? (json['review_count'] as num).toInt()
          : 0,
      serviceability: (json['serviceability'] ?? '').toString(),
      estimatedDays: json['estimated_days'] is num
          ? (json['estimated_days'] as num).toInt()
          : 0,
      fromPrice: fromPrice is num
          ? fromPrice.toDouble()
          : double.tryParse(fromPrice?.toString() ?? '') ?? 0,
      packages: rawPackages is List
          ? rawPackages
                .whereType<Map>()
                .map(
                  (item) => AreaCoveragePackage.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList(growable: false)
          : const [],
    );
  }
}

class AreaCoveragePage {
  const AreaCoveragePage({
    required this.county,
    required this.town,
    required this.estate,
    required this.ispCount,
    required this.packageCount,
    required this.fromPrice,
    required this.isps,
  });

  final String county;
  final String town;
  final String estate;
  final int ispCount;
  final int packageCount;
  final double fromPrice;
  final List<AreaCoverageIsp> isps;

  factory AreaCoveragePage.fromJson(Map<String, dynamic> json) {
    final isps = json['isps'];
    final count = json['isp_count'];
    final packageCount = json['package_count'];
    final fromPrice = json['from_price'];
    return AreaCoveragePage(
      county: (json['county'] ?? '').toString(),
      town: (json['town'] ?? '').toString(),
      estate: (json['estate'] ?? '').toString(),
      ispCount: count is num ? count.toInt() : 0,
      packageCount: packageCount is num ? packageCount.toInt() : 0,
      fromPrice: fromPrice is num
          ? fromPrice.toDouble()
          : double.tryParse(fromPrice?.toString() ?? '') ?? 0,
      isps: isps is List
          ? isps
                .whereType<Map>()
                .map(
                  (item) =>
                      AreaCoverageIsp.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList(growable: false)
          : const [],
    );
  }
}

class AreaCoverageRepository {
  AreaCoverageRepository(this._dio);

  final Dio _dio;

  Future<AreaCoveragePage> loadCoverage({
    required String county,
    String? town,
    String? estate,
  }) async {
    final response = await _dio.get<Object?>(
      '/public/coverage',
      queryParameters: {
        'county': county.trim(),
        if (town != null && town.trim().isNotEmpty) 'town': town.trim(),
        if (estate != null && estate.trim().isNotEmpty) 'estate': estate.trim(),
      },
    );
    final data = _unwrapMap(response.data);
    return AreaCoveragePage.fromJson(data);
  }

  Map<String, dynamic> _unwrapMap(Object? raw) {
    if (raw is Map) {
      final data = raw['data'];
      if (data is Map) return Map<String, dynamic>.from(data);
      return Map<String, dynamic>.from(raw);
    }
    return const {};
  }
}

final areaCoverageRepositoryProvider = Provider<AreaCoverageRepository>((ref) {
  return AreaCoverageRepository(ref.watch(safeDioProvider));
});

String? areaPlaceValidationError({
  required String county,
  String town = '',
  String estate = '',
}) {
  bool valid(String value) =>
      value.length <= 80 && RegExp(r"^[A-Za-z0-9 '\-.,_]+$").hasMatch(value);
  final countyValue = county.trim();
  final townValue = town.trim();
  final estateValue = estate.trim();
  if (countyValue.isEmpty) return 'Choose a county to check coverage.';
  if (!valid(countyValue)) {
    return 'County names can only contain letters, numbers, spaces, apostrophes, hyphens, dots, underscores or commas.';
  }
  if (townValue.isNotEmpty && !valid(townValue)) {
    return 'Town names can only contain letters, numbers, spaces, apostrophes, hyphens, dots, underscores or commas.';
  }
  if (estateValue.isNotEmpty && townValue.isEmpty) {
    return 'Enter a town or sub-county before the estate.';
  }
  if (estateValue.isNotEmpty && !valid(estateValue)) {
    return 'Estate names can only contain letters, numbers, spaces, apostrophes, hyphens, dots, underscores or commas.';
  }
  return null;
}
