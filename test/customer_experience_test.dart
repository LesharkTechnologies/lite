import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/features/briefings/data/briefing_repository.dart';
import 'package:ispilo_lite/features/discovery/compare_plans_screen.dart';
import 'package:ispilo_lite/features/discovery/data/area_coverage_repository.dart';
import 'package:ispilo_lite/features/discovery/data/discovery_repository.dart';
import 'package:ispilo_lite/features/discovery/data/isp_card.dart';
import 'package:ispilo_lite/features/discovery/data/isp_details.dart';
import 'package:ispilo_lite/features/discovery/providers.dart';
import 'package:ispilo_lite/features/discovery/data/outage_notices.dart';
import 'package:ispilo_lite/features/discovery/data/plan_comparison.dart';
import 'package:ispilo_lite/features/requests/installation_progress.dart';
import 'package:ispilo_lite/features/requests/widgets/installation_progress_tracker.dart';
import 'package:ispilo_lite/features/speed_test/data/speed_insights.dart';
import 'package:ispilo_lite/features/speed_test/data/speed_test_repository.dart';
import 'package:ispilo_lite/features/subscriptions/data/subscriptions_repository.dart';
import 'package:ispilo_lite/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('installation tracker widgets', () {
    testWidgets('compact tracker fits a narrow card without overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 280,
                  child: const InstallationProgressTracker(
                    requestId: 'req-1',
                    status: 'scheduled',
                    compact: true,
                    live: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('step 4 of 7'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('full tracker renders every stage and one current stage', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: InstallationProgressTracker(
                  requestId: 'req-1',
                  status: 'in_progress',
                  live: false,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in InstallationProgress.labels) {
        expect(find.text(label), findsWidgets);
      }
      expect(find.text('Now'), findsOneWidget);
      expect(find.text('Installing'), findsNWidgets(2));
    });
  });

  group('plan comparison screen', () {
    testWidgets('opens the side-by-side table after two plans are selected', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1100, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final plans = [
        const IspPackage(
          id: 'pkg-1',
          ispId: 'isp-1',
          name: 'Home 20',
          category: 'home',
          speed: '20 Mbps',
          speedMbps: 20,
          price: 2500,
          installationFee: 0,
          billingCycle: 'monthly',
          description: 'Home plan',
          tier: 'home',
        ),
        const IspPackage(
          id: 'pkg-2',
          ispId: 'isp-1',
          name: 'Home 50',
          category: 'home',
          speed: '50 Mbps',
          speedMbps: 50,
          price: 4500,
          installationFee: 2500,
          billingCycle: 'monthly',
          description: 'Home plan',
          tier: 'home',
        ),
      ];
      const card = IspCard(
        id: 'isp-1',
        name: 'HomeNet',
        imageUrl: null,
        rating: 4.6,
        reviewCount: 12,
        county: 'Machakos',
        subCounty: 'Machakos Town',
        town: 'Machakos',
        startingPrice: 2500,
        techniciansCount: 3,
        identityStatus: 'verified',
        badgeLabel: 'Verified',
        isActive: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            comparisonPackagesProvider('Machakos')
                .overrideWith((ref) async => plans),
            allIspsProvider('Machakos').overrideWith(
              (ref) async =>
                  const IspDiscoverySnapshot(cards: [card], isStale: false),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ComparePlansScreen(county: 'Machakos'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Side-by-side comparison'), findsNothing);

      await tester.tap(find.text('Home 20'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Home 50'));
      await tester.pumpAndSettle();

      expect(find.text('Side-by-side comparison'), findsOneWidget);
      expect(find.text('Installation fee'), findsOneWidget);
      expect(find.text('Free'), findsOneWidget);
      expect(find.text('KES 2500'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('installation progress tracker', () {
    test('maps an open request to the first of seven steps', () {
      final progress = InstallationProgress.fromStatus(status: 'open');
      expect(progress.steps, hasLength(7));
      expect(progress.steps.map((step) => step.label), [
        'Requested',
        'Quoted',
        'Tech assigned',
        'En route',
        'Installing',
        'Speed verified',
        'Completed',
      ]);
      expect(progress.currentIndex, 0);
      expect(progress.steps.first.isCurrent, isTrue);
      expect(progress.fraction, closeTo(1 / 7, 0.001));
    });

    test('a quotation moves progress to the quoted step', () {
      final progress = InstallationProgress.fromStatus(
        status: 'open',
        hasQuote: true,
      );
      expect(progress.currentIndex, 1);
      expect(progress.steps[1].isCurrent, isTrue);
      expect(progress.steps[1].detail, contains('quotations'));
    });

    test('scheduled work highlights en route without claiming arrival', () {
      final progress = InstallationProgress.fromStatus(status: 'scheduled');
      expect(progress.currentIndex, 3);
      expect(progress.steps[3].label, 'En route');
      expect(progress.steps[3].detail, contains('scheduled'));
      expect(progress.steps[4].state, InstallationStepState.upcoming);
    });

    test('completed work marks every step done', () {
      final progress = InstallationProgress.fromStatus(status: 'completed');
      expect(progress.currentIndex, 6);
      expect(progress.steps.every((step) => step.isDone), isTrue);
      expect(progress.fraction, 1);
      expect(progress.headline, 'Installation completed');
    });

    test('unavailable and closed requests are not shown as active', () {
      final unavailable = InstallationProgress.fromStatus(
        status: 'unavailable',
      );
      final lost = InstallationProgress.fromStatus(status: 'lost');

      expect(unavailable.isStopped, isTrue);
      expect(unavailable.headline, 'Unavailable in this area');
      expect(unavailable.fraction, 0);
      expect(lost.isStopped, isTrue);
      expect(lost.headline, 'Request closed');
    });

    test('cancelled work is surfaced separately', () {
      final progress = InstallationProgress.fromStatus(status: 'cancelled');
      expect(progress.isCancelled, isTrue);
      expect(progress.headline, 'Request cancelled');
      expect(progress.steps.first.isDone, isTrue);
      expect(progress.steps.skip(1).every((step) => !step.isDone), isTrue);
    });

    test('status labels are customer friendly', () {
      expect(installationStatusLabel('assigned'), 'Technician assigned');
      expect(
        installationStatusLabel('in_progress'),
        'Installation in progress',
      );
      expect(installationStatusLabel('completed'), 'Connected');
    });
  });

  group('phone call target', () {
    test('sanitises a technician phone number', () {
      expect(phoneUri('(0712) 345-678')?.toString(), 'tel:0712345678');
      expect(phoneUri('+254 712 345 678')?.toString(), 'tel:+254712345678');
    });

    test('rejects empty or unusable numbers', () {
      expect(phoneUri(''), isNull);
      expect(phoneUri('12-3'), isNull);
    });
  });

  group('plan comparison', () {
    IspPackage plan(
      String id, {
      double price = 3000,
      double speedMbps = 20,
      double? fee,
      String name = 'Home plan',
    }) {
      return IspPackage(
        id: id,
        ispId: 'isp-$id',
        name: name,
        category: 'home',
        speed: '$speedMbps Mbps',
        speedMbps: speedMbps,
        price: price,
        installationFee: fee,
        billingCycle: 'monthly',
        description: 'Test plan',
        tier: 'home',
      );
    }

    test('limits the comparison to three plans and toggles selection', () {
      var selected = <IspPackage>[];
      selected = PlanComparison.toggle(selected, plan('1'));
      selected = PlanComparison.toggle(selected, plan('2'));
      selected = PlanComparison.toggle(selected, plan('3'));
      expect(selected, hasLength(3));

      selected = PlanComparison.toggle(selected, plan('4'));
      expect(selected, hasLength(3));
      expect(PlanComparison.isSelected(selected, '1'), isTrue);

      selected = PlanComparison.toggle(selected, plan('2'));
      expect(selected.map((item) => item.id), ['1', '3']);
    });

    test('formats price, fee, billing and missing values honestly', () {
      expect(PlanComparison.priceLabel(plan('1')), 'KES 3000');
      expect(
        PlanComparison.priceLabel(plan('2', price: 0)),
        'Price on request',
      );
      expect(PlanComparison.installationFeeLabel(plan('1', fee: 0)), 'Free');
      expect(
        PlanComparison.installationFeeLabel(plan('1', fee: 2500)),
        'KES 2500',
      );
      expect(PlanComparison.installationFeeLabel(plan('1')), 'Not listed');
      expect(PlanComparison.billingLabel(plan('1')), 'monthly');
    });

    test('normalises package speed and installation fee from JSON', () {
      final gigabit = IspPackage.fromJson({
        'id': 'pkg-1',
        'isp_id': 'isp-1',
        'name': 'Gigabit',
        'category': 'home',
        'speed_value': 1,
        'speed_unit': 'Gbps',
        'base_price': 8000,
        'billing_cycle': 'monthly',
        'installation_fee': 3500,
      });
      expect(gigabit.speedMbps, 1000);
      expect(gigabit.installationFee, 3500);
      expect(gigabit.ispId, 'isp-1');
    });
  });

  group('outage notices', () {
    IspBriefing notice({
      required String id,
      required String title,
      required String body,
      DateTime? date,
    }) {
      return IspBriefing(
        id: id,
        title: title,
        subject: 'Network notice',
        body: body,
        firstParagraph: body,
        status: 'published',
        submitterName: 'ISP',
        submitterPhone: '',
        adminNote: '',
        publishedAt: date,
      );
    }

    test('matches area notices first and drops unrelated or stale items', () {
      final feed = OutageNoticeFeed.fromBriefings(
        [
          notice(
            id: '1',
            title: 'KPLC power outage in Machakos',
            body: 'Fibre cut affecting Machakos town.',
            date: DateTime(2026, 12, 10),
          ),
          notice(
            id: '2',
            title: 'Scheduled maintenance',
            body: 'Nairobi backbone maintenance.',
            date: DateTime(2026, 12, 9),
          ),
          notice(
            id: '3',
            title: 'New product launch',
            body: 'Faster plans now available.',
            date: DateTime(2026, 12, 8),
          ),
          notice(
            id: '4',
            title: 'Old outage notice',
            body: 'Machakos fibre outage from last year.',
            date: DateTime(2025, 1, 1),
          ),
        ],
        areaTokens: ['Machakos'],
        now: DateTime(2026, 12, 12),
      );

      expect(feed.local, hasLength(1));
      expect(feed.local.first.briefing.id, '1');
      expect(feed.other, hasLength(1));
      expect(feed.other.first.briefing.id, '2');
      expect(feed.count, 2);
    });
  });

  group('speed insights', () {
    SpeedTestRecord record({
      required String id,
      required String isp,
      required double download,
      required double upload,
      required String createdAt,
      String ispId = '',
    }) {
      return SpeedTestRecord(
        id: id,
        ispId: ispId,
        ispName: isp,
        downloadMbps: download,
        uploadMbps: upload,
        latencyMs: 20,
        county: 'Machakos',
        town: 'Machakos',
        createdAt: createdAt,
      );
    }

    SubscriptionItem subscription({
      required String isp,
      required double speed,
    }) {
      return SubscriptionItem(
        id: 'sub-1',
        packageId: 'pkg-1',
        packageName: 'Fibre 50',
        ispName: isp,
        ispId: 'isp-1',
        speedMbps: speed,
        status: 'active',
        autoRenew: true,
        monthlyPrice: 5000,
        currency: 'KES',
        usageGb: 10,
        expiresAt: '',
      );
    }

    test('groups tests per ISP and computes latest and averages', () {
      final insights = SpeedInsights.fromTests([
        record(
          id: 'a',
          isp: 'HomeNet',
          download: 20,
          upload: 10,
          createdAt: '2026-12-10T10:00:00Z',
        ),
        record(
          id: 'b',
          isp: 'HomeNet',
          download: 30,
          upload: 15,
          createdAt: '2026-12-11T10:00:00Z',
        ),
        record(
          id: 'c',
          isp: 'FastFibre',
          download: 80,
          upload: 40,
          createdAt: '2026-12-09T10:00:00Z',
        ),
      ]);

      expect(insights.groups, hasLength(2));
      final home = insights.groups.firstWhere((g) => g.ispName == 'HomeNet');
      expect(home.tests, hasLength(2));
      expect(home.latest.id, 'b');
      expect(home.averageDownloadMbps, 25);
      expect(home.averageUploadMbps, 12.5);
      expect(home.trendMbps, 10);
      expect(home.improving, isTrue);
    });

    test('flags a latest test below the advertised plan', () {
      final insights = SpeedInsights.fromTests(
        [
          record(
            id: 'a',
            isp: 'HomeNet',
            download: 20,
            upload: 10,
            createdAt: '2026-12-11T10:00:00Z',
          ),
        ],
        subscriptions: [subscription(isp: 'HomeNet', speed: 50)],
      );

      expect(insights.belowAdvertisedPlan, isTrue);
      final comparison = insights.planComparison!;
      expect(comparison.ratio, closeTo(0.4, 0.001));
      expect(comparison.message, contains('40%'));
      expect(comparison.comparePrompt, contains('Compare faster ISPs'));
    });

    test('matches a plan by provider id when isp_name is omitted', () {
      final insights = SpeedInsights.fromTests(
        [
          record(
            id: 'a',
            isp: 'ISP',
            ispId: 'isp-1',
            download: 20,
            upload: 10,
            createdAt: '2026-12-11T10:00:00Z',
          ),
        ],
        subscriptions: [subscription(isp: 'ISP', speed: 50)],
      );

      expect(insights.planComparison, isNotNull);
      expect(insights.belowAdvertisedPlan, isTrue);
    });

    test('does not flag speeds at or above the plan', () {
      final insights = SpeedInsights.fromTests(
        [
          record(
            id: 'a',
            isp: 'HomeNet',
            download: 48,
            upload: 20,
            createdAt: '2026-12-11T10:00:00Z',
          ),
        ],
        subscriptions: [subscription(isp: 'HomeNet', speed: 50)],
      );

      expect(insights.belowAdvertisedPlan, isFalse);
      expect(insights.planComparison?.belowPlan, isFalse);
    });
  });

  group('area coverage input validation', () {
    test('requires a county and a town before an estate', () {
      expect(areaPlaceValidationError(county: ''), contains('county'));
      expect(
        areaPlaceValidationError(county: 'Machakos', estate: 'Mumbuni'),
        contains('town'),
      );
      expect(
        areaPlaceValidationError(county: 'Machakos', town: 'Town', estate: ''),
        isNull,
      );
      expect(
        areaPlaceValidationError(
          county: 'Machakos',
          town: 'Machakos Town',
          estate: 'Mumbuni',
        ),
        isNull,
      );
    });

    test('rejects unsafe place characters', () {
      expect(
        areaPlaceValidationError(county: 'Machakos/Kitengela'),
        contains('letters'),
      );
      expect(
        areaPlaceValidationError(county: 'Machakos', town: '<script>'),
        contains('letters'),
      );
    });
  });

  group('area coverage response', () {
    test('parses verified providers and their packages', () {
      final page = AreaCoveragePage.fromJson({
        'county': 'Machakos',
        'town': 'Machakos Town',
        'estate': 'Mumbuni',
        'isp_count': 1,
        'package_count': 2,
        'from_price': 2500,
        'isps': [
          {
            'id': 'isp-1',
            'name': 'HomeNet',
            'rating': 4.6,
            'review_count': 12,
            'serviceability': 'covered',
            'estimated_days': 3,
            'from_price': 2500,
            'packages': [
              {
                'id': 'pkg-1',
                'name': 'Home 20',
                'category': 'home',
                'speed_value': 20,
                'speed_unit': 'Mbps',
                'price': 2500,
                'billing_cycle': 'monthly',
              },
            ],
          },
        ],
      });

      expect(page.ispCount, 1);
      expect(page.packageCount, 2);
      expect(page.isps.single.covered, isTrue);
      expect(page.isps.single.packages.single.speedMbps, 20);
      expect(page.isps.single.packages.single.name, 'Home 20');
    });

    test('never treats not_serviceable as covered', () {
      final likely = AreaCoverageIsp.fromJson({
        'id': 'isp-1',
        'name': 'HomeNet',
        'serviceability': 'likely_serviceable',
      });
      final notServed = AreaCoverageIsp.fromJson({
        'id': 'isp-2',
        'name': 'OtherNet',
        'serviceability': 'not_serviceable',
      });
      final unknown = AreaCoverageIsp.fromJson({
        'id': 'isp-3',
        'name': 'UnknownNet',
      });

      expect(likely.covered, isTrue);
      expect(likely.coverageLabel, 'Likely serviceable');
      expect(notServed.covered, isFalse);
      expect(notServed.coverageLabel, 'Not serviceable');
      expect(unknown.covered, isFalse);
      expect(unknown.coverageLabel, 'Coverage listed');
    });
  });
}
