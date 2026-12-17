import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_providers.dart';

class SubscriptionItem {
  const SubscriptionItem({
    required this.id,
    required this.packageId,
    required this.packageName,
    required this.ispName,
    required this.status,
    required this.autoRenew,
    required this.monthlyPrice,
    required this.currency,
    required this.usageGb,
    required this.expiresAt,
    this.ispId = '',
    this.speedMbps = 0,
  });

  final String id;
  final String packageId;
  final String packageName;
  final String ispName;
  final String ispId;
  final double speedMbps;
  final String status;
  final bool autoRenew;
  final num monthlyPrice;
  final String currency;
  final double usageGb;
  final String expiresAt;

  factory SubscriptionItem.fromJson(Map<String, dynamic> json) {
    final price = json['monthly_price'] ?? json['price'] ?? 0;
    final usage = json['usage_gb'] ?? json['data_used_gb'] ?? 0;
    final rawSpeed = json['speed_value'] ?? json['speed_mbps'];
    final speedUnit = (json['speed_unit'] ?? '').toString().toLowerCase();
    var speedMbps = rawSpeed is num
        ? rawSpeed.toDouble()
        : double.tryParse(rawSpeed?.toString() ?? '') ?? 0;
    if (speedUnit.contains('gbps')) speedMbps *= 1000;
    if (speedUnit.contains('kbps')) speedMbps /= 1000;
    return SubscriptionItem(
      id: (json['id'] ?? '').toString(),
      packageId: (json['package_id'] ?? '').toString(),
      packageName:
          (json['package_name'] ?? json['plan_name'] ?? 'Internet Plan')
              .toString(),
      ispName: (json['isp_name'] ?? json['provider_name'] ?? 'ISP').toString(),
      ispId: (json['isp_id'] ?? json['provider_id'] ?? '').toString(),
      speedMbps: speedMbps,
      status: (json['status'] ?? 'active').toString(),
      autoRenew: json['auto_renew'] == true,
      monthlyPrice: price is num ? price : num.tryParse(price.toString()) ?? 0,
      currency: (json['currency'] ?? 'KES').toString(),
      usageGb: usage is num
          ? usage.toDouble()
          : double.tryParse(usage.toString()) ?? 0,
      expiresAt: (json['expires_at'] ?? json['next_billing_date'] ?? '')
          .toString(),
    );
  }
}

class SubscriptionsRepository {
  SubscriptionsRepository(this._dio);

  final Dio _dio;

  Future<String> reservePackage(String packageId) async {
    final res = await _dio.post<Object?>(
      '/package-reservations',
      data: {'package_id': packageId},
    );
    final raw = res.data;
    if (raw is Map) {
      final data = raw['data'] is Map ? raw['data'] as Map : raw;
      return (data['id'] ?? data['reservation_id'] ?? '').toString();
    }
    return '';
  }

  Future<void> subscribeReservation(String reservationId) async {
    await _dio.post<Object?>('/package-reservations/$reservationId/subscribe');
  }

  Future<List<SubscriptionItem>> mySubscriptions() async {
    final res = await _dio.get<Object?>('/my/subscriptions');
    return _unwrapList(res.data).map(SubscriptionItem.fromJson).toList();
  }

  Future<void> updateSubscription(String id, {String? status}) async {
    await _dio.put<Object?>('/subscriptions/$id', data: {'status': ?status});
  }

  Future<void> setAutoRenew(String id, bool autoRenew) async {
    await _dio.patch<Object?>(
      '/subscriptions/$id/auto-renew',
      data: {'auto_renew': autoRenew},
    );
  }

  Future<void> recordUsage(String id, double usageGb) async {
    await _dio.post<Object?>(
      '/subscriptions/$id/usage',
      data: {'usage_gb': usageGb},
    );
  }
}

final subscriptionsRepositoryProvider = Provider<SubscriptionsRepository>((
  ref,
) {
  return SubscriptionsRepository(ref.watch(safeDioProvider));
});

final mySubscriptionsProvider =
    FutureProvider.autoDispose<List<SubscriptionItem>>((ref) {
      return ref.watch(subscriptionsRepositoryProvider).mySubscriptions();
    });

List<Map<String, dynamic>> _unwrapList(Object? raw) {
  if (raw is List) {
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
  if (raw is Map) {
    final inner = raw['data'] ?? raw['items'] ?? raw['subscriptions'];
    if (inner is List) {
      return inner
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
  }
  return const [];
}
