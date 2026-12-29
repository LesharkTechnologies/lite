import 'package:dio/dio.dart';

import 'technician_card.dart';

class TechnicianDirectoryRepository {
  TechnicianDirectoryRepository(this._dio);

  final Dio _dio;

  Future<List<TechnicianDirectoryCard>> load({
    String? county,
    String? town,
    String? skill,
    int limit = 20,
  }) async {
    final response = await _dio.get<Object?>(
      '/cards/technicians',
      queryParameters: {
        'limit': limit.clamp(1, 100),
        if (county != null && county.trim().isNotEmpty) 'county': county.trim(),
        if (town != null && town.trim().isNotEmpty) 'town': town.trim(),
        if (skill != null && skill.trim().isNotEmpty) 'skill': skill.trim(),
      },
    );
    final envelope = response.data;
    final data = envelope is Map ? envelope['data'] : null;
    if (data is! List) throw const TechnicianDirectoryUnavailable();
    return data
        .whereType<Map>()
        .map(
          (item) =>
              TechnicianDirectoryCard.fromJson(Map<String, dynamic>.from(item)),
        )
        .where((card) => card.id.isNotEmpty)
        .toList(growable: false);
  }

  Future<TechnicianDirectoryCard?> getById(String id) async {
    TechnicianDirectoryCard? base;
    try {
      final list = await load(limit: 100);
      for (final card in list) {
        if (card.id == id || (card.userId.isNotEmpty && card.userId == id)) {
          base = card;
          break;
        }
      }
    } catch (_) {}

    try {
      final response = await _dio.get<Object?>(
        '/technicians/${Uri.encodeComponent(id)}/profile',
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is Map) {
        final raw = Map<String, dynamic>.from(data);
        final prof = raw['profile'] is Map
            ? Map<String, dynamic>.from(raw['profile'] as Map)
            : const <String, dynamic>{};
        final worksWithRaw = raw['works_with'];
        final companies = <String>[
          if (worksWithRaw is List)
            for (final c in worksWithRaw.whereType<Map>())
              if (c['company_name'] is String &&
                  (c['company_name'] as String).trim().isNotEmpty)
                (c['company_name'] as String).trim(),
        ];

        final skillsRaw = prof['skills'];
        final skills = skillsRaw is List
            ? skillsRaw.whereType<String>().toList(growable: false)
            : (base?.skills ?? const <String>[]);

        String text(Map<String, dynamic> m, String k) =>
            m[k] is String ? (m[k] as String).trim() : '';

        final rawUsername = text(raw, 'username').replaceFirst('@', '').trim();
        final baseHandle = (base?.name ?? '').trim();
        final name = rawUsername.isNotEmpty
            ? '@$rawUsername'
            : (baseHandle.startsWith('@')
                  ? baseHandle
                  : (text(raw, 'display_name').isNotEmpty
                        ? text(raw, 'display_name')
                        : (text(raw, 'name').isNotEmpty
                              ? text(raw, 'name')
                              : (baseHandle.isNotEmpty
                                    ? baseHandle
                                    : 'Technician'))));

        return TechnicianDirectoryCard(
          id: base?.id ?? id,
          userId: base?.userId.isNotEmpty == true ? base!.userId : id,
          name: name,
          imageUrl: text(raw, 'avatar_url').isNotEmpty
              ? text(raw, 'avatar_url')
              : base?.imageUrl,
          rating: raw['rating'] is num
              ? (raw['rating'] as num).toDouble()
              : (base?.rating ?? 0),
          reviewCount: raw['review_count'] is num
              ? (raw['review_count'] as num).toInt()
              : (base?.reviewCount ?? 0),
          jobsDone: base?.jobsDone ?? 0,
          experienceYears: prof['experience_years'] is num
              ? (prof['experience_years'] as num).toInt()
              : (base?.experienceYears ?? 0),
          bio: text(prof, 'bio').isNotEmpty
              ? text(prof, 'bio')
              : (base?.bio ?? ''),
          pricePerHour: prof['price_per_hour'] is num
              ? (prof['price_per_hour'] as num).toDouble()
              : (base?.pricePerHour ?? 0),
          skills: skills,
          county: text(prof, 'county').isNotEmpty
              ? text(prof, 'county')
              : (base?.county ?? ''),
          town: text(prof, 'town').isNotEmpty
              ? text(prof, 'town')
              : (base?.town ?? ''),
          available: prof['is_available'] is bool
              ? prof['is_available'] as bool
              : (base?.available ?? false),
          identityStatus: text(raw, 'identity_status').isNotEmpty
              ? text(raw, 'identity_status')
              : (base?.identityStatus ?? ''),
          badgeLabel: base?.badgeLabel ?? '',
          ispName: text(raw, 'isp_name').isNotEmpty
              ? text(raw, 'isp_name')
              : (base?.ispName ?? ''),
          profilePath: text(raw, 'profile_path').isNotEmpty
              ? text(raw, 'profile_path')
              : (base?.profilePath ?? ''),
          profileUrl: text(raw, 'profile_url').isNotEmpty
              ? text(raw, 'profile_url')
              : (base?.profileUrl ?? ''),
          worksWith: companies,
        );
      }
    } catch (_) {}

    return base;
  }

  Future<List<TechnicianDirectoryCard>> search(
    String query, {
    String? county,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        '/search/technicians',
        queryParameters: {
          'q': query.trim(),
          'page_size': 20,
          'active': true,
          if (county != null && county.trim().isNotEmpty)
            'county': county.trim(),
        },
      );
      final envelope = response.data;
      final result = envelope is Map ? envelope['data'] : null;
      final items = result is Map ? result['items'] : null;
      if (items is! List) throw const TechnicianDirectoryUnavailable();
      return items
          .whereType<Map>()
          .map(
            (item) => TechnicianDirectoryCard.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .where((card) => card.id.isNotEmpty)
          .toList(growable: false);
    } on DioException {
      throw const TechnicianDirectoryUnavailable();
    }
  }
}

class TechnicianDirectoryUnavailable implements Exception {
  const TechnicianDirectoryUnavailable();
}
