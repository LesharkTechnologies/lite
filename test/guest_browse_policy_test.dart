import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/app/guest_browse_policy.dart';

void main() {
  group('guest browsing route policy', () {
    test('allows public discovery, profiles, social, stack and settings', () {
      for (final route in [
        '/',
        '/marketplace?kind=isp',
        '/mall',
        '/mall?q=router',
        '/mall/listing/listing-1',
        '/mall/shop/machakos-fiber',
        '/compare-plans?county=Nairobi',
        '/area-check',
        '/search?q=fiber',
        '/speed-test',
        '/market-summary',
        '/briefings',
        '/briefings/123',
        '/isps/isp-1',
        '/providers/isp-1',
        '/technicians/tech-1',
        '/tech/tech-1',
        '/social',
        '/social/posts/post-1',
        '/social/user/user-1',
        '/stack',
        '/stack/search',
        '/stack/categories',
        '/stack/categories/fiber',
        '/stack/questions/q-1',
        '/stack/questions/q-1/answers/a-1',
        '/stack/profile/user-1',
        '/settings',
        '/content/privacy',
        '/quotation/ILO7K4M92X8P',
        '/jobs/job-1',
      ]) {
        expect(isGuestBrowsePath(route), isTrue, reason: route);
      }
    });

    test('keeps private and write routes behind sign-in', () {
      for (final route in [
        '/requests',
        '/requests/new',
        '/requests/new?isp_id=isp-1',
        '/installations/new',
        '/requests/req-1',
        '/quotations',
        '/quotations/new',
        '/jobs/job-1/chat',
        '/chats',
        '/notifications',
        '/profile',
        '/admin',
        '/mall/admin',
        '/billing-systems',
        '/provider-portal',
        '/referrals',
        '/saved',
        '/my/subscriptions',
        '/social/create',
        '/social/chat/user-1',
        '/stack/questions/ask',
        '/stack/questions/q-1/answer',
        '/stack/questions/q-1/edit',
        '/stack/questions/q-1/history',
        '/stack/settings',
        '/stack/hidden',
        '/stack/admin/moderation',
        '/sign-in',
        '/sign-in?next=/requests/new',
        '/register',
        '/verify-phone',
      ]) {
        expect(isGuestBrowsePath(route), isFalse, reason: route);
      }
    });

    test('rejects external and malformed locations', () {
      expect(isGuestBrowsePath('https://evil.example/'), isFalse);
      expect(isGuestBrowsePath('//evil.example/'), isFalse);
      expect(isGuestBrowsePath('javascript:alert(1)'), isFalse);
      expect(isGuestBrowsePath(''), isFalse);
    });

    test('safe guest destination only returns public local routes', () {
      expect(
        safeGuestBrowseDestination('/social/posts/p1'),
        '/social/posts/p1',
      );
      expect(
        safeGuestBrowseDestination('/marketplace?kind=isp'),
        '/marketplace?kind=isp',
      );
      expect(safeGuestBrowseDestination('/isps/isp-1'), '/isps/isp-1');
      expect(
        safeGuestBrowseDestination('/mall/listing/listing-1'),
        '/mall/listing/listing-1',
      );
      expect(
        safeGuestBrowseDestination('/mall/shop/machakos-fiber'),
        '/mall/shop/machakos-fiber',
      );
      expect(safeGuestBrowseDestination('/requests/new'), null);
      expect(safeGuestBrowseDestination('/chats'), null);
      expect(safeGuestBrowseDestination('/sign-in'), null);
      expect(safeGuestBrowseDestination('//evil.example'), null);
      expect(safeGuestBrowseDestination('https://evil.example'), null);
    });

    test('post-auth redirects preserve local routes but reject auth loops', () {
      expect(
        safePostAuthDestination('/requests/new?isp_id=isp-1'),
        '/requests/new?isp_id=isp-1',
      );
      expect(safePostAuthDestination('/jobs/job-1/chat'), '/jobs/job-1/chat');
      expect(safePostAuthDestination('/sign-in'), null);
      expect(safePostAuthDestination('/register'), null);
      expect(safePostAuthDestination('//evil.example'), null);
      expect(safePostAuthDestination('https://evil.example/path'), null);
    });
  });
}
