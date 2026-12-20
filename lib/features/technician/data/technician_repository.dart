import 'package:dio/dio.dart';

class TechnicianJob {
  const TechnicianJob({
    required this.id,
    required this.customerId,
    required this.serviceType,
    required this.description,
    required this.county,
    required this.town,
    this.latitude,
    this.longitude,
    required this.status,
    required this.mode,
    required this.budget,
    required this.speedMbps,
    required this.createdAt,
    this.maskedContact = '',
  });

  final String id;
  final String customerId;
  final String serviceType;
  final String description;
  final String county;
  final String town;
  final double? latitude;
  final double? longitude;
  final String status;
  final String mode;
  final double budget;
  final int? speedMbps;
  final DateTime? createdAt;
  final String maskedContact;

  String get displayContact => maskedContact.isNotEmpty
      ? maskedContact
      : 'Contact shared after request acceptance';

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

  factory TechnicianJob.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    final rawBudget = json['budget'];
    final rawSpeed = json['speed_mbps'];
    final rawCreated = json['created_at'];
    final rawContact = text('masked_contact').isNotEmpty
        ? text('masked_contact')
        : (text('customer_phone').isNotEmpty
            ? maskPhone(text('customer_phone'))
            : '');
    return TechnicianJob(
      id: text('id'),
      customerId: text('customer_id'),
      serviceType: text('service_type').isEmpty
          ? 'Installation service'
          : text('service_type'),
      description: text('description'),
      county: text('county'),
      town: text('town'),
      latitude: json['latitude'] is num
          ? (json['latitude'] as num).toDouble()
          : double.tryParse(json['latitude']?.toString() ?? ''),
      longitude: json['longitude'] is num
          ? (json['longitude'] as num).toDouble()
          : double.tryParse(json['longitude']?.toString() ?? ''),
      status: text('status').toLowerCase(),
      mode: text('mode'),
      budget: rawBudget is num ? rawBudget.toDouble() : 0,
      speedMbps: rawSpeed is num ? rawSpeed.toInt() : null,
      createdAt: rawCreated is String ? DateTime.tryParse(rawCreated) : null,
      maskedContact: rawContact,
    );
  }

  String get statusLabel => switch (status) {
    'open' => 'Open for offers',
    'assigned' => 'Assigned to you',
    'scheduled' => 'Scheduled',
    'accepted' => 'Accepted',
    'in_progress' => 'In progress',
    'completed' => 'Complete',
    'cancelled' => 'Cancelled',
    'unavailable' => 'Unavailable',
    'lost' => 'Closed',
    _ => 'Job update',
  };
}

class TechnicianEarnings {
  const TechnicianEarnings({
    required this.currency,
    required this.period,
    required this.settled,
    required this.pending,
    required this.completedJobs,
    required this.averageRating,
    required this.series,
  });

  final String currency;
  final String period;
  final double settled;
  final double pending;
  final int completedJobs;
  final double averageRating;
  final List<EarningsPoint> series;

  factory TechnicianEarnings.fromJson(Map<String, dynamic> json) {
    double number(String key) =>
        json[key] is num ? (json[key] as num).toDouble() : 0;
    final rawSeries = json['series'];
    return TechnicianEarnings(
      currency: json['currency'] is String ? json['currency'] as String : 'KES',
      period: json['period'] is String ? json['period'] as String : 'month',
      settled: number('settled_earnings'),
      pending: number('pending_release'),
      completedJobs: json['completed_jobs'] is num
          ? (json['completed_jobs'] as num).toInt()
          : 0,
      averageRating: number('average_rating'),
      series: rawSeries is List
          ? rawSeries
                .whereType<Map>()
                .map(
                  (item) =>
                      EarningsPoint.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList(growable: false)
          : const [],
    );
  }
}

class EarningsPoint {
  const EarningsPoint({required this.label, required this.amount});

  final String label;
  final double amount;

  factory EarningsPoint.fromJson(Map<String, dynamic> json) {
    final rawPeriod = json['period_start'];
    final rawAmount = json['amount'];
    final date = rawPeriod is String ? DateTime.tryParse(rawPeriod) : null;
    return EarningsPoint(
      label: date == null ? '' : '${date.month}/${date.year}',
      amount: rawAmount is num ? rawAmount.toDouble() : 0,
    );
  }
}

class TechnicianProfileData {
  const TechnicianProfileData({
    required this.userId,
    required this.name,
    required this.displayName,
    required this.maskedPhone,
    required this.maskedEmail,
    required this.bio,
    required this.experienceYears,
    required this.pricePerHour,
    required this.isAvailable,
    required this.county,
    required this.town,
    required this.village,
    required this.skills,
    required this.identityStatus,
    required this.avatarUrl,
  });

  final String userId;
  final String name;
  final String displayName;
  final String maskedPhone;
  final String maskedEmail;
  final String bio;
  final int experienceYears;
  final double pricePerHour;
  final bool isAvailable;
  final String county;
  final String town;
  final String village;
  final List<String> skills;
  final String identityStatus;
  final String avatarUrl;

