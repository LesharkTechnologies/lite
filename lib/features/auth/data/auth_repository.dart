import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/security/secure_token_store.dart';
import '../../../core/security/auth_session_coordinator.dart';

class PendingOtp {
  const PendingOtp({
    required this.userId,
    required this.phone,
    required this.expiresInSeconds,
    this.registration = false,
    this.targetRole = 'customer',
    this.otpSent = true,
  });

  final String userId;
  final String phone;
  final int expiresInSeconds;
  final bool registration;
  final String targetRole;
  final bool otpSent;
}

class AuthSession {
  const AuthSession({required this.role});

  final String role;
}

class ActiveSessionModel {
  const ActiveSessionModel({
    required this.id,
    required this.deviceName,
    required this.devicePlatform,
    required this.ipAddress,
    required this.createdAt,
    required this.lastUsedAt,
    required this.expiresAt,
    required this.isCurrent,
  });

  final String id;
  final String deviceName;
  final String devicePlatform;
  final String ipAddress;
  final DateTime? createdAt;
  final DateTime? lastUsedAt;
  final DateTime? expiresAt;
  final bool isCurrent;

  factory ActiveSessionModel.fromJson(Map<String, dynamic> json) {
    DateTime? parseTime(Object? raw) {
      if (raw is! String || raw.trim().isEmpty) return null;
      return DateTime.tryParse(raw.trim())?.toLocal();
    }

    return ActiveSessionModel(
      id: (json['id'] ?? '').toString().trim(),
      deviceName: (json['device_name'] ?? '').toString().trim(),
      devicePlatform: (json['device_platform'] ?? '').toString().trim(),
      ipAddress: (json['ip_address'] ?? '').toString().trim(),
      createdAt: parseTime(json['created_at']),
      lastUsedAt: parseTime(json['last_used_at']),
      expiresAt: parseTime(json['expires_at']),
      isCurrent: json['is_current'] == true,
    );
  }
}

enum LogoutResultKind {
  confirmed,
  localOnly,
  revocationNotConfirmed,
  unexpectedFailure,
}

class LogoutResult {
  const LogoutResult(this.kind, {this.statusCode});
  final LogoutResultKind kind;
  final int? statusCode;

  bool get remoteRevocationConfirmed => kind == LogoutResultKind.confirmed;
}

enum AuthFailureKind {
  network,
  rateLimited,
  denied,
  phoneUnverified,
  notFound,
  invalid,
  alreadyExists,
  unavailable,
}

class AuthFailure implements Exception {
  const AuthFailure(
    this.kind, {
    this.retryAfterSeconds,
    this.serverMessage,
    this.statusCode,
  });

  final AuthFailureKind kind;
  final int? retryAfterSeconds;
  final String? serverMessage;
  final int? statusCode;

  bool get isAlreadyExists =>
      kind == AuthFailureKind.alreadyExists ||
      statusCode == 409 ||
      (serverMessage != null &&
          (serverMessage!.toLowerCase().contains('already exists') ||
              serverMessage!.toLowerCase().contains('already registered')));

  String get safeMessage {
    if (serverMessage != null && serverMessage!.trim().isNotEmpty) {
      return serverMessage!;
    }
    return switch (kind) {
      AuthFailureKind.network => 'Can’t connect to server right now. Check your internet connection and verify the server is running.',
      AuthFailureKind.rateLimited =>
        retryAfterSeconds == null
            ? 'Too many attempts. Please wait a little and try again.'
            : 'Too many attempts. Try again in $retryAfterSeconds seconds.',
      AuthFailureKind.denied =>
        'Those details didn’t match. Check them and try again.',
      AuthFailureKind.phoneUnverified => 'Verify your phone number before signing in. Contact your administrator.',
      AuthFailureKind.notFound =>
        'No account found with those details. Please register.',
      AuthFailureKind.alreadyExists =>
        'An account with those details already exists. Please log in instead.',
      AuthFailureKind.invalid => 'Check the information and try again.',
      AuthFailureKind.unavailable =>
        'We couldn’t complete that right now. Please try again.',
    };
  }

