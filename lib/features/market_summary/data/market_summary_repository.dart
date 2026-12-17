import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_providers.dart';
import 'market_summary.dart';

typedef MarketSummaryQuery = ({String? county, String service, String period});

class MarketSummaryRepository {
  const MarketSummaryRepository(this._dio);

  final Dio _dio;

  Future<MarketSummary> load(MarketSummaryQuery query) async {
    final response = await _dio.get<Object?>(
      '/market-summary',
      queryParameters: {
        if (query.county != null && query.county!.isNotEmpty)
          'county': query.county,
        if (query.service.isNotEmpty) 'service_type': query.service,
        'period': query.period,
      },
    );
    final raw = response.data;
    if (raw is Map) {
      final data = raw['data'] ?? raw;
      if (data is Map) {
        return MarketSummary.fromJson(Map<String, dynamic>.from(data));
      }
    }
    throw const FormatException('Invalid market summary response');
  }
}

final marketSummaryRepositoryProvider = Provider<MarketSummaryRepository>((
  ref,
) {
  return MarketSummaryRepository(ref.watch(safeDioProvider));
});

final marketSummaryProvider = FutureProvider.autoDispose
    .family<MarketSummary, MarketSummaryQuery>((ref, query) {
      return ref.watch(marketSummaryRepositoryProvider).load(query);
    });
