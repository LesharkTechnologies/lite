import '../../../core/security/url_allowlist.dart';
import '../../../widgets/entity_card.dart';

/// Client DTO for public `GET /cards/customers-with-jobs` discovery cards.
///
/// Public identity is username-first (`@username`) and never falls back to a
/// private phone number or contact detail.
class CustomerWithJobsCard {
  const CustomerWithJobsCard({
    required this.customerId,
    required this.name,
    this.username = '',
    this.displayName = '',
    this.primaryName = '',
    this.identityStatus = '',
    this.badgeLabel = '',
    this.imageUrl,
    this.county = '',
    this.town = '',
    this.activeJobsCount = 0,
    this.latestJobTitle = '',
    this.latestJobService = '',
    this.latestJobBudget = 0,
    this.latestJobDate,
    this.ispId = '',
    this.ispName = '',
  });

  final String customerId;
  final String name;
  final String username;
  final String displayName;
  final String primaryName;
  final String identityStatus;
  final String badgeLabel;
  final String? imageUrl;
  final String county;
  final String town;
  final int activeJobsCount;
  final String latestJobTitle;
  final String latestJobService;
  final double latestJobBudget;
  final DateTime? latestJobDate;
  final String ispId;
  final String ispName;

  String get publicName {
    final handle = username.trim().replaceFirst(RegExp(r'^@+'), '');
    if (handle.isNotEmpty) return '@$handle';
    if (primaryName.trim().isNotEmpty) return primaryName.trim();
    if (displayName.trim().isNotEmpty) return displayName.trim();
    if (name.trim().isNotEmpty) return name.trim();
    return 'ISPilo customer';
  }

  bool get verified {
    final status = identityStatus.toLowerCase().replaceAll('-', '_');
    final badge = badgeLabel.toLowerCase();
    return status.contains('verified') ||
        status == 'both' ||
        badge.contains('verified') ||
        badge == 'both';
  }

  String get location {
    final parts = <String>{
      if (town.trim().isNotEmpty) town.trim(),
      if (county.trim().isNotEmpty) county.trim(),
    }.toList(growable: false);
    return parts.join(', ');
  }

  String get latestJobLabel {
    final title = latestJobTitle.trim();
    if (title.isNotEmpty) return title;
    return latestJobService.trim();
  }

  factory CustomerWithJobsCard.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    double number(String key) => json[key] is num
        ? (json[key] as num).toDouble()
        : double.tryParse(json[key]?.toString() ?? '') ?? 0;
    int integer(String key) => json[key] is num
        ? (json[key] as num).toInt()
        : int.tryParse(json[key]?.toString() ?? '') ?? 0;

    final dateRaw = text('latest_job_date');
    return CustomerWithJobsCard(
      customerId: text('customer_id').isNotEmpty
          ? text('customer_id')
          : text('id'),
      name: text('name'),
      username: text('username'),
      displayName: text('display_name'),
      primaryName: text('primary_name'),
      identityStatus: text('identity_status').toLowerCase(),
      badgeLabel: text('badge_label'),
      imageUrl: UrlAllowlist.parse(text('icon_url'))?.toString(),
      county: text('county'),
      town: text('town'),
      activeJobsCount: integer('active_jobs_count'),
      latestJobTitle: text('latest_job_title'),
      latestJobService: text('latest_job_service'),
      latestJobBudget: number('latest_job_budget'),
      latestJobDate: dateRaw.isEmpty ? null : DateTime.tryParse(dateRaw),
      ispId: text('isp_id'),
      ispName: text('isp_name'),
    );
  }

  EntityCardData toEntityCard() {
    final jobLabel = latestJobLabel;
    return EntityCardData.customer(
      id: customerId,
      title: publicName,
      imageUrl: imageUrl,
      verified: verified,
      meta: <String>[
        if (location.isNotEmpty) location,
      ],
      chips: <String>[
        if (activeJobsCount > 0)
          '$activeJobsCount active ${activeJobsCount == 1 ? 'job' : 'jobs'}',
        if (jobLabel.isNotEmpty) jobLabel,
        if (ispName.isNotEmpty) ispName,
      ],
      price: latestJobBudget > 0
          ? PriceValue(amount: latestJobBudget, suffix: 'latest budget')
          : null,
      availability: activeJobsCount > 0
          ? Availability(
              label:
                  '$activeJobsCount open ${activeJobsCount == 1 ? 'request' : 'requests'}',
              tone: AvailabilityTone.success,
            )
          : null,
    );
  }
}