  factory AuthFailure.fromDio(DioException error) {
    final status = error.response?.statusCode;
    final data = error.response?.data;
    int? retryAfter = int.tryParse(
      error.response?.headers.value('retry-after') ?? '',
    );
    if (retryAfter == null && data is Map && data['retry_after'] is num) {
      retryAfter = (data['retry_after'] as num).toInt();
    }
    String? message;
    if (data is Map && data['message'] is String) {
      message = (data['message'] as String).trim();
    } else if (data is String &&
        data.trim().isNotEmpty &&
        !data.contains('<html')) {
      message = data.trim();
    }

    if (error.response == null) {
      return const AuthFailure(AuthFailureKind.network);
    }
    if (status == 429) {
      return AuthFailure(
        AuthFailureKind.rateLimited,
        retryAfterSeconds: retryAfter ?? 60,
        serverMessage: message,
        statusCode: status,
      );
    }
    if (status == 503) {
      final errCode = data is Map
          ? data['error']?.toString().trim().toLowerCase()
          : null;
      final fallbackMsg = errCode == 'maintenance_mode'
          ? 'ISPilo is temporarily undergoing maintenance. Please try again shortly.'
          : errCode == 'feature_disabled'
          ? 'This feature is temporarily unavailable.'
          : message;
      return AuthFailure(
        AuthFailureKind.unavailable,
        retryAfterSeconds: retryAfter,
        serverMessage: (message != null && message.isNotEmpty)
            ? message
            : fallbackMsg,
        statusCode: status,
      );
    }
    if (status == 409) {
      final innerData = data is Map ? data['data'] : null;
      final isUsernameField =
          (innerData is Map && innerData['field']?.toString() == 'username') ||
          (message != null &&
              (message.toLowerCase().contains('username') ||
                  message.toLowerCase().contains('not available')));
      if (isUsernameField) {
        return AuthFailure(
          AuthFailureKind.invalid,
          serverMessage: message ?? 'That username is already taken.',
          statusCode: status,
        );
      }
    }
    if (status == 409 ||
        (message != null &&
            (message.toLowerCase().contains('already exists') ||
                message.toLowerCase().contains('already registered')))) {
      return AuthFailure(
        AuthFailureKind.alreadyExists,
        serverMessage: message,
        statusCode: status,
      );
    }
    if (status == 403 &&
        _isKnownPhoneVerificationMessage(error.response?.data)) {
      return AuthFailure(AuthFailureKind.phoneUnverified, statusCode: status);
    }
    if (status == 401 || status == 403) {
      return AuthFailure(
        AuthFailureKind.denied,
        serverMessage: message,
        statusCode: status,
      );
    }
    if (status == 404) {
      return AuthFailure(
        AuthFailureKind.notFound,
        serverMessage: message,
        statusCode: status,
      );
    }
    if (status == 400) {
      return AuthFailure(
        AuthFailureKind.invalid,
        serverMessage: message,
        statusCode: status,
      );
    }
    return AuthFailure(
      AuthFailureKind.unavailable,
      serverMessage: message,
      statusCode: status,
    );
  }

  static bool _isKnownPhoneVerificationMessage(Object? data) {
    if (data is! Map) return false;
    final message = data['message'];
    return message is String &&
        message.trim().toLowerCase() ==
            'verify your phone number before logging in';
  }
}

class UsernameAvailability {
  const UsernameAvailability({
    required this.username,
    required this.available,
    required this.message,
    this.suggestions = const [],
  });

  final String username;
  final bool available;
  final String message;
  final List<String> suggestions;
}

/// Flutter client for the existing hosted auth routes; this does not modify
/// server behavior or expose raw API messages to screens.
class AuthRepository {
  AuthRepository(this._dio, this._tokens, [AuthSessionCoordinator? sessions])
    : _sessions = sessions ?? AuthSessionCoordinator(_tokens);

  final Dio _dio;
  final TokenStore _tokens;
  final AuthSessionCoordinator _sessions;
  LogoutResult? lastLogoutResult;

  Future<UsernameAvailability> checkUsername(String rawUsername) async {
    final clean = rawUsername.trim().replaceFirst(RegExp(r'^@+'), '');
    final res = await _dio.get<Object?>(
      '/auth/username/check',
      queryParameters: {'username': clean},
    );
    final root = res.data;
    final data = (root is Map && root['data'] is Map)
        ? Map<String, dynamic>.from(root['data'] as Map)
        : (root is Map ? Map<String, dynamic>.from(root) : <String, dynamic>{});
    final rawSuggestions = data['suggestions'];
    final suggestions = rawSuggestions is List
        ? rawSuggestions
              .map((e) => e.toString().trim())
              .where((s) => s.isNotEmpty)
              .toList(growable: false)
        : const <String>[];
    return UsernameAvailability(
      username: (data['username'] ?? clean).toString(),
      available: data['available'] == true,
      message: (data['message'] ?? '').toString(),
      suggestions: suggestions,
    );
  }

