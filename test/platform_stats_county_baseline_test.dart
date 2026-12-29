import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/features/market_summary/widgets/platform_stats_strip.dart';

void main() {
  group('county-distributed customer baseline', () {
    test('distributes the full 36 across seven launch counties', () {
      expect(kBaselineCustomersByCounty.length, 7);
      expect(
        kBaselineCustomersByCounty.values.fold<int>(0, (sum, v) => sum + v),
        kBaselineCustomersOffset,
      );
    });

    test('nationwide receives the full baseline', () {
      expect(baselineCustomersForCounty(null), kBaselineCustomersOffset);
      expect(baselineCustomersForCounty(''), kBaselineCustomersOffset);
      expect(baselineCustomersForCounty('   '), kBaselineCustomersOffset);
    });

    test('launch counties receive only their share', () {
      expect(baselineCustomersForCounty('Nairobi'), 12);
      expect(baselineCustomersForCounty('kiambu'), 6);
      expect(baselineCustomersForCounty('MOMBASA'), 5);
      expect(baselineCustomersForCounty(' Nakuru '), 5);
      expect(baselineCustomersForCounty('Kisumu'), 4);
      expect(baselineCustomersForCounty('Uasin Gishu'), 2);
      expect(baselineCustomersForCounty('Machakos'), 2);
    });

    test('counties outside the launch allocation receive no baseline', () {
      expect(baselineCustomersForCounty('Turkana'), 0);
      expect(baselineCustomersForCounty('Wajir'), 0);
    });
  });
}
