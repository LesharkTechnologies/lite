import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/features/auth/providers.dart';
import 'package:ispilo_lite/features/quotations/data/quotation_repository.dart';
import 'package:ispilo_lite/features/quotations/providers.dart';
import 'package:ispilo_lite/features/quotations/quotation_screens.dart';
import 'package:ispilo_lite/theme/app_theme.dart';
import 'package:ispilo_lite/widgets/ispilo_share_sheet.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final testQuotation = QuotationSummary(
    id: 'quote-100',
    requestId: 'req-200',
    number: 'QT-2026-001',
    companyName: 'Mwangaza Networks',
    companyPhone: '+254700112233',
    companyEmail: 'support@mwangaza.co.ke',
    companyAddress: 'Westlands Commercial Centre, Nairobi',
    issuerUsername: 'mwangaza_admin',
    customerName: 'Amina Kimani',
    customerPhone: '+254712345678',
    customerEmail: 'amina@example.com',
    customerLocation: 'Westlands, Nairobi',
    currency: 'KES',
    status: 'finalized',
    total: 4500,
    createdAt: DateTime(2026, 11, 22),
    items: const [
      QuotationLineItem(
        name: 'Cat6 Ethernet Cable',
        description: 'Outdoor UV-shielded cable 50m',
        quantity: 50,
        unitName: 'meters',
        unitPrice: 50,
        amount: 2500,
      ),
      QuotationLineItem(
        name: 'Installation & Terminations',
        description: 'Wall drilling and RJ45 crimping',
        quantity: 1,
        unitName: 'job',
        unitPrice: 2000,
        amount: 2000,
      ),
    ],
    subtotal: 4500,
    transport: 0,
    tax: 0,
    terms: const ['30-day workmanship warranty'],
    notes: 'Access to roof required on installation day',
    publicCode: 'MWANGAZA-001',
    downloadUrl: '/api/v1/documents/doc-55/download',
    documentId: 'doc-55',
  );

  test(
    'QuotationSummary.fromJson parses sender, receiver, username and doc urls',
    () {
      final json = {
        'id': 'q-1',
        'request_id': 'req-1',
        'quotation_number': 'QT-77',
        'company_name': 'Fiber Link Ltd',
        'company_phone': '+254722000111',
        'company_email': 'info@fiberlink.ke',
        'company_address': 'Kilimani, Nairobi',
        'issuer_username': 'fiberlink_hq',
        'customer_name': 'David Mwangi',
        'customer_phone': '+254733444555',
        'customer_email': 'david@gmail.com',
        'customer_location': 'Kilimani, Nairobi',
        'currency': 'KES',
        'status': 'FINALIZED',
        'total_amount': 7000.0,
        'created_at': '2026-11-22T10:00:00Z',
        'items': [
          {
            'item': 'WiFi Router',
            'description': 'Dual-band Gigabit',
            'quantity': 1,
            'unit_name': 'pcs',
            'unit_price': 7000.0,
            'amount': 7000.0,
          },
        ],
        'subtotal': 7000.0,
        'transport_amount': 0.0,
        'tax_amount': 0.0,
        'terms': ['1 year warranty'],
        'notes': 'Call ahead',
        'public_code': 'FLINK-99',
        'document': {
          'id': 'doc-123',
          'download_url': '/api/v1/documents/doc-123/download',
        },
      };

      final quote = QuotationSummary.fromJson(json);
      expect(quote.id, 'q-1');
      expect(quote.companyName, 'Fiber Link Ltd');
      expect(quote.companyPhone, '+254722000111');
      expect(quote.issuerUsername, 'fiberlink_hq');
      expect(quote.customerName, 'David Mwangi');
      expect(quote.customerPhone, '+254733444555');
      expect(quote.customerLocation, 'Kilimani, Nairobi');
      expect(quote.shareUrl, 'https://ispilo.co.ke/quotation/FLINK-99');
      expect(quote.downloadUrl, '/api/v1/documents/doc-123/download');
      expect(quote.documentId, 'doc-123');
    },
  );

  testWidgets(
    'QuotationDetailScreen displays provider, sender username & phone, and receiver phone & name on customer view',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            hasSessionProvider.overrideWith((ref) async => true),
            sessionRoleProvider.overrideWith((ref) async => 'customer'),
            quotationProvider('quote-100')
                .overrideWith((ref) async => testQuotation),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const QuotationDetailScreen(quotationId: 'quote-100'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Provider (Sender) details
      expect(find.text('Mwangaza Networks'), findsWidgets);
      expect(find.text('@mwangaza_admin'), findsWidgets);
      expect(find.text('2547001XXXX233'), findsOneWidget);
      expect(find.text('Sender · Provider'), findsOneWidget);

      // Actions on customer view: Share quotation & Download PDF
      expect(find.widgetWithText(OutlinedButton, 'Share'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Download'), findsOneWidget);
      expect(find.byIcon(Icons.share_outlined), findsWidgets);
      expect(find.byIcon(Icons.picture_as_pdf_outlined), findsWidgets);
    },
  );

  test('QuotationSummary.displayCustomerPhone and displayCompanyPhone mask phone until accepted', () {
    final pendingQuote = QuotationSummary(
      id: 'q-pending',
      requestId: 'r-1',
      number: 'QT-01',
      companyName: 'ISP',
      companyPhone: '+254700112233',
      customerName: 'Customer',
      customerPhone: '+254712345678',
      currency: 'KES',
      status: 'finalized',
      total: 1000,
      createdAt: DateTime.now(),
      items: const [],
      subtotal: 1000,
      transport: 0,
      tax: 0,
      terms: const [],
      notes: '',
      publicCode: 'P1',
    );
    expect(pendingQuote.isAccepted, isFalse);
    expect(pendingQuote.displayCustomerPhone, '2547123XXXX678');
    expect(pendingQuote.displayCompanyPhone, '2547001XXXX233');

    final acceptedQuote = QuotationSummary(
      id: 'q-accepted',
      requestId: 'r-1',
      number: 'QT-02',
      companyName: 'ISP',
      companyPhone: '+254700112233',
      customerName: 'Customer',
      customerPhone: '+254712345678',
      currency: 'KES',
      status: 'accepted',
      total: 1000,
      createdAt: DateTime.now(),
      items: const [],
      subtotal: 1000,
      transport: 0,
      tax: 0,
      terms: const [],
      notes: '',
      publicCode: 'A1',
    );
    expect(acceptedQuote.isAccepted, isTrue);
    expect(acceptedQuote.displayCustomerPhone, '+254712345678');
    expect(acceptedQuote.displayCompanyPhone, '+254700112233');
  });

  testWidgets(
    'QuotationDetailScreen displays provider, sender, and masked receiver and provider phone on provider view while waiting for reply',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            hasSessionProvider.overrideWith((ref) async => true),
            sessionRoleProvider.overrideWith((ref) async => 'isp'),
            quotationProvider('quote-100')
                .overrideWith((ref) async => testQuotation),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const QuotationDetailScreen(quotationId: 'quote-100'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify both sides have Share link and Download PDF available
      expect(find.widgetWithText(OutlinedButton, 'Share'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Download'), findsOneWidget);
      expect(find.text('Mwangaza Networks'), findsWidgets);
      expect(find.text('@mwangaza_admin'), findsWidgets);
      // Masked provider phone while waiting for reply
      expect(find.text('2547001XXXX233'), findsOneWidget);
      expect(find.text('Amina Kimani'), findsWidgets);
      // Masked customer phone while waiting for reply
      expect(find.text('2547123XXXX678'), findsOneWidget);
      expect(find.text('Awaiting reply'), findsWidgets);
    },
  );

  testWidgets(
    'QuotationDetailScreen displays unmasked receiver and provider phone on provider view once quotation is accepted',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final acceptedQuotation = QuotationSummary(
        id: 'quote-100',
        requestId: 'req-200',
        number: 'QT-2026-001',
        companyName: 'Mwangaza Networks',
        companyPhone: '+254700112233',
        companyEmail: 'support@mwangaza.co.ke',
        companyAddress: 'Westlands Commercial Centre, Nairobi',
        issuerUsername: 'mwangaza_admin',
        customerName: 'Amina Kimani',
        customerPhone: '+254712345678',
        customerEmail: 'amina@example.com',
        customerLocation: 'Westlands, Nairobi',
        currency: 'KES',
        status: 'accepted',
        total: 4500,
        createdAt: DateTime(2026, 11, 22),
        items: const [],
        subtotal: 4500,
        transport: 0,
        tax: 0,
        terms: const ['30-day workmanship warranty'],
        notes: '',
        publicCode: 'MWANGAZA-001',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            hasSessionProvider.overrideWith((ref) async => true),
            sessionRoleProvider.overrideWith((ref) async => 'isp'),
            quotationProvider('quote-100')
                .overrideWith((ref) async => acceptedQuotation),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const QuotationDetailScreen(quotationId: 'quote-100'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Amina Kimani'), findsWidgets);
      // Unmasked phone once accepted
      expect(find.text('+254712345678'), findsOneWidget);
      expect(find.text('+254700112233'), findsOneWidget);
    },
  );

  testWidgets('Tapping share button copies link to clipboard', (tester) async {
    String? clipboardText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (methodCall) async {
          if (methodCall.method == 'Clipboard.setData') {
            final data = methodCall.arguments as Map?;
            clipboardText = data?['text'] as String?;
            return null;
          }
          return null;
        });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          hasSessionProvider.overrideWith((ref) async => true),
          sessionRoleProvider.overrideWith((ref) async => 'customer'),
          quotationProvider('quote-100')
              .overrideWith((ref) async => testQuotation),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const QuotationDetailScreen(quotationId: 'quote-100'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(OutlinedButton, 'Share'));
    await tester.pumpAndSettle();

    expect(find.byType(IspiloShareSheet), findsOneWidget);
    await tester.tap(find.text('Copy Link'));
    await tester.pump();

    expect(clipboardText, 'https://ispilo.co.ke/quotation/MWANGAZA-001');
    expect(find.text('Copied'), findsOneWidget);
  });
}
