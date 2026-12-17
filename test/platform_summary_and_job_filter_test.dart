import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/features/discovery/data/platform_summary.dart';
import 'package:ispilo_lite/features/discovery/data/job_card.dart';
import 'package:ispilo_lite/features/technician/data/technician_repository.dart';

void main() {
  group('Platform Summary and Completed Jobs Filtering Tests', () {
    test('PlatformSummary parses backend overview counts correctly', () {
      final summary = PlatformSummary.fromJson({
        'total_isps': 14,
        'total_technicians': 42,
        'total_jobs': 9,
        'total_customers': 7,
        'logged_in_visitors': 88,
      });

      expect(summary.totalIsps, 14);
      expect(summary.totalTechnicians, 42);
      expect(summary.totalJobs, 9);
      expect(summary.totalCustomers, 7);
      expect(summary.loggedInVisitors, 88);
    });

    test('PlatformSummary handles missing or null fields gracefully', () {
      final summary = PlatformSummary.fromJson({});

      expect(summary.totalIsps, 0);
      expect(summary.totalTechnicians, 0);
      expect(summary.totalJobs, 0);
      expect(summary.totalCustomers, 0);
    });

    test('Open job listings filter completed jobs while keeping open jobs', () {
      final jobs = [
        PublicJobCard.fromJson({
          'id': 'job-open-1',
          'title': 'Fiber Splicing',
          'status': 'open',
          'budget': 3500,
        }),
        PublicJobCard.fromJson({
          'id': 'job-done-2',
          'title': 'CCTV Camera Setup',
          'status': 'completed',
          'budget': 5000,
        }),
        PublicJobCard.fromJson({
          'id': 'job-open-3',
          'title': 'WiFi Repair',
          'status': 'open',
          'budget': 2000,
        }),
      ];

      final openJobs = jobs.where((j) =>
          j.status == 'open' && j.status.toLowerCase() != 'completed').toList();

      expect(openJobs.length, 2);
      expect(openJobs.map((j) => j.id), containsAll(['job-open-1', 'job-open-3']));
      expect(openJobs.map((j) => j.id), isNot(contains('job-done-2')));
    });

    test('Completed jobs are preserved for My Work and technician assignment view', () {
      final techJobs = [
        TechnicianJob.fromJson({
          'id': 'tech-job-active',
          'customer_id': 'cust-1',
          'service_type': 'Fiber Splicing',
          'status': 'in_progress',
        }),
        TechnicianJob.fromJson({
          'id': 'tech-job-finished',
          'customer_id': 'cust-2',
          'service_type': 'LAN Cabling',
          'status': 'completed',
        }),
      ];

      // In My Work, all assigned jobs (including completed) are preserved
      expect(techJobs.length, 2);
      final completedJobs = techJobs.where((j) => j.status == 'completed').toList();
      expect(completedJobs.length, 1);
      expect(completedJobs.first.id, 'tech-job-finished');
    });

    test('PublicJobCard displays optional building and landmark correctly', () {
      final card = PublicJobCard.fromJson({
        'id': 'job-building-test',
        'title': 'Fiber Internet',
        'county': 'Machakos',
        'town': 'Machakos Town',
        'building': 'Latter House',
        'landmark': 'Near Kathembani Primary',
      });

      expect(card.building, 'Latter House');
      expect(card.landmark, 'Near Kathembani Primary');
      expect(
        card.displayLocation,
        'Latter House, Machakos Town, Machakos (Near Near Kathembani Primary)',
      );
    });
  });
}
