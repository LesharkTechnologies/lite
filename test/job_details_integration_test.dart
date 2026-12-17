import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ispilo_lite/features/jobs/data/job_detail_repository.dart';
import 'package:ispilo_lite/features/jobs/job_detail_screen.dart';
import 'package:ispilo_lite/features/jobs/providers.dart';
import 'package:ispilo_lite/widgets/copyable_job_id_badge.dart';

void main() {
  group('Job Details and Share Link Integration Tests', () {
    test('formatJobShareUrl formats correctly', () {
      expect(formatJobShareUrl('req-101'), 'https://ispilo.co.ke/jobs/req-101');
      expect(formatJobShareUrl('#999'), 'https://ispilo.co.ke/jobs/999');
    });

    test(
      'JobDetail models applicationsCount and converts to PublicJobCard',
      () {
        final detail = JobDetail.fromJson({
          'job': {
            'id': 'job-456',
            'service_type': 'Fiber Installation',
            'description': 'Connect office to 100Mbps line',
            'county': 'Mombasa',
            'town': 'Nyali',
            'budget': 5000,
            'status': 'open',
            'created_at': '2026-11-23T10:00:00Z',
            'applications_count': 4,
          },
          'requester_phone_masked': '2547956XXXX254',
        });

        expect(detail.id, 'job-456');
        expect(detail.applicationsCount, 4);
        expect(detail.displayContact, '2547956XXXX254');
        expect(detail.postedDay, contains('Nov 2026'));

        final card = detail.toPublicJobCard();
        expect(card.id, 'job-456');
        expect(card.applicationsCount, 4);
        expect(card.displayContact, '2547956XXXX254');
      },
    );

    testWidgets(
      'JobDetailScreen displays copyable Job ID badge, requests counter, client contact and share button',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final sampleJob = JobDetail(
          id: 'job-789',
          requesterName: 'Jane Doe',
          requesterId: 'usr-1',
          serviceType: 'Wireless AP Setup',
          description: 'Need 3 access points configured',
          county: 'Kiambu',
          town: 'Thika',
          village: 'Makongeni',
          status: 'open',
          mode: 'broadcast',
          budget: 3500,
          speedMbps: 20,
          preferredDate: null,
          createdAt: DateTime.parse('2026-11-23T08:00:00Z'),
          requesterRole: 'customer',
          requesterPhoneMasked: '2547956XXXX254',
          requesterPhone: '',
          requesterContactReleased: false,
          installerName: '',
          installerRole: '',
          installerPhoneMasked: '',
          installerPhone: '',
          installerContactReleased: false,
          applicationsCount: 2,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              jobDetailProvider('job-789')
                  .overrideWith((ref) => Future.value(sampleJob)),
            ],
            child: const MaterialApp(home: JobDetailScreen(jobId: 'job-789')),
          ),
        );

        await tester.pumpAndSettle();

        // Check title and copyable badge
        expect(find.text('Wireless AP Setup'), findsOneWidget);
        expect(find.byType(CopyableJobIdBadge), findsOneWidget);
        expect(find.text('Job ID: #job-789'), findsOneWidget);

        // Check request counter
        expect(find.text('2 requests sent'), findsOneWidget);
        expect(find.text('Requests / Offers: 2 received'), findsOneWidget);

        // Check client contact and posted date
        expect(
          find.text('Client contact: 2547956XXXX254 (Waiting for reply)'),
          findsOneWidget,
        );
        expect(find.textContaining('Posted on'), findsOneWidget);

        // Check share buttons
        expect(find.text('Share job link via WhatsApp / SMS'), findsOneWidget);
        expect(find.byIcon(Icons.share_rounded), findsWidgets);
      },
    );

    testWidgets('Tapping CopyableJobIdBadge copies to clipboard', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CopyableJobIdBadge(jobId: 'job-abc-123')),
        ),
      );

      expect(find.text('Job ID: #job-abc-123'), findsOneWidget);
      expect(find.byIcon(Icons.copy_rounded), findsOneWidget);

      await tester.tap(find.byType(CopyableJobIdBadge));
      await tester.pump();

      expect(
        find.text('Job ID #job-abc-123 copied to clipboard'),
        findsOneWidget,
      );
    });
  });
}
