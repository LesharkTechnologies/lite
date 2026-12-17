import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/core/security/secure_token_store.dart';
import 'package:ispilo_lite/features/auth/data/auth_repository.dart';

class _MemoryTokens implements TokenStore {
  TokenPair? pair;
  @override
  Future<void> clear() async => pair = null;
  @override
  Future<TokenPair?> read() async => pair;
  @override
  Future<void> write(TokenPair tokens) async => pair = tokens;
}

class _RecoveryAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final data = options.path.endsWith('/forgot-password')
        ? {'user_id': 'user-1', 'phone': '+254712345678', 'expires_in': 600}
        : {
            'access_token': 'new-access',
            'refresh_token': 'new-refresh',
            'expires_in': 900,
            'user': {'role': 'customer'},
          };
    return ResponseBody.fromString(
      jsonEncode({'success': true, 'data': data}),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'forgot password accepts username and uses server phone for reset',
    () async {
      final adapter = _RecoveryAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
        ..httpClientAdapter = adapter;
      final tokens = _MemoryTokens();
      final repository = AuthRepository(dio, tokens);

      final pending = await repository.forgotPassword('jkamau');
      expect(adapter.requests.first.path, '/auth/forgot-password');
      expect(adapter.requests.first.data, {'username': 'jkamau'});
      expect(pending.userId, 'user-1');
      expect(pending.phone, '+254712345678');

      final session = await repository.resetPassword(
        userId: pending.userId,
        phone: pending.phone,
        code: '123456',
        newPassword: 'SecurePass123',
      );
      expect(adapter.requests.last.path, '/auth/reset-password');
      expect(adapter.requests.last.data, containsPair('otp', '123456'));
      expect(session.role, 'customer');
      expect(tokens.pair?.accessToken, 'new-access');
      expect(tokens.pair?.refreshToken, 'new-refresh');
    },
  );

  test('forgot password sends phone identifiers as phone', () async {
    final adapter = _RecoveryAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    await AuthRepository(dio, _MemoryTokens()).forgotPassword('+254712345678');
    expect(adapter.requests.single.data, {'phone': '+254712345678'});
  });

  test('customer signs in directly with phone number and password', () async {
    final adapter = _RecoveryAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
      ..httpClientAdapter = adapter;
    final tokens = _MemoryTokens();
    final session = await AuthRepository(
      dio,
      tokens,
    ).signIn(identifier: '+254712345678', password: 'SecurePass123');

    expect(adapter.requests.single.path, '/auth/login');
    expect(adapter.requests.single.data, {
      'phone': '+254712345678',
      'password': 'SecurePass123',
    });
    expect(session.role, 'customer');
    expect(tokens.pair?.accessToken, 'new-access');
  });
}
