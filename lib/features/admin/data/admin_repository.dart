import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_providers.dart';

class AdminRepository {
  AdminRepository(this._dio);

  final Dio _dio;

  // --- Database, Audit & System Ops ---
  Future<Map<String, dynamic>> databaseOverview() async {
    final res = await _dio.get<Object?>('/admin/database/overview');
    return _unwrapMap(res.data);
  }

  Future<List<Map<String, dynamic>>> auditLogs({int limit = 50}) async {
    final res = await _dio.get<Object?>(
      '/admin/audit',
      queryParameters: {'limit': limit},
    );
    return _unwrapList(res.data);
  }

  Future<Map<String, dynamic>> exportAudit() async {
    final res = await _dio.post<Object?>('/admin/audit/export');
    return _unwrapMap(res.data);
  }

  Future<void> purgeExpiredRetention() async {
    await _dio.post<Object?>('/admin/retention/purge-expired');
  }

  Future<void> sendCriticalAlert({
    required String title,
    required String message,
  }) async {
    await _dio.post<Object?>(
      '/admin/critical-alerts',
      data: {'title': title, 'message': message},
    );
  }

  // --- Users & Deletions ---
  Future<List<Map<String, dynamic>>> listUsers({String query = ''}) async {
    final res = await _dio.get<Object?>(
      '/admin/users',
      queryParameters: {
        'limit': 50,
        if (query.trim().isNotEmpty) 'q': query.trim(),
      },
    );
    return _unwrapList(res.data);
  }

  Future<void> createUser({
    required String name,
    required String phone,
    required String role,
    required String password,
  }) async {
    await _dio.post<Object?>(
      '/admin/users',
      data: {'name': name, 'phone': phone, 'role': role, 'password': password},
    );
  }

  Future<void> setUserStatus(String userId, String status) async {
    await _dio.patch<Object?>(
      '/admin/users/$userId/status',
      data: {'status': status},
    );
  }

  /// Flags an account from the admin console. Suspending requires the admin's
  /// own password so a stolen session cannot disable accounts silently.
  Future<void> flagUser(
    String userId, {
    required String category,
    required String reason,
    required String action,
    String password = '',
  }) async {
    await _dio.post<Object?>(
      '/admin/users/$userId/flag',
      data: {
        'category': category,
        'reason': reason,
        'action': action,
        if (password.isNotEmpty) 'password': password,
      },
    );
  }

  Future<void> changeUserRole(String userId, String role) async {
    await _dio.patch<Object?>(
      '/admin/users/$userId/account-type',
      data: {'role': role, 'account_type': role},
    );
  }

  Future<void> deleteUser(String userId) async {
    await _dio.delete<Object?>('/admin/users/$userId');
  }

  Future<List<Map<String, dynamic>>> deletionRequests() async {
    final res = await _dio.get<Object?>('/admin/deletion-requests');
    return _unwrapList(res.data);
  }

  Future<void> approveDeletion(String requestId) async {
    await _dio.delete<Object?>('/admin/deletion-requests/$requestId');
  }

  // --- Identity Verifications ---
  Future<List<Map<String, dynamic>>> identityVerifications() async {
    final res = await _dio.get<Object?>('/admin/identity-verifications');
    return _unwrapList(res.data);
  }

  Future<void> approveIdentity(String id) async {
    await _dio.post<Object?>('/admin/identity-verifications/$id/approve');
  }

  Future<void> rejectIdentity(String id, {String reason = ''}) async {
    await _dio.post<Object?>(
      '/admin/identity-verifications/$id/reject',
      data: {if (reason.isNotEmpty) 'reason': reason},
    );
  }

  // --- Disputes, Flags, Monitoring & Reviews ---
  Future<List<Map<String, dynamic>>> listDisputes() async {
    final res = await _dio.get<Object?>('/admin/disputes');
    return _unwrapList(res.data);
  }

