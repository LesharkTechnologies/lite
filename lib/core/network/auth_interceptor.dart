// The fields are private but the constructor stays readable for callers.
// ignore_for_file: prefer_initializing_formals

import 'package:dio/dio.dart';

import '../security/secure_token_store.dart';
import '../security/auth_session_coordinator.dart';
import 'session_token_refresher.dart';

export 'session_token_refresher.dart' show TokenRefresher;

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
    SessionTokenRefresher? refresher,
    Uri? apiOrigin,
    String? apiHost,
    this.onSessionExpired,
  }) : _dio = dio,
       _refresh = refresh,
       _apiOrigin = apiOrigin ?? Uri(scheme: 'https', host: apiHost ?? '') {
    _sessions = sessions ?? AuthSessionCoordinator(tokens);
    _refresher =
        refresher ??
        SessionTokenRefresher(sessions: _sessions, refresh: _refresh);
  }

  final Dio _dio;
  final TokenRefresher _refresh;
  late final AuthSessionCoordinator _sessions;
  late final SessionTokenRefresher _refresher;
  final Uri _apiOrigin;
  final SessionExpiredCallback? onSessionExpired;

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
      options.extra['auth_access_token'] = pair.accessToken;
      options.headers['Authorization'] = 'Bearer ${pair.accessToken}';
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
    final failedAccessToken = request.extra['auth_access_token'] as String?;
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
      newAccess = await _refresher.refreshAfterUnauthorized(
        generation: requestGeneration,
        failedAccessToken: failedAccessToken,
        refreshToken: pair.refreshToken!,
      );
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
    _sessionExpiredEmitted = false;
    request.extra['auth_retried'] = true;
    request.headers['Authorization'] = 'Bearer $newAccess';
    try {
      handler.resolve(await _dio.fetch<Object?>(request));
    } on DioException {
      handler.next(err);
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
