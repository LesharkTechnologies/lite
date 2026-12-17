import 'package:dio/dio.dart';

class JobPairingSession {
  const JobPairingSession({
    required this.jobId,
    required this.pairingId,
    required this.technicianId,
    required this.customerId,
    required this.amount,
    required this.currency,
    required this.verificationCode,
    required this.qrPayload,
    required this.deepLink,
    required this.expiresInSeconds,
    required this.status,
    this.escrowReleased = false,
  });

  final String jobId;
  final String pairingId;
  final String technicianId;
  final String customerId;
  final double amount;
  final String currency;
  final String verificationCode;
  final String qrPayload;
  final String deepLink;
  final int expiresInSeconds;
  final String status;
  final bool escrowReleased;

  factory JobPairingSession.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    double number(String key) =>
        json[key] is num ? (json[key] as num).toDouble() : 0.0;
    int integer(String key) =>
        json[key] is num ? (json[key] as num).toInt() : 0;
    bool boolean(String key) => json[key] is bool ? (json[key] as bool) : false;

    return JobPairingSession(
      jobId: text('job_id'),
      pairingId: text('pairing_id').isNotEmpty
          ? text('pairing_id')
          : text('id'),
      technicianId: text('technician_id'),
      customerId: text('customer_id'),
      amount: number('amount'),
      currency: text('currency').isEmpty ? 'KES' : text('currency'),
      verificationCode: text('verification_code'),
      qrPayload: text('qr_payload'),
      deepLink: text('deep_link'),
      expiresInSeconds: integer('expires_in_seconds'),
      status: text('status').toLowerCase(),
      escrowReleased: boolean('escrow_released'),
    );
  }

  bool get isConfirmed => status == 'confirmed';
}

class PairingConfirmationResult {
  const PairingConfirmationResult({
    required this.success,
    required this.status,
    required this.escrowReleased,
    required this.releasedAmount,
    this.message = '',
  });

  final bool success;
  final String status;
  final bool escrowReleased;
  final double releasedAmount;
  final String message;

  factory PairingConfirmationResult.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    double number(String key) =>
        json[key] is num ? (json[key] as num).toDouble() : 0.0;
    bool boolean(String key) => json[key] is bool ? (json[key] as bool) : false;

    return PairingConfirmationResult(
      success: boolean('success') || text('status') == 'confirmed',
      status: text('status'),
      escrowReleased: boolean('escrow_released'),
      releasedAmount: number('released_amount'),
      message: text('message'),
    );
  }
}

class JobPairingUnavailable implements Exception {
  const JobPairingUnavailable([
    this.message = 'Handover pairing is temporarily unavailable.',
  ]);
  final String message;
}

class JobPairingRepository {
  const JobPairingRepository(this._dio);

  final Dio _dio;

  Future<JobPairingSession> generatePairingQR({
    required String jobId,
    int expiresInSeconds = 600,
    double? amount,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/pairing-qr',
        data: {
          'expires_in_seconds': expiresInSeconds,
          if (amount != null && amount > 0) 'amount': amount,
        },
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! Map) throw const JobPairingUnavailable('Malformed response');
      return JobPairingSession.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      final message = error.response?.data is Map
          ? (error.response!.data as Map)['error']?.toString()
          : null;
      throw JobPairingUnavailable(message ?? 'Failed to generate handover QR.');
    }
  }

  Future<JobPairingSession?> getPairingStatus(String jobId) async {
    try {
      final response = await _dio.get<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/pairing-status',
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! Map) return null;
      return JobPairingSession.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) return null;
      throw const JobPairingUnavailable();
    }
  }

  Future<PairingConfirmationResult> confirmPairing({
    required String jobId,
    String? pairingId,
    String? verificationCode,
    int? rating,
    String? notes,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/confirm-pairing',
        data: {
          if (pairingId != null && pairingId.isNotEmpty)
            'pairing_id': pairingId,
          if (verificationCode != null && verificationCode.isNotEmpty)
            'verification_code': verificationCode,
          if (rating != null && rating > 0) 'rating': rating,
          if (notes != null && notes.isNotEmpty) 'notes': notes,
        },
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is Map) {
        return PairingConfirmationResult.fromJson(
          Map<String, dynamic>.from(data),
        );
      }
      return const PairingConfirmationResult(
        success: true,
        status: 'confirmed',
        escrowReleased: true,
        releasedAmount: 0,
      );
    } on DioException catch (error) {
      final message = error.response?.data is Map
          ? (error.response!.data as Map)['error']?.toString()
          : null;
      throw JobPairingUnavailable(
        message ?? 'Pairing verification failed. Check the code and try again.',
      );
    }
  }
}
