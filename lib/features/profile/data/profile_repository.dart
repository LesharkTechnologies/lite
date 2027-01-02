import 'package:dio/dio.dart';

import '../../../core/security/secure_token_store.dart';

class CurrentProfile {
  const CurrentProfile({
    required this.userId,
    required this.name,
    this.legalName = '',
    this.username = '',
    required this.role,
    required this.maskedPhone,
    required this.email,
    required this.avatarUrl,
    this.phone = '',
    this.displayName = '',
    this.county = '',
    this.town = '',
    this.description = '',
    this.customerCareNumber = '',
    this.coverageAreas = const [],
    this.rating = 0.0,
    this.reviewCount = 0,
    this.packagesCount = 0,
    this.identityStatus = 'unverified',
    this.verifiedName = '',
    this.createdAt,
    this.joined,
  });

  final String userId;
  final String name;
  final String legalName;
  final String username;
  final String role;
  final String maskedPhone;
  final String email;
  final String avatarUrl;
  final String phone;
  final String displayName;
  final String county;
  final String town;
  final String description;
  final String customerCareNumber;
  final List<String> coverageAreas;
  final double rating;
  final int reviewCount;
  final int packagesCount;
  final String identityStatus;
  final String verifiedName;
  final DateTime? createdAt;
  final DateTime? joined;

  /// Prefers `@username` everywhere outside the Profile page; falls back to
  /// the full/display name when no username is set.
  String get displayHandle {
    final u = username.trim();
    if (u.isNotEmpty) return u.startsWith('@') ? u : '@$u';
    return name;
  }

  factory CurrentProfile.fromJson(
    Map<String, dynamic> json, {
    String fallbackRole = 'customer',
  }) {
    String text(String key) {
      final val = json[key];
      if (val == null) return '';
      final str = val.toString().trim();
      if (str.isEmpty ||
          str.toLowerCase() == 'null' ||
          str.toLowerCase() == 'none' ||
          str.toLowerCase() == 'undefined') {
        return '';
      }
      return str;
    }

    final displayName = text('display_name');
    final rawPhone = text('phone').isNotEmpty
        ? text('phone')
        : text('customer_care_number');
    final masked = rawPhone.isNotEmpty ? _maskPhone(rawPhone) : '';

    final rawCoverage = json['coverage_areas'] ?? json['working_counties'];
    final coverageList = rawCoverage is List
        ? rawCoverage
              .map((e) => e.toString().trim())
              .where(
                (s) =>
                    s.isNotEmpty &&
                    s.toLowerCase() != 'null' &&
                    s.toLowerCase() != 'none' &&
                    s.toLowerCase() != 'undefined',
              )
              .toList(growable: false)
        : const <String>[];

    final ratingVal = (json['rating'] as num?)?.toDouble() ?? 0.0;
    final reviewsVal =
        (json['review_count'] as num?)?.toInt() ??
        (json['total_ratings'] as num?)?.toInt() ??
        0;
    final pkgsVal =
        (json['packages_count'] as num?)?.toInt() ??
        (json['packages'] is List ? (json['packages'] as List).length : 0);

    final rawName = text('name');
    final effectiveName = displayName.isNotEmpty
        ? displayName
        : (rawName.isNotEmpty ? rawName : 'ISP Member');

    final county = text('county');
    final town = text('sub_county').isNotEmpty
        ? text('sub_county')
        : text('town');
    final finalCoverage = coverageList.isNotEmpty
        ? coverageList
        : (county.isNotEmpty ? [county] : const <String>[]);

    return CurrentProfile(
      userId: text('id').isNotEmpty ? text('id') : text('user_id'),
      name: effectiveName,
      legalName: rawName,
      username: text('username'),
      displayName: displayName,
      role: text('role').isEmpty ? fallbackRole : text('role'),
      maskedPhone: masked,
      phone: rawPhone,
      email: text('email'),
      avatarUrl: text('avatar_url').isNotEmpty
          ? text('avatar_url')
          : (text('logo_url').isNotEmpty
              ? text('logo_url')
              : (text('company_logo_url').isNotEmpty
                  ? text('company_logo_url')
                  : text('company_logo'))),
      county: county,
      town: town,
      description: text('description').isNotEmpty
          ? text('description')
          : text('bio'),
      customerCareNumber: text('customer_care_number'),
      coverageAreas: finalCoverage,
      rating: ratingVal,
      reviewCount: reviewsVal,
      packagesCount: pkgsVal,
      identityStatus: text('identity_status').isEmpty
          ? 'unverified'
          : text('identity_status'),
      verifiedName: text('verified_name'),
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      joined: json['joined'] is String
          ? DateTime.tryParse(json['joined'] as String)
          : null,
    );
  }

  static String _maskPhone(String phone) {
    if (phone.length < 6) return phone;
    return '${phone.substring(0, 4)} ••• •• ${phone.substring(phone.length - 2)}';
  }
}

class MissingFieldItem {
  const MissingFieldItem({
    required this.field,
    required this.label,
    required this.category,
    required this.description,
    required this.endpoint,
    required this.method,
  });

  final String field;
  final String label;
  final String category;
  final String description;
  final String endpoint;
  final String method;

  factory MissingFieldItem.fromJson(Map<String, dynamic> json) {
    return MissingFieldItem(
      field: json['field'] as String? ?? '',
      label: json['label'] as String? ?? '',
      category: json['category'] as String? ?? '',
      description: json['description'] as String? ?? '',
      endpoint: json['endpoint'] as String? ?? '',
      method: json['method'] as String? ?? 'PATCH',
    );
  }
}

