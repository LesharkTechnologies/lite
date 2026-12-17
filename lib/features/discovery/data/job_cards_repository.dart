import 'package:dio/dio.dart';

import 'job_card.dart';

class PublicJobCardsRepository {
  PublicJobCardsRepository(this._dio);

  final Dio _dio;

  Future<List<PublicJobCard>> load({String? county, int limit = 20}) async {
    try {
      final response = await _dio.get<Object?>(
        '/cards/jobs',
        queryParameters: {
          'limit': limit.clamp(1, 100),
          if (county != null && county.trim().isNotEmpty)
            'county': county.trim(),
        },
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! List) throw const PublicJobCardsUnavailable();
      return data
          .whereType<Map>()
          .map(
            (item) => PublicJobCard.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((item) =>
              item.id.isNotEmpty &&
              item.status == 'open' &&
              item.status.toLowerCase() != 'completed')
          .toList(growable: false);
    } on DioException {
      throw const PublicJobCardsUnavailable();
    }
  }
}

class PublicJobCardsUnavailable implements Exception {
  const PublicJobCardsUnavailable();
}
