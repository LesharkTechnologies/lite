import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_providers.dart';

class WarrantyClaimItem {
  const WarrantyClaimItem({
    required this.id,
    required this.jobId,
    required this.description,
    required this.status,
    required this.note,
    required this.createdAt,
  });

  final String id;
  final String jobId;
  final String description;
  final String status;
  final String note;
  final String createdAt;

  factory WarrantyClaimItem.fromJson(Map<String, dynamic> json) {
    return WarrantyClaimItem(
      id: (json['id'] ?? '').toString(),
      jobId: (json['job_id'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      status: (json['status'] ?? 'open').toString(),
      note: (json['note'] ?? json['resolution_note'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }
}

class CustomerFlagItem {
  const CustomerFlagItem({
    required this.id,
    required this.category,
    required this.description,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String category;
  final String description;
  final String status;
  final String createdAt;

  factory CustomerFlagItem.fromJson(Map<String, dynamic> json) {
    return CustomerFlagItem(
      id: (json['id'] ?? '').toString(),
      category: (json['category'] ?? 'general').toString(),
      description: (json['description'] ?? '').toString(),
      status: (json['status'] ?? 'open').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }
}

class MatchItem {
  const MatchItem({
    required this.id,
    required this.jobId,
    required this.providerName,
    required this.status,
    required this.score,
    required this.summary,
  });

  final String id;
  final String jobId;
  final String providerName;
  final String status;
  final double score;
  final String summary;

  factory MatchItem.fromJson(Map<String, dynamic> json) {
    final s = json['score'] ?? json['match_score'] ?? 0;
    return MatchItem(
      id: (json['id'] ?? json['match_id'] ?? '').toString(),
      jobId: (json['job_id'] ?? json['request_id'] ?? '').toString(),
      providerName: (json['provider_name'] ??
              json['isp_name'] ??
              json['technician_name'] ??
              json['title'] ??
              'Matched Opportunity')
          .toString(),
      status: (json['status'] ?? 'pending').toString(),
      score: s is num ? s.toDouble() : double.tryParse(s.toString()) ?? 0,
      summary: (json['county'] ?? json['town'] ?? json['service_type'] ?? '')
          .toString(),
    );
  }
}

class SupportIssuesRepository {
  SupportIssuesRepository(this._dio);

  final Dio _dio;

  // Warranty claims
  Future<void> createWarrantyClaim({
    required String jobId,
    required String description,
  }) async {
    await _dio.post<Object?>(
      '/jobs/$jobId/warranty-claims',
      data: {'description': description},
    );
  }

  Future<List<WarrantyClaimItem>> listWarrantyClaims() async {
    final res = await _dio.get<Object?>('/warranty-claims');
    return _unwrapList(res.data).map(WarrantyClaimItem.fromJson).toList();
  }

  Future<void> resolveWarrantyClaim({
    required String claimId,
    required String status,
    String? note,
  }) async {
    await _dio.patch<Object?>(
      '/warranty-claims/$claimId',
      data: {
        'status': status,
        if (note != null && note.isNotEmpty) 'note': note,
      },
    );
  }

  // Job disputes
  Future<String> createDispute({
    required String jobId,
    required String reason,
    required String description,
  }) async {
    final res = await _dio.post<Object?>(
      '/jobs/$jobId/disputes',
      data: {'reason': reason, 'description': description},
    );
    final raw = res.data;
    if (raw is Map) {
      final data = raw['data'] is Map ? raw['data'] as Map : raw;
      return (data['id'] ?? '').toString();
    }
    return '';
  }

  Future<Map<String, dynamic>> getDispute(String id) async {
    final res = await _dio.get<Object?>('/disputes/$id');
    return _unwrapMap(res.data);
  }

  Future<void> commentDispute(String id, String body) async {
    await _dio.post<Object?>('/disputes/$id/comments', data: {'body': body});
  }

  Future<void> withdrawDispute(String id) async {
    await _dio.post<Object?>('/disputes/$id/withdraw');
  }

  // Customer flags
  Future<void> createFlag({
    required String reportedUserId,
    required String category,
    required String description,
  }) async {
    await _dio.post<Object?>(
      '/flags',
      data: {
        'reported_user_id': reportedUserId,
        'category': category,
        'description': description,
      },
    );
  }

  Future<List<CustomerFlagItem>> myFlags() async {
    final res = await _dio.get<Object?>('/my/flags');
    return _unwrapList(res.data).map(CustomerFlagItem.fromJson).toList();
  }

  Future<void> cancelFlag(String id) async {
    await _dio.post<Object?>('/flags/$id/cancel');
  }

  // Smart matching
  Future<List<MatchItem>> matchesForRequest(String requestId) async {
    final res = await _dio.get<Object?>('/matches/request/$requestId');
    return _unwrapList(res.data).map(MatchItem.fromJson).toList();
  }

  Future<List<MatchItem>> myMatches() async {
    final res = await _dio.get<Object?>('/my/matches');
    return _unwrapList(res.data).map(MatchItem.fromJson).toList();
  }

  Future<void> respondMatch(String matchId, {String action = 'accept'}) async {
    await _dio.post<Object?>(
      '/matches/$matchId/respond',
      data: {'action': action},
    );
  }

  Future<void> declineMatch(String matchId) async {
    await _dio.delete<Object?>('/matches/$matchId');
  }

  // Job live location & events
  Future<List<Map<String, dynamic>>> jobEvents(String jobId) async {
    final res = await _dio.get<Object?>('/jobs/$jobId/events');
    return _unwrapList(res.data);
  }

  Future<Map<String, dynamic>> getJobLocation(String jobId) async {
    final res = await _dio.get<Object?>('/jobs/$jobId/location');
    return _unwrapMap(res.data);
  }

  Future<void> updateJobLocation({
    required String jobId,
    required double lat,
    required double lng,
  }) async {
    await _dio.post<Object?>(
      '/jobs/$jobId/location',
      data: {'lat': lat, 'lng': lng},
    );
  }
}

final supportIssuesRepositoryProvider = Provider<SupportIssuesRepository>((
  ref,
) {
  return SupportIssuesRepository(ref.watch(safeDioProvider));
});

final warrantyClaimsProvider =
    FutureProvider.autoDispose<List<WarrantyClaimItem>>((ref) {
  return ref.watch(supportIssuesRepositoryProvider).listWarrantyClaims();
});

final myFlagsProvider = FutureProvider.autoDispose<List<CustomerFlagItem>>((
  ref,
) {
  return ref.watch(supportIssuesRepositoryProvider).myFlags();
});

final myMatchesProvider = FutureProvider.autoDispose<List<MatchItem>>((ref) {
  return ref.watch(supportIssuesRepositoryProvider).myMatches();
});

Map<String, dynamic> _unwrapMap(Object? raw) {
  if (raw is Map) {
    final data = raw['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    return Map<String, dynamic>.from(raw);
  }
  return const {};
}

List<Map<String, dynamic>> _unwrapList(Object? raw) {
  if (raw is List) {
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
  if (raw is Map) {
    final inner = raw['data'] ?? raw['items'] ?? raw['matches'] ?? raw['claims'];
    if (inner is List) {
      return inner
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
  }
  return const [];
}
