import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/core/diagnostics/diagnostic_queue.dart';
import 'package:ispilo_lite/core/security/deep_link_guard.dart';
import 'package:ispilo_lite/core/security/input_validators.dart';
import 'package:ispilo_lite/core/security/log_redactor.dart';
import 'package:ispilo_lite/core/security/url_allowlist.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('phone validation', () {
    test('normalises Kenyan mobile formats to E.164', () {
      expect(
        AppValidators.normalizeKenyanPhone('0712 345 678'),
        '+254712345678',
      );
      expect(
        AppValidators.normalizeKenyanPhone('254712345678'),
        '+254712345678',
      );
      expect(AppValidators.normalizeKenyanPhone('712345678'), '+254712345678');
      expect(
        AppValidators.normalizeKenyanPhone('+254 712 345 678'),
        '+254712345678',
      );
    });

    test('rejects malformed or non-mobile numbers', () {
      expect(AppValidators.normalizeKenyanPhone('12345'), isNull);
      expect(AppValidators.normalizeKenyanPhone('+254812345678'), isNull);
      expect(AppValidators.phone(''), isNotNull);
      expect(AppValidators.phone('0712345678'), isNull);
    });
  });

  group('input validation', () {
    test('OTP is exactly six digits', () {
      expect(AppValidators.otp('123456'), isNull);
      expect(AppValidators.otp('12345'), isNotNull);
      expect(AppValidators.otp('12345a'), isNotNull);
    });

    test('names and emails are bounded and sane', () {
      expect(AppValidators.name('Amina'), isNull);
      expect(AppValidators.name('A'), isNotNull);
      expect(AppValidators.email('amina@example.com'), isNull);
      expect(AppValidators.email('not-an-email'), isNotNull);
      expect(AppValidators.email(''), isNull);
    });

    test('money never becomes negative or over-precise', () {
      expect(AppValidators.money('1,250.50'), isNull);
      expect(AppValidators.money('12.345'), isNotNull);
      expect(AppValidators.money('-1'), isNotNull);
      expect(AppValidators.money('not money'), isNotNull);
    });

    test('UUIDs are parseable', () {
      expect(
        AppValidators.uuid('123e4567-e89b-12d3-a456-426614174000'),
        isNull,
      );
      expect(AppValidators.uuid('not-a-uuid'), isNotNull);
    });

    test('LIKE wildcards are escaped for literal search', () {
      final escaped = AppValidators.escapeLike(r'50%_off\');
      expect(escaped, contains(r'\%'));
      expect(escaped, contains(r'\_'));
      expect(escaped, contains(r'\\'));
    });
  });

  group('URL allowlist', () {
    test('accepts owned HTTPS hosts', () {
      expect(
        UrlAllowlist.isAllowed('https://lite.ispilo.co.ke/jobs/123'),
        isTrue,
      );
      expect(
        UrlAllowlist.isAllowed('https://ispilo.co.ke/assets/provider.png'),
        isTrue,
      );
    });

    test('rejects HTTP, userinfo, and lookalike hosts', () {
      expect(UrlAllowlist.isAllowed('http://lite.ispilo.co.ke'), isFalse);
      expect(UrlAllowlist.isAllowed('https://user@lite.ispilo.co.ke'), isFalse);
      expect(
        UrlAllowlist.isAllowed('https://lite.ispilo.co.ke.evil.example'),
        isFalse,
      );
      expect(UrlAllowlist.isAllowed('https://cdn.ispilo.co.ke/x'), isFalse);
      expect(
        UrlAllowlist.isAllowed('https://media.ispilo.co.ke/profiles/demo.jpg'),
        isTrue,
      );
    });
  });

  group('deep links', () {
    const jobId = '123e4567-e89b-12d3-a456-426614174000';

    test('parses owned HTTPS and custom-scheme job links', () {
      final https = DeepLinkGuard.parse(
        Uri.parse('https://lite.ispilo.co.ke/jobs/$jobId'),
      );
      expect(https?.type, DeepLinkType.job);
      expect(https?.id, jobId);

      final custom = DeepLinkGuard.parse(Uri.parse('ispilo://jobs/$jobId'));
      expect(custom?.type, DeepLinkType.job);
      expect(custom?.id, jobId);
    });

    test('rejects unknown hosts, paths, and malformed ids', () {
      expect(
        DeepLinkGuard.parse(Uri.parse('https://evil.example/jobs/$jobId')),
        isNull,
      );
      expect(
        DeepLinkGuard.parse(Uri.parse('https://lite.ispilo.co.ke/jobs/abc')),
        isNull,
      );
      expect(DeepLinkGuard.parse(Uri.parse('ispilo://unknown/$jobId')), isNull);
    });

    test('pairing links require a valid job, code, and amount', () {
      final valid = PairingLink.from(
        Uri.parse('ispilo://pairing?job=$jobId&code=abc123&amount=1200'),
      );
      expect(valid?.jobId, jobId);
      expect(valid?.code, 'abc123');
      expect(valid?.amount, 1200);

      expect(
        PairingLink.from(Uri.parse('ispilo://pairing?job=$jobId')),
        isNull,
      );
      expect(
        PairingLink.from(
          Uri.parse('ispilo://pairing?job=$jobId&code=abc&amount=-1'),
        ),
        isNull,
      );
    });
  });

  group('log redaction', () {
    test('removes bearer tokens, JWTs, phones, and emails', () {
      final redacted = LogRedactor.text(
        'Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.abc123 '
        '+254712345678 amina@example.com',
      );
      expect(redacted, isNot(contains('eyJhbGci')));
      expect(redacted, isNot(contains('+254712345678')));
      expect(redacted, isNot(contains('amina@example.com')));
      expect(redacted, contains('[redacted]'));
    });

    test('redacts sensitive map keys recursively', () {
      final value = LogRedactor.value({
        'phone': '+254712345678',
        'access_token': 'secret',
        'nested': {'otp': '123456', 'name': 'Amina'},
      }) as Map<String, Object?>;

      expect(value['phone'], '[redacted]');
      expect(value['access_token'], '[redacted]');
      final nested = value['nested'] as Map<String, Object?>;
      expect(nested['otp'], '[redacted]');
      expect(nested['name'], 'Amina');
    });

    test('never logs authorization or cookie headers', () {
      final headers = LogRedactor.headers({
        'Authorization': 'Bearer secret',
        'Cookie': 'session=secret',
        'Accept': 'application/json',
      });
      expect(headers['Authorization'], '[redacted]');
      expect(headers['Cookie'], '[redacted]');
      expect(headers['Accept'], 'application/json');
    });

    test('redacts media tickets in raw, query, encoded, and nested forms', () {
      final ticket = List.filled(64, 'a').join();
      final text = LogRedactor.text(
        'https://worker.example/media/key?mt=$ticket '
        'next%3Fmt%3D$ticket raw=$ticket',
      );
      expect(text, isNot(contains(ticket)));
      final nested = LogRedactor.value({
        'data': {
          'ticket': ticket,
          'headers': {'x-media-access-ticket': ticket},
        },
      }).toString();
      expect(nested, isNot(contains(ticket)));
      final headers = LogRedactor.headers({'X-Media-Access-Ticket': ticket});
      expect(headers.values.single, '[redacted]');
    });

    test('route logs omit object IDs and query parameters', () {
      final path = LogRedactor.path(
        Uri.parse(
          'https://lite.ispilo.co.ke/api/v1/jobs/'
          '123e4567-e89b-12d3-a456-426614174000?phone=+254712345678',
        ),
      );
      expect(path, '/api/v1/jobs/:id');
      expect(path, isNot(contains('123e4567')));
      expect(path, isNot(contains('+254')));
    });
  });

  group('diagnostic queue', () {
    test('stores only a safe route template for offline failures', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final preferences = await SharedPreferences.getInstance();
      final queue = DiagnosticQueue(preferences);
      const jobId = '123e4567-e89b-12d3-a456-426614174000';
      final request = RequestOptions(
        baseUrl: 'https://lite.ispilo.co.ke/api/v1',
        path: '/jobs/$jobId',
        queryParameters: {'phone': '+254712345678'},
        headers: {'X-Request-Id': 'req-123'},
      );

      await queue.recordNetworkFailure(
        DioException(
          requestOptions: request,
          type: DioExceptionType.connectionError,
          message: 'offline +254712345678',
        ),
      );

      final events = await queue.readPending();
      expect(events, hasLength(1));
      expect(events.single.route, '/api/v1/jobs/:id');
      expect(events.single.kind, 'network_unavailable');
      expect(jsonEncode(events.single.toJson()), isNot(contains('+254')));
      expect(jsonEncode(events.single.toJson()), isNot(contains(jobId)));
    });
  });
}
