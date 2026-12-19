import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_providers.dart';

class OperationsRepository {
  OperationsRepository(this._dio);

  final Dio _dio;

  // --- ISP Technicians ---
  Future<List<Map<String, dynamic>>> myTechnicians() async {
    final res = await _dio.get<Object?>('/my/technicians');
    return _unwrapList(res.data);
  }

  Future<void> addTechnician({
    required String name,
    required String username,
    required String phone,
    required String password,
    String? email,
  }) async {
    await _dio.post<Object?>(
      '/my/technicians',
      data: {
        'name': name,
        'username': username,
        'phone': phone,
        'password': password,
        if (email != null && email.isNotEmpty) 'email': email,
      },
    );
  }

  Future<void> linkTechnician(String id) async {
    await _dio.post<Object?>('/my/technicians/$id/link');
  }

  Future<void> setTechnicianStatus(String id, String status) async {
    await _dio.patch<Object?>(
      '/my/technicians/$id/status',
      data: {'status': status},
    );
  }

  Future<void> removeTechnician(String id) async {
    await _dio.delete<Object?>('/my/technicians/$id');
  }

  Future<void> assignTechnicianToRequest(String requestId, String techId) async {
    await _dio.put<Object?>(
      '/my/requests/$requestId/assign-technician',
      data: {'technician_id': techId},
    );
  }

  Future<void> sendTechnicianWorkRequest({
    required String technicianId,
    required String title,
    required String description,
  }) async {
    await _dio.post<Object?>(
      '/my/technician-work-requests',
      data: {
        'technician_id': technicianId,
        'title': title,
        'description': description,
      },
    );
  }

  // --- Vacancies ---
  Future<List<Map<String, dynamic>>> myVacancies() async {
    final res = await _dio.get<Object?>('/my/vacancies');
    return _unwrapList(res.data);
  }

  Future<void> createVacancy({
    required String title,
    required String serviceType,
    required String description,
    int slots = 1,
    String? county,
  }) async {
    await _dio.post<Object?>(
      '/my/vacancies',
      data: {
        'title': title,
        'service_type': serviceType,
        'description': description,
        'slots': slots,
        if (county != null && county.isNotEmpty) 'county': county,
      },
    );
  }

  Future<void> closeVacancy(String id) async {
    await _dio.delete<Object?>('/my/vacancies/$id');
  }

  Future<List<Map<String, dynamic>>> vacancyApplications(String id) async {
    final res = await _dio.get<Object?>('/my/vacancies/$id/applications');
    return _unwrapList(res.data);
  }

  Future<void> decideApplication(
    String vacancyId,
    String appId,
    String status,
  ) async {
    await _dio.patch<Object?>(
      '/my/vacancies/$vacancyId/applications/$appId',
      data: {'status': status},
    );
  }

  Future<void> applyVacancy(String vacancyId, {String? note}) async {
    await _dio.post<Object?>(
      '/vacancies/$vacancyId/apply',
      data: {if (note != null && note.isNotEmpty) 'cover_letter': note},
    );
  }

  Future<void> withdrawVacancy(String vacancyId) async {
    await _dio.delete<Object?>('/vacancies/$vacancyId/apply');
  }

  // --- ISP Coverage & Serviceability ---
  Future<List<Map<String, dynamic>>> myCoverage() async {
    final res = await _dio.get<Object?>('/my/coverage');
    return _unwrapList(res.data);
  }

  Future<void> addCoverageArea({
    required String county,
    String? town,
    String? estate,
  }) async {
    await _dio.post<Object?>(
      '/my/coverage',
      data: {
        'county': county,
        if (town != null && town.isNotEmpty) 'town': town,
        if (estate != null && estate.isNotEmpty) 'estate': estate,
      },
    );
  }

  Future<void> deleteCoverageArea(String id) async {
    await _dio.delete<Object?>('/my/coverage/areas/$id');
  }

  Future<void> createCoveragePolygon({
    required String name,
    required String county,
    required List<List<double>> coordinates,
  }) async {
    await _dio.post<Object?>(
      '/my/coverage/polygons',
      data: {
        'name': name,
        'county': county,
        'geometry': {
          'type': 'Polygon',
          'coordinates': [coordinates],
        },
      },
    );
  }

  Future<void> deleteCoveragePolygon(String id) async {
    await _dio.delete<Object?>('/my/coverage/polygons/$id');
  }

  Future<List<Map<String, dynamic>>> coverageRecommendations() async {
    final res = await _dio.get<Object?>('/my/coverage/recommendations');
    return _unwrapList(res.data);
  }

  Future<List<Map<String, dynamic>>> myServiceability() async {
    final res = await _dio.get<Object?>('/my/serviceability');
    return _unwrapList(res.data);
  }

  Future<void> upsertServiceability({
    required String county,
    String? town,
    String? estate,
    String status = 'available',
  }) async {
    await _dio.post<Object?>(
      '/my/serviceability',
      data: {
        'county': county,
        if (town != null && town.isNotEmpty) 'town': town,
        if (estate != null && estate.isNotEmpty) 'estate': estate,
        'status': status,
      },
    );
  }

  Future<void> deleteServiceability(String id) async {
    await _dio.delete<Object?>('/my/serviceability/$id');
  }

  Future<List<Map<String, dynamic>>> serviceabilityWaitlist() async {
    final res = await _dio.get<Object?>('/my/serviceability/waitlist');
    return _unwrapList(res.data);
  }

  Future<void> setPackageCountyPrice({
    required String packageId,
    required String county,
    required num price,
  }) async {
    await _dio.put<Object?>(
      '/packages/$packageId/prices',
      data: {'county': county, 'price': price},
    );
  }