  String get publicName => displayName.isNotEmpty ? displayName : name;
}

class TechnicianPortfolioPost {
  const TechnicianPortfolioPost({
    required this.id,
    required this.title,
    required this.description,
    required this.serviceType,
    required this.mediaUrls,
    required this.status,
  });
  final String id, title, description, serviceType, status;
  final List<String> mediaUrls;

  factory TechnicianPortfolioPost.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    final media = json['media_urls'];
    return TechnicianPortfolioPost(
      id: text('id'),
      title: text('title'),
      description: text('description'),
      serviceType: text('service_type'),
      mediaUrls: media is List
          ? media.whereType<String>().toList(growable: false)
          : const [],
      status: text('status'),
    );
  }
}

enum TechnicianFailureKind { network, denied, conflict, unavailable }

class TechnicianFailure implements Exception {
  const TechnicianFailure(this.kind);

  final TechnicianFailureKind kind;

  String get safeMessage => switch (kind) {
    TechnicianFailureKind.network =>
      'Can’t connect right now. Check your connection and try again.',
    TechnicianFailureKind.denied =>
      'Your session needs attention. Sign in again to continue.',
    TechnicianFailureKind.conflict =>
      'This job is no longer available. Refresh the list to see current work.',
    TechnicianFailureKind.unavailable =>
      'We couldn’t complete that right now. Please try again.',
  };

  factory TechnicianFailure.fromDio(DioException error) {
    final status = error.response?.statusCode;
    if (error.response == null) {
      return const TechnicianFailure(TechnicianFailureKind.network);
    }
    if (status == 401 || status == 403) {
      return const TechnicianFailure(TechnicianFailureKind.denied);
    }
    if (status == 409) {
      return const TechnicianFailure(TechnicianFailureKind.conflict);
    }
    return const TechnicianFailure(TechnicianFailureKind.unavailable);
  }
}

class TechnicianRepository {
  TechnicianRepository(this._dio);

  final Dio _dio;

