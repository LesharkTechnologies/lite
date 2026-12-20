import '../../../widgets/entity_card.dart';
import '../../../core/security/url_allowlist.dart';

/// Client DTO for the public `GET /cards/isps` route.
class IspCard {
  const IspCard({
    required this.id,
    required this.name,
    this.username = '',
    required this.imageUrl,
    required this.rating,
    required this.reviewCount,
    required this.county,
    required this.subCounty,
    required this.town,
    required this.startingPrice,
    required this.techniciansCount,
    this.jobsDone = 0,
    required this.identityStatus,
    required this.badgeLabel,
    required this.isActive,
  });

  final String id;
  final String name;
  final String username;
  final String? imageUrl;
  final double rating;
  final int reviewCount;
  final String county;
  final String subCounty;
  final String town;
  final double startingPrice;
  final int techniciansCount;
  final int jobsDone;
  final String identityStatus;
  final String badgeLabel;
  final bool isActive;

  String get publicName => username.trim().isNotEmpty
      ? (username.trim().startsWith('@')
            ? username.trim()
            : '@${username.trim()}')
      : name;

  factory IspCard.fromJson(Map<String, dynamic> json) {
    String stringValue(String key, [String fallback = '']) {
      final value = json[key];
      return value is String ? value.trim() : fallback;
    }

    double numberValue(String key) {
      final value = json[key];
      if (value is num && value.isFinite) return value.toDouble();
      return double.tryParse(value?.toString() ?? '') ?? 0;
    }

    int intValue(String key) {
      final value = json[key];
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString() ?? '') ?? 0;
    }

    final displayName = stringValue('display_name');
    final primaryName = stringValue('primary_name');
    final name = displayName.isNotEmpty
        ? displayName
        : primaryName.isNotEmpty
        ? primaryName
        : stringValue('name', 'Internet provider');
    final iconUrl = stringValue('icon_url');
    final logoUrl = stringValue('logo_url');
    final avatarUrl = stringValue('avatar_url');

    return IspCard(
      id: stringValue('id'),
      name: name,
      username: stringValue('username'),
      imageUrl: _allowedImageUrl(
        iconUrl.isNotEmpty
            ? iconUrl
            : logoUrl.isNotEmpty
            ? logoUrl
            : avatarUrl,
      ),
      rating: numberValue('rating'),
      reviewCount: intValue('review_count'),
      county: stringValue('county'),
      subCounty: stringValue('sub_county'),
      town: stringValue('town'),
      startingPrice: numberValue('starting_price'),
      techniciansCount: intValue('technicians_count'),
      jobsDone: intValue('jobs_done'),
      identityStatus: stringValue('identity_status').toLowerCase(),
      badgeLabel: stringValue('badge_label'),
      isActive: json['is_active'] != false,
    );
  }

  bool get isVerified {
    final status = identityStatus.replaceAll('-', '_');
    final badge = badgeLabel.toLowerCase();
    return status.contains('verified') ||
        status == 'both' ||
        badge.contains('verified') ||
        badge == 'both';
  }

  EntityCardData toEntityCard() {
    final location = <String>[
      if (county.isNotEmpty) 'Main: $county',
      if (town.isNotEmpty && town.toLowerCase() != county.toLowerCase())
        town
      else if (subCounty.isNotEmpty &&
          subCounty.toLowerCase() != county.toLowerCase())
        subCounty,
    ];
    final tags = <String>[
      if (county.isNotEmpty) '📍 $county',
      if (startingPrice > 0) 'From KES ${startingPrice.toStringAsFixed(0)}',
      if (jobsDone > 0) '✅ $jobsDone jobs done',
      if (isVerified) 'Verified business',
      if (techniciansCount > 0) '$techniciansCount installers',
    ];

    return EntityCardData.isp(
      id: id,
      title: publicName,
      imageUrl: imageUrl,
      verified: isVerified,
      rating: rating > 0
          ? RatingValue(score: rating, count: reviewCount)
          : null,
      meta: location,
      chips: tags,
    );
  }

  static String? _allowedImageUrl(String raw) {
    if (raw.isEmpty) return null;
    return UrlAllowlist.parse(raw)?.toString();
  }
}
