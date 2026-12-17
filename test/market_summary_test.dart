import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/features/market_summary/data/market_summary.dart';

void main() {
  test('market summary parses data-first aggregate response', () {
    final summary = MarketSummary.fromJson({
      'period': '30d',
      'county': 'Nairobi',
      'overview': {
        'total_requests': 100,
        'open_requests': 20,
        'completed_requests': 42,
        'active_technicians': 18,
        'active_isps': 6,
        'median_budget': 8500,
        'median_accepted_quote': 9200,
        'currency': 'KES',
      },
      'services': [
        {
          'service_type': 'cctv_installation',
          'requests': 60,
          'completed': 24,
          'open': 12,
          'previous_requests': 50,
          'change_percent': 20,
          'median_budget': 15000,
          'median_quote': 17500,
        },
      ],
      'hard_to_fill': [
        {
          'service_type': 'fiber_splicing',
          'open_requests': 10,
          'no_application_jobs': 4,
          'no_application_rate': 40,
          'average_applications': 0.8,
        },
      ],
      'speed': {
        'published': true,
        'sample_count': 15,
        'median_download_mbps': 24.5,
        'median_upload_mbps': 8.2,
        'median_latency_ms': 31,
      },
      'funnel': {'requests': 100, 'received_response': 70},
      'methodology': {
        'request_count': 100,
        'leaderboard_minimum_completed_jobs': 3,
        'speed_minimum_samples': 10,
      },
    });

    expect(summary.overview.totalRequests, 100);
    expect(summary.services.single.serviceType, 'cctv_installation');
    expect(summary.hardToFill.single.noApplicationRate, 40);
    expect(summary.speed.published, isTrue);
    expect(summary.speed.medianDownload, 24.5);
    expect(summary.methodology.speedMinimumSamples, 10);
  });
}
