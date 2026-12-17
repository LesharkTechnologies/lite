import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/features/billing/billing_repository.dart';

class BillingAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final Object data = options.path.endsWith('/pricing')
        ? [
            {
              'service_type': 'hotspot',
              'currency': 'KES',
              'amount': null,
              'available': true,
              'setup_fee': 500,
              'subscriber_limit': 100,
              'extra_subscriber_cost': 10,
              'transaction_fee_percent': 1.5,
            },
          ]
        : options.path.endsWith('/reviews')
        ? {
            'items': [
              {
                'reviewer_name': 'Jane',
                'average_score': 4.5,
                'comment': 'Helpful support',
              },
            ],
            'total': 1,
          }
        : options.path == '/billing-systems'
        ? {
            'items': [
              {'id': 'billing-1', 'name': 'Clear Billing'},
            ],
            'total': 21,
          }
        : {
            'id': 'billing-1',
            'name': 'Clear Billing',
            'support_phone': '+254712345678',
          };
    return ResponseBody.fromString(
      jsonEncode({'success': true, 'data': data}),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('billing directory uses live endpoint shapes and pagination', () async {
    final adapter = BillingAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
      ..httpClientAdapter = adapter;
    final repo = BillingRepository(dio);
    final page = await repo.list(query: 'Clear', offset: 20);
    expect(page.total, 21);
    expect(page.items.single.name, 'Clear Billing');
    expect(adapter.requests.first.queryParameters['offset'], 20);
    expect(adapter.requests.first.queryParameters['q'], 'Clear');
    final system = await repo.get('billing-1');
    expect(system.phone, '+254712345678');
    final prices = await repo.pricing('billing-1');
    expect(
      prices.single.amount,
      isNull,
    ); // unpublished is not displayed as free
    expect(prices.single.setupFee, 500);
    expect(prices.single.transactionFeePercent, 1.5);
    final reviews = await repo.reviews('billing-1');
    expect(reviews.single.name, 'Jane');
    expect(reviews.single.rating, 4.5);
    expect(adapter.requests.map((r) => r.path), [
      '/billing-systems',
      '/billing-systems/billing-1',
      '/billing-systems/billing-1/pricing',
      '/billing-systems/billing-1/reviews',
    ]);
  });
}
