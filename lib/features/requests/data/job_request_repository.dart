import 'package:dio/dio.dart';

class CreatedJobRequest {
  const CreatedJobRequest({required this.id, required this.status});

  final String id;
  final String status;
}

class CustomerRequestPassStatus {
  const CustomerRequestPassStatus({
    this.freeLimit = 3,
    this.freeUsed = 0,
    this.freeRemaining = 3,
    this.weeklyFeeKes = 50,
    this.weeklyMaxRequests = 10,
    this.passActive = false,
    this.passUsed = 0,
    this.passRemaining = 0,
    this.passExpiresAt,
    this.requiresPass = false,
    this.canRequest = true,
    this.badgeTitle = 'Verified Request Confirmation',
    this.friendlyMessage =
        'To confirm actual requests, we added a KES 50 weekly request confirmation pass (up to 10 requests/week) after your first 3 free installation requests. This is only for confirmation.',
  });

  final int freeLimit;
  final int freeUsed;
  final int freeRemaining;
  final int weeklyFeeKes;
  final int weeklyMaxRequests;
  final bool passActive;
  final int passUsed;
  final int passRemaining;
  final DateTime? passExpiresAt;
  final bool requiresPass;
  final bool canRequest;
  final String badgeTitle;
  final String friendlyMessage;

  factory CustomerRequestPassStatus.fromJson(Map<String, dynamic> json) {
    return CustomerRequestPassStatus(
      freeLimit: (json['free_limit'] as num?)?.toInt() ?? 3,
      freeUsed: (json['free_used'] as num?)?.toInt() ?? 0,
      freeRemaining: (json['free_remaining'] as num?)?.toInt() ?? 3,
      weeklyFeeKes: (json['weekly_fee_kes'] as num?)?.toInt() ?? 50,
      weeklyMaxRequests: (json['weekly_max_requests'] as num?)?.toInt() ?? 10,
      passActive: json['pass_active'] == true,
      passUsed: (json['pass_used'] as num?)?.toInt() ?? 0,
      passRemaining: (json['pass_remaining'] as num?)?.toInt() ?? 0,
      passExpiresAt: json['pass_expires_at'] is String
          ? DateTime.tryParse(json['pass_expires_at'] as String)
          : null,
      requiresPass: json['requires_pass'] == true,
      canRequest: json['can_request'] != false,
      badgeTitle: (json['badge_title'] ?? 'Verified Request Confirmation')
          .toString(),
      friendlyMessage:
          (json['friendly_message'] ??
                  'To confirm actual requests, we added a KES 50 weekly request confirmation pass (up to 10 requests/week) after your first 3 free installation requests. This is only for confirmation.')
              .toString(),
    );
  }
}

enum JobRequestFailureKind {
  network,
  denied,
  invalid,
  rateLimited,
  unavailable,
}

class JobRequestFailure implements Exception {
  const JobRequestFailure(this.kind, [this.serverMessage, this.blockedUntil]);

  final JobRequestFailureKind kind;
  final String? serverMessage;
  final DateTime? blockedUntil;

  String get safeMessage {
    if (serverMessage != null && serverMessage!.trim().isNotEmpty) {
      return serverMessage!.trim();
    }
    return switch (kind) {
      JobRequestFailureKind.network =>
        'Your request wasn’t sent. Check your connection and try again.',
      JobRequestFailureKind.denied => 'Sign in again to send this request.',
      JobRequestFailureKind.invalid =>
        'Check the request details and try again.',
      JobRequestFailureKind.rateLimited =>
        'Installation requests are temporarily limited.',
      JobRequestFailureKind.unavailable =>
        'We couldn’t send your request right now. Please try again.',
    };
  }

