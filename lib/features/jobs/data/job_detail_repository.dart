import 'package:dio/dio.dart';

import '../../discovery/data/job_card.dart';

class JobDetail {
  const JobDetail({
    required this.id,
    required this.requesterName,
    required this.requesterId,
    required this.serviceType,
    required this.description,
    required this.county,
    required this.town,
    required this.village,
    this.latitude,
    this.longitude,
    required this.status,
    required this.mode,
    required this.budget,
    required this.speedMbps,
    required this.preferredDate,
    required this.createdAt,
    required this.requesterRole,
    required this.requesterPhoneMasked,
    required this.requesterPhone,
    required this.requesterContactReleased,
    required this.installerName,
    required this.installerRole,
    required this.installerPhoneMasked,
    required this.installerPhone,
    required this.installerContactReleased,
    this.applicationsCount = 0,
    this.currency = 'KES',
  });

  final String id;
  final String requesterName;
  final String requesterId;
  final String requesterRole;
  final String requesterPhoneMasked;
  final String requesterPhone;
  final bool requesterContactReleased;
  final String installerName;
  final String installerRole;
  final String installerPhoneMasked;
  final String installerPhone;
  final bool installerContactReleased;
  final String serviceType;
  final String description;
  final String county;
  final String town;
  final String village;
  final double? latitude;
  final double? longitude;
  final String status;
  final String mode;
  final double budget;
  final int? speedMbps;
  final DateTime? preferredDate;
  final DateTime? createdAt;
  final int applicationsCount;
  final String currency;

  String get displayContact {
    if (requesterContactReleased && requesterPhone.isNotEmpty) {
      return requesterPhone;
    }
    if (requesterPhoneMasked.isNotEmpty) return requesterPhoneMasked;
    return 'Contact shared after request acceptance';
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
      'Sunday',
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
      'Dec',
    ];
    final local = createdAt!.toLocal();
    final weekday = weekdays[local.weekday - 1];
    final month = months[local.month - 1];
    return '$weekday, ${local.day} $month ${local.year}';
  }

  PublicJobCard toPublicJobCard() {
    return PublicJobCard(
      id: id,
      title: serviceType,
      serviceType: serviceType,
      iconType: 'fiber',
      description: description,
      budget: budget,
      currency: currency,
      county: county,
      town: town,
      status: status,
      applicationsCount: applicationsCount,
      createdAt: createdAt,
      customerAvatarUrl: null,
      maskedContact: displayContact,
    );
  }

  factory JobDetail.fromPublicCard(PublicJobCard card) {
    return JobDetail(
      id: card.id,
      requesterName: 'Customer',
      requesterId: '',
      requesterRole: 'customer',
      requesterPhoneMasked: card.displayContact,
      requesterPhone: '',
      requesterContactReleased: false,
      installerName: '',
      installerRole: '',
      installerPhoneMasked: '',
      installerPhone: '',
      installerContactReleased: false,
      serviceType: card.serviceType.isNotEmpty ? card.serviceType : card.title,
      description: card.description,
      county: card.county,
      town: card.town,
      village: '',
      status: card.status,
      mode: 'broadcast',
      budget: card.budget,
      speedMbps: null,
      preferredDate: null,
      createdAt: card.createdAt,
      applicationsCount: card.applicationsCount,
      currency: card.currency,
    );
  }

  /// Builds an immediately renderable detail model from a list-card payload.
  /// The detail endpoint still refreshes contact and participant-only fields.
  factory JobDetail.fromSummary(Map<String, dynamic> summary) {
    return JobDetail.fromJson(<String, dynamic>{'job': summary});
  }

  factory JobDetail.fromJson(Map<String, dynamic> envelope) {
    final raw = envelope['job'];
    final json = raw is Map
        ? Map<String, dynamic>.from(raw)
        : Map<String, dynamic>.from(envelope);
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    String top(String key) =>
        envelope[key] is String ? (envelope[key] as String).trim() : '';
    DateTime? date(String key) =>
        json[key] is String ? DateTime.tryParse(json[key] as String) : null;
    final rawBudget = envelope['offer'] ?? json['budget'];
    final requesterReleased = envelope['requester_contact_released'] == true;
    final installerReleased = envelope['installer_contact_released'] == true;
    final rawAppsCount =
        envelope['applications_count'] ?? json['applications_count'];
    final appsCount = rawAppsCount is num
        ? rawAppsCount.toInt()
        : int.tryParse(rawAppsCount?.toString() ?? '') ?? 0;
    final curr = text('currency').isNotEmpty
        ? text('currency')
        : (envelope['currency'] is String
              ? (envelope['currency'] as String).trim()
              : 'KES');

    return JobDetail(
      id: text('id'),
      requesterName: envelope['requester_name'] is String
          ? (envelope['requester_name'] as String).trim()
          : '',
      requesterId: text('customer_id'),
      requesterRole: top('requester_role').isEmpty
          ? text('requester_role')
          : top('requester_role'),
      requesterPhoneMasked: top('requester_phone_masked'),
      requesterPhone: requesterReleased ? top('requester_phone') : '',
      requesterContactReleased: requesterReleased,
      installerName: top('installer_name'),
      installerRole: top('installer_role'),
      installerPhoneMasked: top('installer_phone_masked'),
      installerPhone: installerReleased ? top('installer_phone') : '',
      installerContactReleased: installerReleased,
      serviceType: text('service_type').isEmpty
          ? 'Service request'
          : text('service_type'),
      description: text('description'),
      county: text('county'),
      town: text('town'),
      village: text('village'),
      latitude: json['latitude'] is num
          ? (json['latitude'] as num).toDouble()
          : double.tryParse(json['latitude']?.toString() ?? ''),
      longitude: json['longitude'] is num
          ? (json['longitude'] as num).toDouble()
          : double.tryParse(json['longitude']?.toString() ?? ''),
      status: text('status').toLowerCase(),
      mode: text('mode'),
      budget: rawBudget is num ? rawBudget.toDouble() : 0,
      speedMbps: json['speed_mbps'] is num
          ? (json['speed_mbps'] as num).toInt()
          : null,
      preferredDate: date('preferred_date'),
      createdAt: date('created_at'),
      applicationsCount: appsCount,
      currency: curr,
    );
  }
}

class JobDetailFailure implements Exception {
  const JobDetailFailure(this.message);

  final String message;
}

class JobDetailRepository {
  JobDetailRepository(this._dio);

  final Dio _dio;

  Future<JobDetail> load(String id) async {
    final cleanId = id.trim().replaceAll('#', '');
    try {
      final response = await _dio.get<Object?>(
        '/jobs/${Uri.encodeComponent(cleanId)}',
        options: Options(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
        ),
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is Map) {
        return JobDetail.fromJson(Map<String, dynamic>.from(data));
      }
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      // Public visitors may not use the participant endpoint. Other failures
      // should surface immediately instead of waiting for a second request.
      if (status != 401 && status != 403 && status != 404) {
        throw const JobDetailFailure(
          'Job details are temporarily unavailable.',
        );
      }
    }

    try {
      final response = await _dio.get<Object?>(
        '/cards/jobs',
        options: Options(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
        ),
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is List) {
        final match = data.whereType<Map>().firstWhere(
          (m) => m['id']?.toString().toLowerCase() == cleanId.toLowerCase(),
          orElse: () => <String, dynamic>{},
        );
        if (match.isNotEmpty) {
          return JobDetail.fromPublicCard(
            PublicJobCard.fromJson(Map<String, dynamic>.from(match)),
          );
        }
      }
    } catch (_) {}

    throw const JobDetailFailure('Job is unavailable or not found.');
  }
}
