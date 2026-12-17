import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A short-lived access token and the refresh credential for the session.
///
/// The API rotates the refresh credential whenever it issues a new access
/// token. Both values are persisted in encrypted Keychain/Keystore storage so
/// closing the app does not end the session.
class TokenPair {
  const TokenPair({
    required this.accessToken,
    this.refreshToken,
    this.expiresAt,
    this.role,
  });

  final String accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;
  final String? role;

  bool get hasAccessToken => accessToken.trim().isNotEmpty;
  bool get hasRefreshToken =>
      refreshToken != null && refreshToken!.trim().isNotEmpty;
}

abstract interface class TokenStore {
  Future<TokenPair?> read();
  Future<void> write(TokenPair tokens);
  Future<void> clear();
}

/// Keychain/Keystore-backed token storage.
///
/// Tokens must never be written to `SharedPreferences`, Hive, Drift, or a plain
/// file. The refresh token is the highest-value secret in the app.
class SecureTokenStore implements TokenStore {
  SecureTokenStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  static const _accessKey = 'auth.access_token';
  static const _refreshKey = 'auth.refresh_token';
  static const _expiryKey = 'auth.access_expires_at';
  static const _roleKey = 'auth.account_role';

  final FlutterSecureStorage _storage;
  Future<void> _tail = Future<void>.value();
  TokenPair? _cached;
  bool _loaded = false;

  Future<T> _serialized<T>(Future<T> Function() operation) {
    final completer = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        completer.complete(await operation());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  @override
  Future<TokenPair?> read() => _serialized(() async {
    if (_loaded) return _cached;
    final access = await _storage.read(key: _accessKey);
    if (access == null || access.trim().isEmpty) {
      _loaded = true;
      _cached = null;
      return null;
    }

    final refresh = await _storage.read(key: _refreshKey);
    final expiry = await _storage.read(key: _expiryKey);
    final role = await _storage.read(key: _roleKey);
    _cached = TokenPair(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expiry == null ? null : DateTime.tryParse(expiry),
      role: role,
    );
    _loaded = true;
    return _cached;
  });

  @override
  Future<void> write(TokenPair tokens) => _serialized(() async {
    if (!tokens.hasAccessToken) {
      throw ArgumentError('An access token is required');
    }

    await _storage.write(key: _accessKey, value: tokens.accessToken);
    if (tokens.hasRefreshToken) {
      await _storage.write(key: _refreshKey, value: tokens.refreshToken);
    } else {
      await _storage.delete(key: _refreshKey);
    }
    if (tokens.expiresAt != null) {
      await _storage.write(
        key: _expiryKey,
        value: tokens.expiresAt!.toUtc().toIso8601String(),
      );
    } else {
      await _storage.delete(key: _expiryKey);
    }
    if (tokens.role != null && tokens.role!.isNotEmpty) {
      await _storage.write(key: _roleKey, value: tokens.role);
    } else {
      await _storage.delete(key: _roleKey);
    }
    _cached = tokens;
    _loaded = true;
  });

  @override
  Future<void> clear() => _serialized(() async {
    await Future.wait<void>([
      _storage.delete(key: _accessKey),
      _storage.delete(key: _refreshKey),
      _storage.delete(key: _expiryKey),
      _storage.delete(key: _roleKey),
    ]);
    _cached = null;
    _loaded = true;
  });
}