class ProfileCompletionReport {
  const ProfileCompletionReport({
    required this.userId,
    required this.role,
    required this.completionPercentage,
    required this.filledCount,
    required this.totalRequired,
    required this.isComplete,
    required this.missingFields,
    required this.filledFields,
    this.identityStatus = 'unverified',
    this.verifiedName = '',
  });

  final String userId;
  final String role;
  final int completionPercentage;
  final int filledCount;
  final int totalRequired;
  final bool isComplete;
  final List<MissingFieldItem> missingFields;
  final List<String> filledFields;
  final String identityStatus;
  final String verifiedName;

  factory ProfileCompletionReport.fromJson(Map<String, dynamic> json) {
    final rawMissing = json['missing_fields'] as List? ?? [];
    final rawFilled = json['filled_fields'] as List? ?? [];
    return ProfileCompletionReport(
      userId: json['user_id'] as String? ?? '',
      role: json['role'] as String? ?? 'technician',
      completionPercentage:
          (json['completion_percentage'] as num?)?.toInt() ?? 0,
      filledCount: (json['filled_count'] as num?)?.toInt() ?? 0,
      totalRequired: (json['total_required'] as num?)?.toInt() ?? 0,
      isComplete: json['is_complete'] as bool? ?? false,
      missingFields: rawMissing
          .whereType<Map>()
          .map((m) => MissingFieldItem.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      filledFields: rawFilled.map((e) => e.toString()).toList(),
      identityStatus: json['identity_status'] as String? ?? 'unverified',
      verifiedName: json['verified_name'] as String? ?? '',
    );
  }
}

class ProfileUnavailable implements Exception {
  const ProfileUnavailable([
    this.message = 'Profile service is temporarily unavailable. Please try again.',
  ]);

  final String message;

  @override
  String toString() => message;
}

class ProfileRepository {
  ProfileRepository(this._dio, this._tokens);

  final Dio _dio;
  final TokenStore _tokens;

  ProfileUnavailable _profileErrorFrom(DioException e) {
    final code = e.response?.statusCode ?? 0;
    final raw = e.response?.data;
    if (raw is Map) {
      final msg = (raw['error'] ?? raw['message'] ?? '').toString().trim();
      if (msg.isNotEmpty) return ProfileUnavailable(msg);
    } else if (raw is String && raw.trim().isNotEmpty && raw.length < 180) {
      return ProfileUnavailable(raw.trim());
    }
    if (code == 401) {
      return const ProfileUnavailable(
        'Your session expired. Please sign in again.',
      );
    }
    return const ProfileUnavailable();
  }

  Future<CurrentProfile> loadCurrentProfile() async {
    try {
      final tokenPair = await _tokens.read();
      final response = await _dio.get<Object?>('/my/profile');
      final raw = response.data;
      final data = raw is Map ? raw['data'] : null;
      if (data is! Map) throw const ProfileUnavailable();
      return CurrentProfile.fromJson(
        Map<String, dynamic>.from(data),
        fallbackRole: tokenPair?.role ?? 'customer',
      );
    } on DioException catch (e) {
      throw _profileErrorFrom(e);
    }
  }

  Future<ProfileCompletionReport> getProfileCompletion() async {
    try {
      final response = await _dio.get<Object?>('/my/profile/completion');
      final raw = response.data;
      final data = raw is Map ? raw['data'] : null;
      if (data is! Map) throw const ProfileUnavailable();
      return ProfileCompletionReport.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (e) {
      throw _profileErrorFrom(e);
    }
  }

  Future<void> fillMissingProfile(Map<String, dynamic> fields) async {
    try {
      await _dio.patch<Object?>('/my/profile/fill-missing', data: fields);
    } on DioException catch (e) {
      throw _profileErrorFrom(e);
    }
  }

  Future<void> updateAvatar(String url, {required String role}) async {
    await fillMissingProfile({
      'avatar_url': url,
      if (role.toLowerCase() == 'isp') 'logo_url': url,
    });
  }

  Future<void> updateProfile({
    required String role,
    String? name,
    String? username,
    String? displayName,
    String? email,
    String? description,
    String? customerCareNumber,
    String? avatarUrl,
    String? county,
    String? town,
  }) async {
    final payload = <String, dynamic>{
      if (name != null) 'name': name.trim(),
      if (username != null) 'username': username.trim(),
      if (displayName != null) 'display_name': displayName.trim(),
      if (email != null) 'email': email.trim(),
      if (description != null) 'description': description.trim(),
      if (customerCareNumber != null)
        'customer_care_number': customerCareNumber.trim(),
      if (avatarUrl != null) 'avatar_url': avatarUrl.trim(),
      if (avatarUrl != null && role.toLowerCase() == 'isp')
        'logo_url': avatarUrl.trim(),
      if (county != null) 'county': county.trim(),
      if (town != null) 'town': town.trim(),
      if (town != null) 'sub_county': town.trim(),
    };
    try {
      await _dio.patch<Object?>('/my/profile', data: payload);
    } on DioException catch (e) {
      throw _profileErrorFrom(e);
    }
  }

  Future<void> submitIdentity({
    required String frontUrl,
    String? backUrl,
    required String documentType,
    required String idNumber,
  }) async {
    try {
      await _dio.post<Object?>(
        '/identity/verify',
        data: {
          'id_photo_url': frontUrl,
          if (backUrl != null && backUrl.isNotEmpty)
            'id_photo_back_url': backUrl,
          'document_type': documentType,
          'id_number': idNumber.trim(),
        },
      );
    } on DioException catch (e) {
      throw _profileErrorFrom(e);
    }
  }
}