  // --- Technician Availability & Portfolio ---
  Future<Map<String, dynamic>> myAvailabilitySchedule() async {
    final res = await _dio.get<Object?>('/my/availability');
    return _unwrapMap(res.data);
  }

  Future<List<Map<String, dynamic>>> technicianAvailability(String techId) async {
    final res = await _dio.get<Object?>('/technicians/$techId/availability');
    return _unwrapList(res.data);
  }

  Future<void> replaceAvailability(List<Map<String, dynamic>> rules) async {
    await _dio.put<Object?>('/my/availability', data: {'rules': rules});
  }

  Future<void> addAvailabilityException(
    String date, {
    bool available = false,
    String? reason,
  }) async {
    await _dio.post<Object?>(
      '/my/availability/exceptions',
      data: {
        'date': date,
        'available': available,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
  }

  Future<void> deleteAvailabilityException(String date) async {
    await _dio.delete<Object?>(
      '/my/availability/exceptions/${Uri.encodeComponent(date)}',
    );
  }

  Future<void> updatePortfolioPost(String id, Map<String, dynamic> data) async {
    await _dio.put<Object?>('/my/portfolio/posts/$id', data: data);
  }

  Future<void> deletePortfolioPost(String id) async {
    await _dio.delete<Object?>('/my/portfolio/posts/$id');
  }

  // --- Promotions ---
  Future<List<Map<String, dynamic>>> activePromotions({String? placement}) async {
    final res = await _dio.get<Object?>(
      '/promotions',
      queryParameters: {
        if (placement != null && placement.isNotEmpty) 'placement': placement,
      },
    );
    return _unwrapList(res.data);
  }

  Future<void> trackPromotion(String id, String type, String placement) async {
    await _dio.post<Object?>(
      '/promotions/$id/events',
      data: {'type': type, 'placement': placement},
    );
  }

  Future<void> enquirePromotion(
    String id, {
    required String name,
    required String phone,
    required String message,
  }) async {
    await _dio.post<Object?>(
      '/promotions/$id/enquiry',
      data: {
        'name': name,
        'phone': phone,
        'message': message,
        'consent': true,
      },
    );
  }

  Future<List<Map<String, dynamic>>> myPromotions() async {
    final res = await _dio.get<Object?>('/my/promotions');
    return _unwrapList(res.data);
  }

  Future<void> createPromotion({
    required String listingType,
    required String listingId,
    required String placement,
    required int durationDays,
    required double amount,
  }) async {
    await _dio.post<Object?>(
      '/my/promotions',
      data: {
        'listing_type': listingType,
        'listing_id': listingId,
        'placement': placement,
        'duration_days': durationDays,
        'amount': amount,
        'currency': 'KES',
      },
    );
  }

  Future<void> cancelPromotion(String id) async {
    await _dio.post<Object?>('/my/promotions/$id/cancel');
  }

  Future<void> renewPromotion(
    String id, {
    int durationDays = 7,
    double amount = 1500,
  }) async {
    await _dio.post<Object?>(
      '/my/promotions/$id/renew',
      data: {
        'duration_days': durationDays,
        'amount': amount,
        'currency': 'KES',
      },
    );
  }

  Future<List<Map<String, dynamic>>> promotionEnquiries(String id) async {
    final res = await _dio.get<Object?>('/my/promotions/$id/enquiries');
    return _unwrapList(res.data);
  }

  Future<Map<String, dynamic>> promotionInsights(String id) async {
    final res = await _dio.get<Object?>('/my/promotions/$id/insights');
    return _unwrapMap(res.data);
  }

  // --- Business Profile & Tax Rates ---
  Future<Map<String, dynamic>> myBusinessProfile() async {
    final res = await _dio.get<Object?>('/my/business-profile');
    return _unwrapMap(res.data);
  }

  Future<void> updateBusinessProfile(Map<String, dynamic> body) async {
    await _dio.put<Object?>('/my/business-profile', data: body);
  }

  Future<List<Map<String, dynamic>>> myTaxRates() async {
    final res = await _dio.get<Object?>('/tax-rates');
    return _unwrapList(res.data);
  }

  Future<void> createTaxRate({required String name, required double rate}) async {
    await _dio.post<Object?>(
      '/tax-rates',
      data: {'name': name, 'rate': rate},
    );
  }

  Future<void> deleteTaxRate(String id) async {
    await _dio.delete<Object?>('/tax-rates/$id');
  }
}

final operationsRepositoryProvider = Provider<OperationsRepository>((ref) {
  return OperationsRepository(ref.watch(safeDioProvider));
});

final myTechniciansListProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(operationsRepositoryProvider).myTechnicians();
});

final myVacanciesListProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(operationsRepositoryProvider).myVacancies();
});

final myCoverageListProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(operationsRepositoryProvider).myCoverage();
});

final myPromotionsListProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(operationsRepositoryProvider).myPromotions();
});

final activePromotionsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(operationsRepositoryProvider).activePromotions();
});

final myBusinessProfileProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.watch(operationsRepositoryProvider).myBusinessProfile();
});

final myTaxRatesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(operationsRepositoryProvider).myTaxRates();
});

final myAvailabilityScheduleProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.watch(operationsRepositoryProvider).myAvailabilitySchedule();
});

final technicianAvailabilityProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, techId) {
  if (techId.isEmpty) return const [];
  return ref.watch(operationsRepositoryProvider).technicianAvailability(techId);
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
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }
  if (raw is Map) {
    final inner = raw['data'] ?? raw['items'] ?? raw['promotions'] ?? raw['vacancies'];
    if (inner is List) {
      return inner
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
  }
  return const [];
}
