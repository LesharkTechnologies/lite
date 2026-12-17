import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/core/errors/app_error_mapper.dart';
import 'package:ispilo_lite/core/network/auth_interceptor.dart';
import 'package:ispilo_lite/core/security/auth_session_coordinator.dart';
import 'package:ispilo_lite/core/security/secure_token_store.dart';
import 'package:ispilo_lite/core/system/app_runtime_status.dart';
import 'package:ispilo_lite/features/chat/data/realtime_ticket.dart';
import 'package:ispilo_lite/features/media/media_repository.dart';

class _MemoryStore implements TokenStore {
  _MemoryStore([this._pair]);
  TokenPair? _pair;
  @override
  Future<TokenPair?> read() async => _pair;
  @override
  Future<void> write(TokenPair tokens) async => _pair = tokens;
  @override
  Future<void> clear() async => _pair = null;
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);
  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);
}

void main() {
  group('vNext API Integration Regression Tests', () {
    test('AppErrorMapper surfaces 413, 415, 429 Retry-After, and 503 states', () {
      final req = RequestOptions(path: '/test');

      final err413 = DioException(
        requestOptions: req,
        type: DioExceptionType.badResponse,
        response: Response(requestOptions: req, statusCode: 413),
      );
      expect(AppErrorMapper.message(err413), contains('too large'));

      final err415 = DioException(
        requestOptions: req,
        type: DioExceptionType.badResponse,
        response: Response(requestOptions: req, statusCode: 415),
      );
      expect(AppErrorMapper.message(err415), contains('Unsupported file format'));

      final err429 = DioException(
        requestOptions: req,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: req,
          statusCode: 429,
          headers: Headers.fromMap({
            'retry-after': ['45'],
          }),
        ),
      );
      expect(AppErrorMapper.message(err429), contains('45s'));

      final err503Maint = DioException(
        requestOptions: req,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: req,
          statusCode: 503,
          data: {'error': 'maintenance_mode', 'retry_after': 120},
        ),
      );
      expect(AppErrorMapper.message(err503Maint), contains('maintenance'));

      final err503Feat = DioException(
        requestOptions: req,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: req,
          statusCode: 503,
          data: {'error': 'feature_disabled', 'feature': 'social_feed'},
        ),
      );
      expect(AppErrorMapper.message(err503Feat), contains('unavailable'));
    });

    test('MediaModerationState maps backend lifecycle statuses cleanly', () {
      expect(
        MediaModerationState.fromBackend('pending'),
        MediaModerationState.uploading,
      );
      expect(
        MediaModerationState.fromBackend('pending_review'),
        MediaModerationState.pendingReview,
      );
      expect(
        MediaModerationState.fromBackend('scanning'),
        MediaModerationState.scanning,
      );
      expect(
        MediaModerationState.fromBackend('approved'),
        MediaModerationState.approved,
      );
      expect(
        MediaModerationState.fromBackend('published'),
        MediaModerationState.approved,
      );
      expect(
        MediaModerationState.fromBackend('rejected'),
        MediaModerationState.rejected,
      );
      expect(
        MediaModerationState.fromBackend('failed'),
        MediaModerationState.failed,
      );
    });

    test('AuthInterceptor recovers 409 refresh race if newer token exists', () async {
      final store = _MemoryStore(
        const TokenPair(accessToken: 'old-access', refreshToken: 'r1'),
      );
      final sessions = AuthSessionCoordinator(store);
      final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'));
      var expiredCalled = false;

      dio.httpClientAdapter = _Adapter((options) async {
        final auth = options.headers['Authorization'];
        if (auth == 'Bearer fresh-access') {
          return ResponseBody.fromString('{"ok":true}', 200);
        }
        return ResponseBody.fromString('{"error":"unauthorized"}', 401);
      });

      dio.interceptors.add(
        AuthInterceptor(
          dio: dio,
          tokens: store,
          sessions: sessions,
          apiHost: 'lite.ispilo.co.ke',
          onSessionExpired: () async => expiredCalled = true,
          refresh: (token) async {
            // Simulate another concurrent tab rotating the token first, then
            // returning 409 Conflict to this caller.
            await store.write(
              const TokenPair(accessToken: 'fresh-access', refreshToken: 'r2'),
            );
            final req = RequestOptions(path: '/auth/refresh');
            throw DioException(
              requestOptions: req,
              type: DioExceptionType.badResponse,
              response: Response(requestOptions: req, statusCode: 409),
            );
          },
        ),
      );

      final res = await dio.get<Object?>('/me');
      expect(res.statusCode, 200);
      expect(expiredCalled, isFalse);
      expect((await store.read())?.accessToken, 'fresh-access');
    });

    test('requestRealtimeTicketResult stops reconnect on 401 and sends scope', () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'));
      dio.httpClientAdapter = _Adapter((options) async {
        expect(options.path, '/realtime/socket-ticket');
        if (options.data is Map && (options.data as Map)['scope'] == 'chat') {
          return ResponseBody.fromString(
            '{"success":true,"data":{"ticket":"tk-123"}}',
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        return ResponseBody.fromString('{"error":"revoked"}', 401);
      });

      final ok = await requestRealtimeTicketResult(dio, scope: 'chat');
      expect(ok.ticket, 'tk-123');
      expect(ok.unauthorized, isFalse);

      final revoked = await requestRealtimeTicketResult(dio, scope: 'support');
      expect(revoked.ticket, isNull);
      expect(revoked.unauthorized, isTrue);
    });

    test('RealtimeBackoff grows exponentially with bounded cap', () {
      final backoff = RealtimeBackoff(baseSeconds: 2, maxSeconds: 30);
      final d1 = backoff.nextDelay();
      final d2 = backoff.nextDelay();
      final d3 = backoff.nextDelay();
      expect(d1.inSeconds, 2);
      expect(d2.inSeconds, 4);
      expect(d3.inSeconds, 8);
      backoff.reset();
      expect(backoff.nextDelay().inSeconds, 2);
    });

    test('AppRuntimeStatus evaluates feature flags safely', () {
      const empty = AppRuntimeStatus();
      expect(empty.isFeatureEnabled(AppCapability.socialFeed), isTrue);

      const configured = AppRuntimeStatus(
        features: {
          AppCapability.socialFeed: false,
          AppCapability.newRegistration: true,
        },
      );
      expect(configured.isFeatureEnabled(AppCapability.socialFeed), isFalse);
      expect(configured.isFeatureEnabled(AppCapability.newRegistration), isTrue);
      expect(configured.isFeatureEnabled(AppCapability.stack), isTrue);
    });
  });
}
