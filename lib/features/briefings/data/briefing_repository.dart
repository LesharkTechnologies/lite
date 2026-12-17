import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_providers.dart';

class IspBriefing {
  const IspBriefing({
    required this.id,
    required this.title,
    required this.subject,
    required this.body,
    required this.firstParagraph,
    required this.status,
    required this.submitterName,
    required this.submitterPhone,
    required this.adminNote,
    this.publishedAt,
    this.createdAt,
  });

  final String id;
  final String title;
  final String subject;
  final String body;
  final String firstParagraph;
  final String status;
  final String submitterName;
  final String submitterPhone;
  final String adminNote;
  final DateTime? publishedAt;
  final DateTime? createdAt;

  DateTime? get displayDate => publishedAt ?? createdAt;

  factory IspBriefing.fromJson(Map<String, dynamic> json) {
    final body = (json['body'] ?? '').toString().trim();
    final first = (json['first_paragraph'] ?? '').toString().trim();
    return IspBriefing(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      subject: (json['subject'] ?? '').toString(),
      body: body,
      firstParagraph: first.isNotEmpty
          ? first
          : body.split(RegExp(r'\r?\n\r?\n')).first.trim(),
      status: (json['status'] ?? 'pending').toString(),
      submitterName: (json['submitter_name'] ?? '').toString(),
      submitterPhone: (json['submitter_phone'] ?? '').toString(),
      adminNote: (json['admin_note'] ?? '').toString(),
      publishedAt: DateTime.tryParse((json['published_at'] ?? '').toString()),
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()),
    );
  }
}

class BriefingRepository {
  BriefingRepository(this._dio);

  final Dio _dio;

  Future<List<IspBriefing>> listPublic({String query = ''}) async {
    final res = await _dio.get<Object?>(
      '/briefings',
      queryParameters: {
        if (query.trim().isNotEmpty) 'q': query.trim(),
      },
    );
    return _unwrapList(res.data).map(IspBriefing.fromJson).toList();
  }

  Future<IspBriefing> getById(String id) async {
    final res = await _dio.get<Object?>(
      '/briefings/${Uri.encodeComponent(id.trim())}',
    );
    return IspBriefing.fromJson(_unwrapMap(res.data));
  }

  Future<List<IspBriefing>> listMine() async {
    final res = await _dio.get<Object?>('/my/briefings');
    return _unwrapList(res.data).map(IspBriefing.fromJson).toList();
  }

  Future<IspBriefing> submit({
    required String title,
    required String subject,
    required String body,
  }) async {
    final res = await _dio.post<Object?>(
      '/briefings',
      data: {
        'title': title.trim(),
        'subject': subject.trim(),
        'body': body.trim(),
      },
    );
    return IspBriefing.fromJson(_unwrapMap(res.data));
  }
}

final briefingRepositoryProvider = Provider<BriefingRepository>(
  (ref) => BriefingRepository(ref.watch(safeDioProvider)),
);

final publicBriefingsProvider = FutureProvider.autoDispose
    .family<List<IspBriefing>, String>(
      (ref, query) =>
          ref.watch(briefingRepositoryProvider).listPublic(query: query),
    );

final briefingDetailProvider = FutureProvider.autoDispose
    .family<IspBriefing, String>(
      (ref, id) => ref.watch(briefingRepositoryProvider).getById(id),
    );

final myBriefingsProvider = FutureProvider.autoDispose<List<IspBriefing>>(
  (ref) => ref.watch(briefingRepositoryProvider).listMine(),
);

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
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
  if (raw is Map) {
    Object? inner = raw['data'] ?? raw['items'];
    if (inner is Map) {
      inner = inner['items'];
    }
    if (inner is List) {
      return inner
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
  }
  return const [];
}
