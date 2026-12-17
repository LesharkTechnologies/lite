// The fields are private but the constructor stays readable for callers.
// ignore_for_file: prefer_initializing_formals

import 'package:dio/dio.dart';

import '../security/secure_token_store.dart';
import '../security/auth_session_coordinator.dart';
import 'auth_api.dart';

typedef TokenRefresher = Future<RefreshResult?> Function(String refreshToken);
typedef SessionExpiredCallback = Future<void> Function();

/// Attaches the access token only to the API host and rotates it once on 401.
///
/// Refresh is single-flight: ten parallel 401s produce one refresh call and ten
/// retries. A failed refresh clears the session and invokes [onSessionExpired]
/// once per failure chain.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required Dio dio,
    required TokenStore tokens,
    AuthSessionCoordinator? sessions,
    required TokenRefresher refresh,
    Uri? apiOrigin,
    String? apiHost,
    this.onSessionExpired,
  }) : _dio = dio,
       _sessions = sessions ?? AuthSessionCoordinator(tokens),
       _refresh = refresh,
       _apiOrigin = apiOrigin ?? Uri(scheme: 'https', host: apiHost ?? '');

  final Dio _dio;
  final AuthSessionCoordinator _sessions;
  final TokenRefresher _refresh;
  final Uri _apiOrigin;
  final SessionExpiredCallback? onSessionExpired;

  Future<String?>? _refreshInFlight;
  int? _refreshGeneration;
  bool _sessionExpiredEmitted = false;

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isTrustedApiUri(options.uri) || _isAuthPath(options.uri.path)) {
      handler.next(options);
      return;
    }

    final snapshot = await _sessions.snapshot();
    final pair = snapshot.tokens;
    options.extra['auth_session_generation'] = snapshot.generation;
    if (pair != null && pair.hasAccessToken) {
      _sessionExpiredEmitted = false;
      options.headers.putIfAbsent(
        'Authorization',
        () => 'Bearer ${pair.accessToken}',
      );
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final request = err.requestOptions;
    if (err.response?.statusCode != 401 ||
        !_isTrustedApiUri(request.uri) ||
        _isAuthPath(request.uri.path) ||
        request.extra['skip_auth_refresh'] == true ||
        request.extra['auth_retried'] == true) {
      handler.next(err);
      return;
    }

    final requestGeneration = request.extra['auth_session_generation'] as int?;
    final snapshot = await _sessions.snapshot();
    if (requestGeneration == null || snapshot.generation != requestGeneration) {
      handler.next(err);
      return;
    }
    final pair = snapshot.tokens;
    if (pair == null || !pair.hasRefreshToken) {
      await _expire(requestGeneration);
      handler.next(err);
      return;
    }

    String? newAccess;
    try {
      newAccess = await _refreshOnce(pair.refreshToken!, requestGeneration);
    } on Object {
      // A connection failure is not a sign-out. Preserve the encrypted token
      // pair so the next request can rotate it when connectivity returns.
      handler.next(err);
      return;
    }
    if (newAccess == null) {
      await _expire(requestGeneration);
      handler.next(err);
      return;
    }

    if (_sessions.generation != requestGeneration) {
      handler.next(err);
      return;
    }
    request.extra['auth_retried'] = true;
    request.headers['Authorization'] = 'Bearer $newAccess';
    try {
      handler.resolve(await _dio.fetch<Object?>(request));
    } on DioException {
      handler.next(err);
    }
  }

  Future<String?> _refreshOnce(String refreshToken, int generation) {
    final active = _refreshInFlight;
    if (active != null && _refreshGeneration == generation) return active;
    final future = _runRefresh(refreshToken, generation);
    _refreshInFlight = future;
    _refreshGeneration = generation;
    return future.whenComplete(() {
      if (identical(_refreshInFlight, future)) {
        _refreshInFlight = null;
        _refreshGeneration = null;
      }
    });
  }

  Future<String?> _runRefresh(String refreshToken, int generation) async {
    try {
      final result = await _refresh(refreshToken);
      if (result == null || result.accessToken.trim().isEmpty) return null;

      final current = (await _sessions.snapshot()).tokens;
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
      if (!committed) return null;
      _sessionExpiredEmitted = false;
      return result.accessToken;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 401 || status == 403) {
        return null;
      }
      // 409 Conflict indicates a concurrent refresh race (e.g. another tab or
      // process rotated the refresh token). Check if storage already holds a
      // newer access token instead of burning the local session.
      if (status == 409) {
        final latest = (await _sessions.snapshot()).tokens;
        if (latest != null &&
            latest.hasAccessToken &&
            latest.refreshToken != null &&
            latest.refreshToken != refreshToken) {
          return latest.accessToken;
        }
      }
      rethrow;
    }
  }

  Future<void> _expire(int generation) async {
    final cleared = await _sessions.invalidate(expectedGeneration: generation);
    if (!cleared) return;
    if (_sessionExpiredEmitted) return;
    _sessionExpiredEmitted = true;
    await onSessionExpired?.call();
  }

  bool _isTrustedApiUri(Uri uri) {
    if (uri.scheme != 'https' || uri.userInfo.isNotEmpty) return false;
    if (uri.host.toLowerCase() != _apiOrigin.host.toLowerCase()) return false;
    final actualPort = uri.hasPort ? uri.port : 443;
    final expectedPort = _apiOrigin.hasPort ? _apiOrigin.port : 443;
    return actualPort == expectedPort;
  }

  bool _isAuthPath(String path) {
    return path.endsWith('/auth/login') ||
        path.endsWith('/auth/register') ||
        path.endsWith('/auth/verify-otp') ||
        path.endsWith('/auth/resend-otp') ||
        path.endsWith('/auth/forgot-password') ||
        path.endsWith('/auth/reset-password') ||
        path.endsWith('/auth/refresh');
  }
}