  Future<void> resolveDispute(String id, String resolution) async {
    await _dio.patch<Object?>(
      '/admin/disputes/$id',
      data: {'resolution': resolution},
    );
  }

  Future<List<Map<String, dynamic>>> listFlags() async {
    final res = await _dio.get<Object?>('/admin/flags');
    return _unwrapList(res.data);
  }

  Future<void> reviewFlag(String id, String status, String feedback) async {
    await _dio.patch<Object?>(
      '/admin/flags/$id',
      data: {'status': status, 'admin_feedback': feedback},
    );
  }

  Future<List<Map<String, dynamic>>> monitoringList() async {
    final res = await _dio.get<Object?>('/admin/monitoring');
    return _unwrapList(res.data);
  }

  Future<void> releaseMonitoring(String userId) async {
    await _dio.delete<Object?>('/admin/monitoring/$userId');
  }

  Future<List<Map<String, dynamic>>> pendingReviews() async {
    final res = await _dio.get<Object?>('/admin/reviews');
    return _unwrapList(res.data);
  }

  Future<void> moderateReview(String id, String status) async {
    await _dio.put<Object?>('/admin/reviews/$id', data: {'status': status});
  }

  Future<void> deleteReview(String id) async {
    await _dio.delete<Object?>('/admin/reviews/$id');
  }

  // --- Promotions & Speed Tests ---
  Future<List<Map<String, dynamic>>> listPromotions() async {
    final res = await _dio.get<Object?>('/admin/promotions');
    return _unwrapList(res.data);
  }

  Future<void> approvePromotion(String id) async {
    await _dio.post<Object?>('/admin/promotions/$id/approve');
  }

  Future<void> rejectPromotion(String id, {String reason = ''}) async {
    await _dio.post<Object?>(
      '/admin/promotions/$id/reject',
      data: {if (reason.isNotEmpty) 'reason': reason},
    );
  }

  Future<List<Map<String, dynamic>>> speedTestQueue() async {
    final res = await _dio.get<Object?>('/admin/speed-tests');
    return _unwrapList(res.data);
  }

  Future<void> moderateSpeedTest(String id, String status) async {
    await _dio.patch<Object?>(
      '/admin/speed-tests/$id',
      data: {'status': status},
    );
  }

  Future<void> aggregateSpeedTests(int year, int month) async {
    await _dio.post<Object?>(
      '/admin/speed-tests/aggregate',
      data: {'year': year, 'month': month},
    );
  }

  // --- SMS, Settlements, Tax Rates & System Units ---
  Future<Map<String, dynamic>> smsBalance() async {
    final res = await _dio.get<Object?>('/admin/sms/balance');
    return _unwrapMap(res.data);
  }

  Future<List<Map<String, dynamic>>> smsContacts() async {
    final res = await _dio.get<Object?>('/admin/sms/contacts');
    return _unwrapList(res.data);
  }

  Future<void> sendAdminSms({
    required String to,
    required String message,
  }) async {
    await _dio.post<Object?>(
      '/admin/sms',
      data: {'to': to, 'message': message},
    );
  }

  Future<List<Map<String, dynamic>>> settlementOutbox() async {
    final res = await _dio.get<Object?>('/admin/settlements/outbox');
    return _unwrapList(res.data);
  }

  Future<void> retrySettlement(String id) async {
    await _dio.post<Object?>('/admin/settlements/outbox/$id/retry');
  }

  Future<List<Map<String, dynamic>>> adminTaxRates() async {
    final res = await _dio.get<Object?>('/admin/tax-rates');
    return _unwrapList(res.data);
  }

  Future<void> createAdminTaxRate(String name, double rate) async {
    await _dio.post<Object?>(
      '/admin/tax-rates',
      data: {'name': name, 'rate': rate},
    );
  }

  Future<void> deleteAdminTaxRate(String id) async {
    await _dio.delete<Object?>('/admin/tax-rates/$id');
  }

