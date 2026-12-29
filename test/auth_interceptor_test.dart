import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/core/network/auth_api.dart';
import 'package:ispilo_lite/core/network/auth_interceptor.dart';
import 'package:ispilo_lite/core/network/session_token_refresher.dart';
import 'package:ispilo_lite/core/security/secure_token_store.dart';
import 'package:ispilo_lite/core/security/auth_session_coordinator.dart';

void main() {
  test('parallel 401s refresh once and retry both requests', () async {
    final store = _MemoryTokenStore(
      TokenPair(accessToken: 'old', refreshToken: 'refresh'),
    );
    final adapter = _AuthAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    var refreshCalls = 0;

    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        tokens: store,
        refresh: (refreshToken) async {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return const RefreshResult(
            accessToken: 'new',
            refreshToken: 'rotated-refresh',
          );
        },
        apiHost: 'lite.ispilo.co.ke',
      ),
    );

    final responses = await Future.wait([
      dio.get<Object?>('/jobs'),
      dio.get<Object?>('/jobs'),
    ]);

    expect(responses.map((response) => response.statusCode), everyElement(200));
    expect(refreshCalls, 1);
    expect(adapter.requests, 4);
    expect(store.pair?.accessToken, 'new');
    expect(store.pair?.refreshToken, 'rotated-refresh');
  });

  test('a failed refresh clears the session and notifies once', () async {
    final store = _MemoryTokenStore(
      TokenPair(accessToken: 'old', refreshToken: 'refresh'),
    );
    final adapter = _AuthAdapter(alwaysUnauthorized: true);
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    var refreshCalls = 0;
    var expiredCalls = 0;

    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        tokens: store,
        refresh: (refreshToken) async {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return null;
        },
        apiHost: 'lite.ispilo.co.ke',
        onSessionExpired: () async {
          expiredCalls++;
        },
      ),
    );

    await Future.wait([
      expectLater(dio.get<Object?>('/jobs'), throwsA(isA<DioException>())),
      expectLater(dio.get<Object?>('/jobs'), throwsA(isA<DioException>())),
    ]);

    expect(refreshCalls, 1);
    expect(expiredCalls, 1);
    expect(store.pair, isNull);
  });

  test('a transient refresh outage preserves the encrypted session', () async {
    final store = _MemoryTokenStore(
      const TokenPair(accessToken: 'old', refreshToken: 'refresh'),
    );
    final adapter = _AuthAdapter(alwaysUnauthorized: true);
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    var expiredCalls = 0;

    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        tokens: store,
        refresh: (_) => throw DioException(
          requestOptions: RequestOptions(path: '/auth/refresh'),
          type: DioExceptionType.connectionError,
        ),
        apiHost: 'lite.ispilo.co.ke',
        onSessionExpired: () async {
          expiredCalls++;
        },
      ),
    );

    await expectLater(dio.get<Object?>('/jobs'), throwsA(isA<DioException>()));

    expect(expiredCalls, 0);
    expect(store.pair?.accessToken, 'old');
    expect(store.pair?.refreshToken, 'refresh');
  });

  test('logout during refresh cannot restore stale credentials', () async {
    final store = _MemoryTokenStore(
      const TokenPair(accessToken: 'old', refreshToken: 'refresh'),
    );
    final sessions = AuthSessionCoordinator(store);
    final refresh = Completer<RefreshResult?>();
    final adapter = _AuthAdapter(alwaysUnauthorized: true);
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        tokens: store,
        sessions: sessions,
        refresh: (_) => refresh.future,
        apiOrigin: Uri.parse('https://lite.ispilo.co.ke/api/v1'),
      ),
    );

    final request = dio.get<Object?>('/jobs');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await sessions.invalidate();
    refresh.complete(const RefreshResult(accessToken: 'stale'));
    await expectLater(request, throwsA(isA<DioException>()));
    expect(store.pair, isNull);
  });

  test('old refresh cannot overwrite a newly signed-in account', () async {
    final store = _MemoryTokenStore(
      const TokenPair(accessToken: 'old', refreshToken: 'old-refresh'),
    );
    final sessions = AuthSessionCoordinator(store);
    final refresh = Completer<RefreshResult?>();
    final adapter = _AuthAdapter(alwaysUnauthorized: true);
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        tokens: store,
        sessions: sessions,
        refresh: (_) => refresh.future,
        apiOrigin: Uri.parse('https://lite.ispilo.co.ke/api/v1'),
      ),
    );

    final request = dio.get<Object?>('/jobs');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await sessions.replaceSession(
      const TokenPair(accessToken: 'new-account', refreshToken: 'new-refresh'),
    );
    refresh.complete(const RefreshResult(accessToken: 'stale'));
    await expectLater(request, throwsA(isA<DioException>()));
    expect(store.pair?.accessToken, 'new-account');
    expect(store.pair?.refreshToken, 'new-refresh');
  });

  test('a token rolled by another tab is retried without refreshing', () async {
    final store = _MemoryTokenStore(
      const TokenPair(accessToken: 'old', refreshToken: 'refresh'),
    );
    final adapter = _RotatingStoreAdapter(store);
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    var refreshCalls = 0;

    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        tokens: store,
        refresh: (_) async {
          refreshCalls++;
          return const RefreshResult(accessToken: 'should-not-run');
        },
        apiHost: 'lite.ispilo.co.ke',
      ),
    );

    final response = await dio.get<Object?>('/jobs');

    expect(response.statusCode, 200);
    expect(refreshCalls, 0);
    expect(adapter.seenAuthorization, ['Bearer old', 'Bearer new']);
    expect(store.pair?.accessToken, 'new');
  });

  test('main and Mall clients share a single refresh call', () async {
    final store = _MemoryTokenStore(
      const TokenPair(accessToken: 'old', refreshToken: 'refresh'),
    );
    final sessions = AuthSessionCoordinator(store);
    var refreshCalls = 0;
    final refresher = SessionTokenRefresher(
      sessions: sessions,
      refresh: (_) async {
        refreshCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return const RefreshResult(
          accessToken: 'new',
          refreshToken: 'rotated-refresh',
        );
      },
    );
    final mainAdapter = _AuthAdapter();
    final mallAdapter = _AuthAdapter();
    final mainDio = Dio(
      BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'),
    )..httpClientAdapter = mainAdapter;
    final mallDio = Dio(
      BaseOptions(baseUrl: 'https://mall.ispilo.co.ke/api/v1'),
    )..httpClientAdapter = mallAdapter;
    mainDio.interceptors.add(
      AuthInterceptor(
        dio: mainDio,
        tokens: store,
        sessions: sessions,
        refresh: (_) async => null,
        refresher: refresher,
        apiOrigin: Uri.parse('https://lite.ispilo.co.ke/api/v1'),
      ),
    );
    mallDio.interceptors.add(
      AuthInterceptor(
        dio: mallDio,
        tokens: store,
        sessions: sessions,
        refresh: (_) async => null,
        refresher: refresher,
        apiOrigin: Uri.parse('https://mall.ispilo.co.ke/api/v1'),
      ),
    );

    final responses = await Future.wait([
      mainDio.get<Object?>('/jobs'),
      mallDio.get<Object?>('/sponsored'),
    ]);

    expect(responses.map((response) => response.statusCode), everyElement(200));
    expect(refreshCalls, 1);
    expect(sessions.tokenRevision, 1);
  });

  test(
    '409 conflict waits for another process to persist the new tokens',
    () async {
      final store = _MemoryTokenStore(
        const TokenPair(accessToken: 'old', refreshToken: 'refresh'),
      );
      final adapter = _AuthAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
        ..httpClientAdapter = adapter;
      var refreshCalls = 0;

      dio.interceptors.add(
        AuthInterceptor(
          dio: dio,
          tokens: store,
          refresh: (_) async {
            refreshCalls++;
            Future<void>.delayed(const Duration(milliseconds: 150), () {
              store.write(
                const TokenPair(accessToken: 'new', refreshToken: 'rotated'),
              );
            });
            throw DioException(
              requestOptions: RequestOptions(path: '/auth/refresh'),
              response: Response(
                requestOptions: RequestOptions(path: '/auth/refresh'),
                statusCode: 409,
              ),
              type: DioExceptionType.badResponse,
            );
          },
          apiHost: 'lite.ispilo.co.ke',
        ),
      );

      final response = await dio.get<Object?>('/jobs');

      expect(response.statusCode, 200);
      expect(refreshCalls, 1);
      expect(store.pair?.accessToken, 'new');
    },
  );

  test('authorization is never attached to Worker or R2 origins', () async {
    final store = _MemoryTokenStore(
      const TokenPair(accessToken: 'access', refreshToken: 'refresh'),
    );
    final adapter = _CaptureAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        tokens: store,
        refresh: (_) async => null,
        apiOrigin: Uri.parse('https://lite.ispilo.co.ke/api/v1'),
      ),
    );

    await dio.getUri<Object?>(
      Uri.parse('https://ispilo-media.lesharktechnologies.workers.dev/media/x'),
    );
    await dio.getUri<Object?>(
      Uri.parse('https://bucket.r2.cloudflarestorage.com/x'),
    );
    expect(adapter.authorization, everyElement(isNull));
  });
}

