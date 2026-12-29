import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/core/network/media_ticket_manager.dart';
import 'package:ispilo_lite/core/security/auth_session_coordinator.dart';
import 'package:ispilo_lite/core/security/secure_token_store.dart';

void main() {
  const uuid = '123e4567-e89b-12d3-a456-426614174000';
  const name = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  final token64 = List.filled(64, 'a').join();
  const key = 'ispilolite/social/images/$uuid/2026/12/$name.jpg';
  final original = Uri.parse('https://lite.ispilo.co.ke/media/$key');

  test('issues, validates, caches, and deduplicates a ticket', () async {
    final adapter = _TicketAdapter(key);
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    final store = _MemoryStore(
      const TokenPair(accessToken: 'access', refreshToken: 'refresh'),
    );
    final manager = MediaTicketManager(
      api: dio,
      sessions: AuthSessionCoordinator(store),
    );

    final resolved = await Future.wait([
      manager.resolve(original),
      manager.resolve(original),
    ]);
    expect(adapter.calls, 1);
    expect(resolved.first.queryParameters['mt'], token64);
    expect(resolved.last, resolved.first);
    await manager.resolve(original);
    expect(adapter.calls, 1);
    manager.dispose();
  });

  test('rejects malformed and wrong-key ticket responses', () async {
    final adapter = _TicketAdapter(key, token: 'invalid');
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    final manager = MediaTicketManager(
      api: dio,
      sessions: AuthSessionCoordinator(_MemoryStore(null)),
    );
    await expectLater(
      manager.resolve(original),
      throwsA(isA<MediaTicketException>()),
    );
    manager.dispose();
  });

  test('logout during issuance discards the stale response', () async {
    final adapter = _TicketAdapter(
      key,
      delay: const Duration(milliseconds: 30),
    );
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    final sessions = AuthSessionCoordinator(
      _MemoryStore(
        const TokenPair(accessToken: 'access', refreshToken: 'refresh'),
      ),
    );
    final manager = MediaTicketManager(api: dio, sessions: sessions);
    final pending = manager.resolve(original);
    await sessions.invalidate();
    await expectLater(pending, throwsA(isA<MediaTicketException>()));
    manager.dispose();
  });

  test('token rotation invalidates cached tickets', () async {
    final adapter = _TicketAdapter(key);
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    final store = _MemoryStore(
      const TokenPair(accessToken: 'access', refreshToken: 'refresh'),
    );
    final sessions = AuthSessionCoordinator(store);
    final manager = MediaTicketManager(api: dio, sessions: sessions);

    await manager.resolve(original);
    expect(adapter.calls, 1);

    final rotated = await sessions.rotate(
      expectedGeneration: sessions.generation,
      expectedRefreshToken: 'refresh',
      tokens: const TokenPair(
        accessToken: 'access-2',
        refreshToken: 'refresh-2',
      ),
    );
    expect(rotated, isTrue);
    expect(sessions.tokenRevision, 1);

    await manager.resolve(original);
    expect(adapter.calls, 2);
    manager.dispose();
  });

  test('fetchImage retries once when a cached ticket is rejected', () async {
    final apiAdapter = _TicketAdapter(key);
    final apiDio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = apiAdapter;
    final deliveryAdapter = _ImageAdapter();
    final deliveryDio = Dio()..httpClientAdapter = deliveryAdapter;
    final manager = MediaTicketManager(
      api: apiDio,
      delivery: deliveryDio,
      sessions: AuthSessionCoordinator(_MemoryStore(null)),
    );

    final bytes = await manager.fetchImage(original);

    expect(bytes, [1, 2, 3]);
    expect(apiAdapter.calls, 2);
    expect(deliveryAdapter.calls, 2);
    expect(
      deliveryAdapter.requestedUris.every(
        (uri) => uri.queryParameters['mt'] == token64,
      ),
      isTrue,
    );
    manager.dispose();
  });

  test('public Stack bypasses issuance', () async {
    final adapter = _TicketAdapter(key);
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    final manager = MediaTicketManager(
      api: dio,
      sessions: AuthSessionCoordinator(_MemoryStore(null)),
    );
    final stack = Uri.parse(
      'https://lite.ispilo.co.ke/media/ispilolite/stack-attachments/$uuid/2026/12/$name.jpg',
    );
    final resolved = await manager.resolve(stack);
    expect(resolved.queryParameters, isEmpty);
    expect(adapter.calls, 0);
    manager.dispose();
  });
}

class _MemoryStore implements TokenStore {
  _MemoryStore(this.value);
  TokenPair? value;
  @override
  Future<void> clear() async => value = null;
  @override
  Future<TokenPair?> read() async => value;
  @override
  Future<void> write(TokenPair tokens) async => value = tokens;
}

class _ImageAdapter implements HttpClientAdapter {
  int calls = 0;
  final List<Uri> requestedUris = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    requestedUris.add(options.uri);
    if (calls == 1) {
      return ResponseBody.fromString('', 401, headers: const {});
    }
    return ResponseBody.fromBytes(
      [1, 2, 3],
      200,
      headers: const {
        Headers.contentTypeHeader: ['image/jpeg'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _TicketAdapter implements HttpClientAdapter {
  _TicketAdapter(this.key, {this.token, this.delay});
  final String key;
  final String? token;
  final Duration? delay;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    if (delay != null) await Future<void>.delayed(delay!);
    return ResponseBody.fromString(
      jsonEncode({
        'success': true,
        'data': {
          'ticket': token ?? List.filled(64, 'a').join(),
          'key': key,
          'expires_at': DateTime.now()
              .toUtc()
              .add(const Duration(minutes: 4))
              .toIso8601String(),
          'expires_in': 240,
        },
      }),
      201,
      headers: const {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
