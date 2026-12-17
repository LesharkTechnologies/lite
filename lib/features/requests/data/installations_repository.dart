import 'package:dio/dio.dart';

class CustomerInstallation {
  const CustomerInstallation({
    required this.id,
    required this.serviceType,
    required this.description,
    required this.status,
    required this.budget,
    required this.ispId,
    required this.technicianId,
    required this.preferredDate,
    required this.createdAt,
    this.county = '',
    this.town = '',
  });

  final String id;
  final String serviceType;
  final String description;
  final String status;
  final double budget;
  final String ispId;
  final String technicianId;
  final DateTime? preferredDate;
  final DateTime? createdAt;
  final String county;
  final String town;

  factory CustomerInstallation.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    double amount(String key) =>
        json[key] is num ? (json[key] as num).toDouble() : 0;
    DateTime? date(String key) =>
        json[key] is String ? DateTime.tryParse(json[key] as String) : null;

    return CustomerInstallation(
      id: text('id'),
      serviceType: text('service_type').isEmpty
          ? 'Internet installation'
          : text('service_type'),
      description: text('description'),
      status: text('status').toLowerCase(),
      budget: amount('budget'),
      ispId: text('isp_id'),
      technicianId: text('technician_id'),
      preferredDate: date('preferred_date'),
      createdAt: date('created_at'),
      county: text('county'),
      town: text('town'),
    );
  }

  bool get isDirectRequest => ispId.isNotEmpty || technicianId.isNotEmpty;

  bool get isCancelled => status == 'cancelled' || status == 'canceled';

  String get statusLabel {
    if (isCancelled) {
      return isDirectRequest ? 'Direct Request · Cancelled' : 'Cancelled';
    }
    return switch (status) {
      'open' => 'Request received',
      'assigned' => 'Provider selected',
      'scheduled' => 'Installation scheduled',
      'accepted' => 'Ready to get started',
      'in_progress' => 'Installation in progress',
      'completed' => 'Connected',
      'unavailable' => 'Unavailable in this area',
      'lost' => 'Closed',
      _ => 'Installation update',
    };
  }
}

class InstallationsUnavailable implements Exception {
  const InstallationsUnavailable();
}

class InstallationsRepository {
  InstallationsRepository(this._dio);

  final Dio _dio;

  Future<List<CustomerInstallation>> loadMine() async {
    try {
      final response = await _dio.get<Object?>('/my/installations');
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! List) throw const InstallationsUnavailable();
      return data
          .whereType<Map>()
          .map(
            (item) =>
                CustomerInstallation.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((item) => item.id.isNotEmpty)
          .toList(growable: false);
    } on DioException {
      throw const InstallationsUnavailable();
    }
  }

  Future<void> cancelInstallation(String installationId) async {
    try {
      await _dio.post<Object?>(
        '/my/jobs/${Uri.encodeComponent(installationId)}/terminate',
        data: {'reason': 'Customer cancelled installation request'},
      );
    } on DioException {
      throw const InstallationsUnavailable();
    }
  }
}
