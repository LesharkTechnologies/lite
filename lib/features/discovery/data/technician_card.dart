import '../../../core/security/url_allowlist.dart';
import '../../../widgets/entity_card.dart';

/// Client DTO for public `GET /cards/technicians` directory cards.
class TechnicianDirectoryCard {
  const TechnicianDirectoryCard({
    required this.id,
    this.userId = '',
    this.username = '',
    required this.name,
    required this.imageUrl,
    required this.rating,
    required this.jobsDone,
    required this.pricePerHour,
    required this.skills,
    required this.county,
    required this.town,
    required this.available,
    required this.identityStatus,
    required this.badgeLabel,
    required this.ispName,
    this.reviewCount = 0,
    this.experienceYears = 0,
    this.bio = '',
    this.profilePath = '',
    this.profileUrl = '',
    this.worksWith = const [],
  });

  final String id;
  final String userId;
  final String username;
  final String name;
  final String? imageUrl;
  final double rating;
  final int jobsDone;
  final double pricePerHour;
  final List<String> skills;
  final String county;
  final String town;
  final bool available;
  final String identityStatus;
  final String badgeLabel;
  final String ispName;
  final int reviewCount;
  final int experienceYears;
  final String bio;
  final String profilePath;
  final String profileUrl;
  final List<String> worksWith;

  String get publicName => username.trim().isNotEmpty
      ? (username.trim().startsWith('@')
            ? username.trim()
            : '@${username.trim()}')
      : name;

  bool get verified {
    final status = identityStatus.toLowerCase();
    final badge = badgeLabel.toLowerCase();
    return status.contains('verified') ||
        status == 'both' ||
        badge.contains('verified') ||
        badge == 'both';
  }

  factory TechnicianDirectoryCard.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    double number(String key) => json[key] is num
        ? (json[key] as num).toDouble()
        : double.tryParse(json[key]?.toString() ?? '') ?? 0;
    int integer(String key) => json[key] is num
        ? (json[key] as num).toInt()
        : int.tryParse(json[key]?.toString() ?? '') ?? 0;

    final displayName = text('display_name');
    final primaryName = text('primary_name');
    final usernameRaw = text('username');
    final publicName = usernameRaw.isNotEmpty
        ? (usernameRaw.startsWith('@') ? usernameRaw : '@$usernameRaw')
        : (primaryName.isNotEmpty
              ? primaryName
              : (displayName.isNotEmpty ? displayName : text('name')));
    final rawImage = text('icon_url').isNotEmpty
        ? text('icon_url')
        : text('avatar_url');
    final skills = json['skills'];

    return TechnicianDirectoryCard(
      id: text('id').isNotEmpty ? text('id') : text('user_id'),
      userId: text('user_id'),
      username: usernameRaw,
      name: publicName,
      imageUrl: UrlAllowlist.parse(rawImage)?.toString(),
      rating: number('rating'),
      jobsDone: integer('jobs_done'),
      pricePerHour: number('price_per_hour'),
      skills: skills is List
          ? skills.whereType<String>().take(3).toList(growable: false)
          : const [],
      county: text('county'),
      town: text('town'),
      available: json['is_available'] == true,
      identityStatus: text('identity_status'),
      badgeLabel: text('badge_label'),
      ispName: text('isp_name'),
      reviewCount: integer('review_count'),
      experienceYears: integer('experience_years'),
      bio: text('bio'),
      profilePath: text('profile_path'),
      profileUrl: text('profile_url'),
    );
  }

  EntityCardData toEntityCard() => EntityCardData.technician(
    id: id,
    title: publicName.isEmpty ? 'Technician' : publicName,
    imageUrl: imageUrl,
    verified: verified,
    rating: rating > 0 ? RatingValue(score: rating) : null,
    meta: <String>{
      if (town.isNotEmpty) town,
      if (county.isNotEmpty) county,
    }.toList(growable: false),
    chips: [
      if (jobsDone > 0) '✅ $jobsDone jobs done',
      if (experienceYears > 0) '$experienceYears yrs exp',
      ...skills.take(2),
      if (ispName.isNotEmpty) ispName,
    ],
    price: pricePerHour > 0
        ? PriceValue(amount: pricePerHour, suffix: '/ day job')
        : null,
    availability: Availability(
      label: available ? 'Available' : 'Not available',
      tone: available ? AvailabilityTone.success : AvailabilityTone.neutral,
    ),
  );
}
