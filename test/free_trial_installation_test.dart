import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ispilo_lite/features/profile/data/profile_repository.dart';
import 'package:ispilo_lite/features/profile/providers.dart';
import 'package:ispilo_lite/features/requests/data/customer_requests_repository.dart';
import 'package:ispilo_lite/features/requests/providers.dart';
import 'package:ispilo_lite/features/requests/request_detail_screen.dart';

void main() {
  test('CurrentProfile parses created_at and joined correctly', () {
    final now = DateTime.now().toUtc();
    final profile = CurrentProfile.fromJson({
      'id': 'usr-123',
      'name': 'Alice Customer',
      'role': 'customer',
      'phone': '254712345678',
      'email': 'alice@test.com',
      'created_at': now.toIso8601String(),
      'joined': now.toIso8601String(),
    });

    expect(profile.userId, 'usr-123');
    expect(profile.createdAt, isNotNull);
    expect(profile.joined, isNotNull);
  });

  testWidgets('RequestDetailScreen shows 1-Month Free Trial and counter, no deposit button', (tester) async {
    final testAccountOpened = DateTime.now().subtract(const Duration(days: 5));
    final testProfile = CurrentProfile(
      userId: 'usr-trial',
      name: 'Trial User',
      role: 'customer',
      maskedPhone: '2547 ••• •• 78',
      email: 'trial@ispilo.test',
      avatarUrl: '',
      createdAt: testAccountOpened,
      joined: testAccountOpened,
    );

    final testRequest = CustomerJobRequest(
      id: 'req-trial-101',
      serviceType: 'Fibre Installation',
      county: 'Nairobi',
      town: 'Westlands',
      village: 'Parklands',
      status: 'assigned',
      budget: 2500,
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
      mode: 'manual',
      description: 'Need fast home fibre connection',
      speedMbps: 50,
      photoUrls: const [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentProfileProvider.overrideWith((ref) => Future.value(testProfile)),
          customerJobDetailProvider('req-trial-101').overrideWith(
            (ref) => Future.value(testRequest),
          ),
          customerJobApplicationsProvider('req-trial-101').overrideWith(
            (ref) => Future.value(const []),
          ),
        ],
        child: const MaterialApp(
          home: RequestDetailScreen(
            requestId: 'req-trial-101',
            initialRequest: null,
          ),
        ),
      ),
    );

    // Pump to resolve future providers
    await tester.pumpAndSettle();

    // Verify 1-Month Free Trial banner is shown
    expect(find.text('1-Month Free Trial Active'), findsOneWidget);
    expect(find.text('Covered'), findsOneWidget);
    expect(find.text('Zero Upfront Deposit'), findsOneWidget);
    expect(find.text('Free Request Sending'), findsOneWidget);

    // Verify remaining counter is displayed (approx 24 or 25 days remaining out of 30)
    expect(find.textContaining('days'), findsWidgets);
    expect(find.textContaining('remaining'), findsWidgets);

    // Verify the deposit escrow button is REMOVED
    expect(find.text('Deposit to Escrow via M-Pesa'), findsNothing);
    expect(find.text('Send M-Pesa Prompt'), findsNothing);
  });
}
