import 'package:dio/dio.dart';

class EscrowPaymentInfo {
  const EscrowPaymentInfo({
    required this.id,
    required this.jobId,
    required this.payerId,
    required this.amount,
    required this.currency,
    required this.status,
    required this.provider,
    this.releasedAt,
    this.createdAt,
  });

  final String id;
  final String jobId;
  final String payerId;
  final double amount;
  final String currency;
  final String status;
  final String provider;
  final DateTime? releasedAt;
  final DateTime? createdAt;

  factory EscrowPaymentInfo.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    double number(String key) =>
        json[key] is num ? (json[key] as num).toDouble() : 0.0;
    final rawReleasedAt = json['released_at'];
    final rawCreatedAt = json['created_at'];

    return EscrowPaymentInfo(
      id: text('id').isNotEmpty ? text('id') : text('escrow_id'),
      jobId: text('job_id'),
      payerId: text('payer_id'),
      amount: number('amount'),
      currency: text('currency').isEmpty ? 'KES' : text('currency'),
      status: text('status').toLowerCase(),
      provider: text('provider'),
      releasedAt: rawReleasedAt is String
          ? DateTime.tryParse(rawReleasedAt)
          : null,
      createdAt: rawCreatedAt is String
          ? DateTime.tryParse(rawCreatedAt)
          : null,
    );
  }

  bool get isHeld => status == 'held' || status == 'active';
  bool get isReleased => status == 'released' || status == 'confirmed';
  bool get isPending => status == 'pending' || status == 'initiated';
}

class EscrowUnavailable implements Exception {
  const EscrowUnavailable([
    this.message = 'Escrow service is temporarily unavailable.',
  ]);
  final String message;
}

class EscrowRepository {
  const EscrowRepository(this._dio);

  final Dio _dio;

  Future<EscrowPaymentInfo?> getEscrow(String jobId) async {
    try {
      final response = await _dio.get<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/escrow',
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! Map) return null;
      return EscrowPaymentInfo.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) return null;
      throw const EscrowUnavailable();
    }
  }

  Future<void> initiatePayment({
    required String jobId,
    required String phone,
    required double amount,
    String provider = 'mpesa',
  }) async {
    try {
      await _dio.post<Object?>(
        '/jobs/${Uri.encodeComponent(jobId)}/payments',
        data: {
          'provider': provider,
          'phone': phone,
          'amount': amount,
          'idempotency_key':
              'pay_${jobId}_${DateTime.now().millisecondsSinceEpoch}',
        },
      );
    } on DioException catch (error) {
      final message = error.response?.data is Map
          ? (error.response!.data as Map)['error']?.toString()
          : null;
      throw EscrowUnavailable(message ?? 'Could not initiate payment.');
    }
  }

  Future<void> releaseEscrow(String escrowId, {String? milestoneId}) async {
    try {
      await _dio.post<Object?>(
        '/escrows/${Uri.encodeComponent(escrowId)}/release',
        data: {'milestone_id': ?milestoneId},
      );
    } on DioException catch (error) {
      final message = error.response?.data is Map
          ? (error.response!.data as Map)['error']?.toString()
          : null;
      throw EscrowUnavailable(message ?? 'Could not release escrow funds.');
    }
  }
}
