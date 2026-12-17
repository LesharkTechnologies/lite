import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/features/discovery/data/isp_card.dart';
import 'package:ispilo_lite/features/discovery/data/isp_details.dart';
import 'package:ispilo_lite/features/isp/data/isp_package_model.dart';

void main() {
  group('IspPackageModel', () {
    test('parses Home package JSON correctly', () {
      final json = {
        'id': 'pkg-1',
        'name': 'Bronze Home 10',
        'category': 'pppoe',
        'speed_value': 10.0,
        'speed_unit': 'Mbps',
        'base_price': 1500.0,
        'billing_cycle': 'monthly',
        'capacity_type': 'unlimited',
        'description': 'Standard home internet',
        'tier': 'home',
        'is_active': true,
      };

      final model = IspPackageModel.fromJson(json);
      expect(model.id, equals('pkg-1'));
      expect(model.name, equals('Bronze Home 10'));
      expect(model.isHomePackage, isTrue);
      expect(model.isBusinessPackage, isFalse);
      expect(model.formattedSpeed, equals('10 Mbps'));
      expect(model.formattedPrice, equals('KES 1500/mo'));
      expect(model.isActive, isTrue);
    });

    test('parses Business package JSON and detects business category', () {
      final json = {
        'id': 'pkg-biz-1',
        'name': 'Biz Pro 50',
        'category': 'pppoe',
        'speed_value': 50.0,
        'speed_unit': 'Mbps',
        'base_price': 8500.0,
        'billing_cycle': 'monthly',
        'capacity_type': 'unlimited',
        'description': 'Dedicated SMB bandwidth',
        'tier': 'business',
        'is_active': true,
      };

      final model = IspPackageModel.fromJson(json);
      expect(model.id, equals('pkg-biz-1'));
      expect(model.isBusinessPackage, isTrue);
      expect(model.isHomePackage, isFalse);
      expect(model.formattedSpeed, equals('50 Mbps'));
      expect(model.formattedPrice, equals('KES 8500/mo'));
    });

    test('provides 5 standard Home starter templates', () {
      final homeTemplates = IspPackageModel.standardHomeTemplates;
      expect(homeTemplates.length, equals(5));
      for (final t in homeTemplates) {
        expect(t['speed_value'], isPositive);
        expect(t['base_price'], isPositive);
        expect(t['speed_unit'], equals('Mbps'));
        expect(t['tier'], equals('home'));
      }
    });

    test('provides 5 standard Business starter templates', () {
      final bizTemplates = IspPackageModel.standardBusinessTemplates;
      expect(bizTemplates.length, equals(5));
      for (final t in bizTemplates) {
        expect(t['speed_value'], isPositive);
        expect(t['base_price'], isPositive);
        expect(t['speed_unit'], equals('Mbps'));
        expect(t['tier'], equals('business'));
      }
    });
  });

  group('IspProfile & Working Counties', () {
    test('parses main county and all coverage areas', () {
      final json = {
        'id': 'isp-123',
        'name': 'SafariNet Fiber',
        'county': 'Nairobi',
        'sub_county': 'Westlands',
        'coverage_areas': ['Nairobi', 'Kiambu', 'Machakos', 'Nakuru'],
        'rating': 4.8,
        'review_count': 42,
        'technicians_available': 6,
        'identity_status': 'business_verified',
      };

      final profile = IspProfile.fromJson(json);
      expect(profile.county, equals('Nairobi'));
      expect(profile.subCounty, equals('Westlands'));
      expect(
        profile.coverageAreas,
        containsAll(['Nairobi', 'Kiambu', 'Machakos', 'Nakuru']),
      );
      expect(profile.verified, isTrue);

      final cardData = profile.toEntityCard();
      expect(cardData.title, equals('SafariNet Fiber'));
      expect(cardData.meta, contains('Main county: Nairobi'));
      expect(cardData.chips, contains('4 counties served'));
    });
  });

  group('IspCard & Discovery EntityCard', () {
    test('formats main county on card correctly', () {
      final card = IspCard(
        id: 'isp-99',
        name: 'SpeedyNet',
        imageUrl: null,
        rating: 4.5,
        reviewCount: 12,
        county: 'Mombasa',
        subCounty: 'Nyali',
        town: 'Mombasa',
        startingPrice: 2000,
        techniciansCount: 3,
        identityStatus: 'verified',
        badgeLabel: 'Verified',
        isActive: true,
      );

      final entityCard = card.toEntityCard();
      expect(entityCard.title, equals('SpeedyNet'));
      expect(entityCard.meta, contains('Main: Mombasa'));
      expect(entityCard.chips, contains('📍 Mombasa'));
    });
  });

  group('IspPackage category detection', () {
    test('detects home vs business packages', () {
      const homePkg = IspPackage(
        id: 'p1',
        name: 'Silver Home 20',
        category: 'pppoe',
        speed: '20 Mbps',
        price: 2500,
        billingCycle: 'monthly',
        description: 'Home internet',
        tier: 'home',
      );
      expect(homePkg.isHomePackage, isTrue);
      expect(homePkg.isBusinessPackage, isFalse);

      const bizPkg = IspPackage(
        id: 'p2',
        name: 'Enterprise Leased Line',
        category: 'pppoe',
        speed: '100 Mbps',
        price: 15000,
        billingCycle: 'monthly',
        description: 'Corporate connection',
        tier: 'enterprise',
      );
      expect(bizPkg.isBusinessPackage, isTrue);
      expect(bizPkg.isHomePackage, isFalse);
    });
  });
}
