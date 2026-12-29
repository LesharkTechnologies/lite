// Field names stay private while constructor parameters remain public.
// ignore_for_file: prefer_initializing_formals

import 'package:dio/dio.dart';

import '../security/auth_session_coordinator.dart';
import '../security/secure_token_store.dart';
import 'auth_api.dart';

typedef TokenRefresher = Future<RefreshResult?> Function(String refreshToken);

/// Coordinates access-token rotation across every API client.
///
/// The primary API client and the Mall client share one instance so a burst of
/// 401 responses produces one refresh call. It also tolerates another browser
/// tab or process winning the rotation race (HTTP 409) by polling the shared
/// token store for the replacement credentials instead of signing out.
class SessionTokenRefresher {
  SessionTokenRefresher({
    required AuthSessionCoordinator sessions,
    required TokenRefresher refresh,
    this.conflictRetryWindow = const Duration(seconds: 2),
    this.conflictRetryDelay = const Duration(milliseconds: 100),
  }) : _sessions = sessions,
       _refresh = refresh;

  final AuthSessionCoordinator _sessions;
  final TokenRefresher _refresh;
  final Duration conflictRetryWindow;
  final Duration conflictRetryDelay;

  Future<String?>? _inFlight;
  int? _inFlightGeneration;
  String? _inFlightRefreshToken;

  /// Returns a usable access token after a request sent with
  /// [failedAccessToken] received 401, or `null` when the session is
  /// definitively invalid.
  ///
  /// Transient failures (network errors or an unresolved rotation conflict)
  /// are rethrown so callers keep the encrypted token pair for a later retry.
  Future<String?> refreshAfterUnauthorized({
    required int generation,
    required String? failedAccessToken,
    required String refreshToken,
  }) async {
    final snapshot = await _sessions.snapshot(forceReload: true);
    if (snapshot.generation != generation) return null;
    final current = snapshot.tokens;
    if (failedAccessToken != null &&
        current != null &&
        current.hasAccessToken &&
        current.accessToken != failedAccessToken) {
      return current.accessToken;
    }

    final active = _inFlight;
    if (active != null &&
        _inFlightGeneration == generation &&
        _inFlightRefreshToken == refreshToken) {
      return active;
    }

    final future = _runRefresh(
      generation: generation,
      failedAccessToken: failedAccessToken,
      refreshToken: refreshToken,
    );
    _inFlight = future;
    _inFlightGeneration = generation;
    _inFlightRefreshToken = refreshToken;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) {
        _inFlight = null;
        _inFlightGeneration = null;
        _inFlightRefreshToken = null;
      }
    });
  }

  Future<String?> _runRefresh({
    required int generation,
    required String? failedAccessToken,
    required String refreshToken,
  }) async {
    try {
      final result = await _refresh(refreshToken);
      if (result == null || result.accessToken.trim().isEmpty) return null;

      final currentSnapshot = await _sessions.snapshot(forceReload: true);
      if (currentSnapshot.generation != generation) return null;
      final current = currentSnapshot.tokens;
      if (current?.refreshToken != refreshToken) {
        if (_isNewer(current, failedAccessToken, refreshToken)) {
          return current!.accessToken;
        }
        return null;
      }

      final committed = await _sessions.rotate(
        expectedGeneration: generation,
        expectedRefreshToken: refreshToken,
        tokens: TokenPair(
          accessToken: result.accessToken,
          refreshToken: result.refreshToken ?? current?.refreshToken,
          expiresAt: result.expiresAt ?? current?.expiresAt,
          role: current?.role,
        ),
      );
      if (committed) return result.accessToken;

      final latestSnapshot = await _sessions.snapshot(forceReload: true);
      if (latestSnapshot.generation == generation &&
          _isNewer(latestSnapshot.tokens, failedAccessToken, refreshToken)) {
        return latestSnapshot.tokens!.accessToken;
      }
      return null;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 401 || status == 403) return null;
      if (status == 409) {
        final recovered = await _waitForRotatedTokens(
          generation: generation,
          failedAccessToken: failedAccessToken,
          refreshToken: refreshToken,
        );
        if (recovered != null) return recovered;
      }
      rethrow;
    }
  }

  Future<String?> _waitForRotatedTokens({
    required int generation,
    required String? failedAccessToken,
    required String refreshToken,
  }) async {
    final deadline = DateTime.now().add(conflictRetryWindow);
    while (true) {
      final latest = await _sessions.snapshot(forceReload: true);
      if (latest.generation != generation) return null;
      if (_isNewer(latest.tokens, failedAccessToken, refreshToken)) {
        return latest.tokens!.accessToken;
      }
      if (!DateTime.now().isBefore(deadline)) return null;
      await Future<void>.delayed(conflictRetryDelay);
    }
  }

  bool _isNewer(
    TokenPair? candidate,
    String? failedAccessToken,
    String usedRefreshToken,
  ) {
    if (candidate == null || !candidate.hasAccessToken) return false;
    final rotatedRefresh =
        candidate.hasRefreshToken && candidate.refreshToken != usedRefreshToken;
    final rotatedAccess =
        failedAccessToken != null && candidate.accessToken != failedAccessToken;
    return rotatedRefresh || rotatedAccess;
  }
}