  Future<PendingOtp> register({
    required String name,
    required String phone,
    String? email,
    String? username,
    String? password,
    String targetRole = 'customer',
    String? county,
    String? town,
    String locale = 'en-KE',
    String? referralCode,
  }) async {
    try {
      final payload = <String, dynamic>{
        'name': name.trim(),
        'phone': phone.trim(),
        'role': targetRole,
        'locale': locale.trim().isNotEmpty ? locale.trim() : 'en-KE',
        if (county != null && county.trim().isNotEmpty) 'county': county.trim(),
        if (town != null && town.trim().isNotEmpty) 'town': town.trim(),
        if (referralCode != null && referralCode.trim().isNotEmpty)
          'referral_code': referralCode.trim(),
      };
      if (email != null && email.trim().isNotEmpty) {
        payload['email'] = email.trim();
      }
      if (username != null && username.trim().isNotEmpty) {
        payload['username'] = username.trim();
      }
      if (password != null && password.isNotEmpty) {
        payload['password'] = password;
      }
      final response = await _dio.post<Object?>(
        '/auth/register',
        data: payload,
      );
      return _pendingOtp(
        response.data,
        phone,
        registration: true,
        targetRole: targetRole,
      );
    } on DioException catch (error) {
      throw AuthFailure.fromDio(error);
    }
  }

  Future<PendingOtp> forgotPassword(String phoneOrUsername) async {
    try {
      final isPhone =
          phoneOrUsername.trim().startsWith('+') ||
          RegExp(r'^[0-9+]+$').hasMatch(phoneOrUsername.trim());
      final payload = isPhone
          ? {'phone': phoneOrUsername.trim()}
          : {'username': phoneOrUsername.trim()};
      final response = await _dio.post<Object?>(
        '/auth/forgot-password',
        data: payload,
      );
      return _pendingOtp(
        response.data,
        phoneOrUsername.trim(),
        registration: false,
      );
    } on DioException catch (error) {
      throw AuthFailure.fromDio(error);
    }
  }

  /// Resends a fresh 6-digit SMS code for either registration verification
  /// or password reset using the same phone number and challenge details.
  Future<PendingOtp> resendOtp({
    required String userId,
    required String phone,
    required bool registration,
    String targetRole = 'customer',
  }) async {
    if (!registration) {
      return forgotPassword(phone);
    }
    try {
      final response = await _dio.post<Object?>(
        '/auth/resend-otp',
        data: {
          'user_id': userId,
          'phone': phone.trim(),
          'purpose': 'register',
        },
      );
      return _pendingOtp(
        response.data,
        phone.trim(),
        registration: true,
        targetRole: targetRole,
      );
    } on DioException catch (error) {
      throw AuthFailure.fromDio(error);
    }
  }

