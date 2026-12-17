import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/core/security/privacy_shield.dart';
import 'package:ispilo_lite/features/quotations/data/quotation_repository.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('privacy overlay stays off on unauthenticated pages', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PrivacyShield(
          enabled: false,
          child: Scaffold(body: Text('Password form')),
        ),
      ),
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(find.text('Password form'), findsOneWidget);
    expect(find.text('Your account is hidden'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  test('quotation target includes customer and Job ID in its label', () {
    final target = QuotationTarget.fromJson(const {
      'id': '123e4567-e89b-12d3-a456-426614174000',
      'customer_id': 'customer-1',
      'customer_name': 'Amina Kimani',
      'service_type': 'Internet installation',
      'town': 'Machakos',
      'county': 'Machakos',
      'status': 'open',
      'requester_role': 'customer',
    });

    expect(target.displayCustomer, 'Amina Kimani');
    expect(target.label, contains('Amina Kimani'));
    expect(target.label, contains('Job #'));
    expect(target.label, contains('Internet installation'));
  });

  test('quotation target identifies account when API omits customer name', () {
    final target = QuotationTarget.fromJson(const {
      'id': 'job-123',
      'customer_id': 'customer-account-123456789',
      'service_type': 'Internet installation',
      'town': 'Machakos',
      'county': 'Machakos',
      'status': 'open',
      'requester_role': 'customer',
    });

    expect(target.displayCustomer, startsWith('Account #'));
    expect(target.label, contains('Job #job-123'));
  });
}
