import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/core/network/media_url_policy.dart';

void main() {
  const uuid = '123e4567-e89b-12d3-a456-426614174000';
  const name = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  String url(String path) => 'https://lite.ispilo.co.ke/media/$path';

  group('strict media URL policy', () {
    test('accepts protected and public categories', () {
      expect(
        MediaUrlPolicy.parse(
          url('ispilolite/social/images/$uuid/2026/12/$name.jpg'),
        )?.access,
        MediaAccess.protected,
      );
      expect(
        MediaUrlPolicy.parse(
          url('ispilolite/social/videos/$uuid/2026/12/$name.mp4'),
        )?.access,
        MediaAccess.protected,
      );
      expect(
        MediaUrlPolicy.parse(url('ispilolite/chat/$uuid/2026/12/$name.webp'))
            ?.access,
        MediaAccess.protected,
      );
      expect(
        MediaUrlPolicy.parse(
          url('ispilolite/stack-attachments/$uuid/2026/12/$name.png'),
        )?.access,
        MediaAccess.publicMedia,
      );
      expect(
        MediaUrlPolicy.parse(
          url('ispilolite/mall/images/$uuid/2026/12/$name.jpg'),
        )?.access,
        MediaAccess.publicMedia,
      );
      expect(
        MediaUrlPolicy.parse(
          url('ispilolite/mall/videos/$uuid/2026/12/$name.mp4'),
        )?.access,
        MediaAccess.publicMedia,
      );
      expect(
        MediaUrlPolicy.parse(
          url('ispilolite/mall/logos/$uuid/2026/12/$name.png'),
        )?.access,
        MediaAccess.publicMedia,
      );
      expect(
        MediaUrlPolicy.parse(
          url('ispilolite/mall/videos/$uuid/2026/12/$name.jpg'),
        ),
        isNull,
      );
      for (final category in [
        'profiles',
        'showcase-portfolio',
        'promotions',
        'isp-logos',
        'billing-logos',
        'reviews',
      ]) {
        expect(
          MediaUrlPolicy.parse(
            url('ispilolite/$category/$uuid/2026/12/$name.jpg'),
          )?.access,
          MediaAccess.publicMedia,
        );
      }
      for (final category in [
        'installation-proofs',
        'job-requests',
        'identity-documents',
        'documents',
      ]) {
        expect(
          MediaUrlPolicy.parse(
            url('ispilolite/$category/$uuid/2026/12/$name.jpg'),
          )?.access,
          MediaAccess.protected,
        );
      }
    });

    test('rejects hostile origins and ambiguous URLs', () {
      final path = 'media/ispilolite/social/images/$uuid/2026/12/$name.jpg';
      expect(MediaUrlPolicy.parse('https://evil.example/$path'), isNull);
      expect(MediaUrlPolicy.parse('http://lite.ispilo.co.ke/$path'), isNull);
      expect(
        MediaUrlPolicy.parse('https://user@lite.ispilo.co.ke/$path'),
        isNull,
      );
      expect(
        MediaUrlPolicy.parse('https://lite.ispilo.co.ke:444/$path'),
        isNull,
      );
      expect(
        MediaUrlPolicy.parse('https://lite.ispilo.co.ke/$path?x=1'),
        isNull,
      );
      expect(MediaUrlPolicy.parse('https://lite.ispilo.co.ke/$path#x'), isNull);
      expect(
        MediaUrlPolicy.parse('https://lite.ispilo.co.ke/media/%2e%2e/$path'),
        isNull,
      );
      expect(
        MediaUrlPolicy.parse(
          'https://lite.ispilo.co.ke/media/ispilolite%2fsocial/images/$uuid/2026/12/$name.jpg',
        ),
        isNull,
      );
    });

    test('rejects malformed keys and unsupported formats', () {
      expect(
        MediaUrlPolicy.parse(
          url('ispilolite/social/images/not-a-uuid/2026/12/$name.jpg'),
        ),
        isNull,
      );
      expect(
        MediaUrlPolicy.parse(
          url('ispilolite/social/images/$uuid/2026/13/$name.jpg'),
        ),
        isNull,
      );
      expect(
        MediaUrlPolicy.parse(
          url('ispilolite/social/images/$uuid/2026/12/short.jpg'),
        ),
        isNull,
      );
      expect(
        MediaUrlPolicy.parse(
          url('ispilolite/social/images/$uuid/2026/12/$name.gif'),
        ),
        isNull,
      );
      expect(
        MediaUrlPolicy.parse(
          url('ispilolite/social/audio/$uuid/2026/12/$name.mp4'),
        ),
        isNull,
      );
    });
  });
}
