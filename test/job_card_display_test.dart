import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/features/discovery/data/job_card.dart';
import 'package:ispilo_lite/features/technician/data/technician_repository.dart';

void main() {
  group('Job Card display and masking tests', () {
    test('PublicJobCard masks Kenyan middle contact correctly', () {
      final card1 = PublicJobCard.fromJson({
        'id': 'job-uuid-12345',
        'title': 'Fiber Internet Installation',
        'service_type': 'Fiber',
        'budget': 3500,
        'customer_phone': '0795612254',
        'created_at': '2026-11-23T08:00:00Z',
      });

      expect(card1.id, 'job-uuid-12345');
      expect(card1.displayContact, '2547956XXXX254');
      expect(card1.postedDay, contains('Nov 2026'));

      final card2 = PublicJobCard.fromJson({
        'id': 'job-uuid-67890',
        'title': 'WiFi Repair',
        'budget': 2000,
        'customer_phone': '+254712345254',
      });

      expect(card2.id, 'job-uuid-67890');
      expect(card2.displayContact, '2547123XXXX254');
    });

    test('PublicJobCard uses masked_contact from backend when present', () {
      final card = PublicJobCard.fromJson({
        'id': 'job-999',
        'title': 'CCTV Setup',
        'masked_contact': '2547956XXXX254',
      });

      expect(card.id, 'job-999');
      expect(card.displayContact, '2547956XXXX254');
    });

    test('TechnicianJob formats ID, masked contact, and posted day', () {
      final job = TechnicianJob.fromJson({
        'id': 'tech-job-42',
        'customer_id': 'cust-1',
        'service_type': 'Splicing',
        'customer_phone': '0795612254',
        'created_at': '2026-11-23T08:00:00Z',
      });

      expect(job.id, 'tech-job-42');
      expect(job.displayContact, '2547956XXXX254');
      expect(job.postedDay, contains('Nov 2026'));
    });
  });
}