  factory JobRequestFailure.fromDio(DioException error) {
    final status = error.response?.statusCode;
    String? message;
    final resData = error.response?.data;
    if (resData is Map) {
      final rawMsg = resData['message'] ?? resData['error'];
      if (rawMsg is String && rawMsg.trim().isNotEmpty) {
        message = rawMsg.trim();
      }
    }
    if (error.response == null) {
      return JobRequestFailure(JobRequestFailureKind.network, message);
    }
    if (status == 401 || status == 403) {
      return JobRequestFailure(JobRequestFailureKind.denied, message);
    }
    DateTime? blockedUntil;
    if (resData is Map &&
        resData['data'] is Map &&
        resData['data']['blocked_until'] is String) {
      blockedUntil = DateTime.tryParse(
        resData['data']['blocked_until'] as String,
      );
    }
    if (status == 429) {
      return JobRequestFailure(
        JobRequestFailureKind.rateLimited,
        message,
        blockedUntil,
      );
    }
    if (status == 400 || status == 409) {
      return JobRequestFailure(JobRequestFailureKind.invalid, message);
    }
    return JobRequestFailure(JobRequestFailureKind.unavailable, message);
  }
}

/// Posts customer installation requests to the existing idempotent API route.
class JobRequestRepository {
  JobRequestRepository(this._dio);

  final Dio _dio;

  Future<CustomerRequestPassStatus> fetchRequestPassStatus() async {
    final response = await _dio.get<Object?>('/my/jobs/request-pass');
    final root = response.data;
    final data = root is Map ? root['data'] : null;
    if (data is Map) {
      return CustomerRequestPassStatus.fromJson(
        Map<String, dynamic>.from(data),
      );
    }
    return const CustomerRequestPassStatus();
  }

  Future<String> payWeeklyRequestPass(String phone) async {
    final response = await _dio.post<Object?>(
      '/my/jobs/request-pass/pay',
      data: {'phone': phone.trim()},
    );
    final root = response.data;
    final data = root is Map ? root['data'] : null;
    if (data is Map && data['prompt_message'] is String) {
      return data['prompt_message'] as String;
    }
    return 'M-Pesa prompt sent for KES 50 weekly confirmation pass.';
  }

