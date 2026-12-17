import '../../subscriptions/data/subscriptions_repository.dart';
import 'speed_test_repository.dart';

class SpeedPlanComparison {
  const SpeedPlanComparison({
    required this.providerName,
    required this.planName,
    required this.advertisedMbps,
    required this.latestDownloadMbps,
    required this.ratio,
    required this.belowPlan,
    required this.message,
  });

  final String providerName;
  final String planName;
  final double advertisedMbps;
  final double latestDownloadMbps;
  final double ratio;
  final bool belowPlan;
  final String message;

  String get comparePrompt =>
      'Your latest speed is below your advertised plan. Compare faster ISPs in your area.';
}

class SpeedIspSummary {
  const SpeedIspSummary({
    required this.ispName,
    required this.tests,
    required this.latest,
    required this.averageDownloadMbps,
    required this.averageUploadMbps,
    required this.bestDownloadMbps,
    required this.trendMbps,
    this.ispId = '',
  });

  final String ispName;
  final String ispId;
  final List<SpeedTestRecord> tests;
  final SpeedTestRecord latest;
  final double averageDownloadMbps;
  final double averageUploadMbps;
  final double bestDownloadMbps;
  final double trendMbps;

  bool get improving => trendMbps > 0.5;
  bool get declining => trendMbps < -0.5;
}

class SpeedInsights {
  const SpeedInsights({required this.groups, this.planComparison});

  final List<SpeedIspSummary> groups;
  final SpeedPlanComparison? planComparison;

  bool get belowAdvertisedPlan => planComparison?.belowPlan == true;

  static SpeedInsights fromTests(
    List<SpeedTestRecord> tests, {
    List<SubscriptionItem> subscriptions = const [],
    double threshold = 0.7,
  }) {
    final grouped = <String, List<SpeedTestRecord>>{};
    for (final test in tests) {
      final key = test.ispId.isNotEmpty
          ? 'id:${test.ispId}'
          : 'name:${_providerKey(test.ispName)}';
      grouped.putIfAbsent(key, () => []).add(test);
    }

    final groups = <SpeedIspSummary>[];
    for (final entry in grouped.entries) {
      final items = [...entry.value]
        ..sort((a, b) => _time(b.createdAt).compareTo(_time(a.createdAt)));
      final totalDownload = items.fold<double>(
        0,
        (sum, item) => sum + item.downloadMbps,
      );
      final totalUpload = items.fold<double>(
        0,
        (sum, item) => sum + item.uploadMbps,
      );
      final best = items.fold<double>(
        0,
        (value, item) => item.downloadMbps > value ? item.downloadMbps : value,
      );
      final trend = items.length < 2
          ? 0.0
          : items.first.downloadMbps - items[1].downloadMbps;
      final displayName = _providerKey(items.first.ispName);
      groups.add(
        SpeedIspSummary(
          ispName: displayName,
          ispId: items.first.ispId,
          tests: List.unmodifiable(items),
          latest: items.first,
          averageDownloadMbps: totalDownload / items.length,
          averageUploadMbps: totalUpload / items.length,
          bestDownloadMbps: best,
          trendMbps: trend,
        ),
      );
    }

    groups.sort(
      (a, b) => _time(b.latest.createdAt).compareTo(_time(a.latest.createdAt)),
    );

    SpeedPlanComparison? comparison;
    for (final group in groups) {
      if (group.ispName == 'Selected provider' && group.ispId.isEmpty) continue;
      final subscription = _matchingSubscription(group, subscriptions);
      if (subscription == null || subscription.speedMbps <= 0) continue;
      final ratio = group.latest.downloadMbps / subscription.speedMbps;
      final percent = (ratio * 100).clamp(0, 999).round();
      comparison = SpeedPlanComparison(
        providerName: group.ispName,
        planName: subscription.packageName,
        advertisedMbps: subscription.speedMbps,
        latestDownloadMbps: group.latest.downloadMbps,
        ratio: ratio,
        belowPlan: ratio < threshold,
        message:
            'Your latest test on ${group.ispName} is '
            '${_formatMbps(group.latest.downloadMbps)} Mbps — about $percent% '
            'of your ${_formatMbps(subscription.speedMbps)} Mbps '
            '${subscription.packageName} plan.',
      );
      if (comparison.belowPlan) break;
    }

    return SpeedInsights(
      groups: List.unmodifiable(groups),
      planComparison: comparison,
    );
  }

  static String _providerKey(String raw) {
    final value = raw.trim();
    if (value.isEmpty || value.toLowerCase() == 'isp') {
      return 'Selected provider';
    }
    return value;
  }

  static SubscriptionItem? _matchingSubscription(
    SpeedIspSummary group,
    List<SubscriptionItem> subscriptions,
  ) {
    final normalised = group.ispName.trim().toLowerCase();
    for (final subscription in subscriptions) {
      if (subscription.speedMbps <= 0) continue;
      final status = subscription.status.trim().toLowerCase();
      if (status.isNotEmpty && status != 'active') continue;
      if (group.ispId.isNotEmpty && subscription.ispId.isNotEmpty) {
        if (subscription.ispId == group.ispId) return subscription;
        continue;
      }
      if (subscription.ispName.trim().toLowerCase() == normalised) {
        return subscription;
      }
    }
    return null;
  }

  static DateTime _time(String raw) =>
      DateTime.tryParse(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
}

String _formatMbps(double value) {
  if (value >= 100) return value.toStringAsFixed(0);
  return value.toStringAsFixed(1);
}
