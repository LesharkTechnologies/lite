import '../../../core/security/url_allowlist.dart';
import '../../../widgets/entity_card.dart';

class IspProfile {
  const IspProfile({
    required this.id,
    required this.name,
    required this.description,
    required this.imageUrl,
    required this.rating,
    required this.reviewCount,
    required this.county,
    required this.subCounty,
    required this.coverageAreas,
    required this.techniciansAvailable,
    required this.averageResponseMinutes,
    required this.identityStatus,
    this.jobsDone = 0,
    this.customerCareNumber = '',
    this.profilePath = '',
    this.profileUrl = '',
    this.speedAvgMbps = 0,
    this.speedSampleCount = 0,
  });

  final String id;
  final String name;
  final String description;
  final String? imageUrl;
  final double rating;
  final int reviewCount;
  final String county;
  final String subCounty;
  final List<String> coverageAreas;
  final int techniciansAvailable;
  final int averageResponseMinutes;
  final String identityStatus;
  final int jobsDone;
  final String customerCareNumber;
  final String profilePath;
  final String profileUrl;
  final double speedAvgMbps;
  final int speedSampleCount;

  bool get verified {
    final value = identityStatus.toLowerCase();
    return value.contains('verified') || value == 'both';
  }

  factory IspProfile.fromJson(Map<String, dynamic> json) {
    String readString(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    double readNumber(String key) {
      final value = json[key];
      return value is num ? value.toDouble() : 0;
    }

    int readInt(String key) =>
        json[key] is num ? (json[key] as num).toInt() : 0;

    final displayName = readString('display_name');
    final rawImage = readString('avatar_url').isNotEmpty
        ? readString('avatar_url')
        : readString('logo_url');
    final coverage = json['coverage_areas'];

    return IspProfile(
      id: readString('id'),
      name: displayName.isNotEmpty ? displayName : readString('name'),
      description: readString('description'),
      imageUrl: UrlAllowlist.parse(rawImage)?.toString(),
      rating: readNumber('rating'),
      reviewCount: readInt('review_count'),
      county: readString('county'),
      subCounty: readString('sub_county'),
      coverageAreas: coverage is List
          ? coverage
                .whereType<String>()
                .where((s) => s.trim().isNotEmpty)
                .toList(growable: false)
          : const [],
      techniciansAvailable: readInt('technicians_available'),
      averageResponseMinutes: readInt('avg_response_time'),
      identityStatus: readString('identity_status'),
      jobsDone: readInt('jobs_done'),
      customerCareNumber: readString('customer_care_number'),
      profilePath: readString('profile_path'),
      profileUrl: readString('profile_url'),
      speedAvgMbps: readNumber('speed_avg_mbps'),
      speedSampleCount: readInt('speed_sample_count'),
    );
  }

  EntityCardData toEntityCard() => EntityCardData.isp(
    id: id,
    title: name,
    imageUrl: imageUrl,
    verified: verified,
    rating: rating > 0 ? RatingValue(score: rating, count: reviewCount) : null,
    meta: <String>{
      if (county.isNotEmpty) 'Main county: $county',
      if (subCounty.isNotEmpty) subCounty,
    }.toList(growable: false),
    chips: [
      if (coverageAreas.length > 1)
        '${coverageAreas.length} counties served'
      else if (county.isNotEmpty)
        'Covers $county',
      if (techniciansAvailable > 0)
        '$techniciansAvailable installers available',
      if (averageResponseMinutes > 0)
        'Usually responds in $averageResponseMinutes min',
    ],
  );
}

class IspPackage {
  const IspPackage({
    required this.id,
    required this.name,
    required this.category,
    required this.speed,
    required this.price,
    required this.billingCycle,
    required this.description,
    required this.tier,
    this.ispId = '',
    this.speedMbps = 0,
    this.installationFee,
    this.isActive = true,
    this.capacityLabel = '',
  });

  final String id;
  final String ispId;
  final String name;
  final String category;
  final String speed;
  final double speedMbps;
  final double price;
  final double? installationFee;
  final String billingCycle;
  final String description;
  final String tier;
  final bool isActive;
  final String capacityLabel;

  bool get isBusinessPackage {
    final t = tier.toLowerCase();
    final n = name.toLowerCase();
    final c = category.toLowerCase();
    return t == 'business' ||
        t == 'enterprise' ||
        t == 'pro' ||
        c == 'business' ||
        n.contains('biz') ||
        n.contains('business') ||
        n.contains('enterprise') ||
        n.contains('commercial') ||
        n.contains('office') ||
        n.contains('dedicated') ||
        n.contains('leased');
  }

  bool get isHomePackage => !isBusinessPackage;

  factory IspPackage.fromJson(Map<String, dynamic> json) {
    String readString(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';

    final speedText = readString('speed');
    final speedValue = json['speed_value'];
    final speedUnit = readString('speed_unit');
    final formattedSpeed = speedText.isNotEmpty
        ? speedText
        : speedValue is num
        ? '${speedValue.toStringAsFixed(speedValue % 1 == 0 ? 0 : 1)} $speedUnit'
        : 'Speed not listed';
    final speedMbps = _normaliseSpeedMbps(speedValue, speedUnit, speedText);
    final rawInstallationFee =
        json['installation_fee'] ?? json['install_fee'] ?? json['setup_fee'];
    final installationFee = rawInstallationFee is num
        ? rawInstallationFee.toDouble()
        : double.tryParse(rawInstallationFee?.toString() ?? '');
    final effectivePrice = json['effective_price'];
    final basePrice = json['base_price'];
    final price = effectivePrice is num && effectivePrice > 0
        ? effectivePrice.toDouble()
        : basePrice is num
        ? basePrice.toDouble()
        : 0.0;

    final capacityType = readString('capacity_type').toLowerCase();
    final capacityValue = json['capacity_value'];
    final capacityUnit = readString('capacity_unit');
    final capacityLabel = capacityType == 'unlimited'
        ? 'Unlimited'
        : (capacityValue is num && capacityValue > 0)
        ? '${capacityValue.toStringAsFixed(capacityValue % 1 == 0 ? 0 : 1)} ${capacityUnit.isEmpty ? 'GB' : capacityUnit}'
        : '';

    return IspPackage(
      id: readString('id'),
      ispId: readString('isp_id'),
      name: readString('name').isEmpty ? 'Internet plan' : readString('name'),
      category: readString('category'),
      speed: formattedSpeed,
      speedMbps: speedMbps,
      price: price,
      installationFee: installationFee,
      billingCycle: readString('billing_cycle'),
      description: readString('description'),
      tier: readString('tier'),
      isActive: json['is_active'] != false,
      capacityLabel: capacityLabel,
    );
  }
}

double _normaliseSpeedMbps(Object? value, String unit, String speedText) {
  var amount = value is num ? value.toDouble() : 0.0;
  var normalisedUnit = unit.toLowerCase();
  if (amount <= 0 && speedText.isNotEmpty) {
    final match = RegExp(r'([0-9]+(?:\.[0-9]+)?)').firstMatch(speedText);
    amount = double.tryParse(match?.group(1) ?? '') ?? 0;
    normalisedUnit = speedText.toLowerCase();
  }
  if (amount <= 0) return 0;
  if (normalisedUnit.contains('gbps') || normalisedUnit.contains('gb/s')) {
    return amount * 1000;
  }
  if (normalisedUnit.contains('kbps') || normalisedUnit.contains('kb/s')) {
    return amount / 1000;
  }
  return amount;
}
