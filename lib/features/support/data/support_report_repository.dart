import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_providers.dart';

class SupportReportFailure implements Exception {
  const SupportReportFailure(this.message);
  final String message;
}

class SupportReportRepository {
  const SupportReportRepository(this._dio);
  final Dio _dio;

  Future<void> create({
    required String type,
    required String title,
    required String description,
    String targetUserId = '',
    String targetPhone = '',
    List<String> evidenceUrls = const [],
    Map<String, dynamic> appContext = const {},
  }) async {
    try {
      await _dio.post<Object?>(
        '/support-reports',
        data: {
          'type': type,
          'title': title.trim(),
          'description': description.trim(),
          if (targetUserId.trim().isNotEmpty)
            'target_user_id': targetUserId.trim(),
          if (targetPhone.trim().isNotEmpty) 'target_phone': targetPhone.trim(),
          'evidence_urls': evidenceUrls,
          'app_context': appContext,
        },
      );
    } on DioException catch (error) {
      final raw = error.response?.data;
      final message = raw is Map ? raw['message']?.toString() : null;
      throw SupportReportFailure(message ?? 'Could not submit the report.');
    }
  }

  Future<List<Map<String, dynamic>>> mine() => _list('/my/support-reports');

  Future<List<Map<String, dynamic>>> adminList({
    String status = '',
    String type = '',
    String query = '',
  }) => _list(
    '/admin/support-reports',
    query: {'status': status, 'type': type, 'q': query},
  );

  Future<void> adminUpdate(
    String id, {
    required String status,
    required String action,
    required String priority,
    required String note,
  }) async {
    try {
      await _dio.patch<Object?>(
        '/admin/support-reports/${Uri.encodeComponent(id)}',
        data: {
          'status': status,
          'action': action,
          'priority': priority,
          'note': note.trim(),
        },
      );
    } on DioException {
      throw const SupportReportFailure('Could not update the report.');
    }
  }

  Future<List<Map<String, dynamic>>> _list(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final response = await _dio.get<Object?>(path, queryParameters: query);
      final raw = response.data;
      final data = raw is Map ? raw['data'] : null;
      if (data is! List) return const [];
      return data
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
    } on DioException {
      throw const SupportReportFailure('Could not load reports.');
    }
  }
}

final supportReportRepositoryProvider = Provider<SupportReportRepository>(
  (ref) => SupportReportRepository(ref.watch(safeDioProvider)),
);

final mySupportReportsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>(
      (ref) => ref.watch(supportReportRepositoryProvider).mine(),
    );

final adminSupportReportsProvider = FutureProvider.autoDispose
    .family<
      List<Map<String, dynamic>>,
      ({String status, String type, String query})
    >(
      (ref, filter) => ref
          .watch(supportReportRepositoryProvider)
          .adminList(
            status: filter.status,
            type: filter.type,
            query: filter.query,
          ),
    );
