import 'package:dio/dio.dart';

class CustomerJobRequest {
  const CustomerJobRequest({
    required this.id,
    required this.serviceType,
    required this.county,
    required this.town,
    required this.village,
    required this.status,
    required this.budget,
    required this.createdAt,
    required this.mode,
    required this.description,
    required this.speedMbps,
    required this.photoUrls,
    this.latitude,
    this.longitude,
  });

  final String id;
  final String serviceType;
  final String county;
  final String town;
  final String village;
  final String status;
  final double budget;
  final DateTime? createdAt;
  final String mode;
  final String description;
  final int? speedMbps;
  final List<String> photoUrls;
  final double? latitude;
  final double? longitude;

  factory CustomerJobRequest.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    final rawBudget = json['budget'];
    final rawCreatedAt = json['created_at'];
    final rawSpeed = json['speed_mbps'];
    return CustomerJobRequest(
      id: text('id'),
      serviceType: text('service_type').isEmpty
          ? 'Installation request'
          : text('service_type'),
      county: text('county'),
      town: text('town'),
      village: text('village'),
      status: text('status').toLowerCase(),
      budget: rawBudget is num ? rawBudget.toDouble() : 0,
      createdAt: rawCreatedAt is String
          ? DateTime.tryParse(rawCreatedAt)
          : null,
      mode: text('mode'),
      description: text('description'),
      speedMbps: rawSpeed is num ? rawSpeed.toInt() : null,
      photoUrls: json['photo_urls'] is List
          ? (json['photo_urls'] as List).whereType<String>().toList(
              growable: false,
            )
          : const [],
      latitude: json['latitude'] is num
          ? (json['latitude'] as num).toDouble()
          : double.tryParse(json['latitude']?.toString() ?? ''),
      longitude: json['longitude'] is num
          ? (json['longitude'] as num).toDouble()
          : double.tryParse(json['longitude']?.toString() ?? ''),
    );
  }

  bool get isDirectRequest =>
      mode.toLowerCase().contains('direct') || mode.toLowerCase() == 'targeted';

  bool get isCancelled => status == 'cancelled' || status == 'canceled';

  String get statusLabel {
    if (isCancelled) {
      return isDirectRequest ? 'Direct Request · Cancelled' : 'Cancelled';
    }
    return switch (status) {
      'open' => 'Waiting for provider replies',
      'assigned' => 'Provider selected',
      'scheduled' => 'Installation scheduled',
      'accepted' => 'Ready to get started',
      'in_progress' => 'Installation in progress',
      'completed' => 'Installation complete',
      'unavailable' => 'No provider available',
      'lost' => 'Request closed',
      _ => 'Request update',
    };
  }
}

class CustomerRequestsUnavailable implements Exception {
  const CustomerRequestsUnavailable();
}

class CustomerRequestsRepository {
  CustomerRequestsRepository(this._dio);

  final Dio _dio;

  Future<List<CustomerJobRequest>> loadMine() async {
    try {
      final response = await _dio.get<Object?>('/my/jobs');
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! List) throw const CustomerRequestsUnavailable();
      return data
          .whereType<Map>()
          .map(
            (item) =>
                CustomerJobRequest.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((item) => item.id.isNotEmpty)
          .toList(growable: false);
    } on DioException {
      throw const CustomerRequestsUnavailable();
    }
  }

  Future<CustomerJobRequest?> findMine(String id) async {
    final jobs = await loadMine();
    for (final job in jobs) {
      if (job.id == id) return job;
    }
    return null;
  }

  Future<List<CustomerJobApplication>> loadApplications(String id) async {
    try {
      final response = await _dio.get<Object?>(
        '/my/jobs/${Uri.encodeComponent(id)}',
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! List) throw const CustomerRequestsUnavailable();
      return data
          .whereType<Map>()
          .map(
            (item) => CustomerJobApplication.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .where((item) => item.id.isNotEmpty)
          .toList(growable: false);
    } on DioException {
      throw const CustomerRequestsUnavailable();
    }
  }

  Future<void> assignApplication(String requestId, String applicationId) async {
    try {
      await _dio.put<Object?>(
        '/my/jobs/${Uri.encodeComponent(requestId)}',
        data: {'application_id': applicationId},
      );
    } on DioException catch (error) {
      if (error.response?.statusCode == 409) {
        throw const RequestAlreadyAssigned();
      }
      throw const CustomerRequestsUnavailable();
    }
  }

  Future<void> cancelJob(String requestId) async {
    try {
      await _dio.delete<Object?>('/my/jobs/${Uri.encodeComponent(requestId)}');
    } on DioException {
      throw const CustomerRequestsUnavailable();
    }
  }

  Future<void> terminateJob(String requestId, String reason) async {
    try {
      await _dio.post<Object?>(
        '/my/jobs/${Uri.encodeComponent(requestId)}/terminate',
        data: {
          'reason': reason,
          'ends_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
    } on DioException {
      throw const CustomerRequestsUnavailable();
    }
  }

  Future<void> requestQuotationPdf({
    required String requestId,
    required String providerId,
    String applicationId = '',
  }) async {
    try {
      await _dio.post<Object?>(
        '/my/jobs/${Uri.encodeComponent(requestId)}/request-quotation',
        data: {
          'provider_id': providerId,
          if (applicationId.isNotEmpty) 'application_id': applicationId,
        },
      );
    } on DioException {
      throw const CustomerRequestsUnavailable();
    }
  }
}

class CustomerJobApplication {
  const CustomerJobApplication({
    required this.id,
    this.applicantId = '',
    required this.applicantName,
    required this.applicantRole,
    required this.message,
    required this.proposedPrice,
    required this.rating,
    required this.status,
  });

  final String id;
  final String applicantId;
  final String applicantName;
  final String applicantRole;
  final String message;
  final double proposedPrice;
  final double rating;
  final String status;

  factory CustomerJobApplication.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    double number(String key) =>
        json[key] is num ? (json[key] as num).toDouble() : 0;
    return CustomerJobApplication(
      id: text('id'),
      applicantId: text('applicant_id'),
      applicantName: text('applicant_name').isEmpty
          ? 'Provider'
          : text('applicant_name'),
      applicantRole: text('applicant_role'),
      message: text('message'),
      proposedPrice: number('proposed_price'),
      rating: number('rating'),
      status: text('status').toLowerCase(),
    );
  }
}

class RequestAlreadyAssigned implements Exception {
  const RequestAlreadyAssigned();
}
