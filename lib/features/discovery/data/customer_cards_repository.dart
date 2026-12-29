import 'package:dio/dio.dart';

import 'customer_with_jobs_card.dart';

class PublicCustomerCardsRepository {
  PublicCustomerCardsRepository(this._dio);

  final Dio _dio;

  Future<List<CustomerWithJobsCard>> load({
    String? county,
    int limit = 20,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        '/cards/customers-with-jobs',
        queryParameters: {
          'limit': limit.clamp(1, 100),
          if (county != null && county.trim().isNotEmpty)
            'county': county.trim(),
        },
      );
      final envelope = response.data;
      final data = envelope is Map ? envelope['data'] : null;
      if (data is! List) throw const PublicCustomerCardsUnavailable();
      return data
          .whereType<Map>()
          .map(
            (item) => CustomerWithJobsCard.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .where(
            (item) =>
                item.customerId.isNotEmpty && item.activeJobsCount > 0,
          )
          .toList(growable: false);
    } on DioException {
      throw const PublicCustomerCardsUnavailable();
    }
  }
}

class PublicCustomerCardsUnavailable implements Exception {
  const PublicCustomerCardsUnavailable();
}
