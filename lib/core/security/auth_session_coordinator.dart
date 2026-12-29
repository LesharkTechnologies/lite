import 'dart:async';

import 'secure_token_store.dart';

class AuthSessionSnapshot {
  const AuthSessionSnapshot({required this.generation, required this.tokens});

  final int generation;
  final TokenPair? tokens;
}

/// Serializes session mutations and prevents stale asynchronous work from
/// committing credentials into a newer (or logged-out) session.
class AuthSessionCoordinator {
  AuthSessionCoordinator(this._store, {this.onSessionChanged});

  final TokenStore _store;
  final void Function()? onSessionChanged;
  Future<void> _tail = Future<void>.value();
  int _generation = 0;
  int _tokenRevision = 0;

  int get generation => _generation;

  /// Increases whenever tokens are rotated without changing the signed-in
  /// identity. Short-lived media tickets keyed by the old credentials are no
  /// longer reused. [generation] intentionally stays stable so in-flight
  /// requests survive a routine refresh.
  int get tokenRevision => _tokenRevision;

  Future<T> runSerialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  Future<AuthSessionSnapshot> snapshot({bool forceReload = false}) =>
      runSerialized(() async {
        final store = _store;
        final tokens = forceReload && store is ReloadableTokenStore
            ? await store.readFresh()
            : await store.read();
        return AuthSessionSnapshot(generation: _generation, tokens: tokens);
      });

  Future<int> replaceSession(TokenPair tokens) => runSerialized(() async {
    _generation++;
    await _store.write(tokens);
    onSessionChanged?.call();
    return _generation;
  });

  Future<bool> rotate({
    required int expectedGeneration,
    required String expectedRefreshToken,
    required TokenPair tokens,
  }) => runSerialized(() async {
    if (_generation != expectedGeneration) return false;
    final current = await _store.read();
    if (current?.refreshToken != expectedRefreshToken) return false;
    await _store.write(tokens);
    _tokenRevision++;
    return true;
  });

  /// Invalidates the current identity before clearing persistent credentials.
  Future<bool> invalidate({int? expectedGeneration}) => runSerialized(() async {
    if (expectedGeneration != null && _generation != expectedGeneration) {
      return false;
    }
    _generation++;
    await _store.clear();
    onSessionChanged?.call();
    return true;
  });
}