  Future<List<TechnicianJob>> loadAvailableJobs({
    String? county,
    String? town,
    String? serviceType,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        '/available-jobs',
        queryParameters: {
          if (county != null && county.trim().isNotEmpty) 'county': county,
          if (town != null && town.trim().isNotEmpty) 'town': town,
          if (serviceType != null && serviceType.trim().isNotEmpty)
            'service_type': serviceType,
        },
      );
      return _decodeJobs(_data(response.data));
    } on DioException catch (error) {
      throw TechnicianFailure.fromDio(error);
    }
  }

  Future<List<TechnicianJob>> loadMyJobs({String? status}) async {
    try {
      final response = await _dio.get<Object?>(
        '/my/technician-jobs',
        queryParameters: {
          if (status != null && status.isNotEmpty) 'status': status,
        },
      );
      final data = _data(response.data);
      final requests = data is Map ? data['requests'] : null;
      return _decodeJobs(requests);
    } on DioException catch (error) {
      throw TechnicianFailure.fromDio(error);
    }
  }

  Future<void> applyToJob({
    required String jobId,
    required String message,
    required double proposedPrice,
  }) async {
    try {
      await _dio.post<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/apply',
        data: {'message': message.trim(), 'proposed_price': proposedPrice},
      );
    } on DioException catch (error) {
      throw TechnicianFailure.fromDio(error);
    }
  }

  Future<TechnicianJob?> updateJobStatus({
    required String jobId,
    required String status,
  }) async {
    try {
      final response = await _dio.put<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}',
        data: {'status': status},
      );
      final data = _data(response.data);
      return data is Map
          ? TechnicianJob.fromJson(Map<String, dynamic>.from(data))
          : null;
    } on DioException catch (error) {
      throw TechnicianFailure.fromDio(error);
    }
  }

  Future<TechnicianEarnings> loadEarnings({String period = 'month'}) async {
    try {
      final response = await _dio.get<Object?>(
        '/my/earnings',
        queryParameters: {'period': period},
      );
      final data = _data(response.data);
      if (data is! Map) {
        throw const TechnicianFailure(TechnicianFailureKind.unavailable);
      }
      return TechnicianEarnings.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      throw TechnicianFailure.fromDio(error);
    }
  }

  Future<TechnicianProfileData> loadProfile() async {
    try {
      final userResponse = await _dio.get<Object?>('/my/profile');
      final userRaw = _data(userResponse.data);
      if (userRaw is! Map) {
        throw const TechnicianFailure(TechnicianFailureKind.unavailable);
      }
      final user = Map<String, dynamic>.from(userRaw);
      final userId = user['id'] is String ? user['id'] as String : '';
      if (userId.isEmpty) {
        throw const TechnicianFailure(TechnicianFailureKind.unavailable);
      }

      var profile = <String, dynamic>{};
      try {
        final profileResponse = await _dio.get<Object?>(
          '/technicians/${Uri.encodeComponent(userId)}/profile',
        );
        final publicData = _data(profileResponse.data);
        final profileRaw = publicData is Map ? publicData['profile'] : null;
        if (profileRaw is Map) {
          profile = Map<String, dynamic>.from(profileRaw);
        }
      } on DioException catch (error) {
        // A new technician may not have created a portfolio profile yet.
        if (error.response?.statusCode != 404) rethrow;
      }

      final skillsResponse = await _dio.get<Object?>('/my/skills');
      final skillsData = _data(skillsResponse.data);
      final rawSkills = skillsData is Map ? skillsData['skills'] : null;
      final skills = rawSkills is List
          ? rawSkills.whereType<String>().toList(growable: false)
          : <String>[];

      String profileText(String key) =>
          profile[key] is String ? (profile[key] as String).trim() : '';
      final experience = profile['experience_years'];
      final price = profile['price_per_hour'];

      return TechnicianProfileData(
        userId: userId,
        name: user['name'] is String ? user['name'] as String : '',
        displayName: user['display_name'] is String
            ? user['display_name'] as String
            : profileText('display_name'),
        maskedPhone: _maskPhone(
          user['phone'] is String ? user['phone'] as String : '',
        ),
        maskedEmail: _maskEmail(
          user['email'] is String ? user['email'] as String : '',
        ),
        bio: profileText('bio'),
        experienceYears: experience is num ? experience.toInt() : 0,
        pricePerHour: price is num ? price.toDouble() : 0,
        isAvailable: profile['is_available'] == true,
        county: profileText('county').isNotEmpty
            ? profileText('county')
            : (user['county'] is String ? (user['county'] as String).trim() : ''),
        town: profileText('town').isNotEmpty
            ? profileText('town')
            : (user['town'] is String ? (user['town'] as String).trim() : ''),
        village: profileText('village'),
        skills: skills,
        identityStatus: profileText('identity_status').isNotEmpty
            ? profileText('identity_status')
            : (user['identity_status'] is String ? (user['identity_status'] as String).trim() : ''),
        avatarUrl: user['avatar_url'] is String
            ? (user['avatar_url'] as String).trim()
            : '',
      );
    } on DioException catch (error) {
      throw TechnicianFailure.fromDio(error);
    }
  }

  String _maskPhone(String phone) {
    final value = phone.trim();
    if (value.length < 6) return '';
    return '${value.substring(0, 4)} ••• •• ${value.substring(value.length - 2)}';
  }

  String _maskEmail(String email) {
    final separator = email.indexOf('@');
    if (separator < 1) return '';
    final name = email.substring(0, separator);
    final visible = name.substring(0, 1);
    return '$visible•••${email.substring(separator)}';
  }

  Future<void> updateProfile(TechnicianProfileData profile) async {
    try {
      await _dio.put<Object?>(
        '/my/portfolio/profile',
        data: {
          'bio': profile.bio,
          'experience_years': profile.experienceYears,
          'price_per_hour': profile.pricePerHour,
          'is_available': profile.isAvailable,
          'county': profile.county,
          'town': profile.town,
          'village': profile.village,
          'skills': profile.skills,
        },
      );
    } on DioException catch (error) {
      throw TechnicianFailure.fromDio(error);
    }
  }

  Future<void> updateAvatar(String url) async {
    try {
      await _dio.patch<Object?>(
        '/my/profile/fill-missing',
        data: {'avatar_url': url},
      );
    } on DioException catch (error) {
      throw TechnicianFailure.fromDio(error);
    }
  }

  Future<void> addSkill(String skill) async {
    try {
      await _dio.post<Object?>('/my/skills', data: {'skill': skill.trim()});
    } on DioException catch (error) {
      throw TechnicianFailure.fromDio(error);
    }
  }

  Future<void> removeSkill(String skill) async {
    try {
      await _dio.delete<Object?>('/my/skills/${Uri.encodeComponent(skill)}');
    } on DioException catch (error) {
      throw TechnicianFailure.fromDio(error);
    }
  }

  Future<List<TechnicianPortfolioPost>> loadPortfolio() async {
    try {
      final response = await _dio.get<Object?>('/my/portfolio/posts');
      final data = _data(response.data);
      if (data is! List) {
        throw const TechnicianFailure(TechnicianFailureKind.unavailable);
      }
      return data
          .whereType<Map>()
          .map(
            (item) => TechnicianPortfolioPost.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .toList(growable: false);
    } on DioException catch (error) {
      throw TechnicianFailure.fromDio(error);
    }
  }

  Future<void> createPortfolioPost({
    required String title,
    required String description,
    required String serviceType,
    required List<String> mediaUrls,
  }) async {
    try {
      await _dio.post<Object?>(
        '/my/portfolio/posts',
        data: {
          'title': title.trim(),
          'description': description.trim(),
          'service_type': serviceType.trim(),
          'media_urls': mediaUrls,
          'status': 'published',
        },
      );
    } on DioException catch (error) {
      throw TechnicianFailure.fromDio(error);
    }
  }

  Object? _data(Object? raw) => raw is Map ? raw['data'] : null;

  List<TechnicianJob> _decodeJobs(Object? raw) {
    if (raw is! List) {
      throw const TechnicianFailure(TechnicianFailureKind.unavailable);
    }
    return raw
        .whereType<Map>()
        .map((item) => TechnicianJob.fromJson(Map<String, dynamic>.from(item)))
        .where((item) => item.id.isNotEmpty)
        .toList(growable: false);
  }
}