class _MemoryTokenStore implements TokenStore {
  _MemoryTokenStore(this.pair);

  TokenPair? pair;

  @override
  Future<TokenPair?> read() async => pair;

  @override
  Future<void> write(TokenPair tokens) async {
    pair = tokens;
  }

  @override
  Future<void> clear() async {
    pair = null;
  }
}

class _AuthAdapter implements HttpClientAdapter {
  _AuthAdapter({this.alwaysUnauthorized = false});

  final bool alwaysUnauthorized;
  int requests = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    final auth = options.headers['Authorization'];
    if (alwaysUnauthorized || auth != 'Bearer new') {
      return ResponseBody.fromString('{}', 401, headers: _headers);
    }
    return ResponseBody.fromString('{"ok":true}', 200, headers: _headers);
  }

  @override
  void close({bool force = false}) {}

  static const Map<String, List<String>> _headers = {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  };
}

class _RotatingStoreAdapter implements HttpClientAdapter {
  _RotatingStoreAdapter(this.store);

  final _MemoryTokenStore store;
  final List<Object?> seenAuthorization = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final auth = options.headers['Authorization'];
    seenAuthorization.add(auth);
    if (auth == 'Bearer old') {
      store.write(
        const TokenPair(accessToken: 'new', refreshToken: 'rotated-refresh'),
      );
      return ResponseBody.fromString('{}', 401, headers: _AuthAdapter._headers);
    }
    if (auth == 'Bearer new') {
      return ResponseBody.fromString(
        '{"ok":true}',
        200,
        headers: _AuthAdapter._headers,
      );
    }
    return ResponseBody.fromString('{}', 401, headers: _AuthAdapter._headers);
  }

  @override
  void close({bool force = false}) {}
}

class _CaptureAdapter implements HttpClientAdapter {
  final List<Object?> authorization = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    authorization.add(options.headers['Authorization']);
    return ResponseBody.fromString('{}', 200, headers: _AuthAdapter._headers);
  }

  @override
  void close({bool force = false}) {}
}