  Future<CreatedJobRequest> create({
    required String county,
    required String town,
    required String serviceType,
    required String mode,
    required String idempotencyKey,
    String? village,
    String? building,
    String? landmark,
    double? latitude,
    double? longitude,
    String? targetIspId,
    String? description,
    double? budget,
    int? speedMbps,
    List<String> photoUrls = const [],
  }) async {
    final combinedDescription = [
      if (description != null && description.trim().isNotEmpty)
        description.trim(),
      if (photoUrls.isNotEmpty)
        'Attached photos:\n${photoUrls.map((u) => u.trim()).where((u) => u.isNotEmpty).join('\n')}',
    ].where((part) => part.isNotEmpty).join('\n\n').trim();

    final data = <String, Object?>{
      'request_type':
          serviceType.trim().toLowerCase() == 'internet installation'
          ? 'internet'
          : 'technician_service',
      'mode': mode,
      'county': county.trim(),
      'town': town.trim(),
      'service_type': serviceType.trim(),
      if (village != null && village.trim().isNotEmpty)
        'village': village.trim(),
      if (building != null && building.trim().isNotEmpty)
        'building': building.trim(),
      if (landmark != null && landmark.trim().isNotEmpty)
        'landmark': landmark.trim(),
      'latitude': ?latitude,
      'longitude': ?longitude,
      if (mode == 'direct' &&
          targetIspId != null &&
          targetIspId.trim().isNotEmpty)
        'target_isp_id': targetIspId.trim(),
      if (combinedDescription.isNotEmpty) 'description': combinedDescription,
      'budget': ?budget,
      'speed_mbps': ?speedMbps,
    };

    try {
      final response = await _dio.post<Object?>(
        '/my/jobs',
        data: data,
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      final envelope = response.data;
      final raw = envelope is Map ? envelope['data'] : null;
      if (raw is! Map || raw['id'] is! String) {
        throw const JobRequestFailure(JobRequestFailureKind.unavailable);
      }
      return CreatedJobRequest(
        id: raw['id'] as String,
        status: raw['status'] is String ? raw['status'] as String : 'open',
      );
    } on DioException catch (error) {
      throw JobRequestFailure.fromDio(error);
    }
  }

  Future<CreatedJobRequest> createTechnicianRequest({
    required String technicianId,
    required String county,
    required String town,
    required String serviceType,
    required String idempotencyKey,
    String? building,
    String? landmark,
    double? latitude,
    double? longitude,
    String? description,
    double? budget,
    List<String> photoUrls = const [],
  }) async {
    final combinedDescription = [
      if (description != null && description.trim().isNotEmpty)
        description.trim(),
      if (photoUrls.isNotEmpty)
        'Attached photos:\n${photoUrls.map((u) => u.trim()).where((u) => u.isNotEmpty).join('\n')}',
    ].where((part) => part.isNotEmpty).join('\n\n').trim();

    try {
      final response = await _dio.post<Object?>(
        '/technicians/${Uri.encodeComponent(technicianId)}/requests',
        data: <String, Object?>{
          'service_type': serviceType.trim(),
          'county': county.trim(),
          'town': town.trim(),
          if (combinedDescription.isNotEmpty)
            'description': combinedDescription,
          'latitude': ?latitude,
          'longitude': ?longitude,
          'budget': ?budget,
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! Map || data['id'] is! String) {
        throw const JobRequestFailure(JobRequestFailureKind.unavailable);
      }
      return CreatedJobRequest(
        id: data['id'] as String,
        status: data['status'] is String ? data['status'] as String : 'open',
      );
    } on DioException catch (error) {
      throw JobRequestFailure.fromDio(error);
    }
  }

  /// Uses the idempotent internet-installation route. Reusing the same key on a
  /// retry prevents a double request after a connection interruption.
  Future<CreatedJobRequest> createInstallation({
    required String county,
    required String town,
    required String serviceType,
    required String idempotencyKey,
    String? village,
    String? building,
    String? landmark,
    double? latitude,
    double? longitude,
    String? targetIspId,
    String? description,
    double? budget,
    int? speedMbps,
    List<String> photoUrls = const [],
  }) async {
    final combinedDescription = [
      if (description != null && description.trim().isNotEmpty)
        description.trim(),
      if (photoUrls.isNotEmpty)
        'Attached photos:\n${photoUrls.map((u) => u.trim()).where((u) => u.isNotEmpty).join('\n')}',
    ].where((part) => part.isNotEmpty).join('\n\n').trim();

    final cleanTargetIspId = targetIspId?.trim();
    try {
      final response = await _dio.post<Object?>(
        '/installations',
        data: <String, Object?>{
          'mode': (cleanTargetIspId == null || cleanTargetIspId.isEmpty)
              ? 'broadcast'
              : 'direct',
          if (cleanTargetIspId != null && cleanTargetIspId.isNotEmpty)
            'target_isp_id': cleanTargetIspId,
          'county': county.trim(),
          'town': town.trim(),
          if (village != null && village.trim().isNotEmpty)
            'village': village.trim(),
          if (building != null && building.trim().isNotEmpty)
            'building': building.trim(),
          if (landmark != null && landmark.trim().isNotEmpty)
            'landmark': landmark.trim(),
          'latitude': ?latitude,
          'longitude': ?longitude,
          'service_type': serviceType.trim(),
          'speed_mbps': ?speedMbps,
          if (combinedDescription.isNotEmpty)
            'description': combinedDescription,
          'budget': ?budget,
        },
        options: Options(headers: {'Idempotency-Key': idempotencyKey}),
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! Map || data['id'] is! String) {
        throw const JobRequestFailure(JobRequestFailureKind.unavailable);
      }
      return CreatedJobRequest(
        id: data['id'] as String,
        status: data['status'] is String ? data['status'] as String : 'open',
      );
    } on DioException catch (error) {
      throw JobRequestFailure.fromDio(error);
    }
  }
}
