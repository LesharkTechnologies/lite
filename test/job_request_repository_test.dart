import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/features/requests/data/job_request_repository.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('JobRequestRepository', () {
    test('create sends payload without photo_urls and appends photos to description', () async {
      RequestOptions? capturedOptions;
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter((options) async {
        capturedOptions = options;
        return ResponseBody.fromString(
          '{"success":true,"data":{"id":"job-123","status":"open"}}',
          201,
          headers: {
            'content-type': ['application/json'],
          },
        );
      });

      final repo = JobRequestRepository(dio);
      final result = await repo.create(
        county: 'Machakos',
        town: 'Kathemboni',
        serviceType: 'Internet installation',
        mode: 'broadcast',
        idempotencyKey: 'idemp-1',
        village: 'Sephkims',
        budget: 3000,
        speedMbps: 20,
        photoUrls: ['https://example.com/p1.jpg', 'https://example.com/p2.jpg'],
      );

      expect(result.id, 'job-123');
      expect(result.status, 'open');
      expect(capturedOptions, isNotNull);
      final data = capturedOptions!.data as Map<String, dynamic>;
      
      // Crucial: photo_urls must NOT be sent as a root field
      expect(data.containsKey('photo_urls'), isFalse);
      expect(data['request_type'], 'internet');
      expect(data['county'], 'Machakos');
      expect(data['town'], 'Kathemboni');
      expect(data['village'], 'Sephkims');
      expect(data['budget'], 3000);
      expect(data['speed_mbps'], 20);
      expect(data['description'], contains('https://example.com/p1.jpg'));
      expect(data['description'], contains('https://example.com/p2.jpg'));
    });

    test('createInstallation sends payload without photo_urls', () async {
      RequestOptions? capturedOptions;
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter((options) async {
        capturedOptions = options;
        return ResponseBody.fromString(
          '{"success":true,"data":{"id":"install-456","status":"open"}}',
          201,
          headers: {
            'content-type': ['application/json'],
          },
        );
      });

      final repo = JobRequestRepository(dio);
      final result = await repo.createInstallation(
        county: 'Nairobi',
        town: 'Westlands',
        serviceType: 'Internet installation',
        idempotencyKey: 'idemp-2',
        budget: 5000,
        speedMbps: 50,
      );

      expect(result.id, 'install-456');
      final data = capturedOptions!.data as Map<String, dynamic>;
      expect(data.containsKey('photo_urls'), isFalse);
      expect(data['county'], 'Nairobi');
      expect(data['mode'], 'broadcast');
    });

    test('createTechnicianRequest sends payload without photo_urls', () async {
      RequestOptions? capturedOptions;
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter((options) async {
        capturedOptions = options;
        return ResponseBody.fromString(
          '{"success":true,"data":{"id":"tech-job-789","status":"open"}}',
          201,
          headers: {
            'content-type': ['application/json'],
          },
        );
      });

      final repo = JobRequestRepository(dio);
      final result = await repo.createTechnicianRequest(
        technicianId: 'tech-1',
        county: 'Kiambu',
        town: 'Thika',
        serviceType: 'Router configuration',
        idempotencyKey: 'idemp-3',
      );

      expect(result.id, 'tech-job-789');
      final data = capturedOptions!.data as Map<String, dynamic>;
      expect(data.containsKey('photo_urls'), isFalse);
      expect(data['service_type'], 'Router configuration');
    });

    test('captures server message on 400 error', () async {
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter((options) async {
        return ResponseBody.fromString(
          '{"success":false,"message":"Custom validation error"}',
          400,
          headers: {
            'content-type': ['application/json'],
          },
        );
      });

      final repo = JobRequestRepository(dio);
      expect(
        () => repo.create(
          county: 'Machakos',
          town: 'Kathemboni',
          serviceType: 'Internet installation',
          mode: 'broadcast',
          idempotencyKey: 'idemp-4',
        ),
        throwsA(isA<JobRequestFailure>().having(
          (f) => f.safeMessage,
          'safeMessage',
          'Custom validation error',
        )),
      );
    });
  });
}
