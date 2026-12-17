import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/features/requests/data/customer_requests_repository.dart';
import 'package:ispilo_lite/widgets/county_picker_sheet.dart';

void main() {
  group('CountyPickerSheet', () {
    test('contains all 47 counties of Kenya', () {
      expect(CountyPickerSheet.counties.length, 47);
      expect(CountyPickerSheet.counties.contains('Machakos'), isTrue);
      expect(CountyPickerSheet.counties.contains('Nairobi'), isTrue);
      expect(CountyPickerSheet.counties.contains('Mombasa'), isTrue);
      expect(CountyPickerSheet.counties.contains('Kiambu'), isTrue);
    });

    test('sorts prefix matches first when searching', () {
      const query = 'ki';
      final matches = CountyPickerSheet.counties
          .where((county) => county.toLowerCase().contains(query))
          .toList(growable: false)
        ..sort((a, b) {
          final aStarts = a.toLowerCase().startsWith(query);
          final bStarts = b.toLowerCase().startsWith(query);
          if (aStarts && !bStarts) return -1;
          if (!aStarts && bStarts) return 1;
          return a.compareTo(b);
        });

      // Counties starting with 'Ki' must precede counties only containing 'ki'
      expect(matches.first.startsWith('Ki'), isTrue);
      for (int i = 0; i < matches.length - 1; i++) {
        if (matches[i].toLowerCase().startsWith(query) &&
            !matches[i + 1].toLowerCase().startsWith(query)) {
          // After this point, no element should start with 'ki'
          for (int j = i + 1; j < matches.length; j++) {
            expect(matches[j].toLowerCase().startsWith(query), isFalse);
          }
          break;
        }
      }
    });
  });

  group('Request sorting by county', () {
    test('sorts requests matching selected county to the top', () {
      final now = DateTime.now();
      final r1 = CustomerJobRequest(
        id: '1',
        serviceType: 'Internet installation',
        county: 'Nairobi',
        town: 'Westlands',
        village: '',
        status: 'open',
        budget: 3000,
        createdAt: now.subtract(const Duration(hours: 1)),
        mode: 'broadcast',
        description: '',
        speedMbps: 20,
        photoUrls: const [],
      );
      final r2 = CustomerJobRequest(
        id: '2',
        serviceType: 'Internet installation',
        county: 'Machakos',
        town: 'Kathemboni',
        village: 'Sephkims',
        status: 'open',
        budget: 3000,
        createdAt: now.subtract(const Duration(hours: 2)),
        mode: 'broadcast',
        description: '',
        speedMbps: 20,
        photoUrls: const [],
      );
      final r3 = CustomerJobRequest(
        id: '3',
        serviceType: 'Wi-Fi setup',
        county: 'Mombasa',
        town: 'Nyali',
        village: '',
        status: 'open',
        budget: 2000,
        createdAt: now,
        mode: 'broadcast',
        description: '',
        speedMbps: 10,
        photoUrls: const [],
      );

      final requests = [r1, r2, r3];
      const selectedCounty = 'Machakos';

      final sorted = [...requests]..sort((a, b) {
        final aMatches = a.county.trim().toLowerCase() == selectedCounty.toLowerCase();
        final bMatches = b.county.trim().toLowerCase() == selectedCounty.toLowerCase();
        if (aMatches && !bMatches) return -1;
        if (!aMatches && bMatches) return 1;
        final aDate = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bDate = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bDate.compareTo(aDate);
      });

      // Machakos request must be first even though r3 is newer
      expect(sorted.first.id, '2');
      expect(sorted.first.county, 'Machakos');
      // Then newest among remaining
      expect(sorted[1].id, '3');
      expect(sorted[2].id, '1');
    });
  });
}
