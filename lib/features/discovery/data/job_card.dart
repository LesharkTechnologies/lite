import '../../../core/security/url_allowlist.dart';

class PublicJobCard {
  const PublicJobCard({
    required this.id,
    required this.title,
    required this.serviceType,
    required this.iconType,
    required this.description,
    required this.budget,
    required this.currency,
    required this.county,
    required this.town,
    this.building = '',
    this.landmark = '',
    required this.status,
    required this.applicationsCount,
    required this.createdAt,
    required this.customerAvatarUrl,
    this.customerName = '',
    this.maskedContact = '',
  });

  final String id;
  final String title;
  final String serviceType;
  final String iconType;
  final String description;
  final double budget;
  final String currency;
  final String county;
  final String town;
  final String building;
  final String landmark;
  final String status;
  final int applicationsCount;
  final DateTime? createdAt;
  final String? customerAvatarUrl;
  final String customerName;
  final String maskedContact;

  String get displayContact => maskedContact.isNotEmpty
      ? maskedContact
      : 'Contact shared after request acceptance';

  String get displayLocation {
    final parts = [
      if (building.isNotEmpty) building,
      if (town.isNotEmpty) town,
      if (county.isNotEmpty) county,
    ];
    final base = parts.isNotEmpty ? parts.join(', ') : 'Kenya';
    return landmark.isNotEmpty ? '$base (Near $landmark)' : base;
  }

  String get postedDay {
    if (createdAt == null) return 'Recently';
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday'
    ];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    final local = createdAt!.toLocal();
    final weekday = weekdays[local.weekday - 1];
    final month = months[local.month - 1];
    return '$weekday, ${local.day} $month ${local.year}';
  }

  static String maskPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    var d = digits;
    if (d.startsWith('0') && d.length == 10) {
      d = '254${d.substring(1)}';
    }
    if (d.length >= 10) {
      const prefixLen = 7;
      const suffixLen = 3;
      if (d.length >= prefixLen + suffixLen) {
        return '${d.substring(0, prefixLen)}XXXX${d.substring(d.length - suffixLen)}';
      }
    }
    if (d.length >= 6) {
      return '${d.substring(0, 3)}XXXX${d.substring(d.length - 2)}';
    }
    return d.isNotEmpty
        ? '${d.substring(0, d.length ~/ 2)}XXXX'
        : '';
  }

  factory PublicJobCard.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    double number(String key) => json[key] is num
        ? (json[key] as num).toDouble()
        : double.tryParse(json[key]?.toString() ?? '') ?? 0;
    int integer(String key) => json[key] is num
        ? (json[key] as num).toInt()
        : int.tryParse(json[key]?.toString() ?? '') ?? 0;

    final title = text('title');
    final service = text('service_type');
    final created = text('created_at');
    final rawContact = text('masked_contact').isNotEmpty
        ? text('masked_contact')
        : (text('customer_phone').isNotEmpty
            ? maskPhone(text('customer_phone'))
            : '');
    final rawCustUsername = text('customer_username')
        .replaceFirst('@', '')
        .trim();
    final custName = rawCustUsername.isNotEmpty
        ? '@$rawCustUsername'
        : (text('customer_primary_name').isNotEmpty
              ? text('customer_primary_name')
              : (text('customer_display_name').isNotEmpty
                    ? text('customer_display_name')
                    : text('customer_name')));
    return PublicJobCard(
      id: text('id'),
      title: title.isNotEmpty ? title : service,
      serviceType: service.isNotEmpty ? service : title,
      iconType: text('icon_type'),
      description: text('description'),
      budget: number('budget'),
      currency: text('currency').isEmpty ? 'KES' : text('currency'),
      county: text('county'),
      town: text('town'),
      building: text('building'),
      landmark: text('landmark'),
      status: text('status').toLowerCase(),
      applicationsCount: integer('applications_count'),
      createdAt: created.isEmpty ? null : DateTime.tryParse(created),
      customerAvatarUrl: UrlAllowlist.parse(text('customer_avatar_url'))
          ?.toString(),
      customerName: custName,
      maskedContact: rawContact,
    );
  }
}
