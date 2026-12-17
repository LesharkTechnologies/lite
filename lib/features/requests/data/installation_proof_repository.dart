import 'package:dio/dio.dart';

class InstallationProof {
  const InstallationProof({
    required this.id,
    required this.requestId,
    required this.technicianId,
    required this.deviceSerial,
    required this.photoUrls,
    required this.checklist,
    this.speedMbps,
    this.checkInAt,
  });

  final String id;
  final String requestId;
  final String technicianId;
  final String deviceSerial;
  final List<String> photoUrls;
  final List<String> checklist;
  final double? speedMbps;
  final DateTime? checkInAt;

  factory InstallationProof.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    double? number(String key) =>
        json[key] is num ? (json[key] as num).toDouble() : null;

    final rawPhotos = json['photo_urls'];
    final photos = rawPhotos is List
        ? rawPhotos.whereType<String>().where((s) => s.isNotEmpty).toList()
        : <String>[];

    final rawChecklist = json['checklist'];
    final checklist = rawChecklist is List
        ? rawChecklist.whereType<String>().where((s) => s.isNotEmpty).toList()
        : <String>[];

    final rawCheckIn = json['check_in_at'];

    return InstallationProof(
      id: text('id'),
      requestId: text('request_id'),
      technicianId: text('technician_id'),
      deviceSerial: text('device_serial'),
      photoUrls: photos,
      checklist: checklist,
      speedMbps: number('speed_mbps'),
      checkInAt: rawCheckIn is String ? DateTime.tryParse(rawCheckIn) : null,
    );
  }
}

class InstallationProofUnavailable implements Exception {
  const InstallationProofUnavailable([
    this.message = 'Installation proof service unavailable.',
  ]);
  final String message;
}

class InstallationProofRepository {
  const InstallationProofRepository(this._dio);

  final Dio _dio;

  Future<InstallationProof?> getProof(String jobId) async {
    try {
      final response = await _dio.get<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/installation-proof',
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! Map) return null;
      return InstallationProof.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) return null;
      throw const InstallationProofUnavailable();
    }
  }

  Future<InstallationProof> submitProof({
    required String jobId,
    required String deviceSerial,
    required List<String> photoUrls,
    required List<String> checklist,
    double? speedMbps,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/installation-proof',
        data: {
          'device_serial': deviceSerial,
          'photo_urls': photoUrls,
          'checklist': checklist,
          'speed_mbps': ?speedMbps,
        },
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! Map) {
        throw const InstallationProofUnavailable('Malformed response');
      }
      return InstallationProof.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      final message = error.response?.data is Map
          ? (error.response!.data as Map)['error']?.toString()
          : null;
      throw InstallationProofUnavailable(
        message ?? 'Failed to submit installation proof.',
      );
    }
  }

  Future<void> confirmInstallation(String jobId) async {
    try {
      await _dio.post<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/installation-confirm',
      );
    } on DioException catch (error) {
      final message = error.response?.data is Map
          ? (error.response!.data as Map)['error']?.toString()
          : null;
      throw InstallationProofUnavailable(
        message ?? 'Could not confirm installation.',
      );
    }
  }
}
