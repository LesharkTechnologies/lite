import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/core/security/deep_link_guard.dart';
import 'package:ispilo_lite/features/discovery/data/technician_card.dart';
import 'package:ispilo_lite/features/quotations/data/quotation_repository.dart';

void main() {
  group('Provider Profile & Deep Link Tests', () {
    test('DeepLinkGuard parses ISP and Technician profile routes', () {
      final ispUri = Uri.parse('https://lite.ispilo.co.ke/isps/isp-uuid-1234');
      final ispTarget = DeepLinkGuard.parse(ispUri);
      expect(ispTarget?.type, DeepLinkType.isp);
      expect(ispTarget?.id, 'isp-uuid-1234');

      final techUri = Uri.parse('https://lite.ispilo.co.ke/technicians/tech-uuid-5678');
      final techTarget = DeepLinkGuard.parse(techUri);
      expect(techTarget?.type, DeepLinkType.technician);
      expect(techTarget?.id, 'tech-uuid-5678');

      final techShortUri = Uri.parse('https://lite.ispilo.co.ke/tech/tech-999');
      final techShortTarget = DeepLinkGuard.parse(techShortUri);
      expect(techShortTarget?.type, DeepLinkType.technician);
      expect(techShortTarget?.id, 'tech-999');

      final ispShortUri = Uri.parse('https://lite.ispilo.co.ke/isp/isp-888');
      final ispShortTarget = DeepLinkGuard.parse(ispShortUri);
      expect(ispShortTarget?.type, DeepLinkType.isp);
      expect(ispShortTarget?.id, 'isp-888');
    });

    test('TechnicianDirectoryCard holds completed installations, areas, and skills', () {
      final card = TechnicianDirectoryCard.fromJson({
        'id': 'tech-42',
        'name': 'Peter Omondi',
        'rating': 4.9,
        'jobs_done': 18,
        'price_per_hour': 1200,
        'skills': ['Fiber Splicing', 'OTDR Testing', 'CCTV Setup'],
        'county': 'Machakos',
        'town': 'Athi River',
        'is_available': true,
        'identity_status': 'verified',
        'badge_label': 'verified',
        'isp_name': 'Machakos Fiber Works',
      });

      expect(card.id, 'tech-42');
      expect(card.name, 'Peter Omondi');
      expect(card.jobsDone, 18);
      expect(card.skills.length, 3);
      expect(card.county, 'Machakos');
      expect(card.town, 'Athi River');
      expect(card.verified, isTrue);

      final entityCard = card.toEntityCard();
      expect(entityCard.chips, contains('✅ 18 jobs done'));
    });

    test('QuotationSummary models issuer role and issuer id for direct profile routing', () {
      final quote = QuotationSummary.fromJson({
        'id': 'qt-10',
        'request_id': 'req-99',
        'quotation_number': 'QT-2026-99',
        'company_name': 'Apex Fiber Solutions',
        'company_phone': '+254711223344',
        'issuer_id': 'usr-apex-01',
        'issuer_role': 'isp',
        'issuer_username': 'apexfiber',
        'customer_name': 'Jane Doe',
        'customer_phone': '+254799887766',
        'currency': 'KES',
        'status': 'finalized',
        'total_amount': 5500.0,
      });

      expect(quote.issuerId, 'usr-apex-01');
      expect(quote.issuerRole, 'isp');
      expect(quote.isAccepted, isFalse);
      expect(quote.displayCustomerPhone, '2547998XXXX766');
    });
  });
}