  Future<AuthSession> resetPassword({
    required String userId,
    required String phone,
    required String code,
    required String newPassword,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '/auth/reset-password',
        data: {
          'user_id': userId,
          'phone': phone,
          'otp': code.trim(),
          'new_password': newPassword,
        },
      );
      return await _saveSession(response.data);
    } on DioException catch (error) {
      throw AuthFailure.fromDio(error);
    }
  }

  Future<AuthSession> signInStaff({
    required String username,
    required String password,
  }) => signIn(identifier: username, password: password);

  /// Password sign-in for every account role. [identifier] may be an E.164
  /// phone number or a username; OTP remains only for phone verification and
  /// password recovery.
  Future<AuthSession> signIn({
    required String identifier,
    required String password,
  }) async {
    try {
      final clean = identifier.trim();
      final isPhone = clean.startsWith('+') || RegExp(r'^\d+$').hasMatch(clean);
      final response = await _dio.post<Object?>(
        '/auth/login',
        data: {
          if (isPhone) 'phone': clean else 'username': clean,
          'password': password,
        },
      );
      return await _saveSession(response.data);
    } on DioException catch (error) {
      throw AuthFailure.fromDio(error);
    }
  }

  Future<AuthSession> verifyOtp({
    required String userId,
    required String code,
    String targetRole = 'customer',
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '/auth/verify-otp',
        data: {'user_id': userId, 'otp': code},
      );
      var session = await _saveSession(response.data);
      if (targetRole != 'customer' &&
          session.role != targetRole &&
          (targetRole == 'technician' || targetRole == 'isp')) {
        session = await switchAccountType(targetRole);
      }
      return session;
    } on DioException catch (error) {
      throw AuthFailure.fromDio(error);
    }
  }

  Future<AuthSession> switchAccountType(
    String role, {
    String? password,
    String? username,
    String? displayName,
    String? county,
    String? town,
    String? bio,
    double? pricePerHour,
    int? experienceYears,
    List<String>? skills,
    String? companyName,
    String? customerCareNumber,
    String? description,
    String? logoUrl,
  }) async {
    try {
      final payload = <String, dynamic>{
        'account_type': role,
        if (password != null && password.isNotEmpty) 'password': password,
        if (username != null && username.isNotEmpty) 'username': username,
        if (displayName != null && displayName.isNotEmpty)
          'display_name': displayName,
        if (county != null && county.isNotEmpty) 'county': county,
        if (town != null && town.isNotEmpty) 'town': town,
        if (bio != null && bio.isNotEmpty) 'bio': bio,
        'price_per_hour': ?pricePerHour,
        'experience_years': ?experienceYears,
        if (skills != null && skills.isNotEmpty) 'skills': skills,
        if (companyName != null && companyName.isNotEmpty)
          'company_name': companyName,
        if (customerCareNumber != null && customerCareNumber.isNotEmpty)
          'customer_care_number': customerCareNumber,
        if (description != null && description.isNotEmpty)
          'description': description,
        if (logoUrl != null && logoUrl.isNotEmpty) 'logo_url': logoUrl,
      };
      final response = await _dio.patch<Object?>(
        '/my/account-type',
        data: payload,
      );
      final data = _payload(response.data);
      final accessToken = data?['access_token'] ?? data?['token'];
      final refreshToken = data?['refresh_token'];
      final expires = data?['expires_in'];
      final current = await _tokens.read();
      if (accessToken is String && accessToken.isNotEmpty) {
        await _sessions.replaceSession(
          TokenPair(
            accessToken: accessToken,
            refreshToken:
                refreshToken is String && refreshToken.trim().isNotEmpty
                ? refreshToken.trim()
                : current?.refreshToken,
            expiresAt: expires is num
                ? DateTime.now().add(Duration(seconds: expires.toInt()))
                : current?.expiresAt,
            role: role,
          ),
        );
      } else if (current != null) {
        await _sessions.replaceSession(
          TokenPair(
            accessToken: current.accessToken,
            refreshToken: current.refreshToken,
            expiresAt: current.expiresAt,
            role: role,
          ),
        );
      }
      return AuthSession(role: role);
    } on DioException catch (error) {
      throw AuthFailure.fromDio(error);
    }
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      await _dio.put<Object?>(
        '/my/password',
        data: {
          'current_password': currentPassword,
          'new_password': newPassword,
        },
      );
    } on DioException catch (error) {
      throw AuthFailure.fromDio(error);
    }
  }

  Future<void> signOut() async {
    lastLogoutResult = await signOutWithResult();
  }

  Future<LogoutResult> signOutWithResult() async {
    AuthSessionSnapshot? snapshot;
    try {
      snapshot = await _sessions.snapshot();
    } on Object {
      snapshot = null;
    }
    final accessToken = snapshot?.tokens?.accessToken;
    final refreshToken = snapshot?.tokens?.refreshToken;
    try {
      await _sessions.invalidate(expectedGeneration: snapshot?.generation);
    } on Object {
      // Local invalidation is best-effort if backing storage was cleared.
    }
    if (accessToken == null || accessToken.isEmpty) {
      return const LogoutResult(LogoutResultKind.localOnly);
    }
    try {
      final response = await _dio.post<Object?>(
        '/auth/logout',
        data: {
          if (refreshToken != null && refreshToken.isNotEmpty)
            'refresh_token': refreshToken,
        },
        options: Options(
          headers: {'Authorization': 'Bearer $accessToken'},
          extra: const {'skip_auth_refresh': true},
        ),
      );
      return response.statusCode == 200
          ? const LogoutResult(LogoutResultKind.confirmed, statusCode: 200)
          : LogoutResult(
              LogoutResultKind.revocationNotConfirmed,
              statusCode: response.statusCode,
            );
    } on DioException catch (error) {
      if (error.response == null) {
        return const LogoutResult(LogoutResultKind.localOnly);
      }
      return LogoutResult(
        LogoutResultKind.revocationNotConfirmed,
        statusCode: error.response?.statusCode,
      );
    } on Object {
      return const LogoutResult(LogoutResultKind.unexpectedFailure);
    }
  }

  /// Lists all active sessions for the signed-in account.
  Future<List<ActiveSessionModel>> listSessions() async {
    try {
      final response = await _dio.get<Object?>('/auth/sessions');
      final raw = response.data;
      Object? items;
      if (raw is Map) {
        final data = raw['data'];
        if (data is List) {
          items = data;
        } else if (data is Map && data['sessions'] is List) {
          items = data['sessions'];
        }
      }
      if (items is! List) return const [];
      return items
          .whereType<Map>()
          .map(
            (item) => ActiveSessionModel.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .where((s) => s.id.isNotEmpty)
          .toList(growable: false);
    } on DioException catch (error) {
      throw AuthFailure.fromDio(error);
    }
  }

  /// Revokes a single session by ID.
  Future<void> revokeSession(String sessionId) async {
    try {
      await _dio.delete<Object?>(
        '/auth/sessions/${Uri.encodeComponent(sessionId)}',
      );
    } on DioException catch (error) {
      throw AuthFailure.fromDio(error);
    }
  }

  /// Revokes every session except the current device's session.
  Future<int> revokeOtherSessions() async {
    try {
      final response = await _dio.post<Object?>('/auth/sessions/revoke-others');
      final data = _payload(response.data);
      final revoked = data?['revoked_count'] ?? data?['revoked'];
      return revoked is num ? revoked.toInt() : 0;
    } on DioException catch (error) {
      throw AuthFailure.fromDio(error);
    }
  }

  /// Signs out from ALL devices, bumping the account security_version on the
  /// server and clearing local credentials.
  Future<LogoutResult> logoutAllDevices() async {
    final snapshot = await _sessions.snapshot();
    final accessToken = snapshot.tokens?.accessToken;
    await _sessions.invalidate(expectedGeneration: snapshot.generation);
    if (accessToken == null || accessToken.isEmpty) {
      return const LogoutResult(LogoutResultKind.localOnly);
    }
    try {
      final response = await _dio.post<Object?>(
        '/auth/logout-all',
        options: Options(
          headers: {'Authorization': 'Bearer $accessToken'},
          extra: const {'skip_auth_refresh': true},
        ),
      );
      lastLogoutResult = response.statusCode == 200
          ? const LogoutResult(LogoutResultKind.confirmed, statusCode: 200)
          : LogoutResult(
              LogoutResultKind.revocationNotConfirmed,
              statusCode: response.statusCode,
            );
      return lastLogoutResult!;
    } on DioException catch (error) {
      if (error.response == null) {
        lastLogoutResult = const LogoutResult(LogoutResultKind.localOnly);
        return lastLogoutResult!;
      }
      lastLogoutResult = LogoutResult(
        LogoutResultKind.revocationNotConfirmed,
        statusCode: error.response?.statusCode,
      );
      return lastLogoutResult!;
    } on Object {
      lastLogoutResult = const LogoutResult(LogoutResultKind.unexpectedFailure);
      return lastLogoutResult!;
    }
  }

  PendingOtp _pendingOtp(
    Object? raw,
    String phone, {
    required bool registration,
    String targetRole = 'customer',
  }) {
    final data = _payload(raw);
    final userId = data?['user_id'];
    if (userId is! String || userId.trim().isEmpty) {
      throw const AuthFailure(AuthFailureKind.unavailable);
    }
    final expires = data?['expires_in'];
    final responsePhone = data?['phone'];
    final otpSent = data?['otp_sent'] is bool ? data!['otp_sent'] as bool : true;
    return PendingOtp(
      userId: userId,
      phone: responsePhone is String && responsePhone.trim().isNotEmpty
          ? responsePhone.trim()
          : phone,
      expiresInSeconds: expires is num ? expires.toInt() : 600,
      registration: registration,
      targetRole: targetRole,
      otpSent: otpSent,
    );
  }

  Future<AuthSession> _saveSession(Object? raw) async {
    final data = _payload(raw);
    final accessToken = data?['access_token'];
    final refreshToken = data?['refresh_token'];
    if (accessToken is! String || accessToken.trim().isEmpty) {
      throw const AuthFailure(AuthFailureKind.unavailable);
    }
    final expires = data?['expires_in'];
    final user = data?['user'];
    final rawRole = data?['role'] ?? (user is Map ? user['role'] : null);
    final role = rawRole is String && rawRole.trim().isNotEmpty
        ? rawRole.trim()
        : 'customer';
    await _sessions.replaceSession(
      TokenPair(
        accessToken: accessToken,
        refreshToken: refreshToken is String ? refreshToken : null,
        expiresAt: expires is num
            ? DateTime.now().add(Duration(seconds: expires.toInt()))
            : null,
        role: role,
      ),
    );
    return AuthSession(role: role);
  }

  Map<String, dynamic>? _payload(Object? raw) {
    Object? decoded = raw;
    if (decoded is String) {
      try {
        decoded = jsonDecode(decoded);
      } on FormatException {
        return null;
      }
    }
    if (decoded is! Map) return null;
    final data = decoded['data'];
    return data is Map ? Map<String, dynamic>.from(data) : null;
  }
}