  Future<void> createSystemUnit(String name, String symbol) async {
    await _dio.post<Object?>(
      '/admin/system-units',
      data: {'name': name, 'symbol': symbol},
    );
  }

  Future<void> moderatePackage(String id, String status) async {
    await _dio.put<Object?>(
      '/admin/packages/$id/moderate',
      data: {'status': status},
    );
  }

  Future<Map<String, dynamic>> smsProfile() async {
    final res = await _dio.get<Object?>('/admin/sms/profile');
    return _unwrapMap(res.data);
  }

  Future<List<Map<String, dynamic>>> supportReports() async {
    final res = await _dio.get<Object?>('/admin/support-reports');
    return _unwrapList(res.data);
  }

  Future<List<Map<String, dynamic>>> billingFlags() async {
    final res = await _dio.get<Object?>('/admin/billing-flags');
    return _unwrapList(res.data);
  }

  Future<List<Map<String, dynamic>>> appReleases() async {
    final res = await _dio.get<Object?>('/admin/app-releases');
    return _unwrapList(res.data);
  }

  Future<List<Map<String, dynamic>>> contentPages() async {
    final res = await _dio.get<Object?>('/admin/content/pages');
    return _unwrapList(res.data);
  }

  Future<List<Map<String, dynamic>>> stackHiddenQueue() async {
    final res = await _dio.get<Object?>('/stack/admin/hidden');
    return _unwrapList(res.data);
  }

  Future<List<Map<String, dynamic>>> stackReportsQueue() async {
    final res = await _dio.get<Object?>('/stack/admin/reports');
    return _unwrapList(res.data);
  }

  Future<List<Map<String, dynamic>>> socialReports({String status = ''}) async {
    final res = await _dio.get<Object?>(
      '/social/admin/reports',
      queryParameters: {if (status.isNotEmpty) 'status': status},
    );
    return _unwrapList(res.data);
  }

  Future<void> resolveSocialReport(String id, String status) async {
    await _dio.patch<Object?>(
      '/social/admin/reports/$id',
      data: {'status': status},
    );
  }

  Future<List<Map<String, dynamic>>> listBriefings({String status = ''}) async {
    final res = await _dio.get<Object?>(
      '/admin/briefings',
      queryParameters: {if (status.trim().isNotEmpty) 'status': status.trim()},
    );
    return _unwrapList(res.data);
  }

  Future<void> createBriefing({
    required String title,
    required String subject,
    required String body,
  }) async {
    await _dio.post<Object?>(
      '/briefings',
      data: {
        'title': title.trim(),
        'subject': subject.trim(),
        'body': body.trim(),
      },
    );
  }

