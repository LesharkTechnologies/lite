import 'dart:convert';

import 'package:dio/dio.dart';

import '../config/api_config.dart';

class RefreshResult {
  const RefreshResult({
    required this.accessToken,
    this.refreshToken,
    this.expiresAt,
  });

  final String accessToken;
  final String? refreshToken;
  final DateTime? expiresAt;
}

/// The small unauthenticated surface needed to rotate a session.
///
/// This uses a bare Dio client so a failed refresh can never recursively invoke
/// the auth interceptor.
class AuthApi {
  AuthApi({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: ApiConfig.baseUrl,
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 20),
              headers: const {'Accept': 'application/json'},
            ),
          );

  final Dio _dio;

  Future<RefreshResult?> refresh(String refreshToken) async {
    final response = await _dio.post<Object?>(
      '/auth/refresh',
      data: {'refresh_token': refreshToken},
    );
    final payload = _payload(response.data);
    final access = payload?['access_token'];
    if (access is! String || access.trim().isEmpty) return null;

    final rawRefresh = payload?['refresh_token'];
    final rawExpiry = payload?['expires_in'];
    final expiresAt = rawExpiry is num
        ? DateTime.now().add(Duration(seconds: rawExpiry.toInt()))
        : null;

    return RefreshResult(
      accessToken: access,
      refreshToken: rawRefresh is String && rawRefresh.trim().isNotEmpty
          ? rawRefresh
          : null,
      expiresAt: expiresAt,
    );
  }

  Map<String, dynamic>? _payload(Object? raw) {
    Object? decoded = raw;
    if (raw is String) {
      try {
        decoded = jsonDecode(raw);
      } on FormatException {
        return null;
      }
    }
    if (decoded is! Map) return null;
    final data = decoded['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    return Map<String, dynamic>.from(decoded);
  }
}