  Future<void> moderateBriefing(
    String id, {
    required String status,
    String adminNote = '',
  }) async {
    await _dio.patch<Object?>(
      '/admin/briefings/$id',
      data: {
        'status': status,
        if (adminNote.trim().isNotEmpty) 'admin_note': adminNote.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> getSystemStatus() async {
    final res = await _dio.get<Object?>('/admin/system/status');
    return _unwrapMap(res.data);
  }

  Future<Map<String, dynamic>> updateSystemStatus({
    required bool maintenanceEnabled,
    required String maintenanceTitle,
    required String maintenanceMessage,
    required String maintenanceEta,
    required bool startupAlertEnabled,
    required String startupAlertMessage,
  }) async {
    final res = await _dio.put<Object?>(
      '/admin/system/status',
      data: {
        'maintenance_enabled': maintenanceEnabled,
        'maintenance_title': maintenanceTitle.trim(),
        'maintenance_message': maintenanceMessage.trim(),
        'maintenance_eta': maintenanceEta.trim(),
        'startup_alert_enabled': startupAlertEnabled,
        'startup_alert_message': startupAlertMessage.trim(),
      },
    );
    return _unwrapMap(res.data);
  }

  Future<List<Map<String, dynamic>>> listTrackedDevices() async {
    final res = await _dio.get<Object?>('/admin/security/devices');
    return _unwrapList(res.data);
  }

  Future<void> setDeviceBlock(
    String fingerprintHash, {
    required bool block,
    String reason = '',
  }) async {
    final action = block ? 'block' : 'unblock';
    await _dio.post<Object?>(
      '/admin/security/devices/$fingerprintHash/$action',
      data: {'reason': reason.trim()},
    );
  }

  Future<Map<String, dynamic>> getUserDetails(String userId) async {
    final res = await _dio.get<Object?>('/admin/users/$userId');
    return _unwrapMap(res.data);
  }

  Future<List<Map<String, dynamic>>> listBlockedPhones() async {
    final res = await _dio.get<Object?>('/admin/security/blocked-phones');
    return _unwrapList(res.data);
  }

  Future<Map<String, dynamic>> blockPhone({
    required String phone,
    String reason = '',
  }) async {
    final res = await _dio.post<Object?>(
      '/admin/security/blocked-phones',
      data: {
        'phone': phone.trim(),
        if (reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
    return _unwrapMap(res.data);
  }

  Future<void> unblockPhone(String idOrPhone) async {
    final encoded = Uri.encodeComponent(idOrPhone.trim());
    await _dio.delete<Object?>('/admin/security/blocked-phones/$encoded');
  }
}

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepository(ref.watch(safeDioProvider));
});

final adminDbOverviewProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
      return ref.watch(adminRepositoryProvider).databaseOverview();
    });

final adminUsersProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).listUsers();
    });

final adminDeletionsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).deletionRequests();
    });

final adminVerificationsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).identityVerifications();
    });

final adminDisputesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).listDisputes();
    });

final adminFlagsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).listFlags();
    });

final adminReviewsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).pendingReviews();
    });

final adminPromotionsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).listPromotions();
    });

final adminSpeedTestsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).speedTestQueue();
    });

final adminSettlementsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).settlementOutbox();
    });

final adminTaxRatesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).adminTaxRates();
    });

final adminAuditLogsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).auditLogs();
    });

final adminMonitoringProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).monitoringList();
    });

final adminSmsBalanceProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
      return ref.watch(adminRepositoryProvider).smsBalance();
    });

final adminSupportReportsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).supportReports();
    });

final adminBillingFlagsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).billingFlags();
    });

final adminAppReleasesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).appReleases();
    });

final adminContentPagesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).contentPages();
    });

final adminStackHiddenProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).stackHiddenQueue();
    });

final adminStackReportsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).stackReportsQueue();
    });

final adminBriefingsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).listBriefings();
    });

final adminSystemStatusProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
      return ref.watch(adminRepositoryProvider).getSystemStatus();
    });

final adminTrackedDevicesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).listTrackedDevices();
    });

final adminBlockedPhonesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.watch(adminRepositoryProvider).listBlockedPhones();
    });

final adminUserDetailsProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, userId) {
      return ref.watch(adminRepositoryProvider).getUserDetails(userId);
    });

Map<String, dynamic> _unwrapMap(Object? raw) {
  if (raw is Map) {
    final data = raw['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    return Map<String, dynamic>.from(raw);
  }
  return const {};
}

List<Map<String, dynamic>> _unwrapList(Object? raw) {
  if (raw is List) {
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
  if (raw is Map) {
    Object? inner =
        raw['data'] ??
        raw['items'] ??
        raw['users'] ??
        raw['logs'] ??
        raw['reviews'] ??
        raw['requests'] ??
        raw['reports'] ??
        raw['flags'] ??
        raw['releases'] ??
        raw['pages'] ??
        raw['rates'];
    if (inner is Map) {
      inner =
          inner['items'] ??
          inner['users'] ??
          inner['logs'] ??
          inner['reviews'] ??
          inner['requests'] ??
          inner['reports'] ??
          inner['flags'] ??
          inner['releases'] ??
          inner['pages'] ??
          inner['rates'] ??
          inner['rows'];
    }
    if (inner is List) {
      return inner
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
  }
  return const [];
}
