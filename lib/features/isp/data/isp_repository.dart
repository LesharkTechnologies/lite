import 'package:dio/dio.dart';

import 'isp_package_model.dart';

class IspRepositoryException implements Exception {
  const IspRepositoryException(this.message);
  final String message;
  @override
  String toString() => message;
}

class IspRepository {
  const IspRepository(this._dio);

  final Dio _dio;

  Future<List<IspPackageModel>> getMyPackages() async {
    try {
      final response = await _dio.get<Object?>('/my/packages');
      final data = _unwrap(response.data);
      if (data is! List) return const [];
      return data
          .whereType<Map>()
          .map(
            (item) => IspPackageModel.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(growable: false);
    } on DioException catch (e) {
      final msg = e.response?.data is Map
          ? (e.response?.data as Map)['error']?.toString()
          : null;
      throw IspRepositoryException(msg ?? 'Failed to load internet packages');
    }
  }

  Future<IspPackageModel> createPackage(Map<String, dynamic> data) async {
    try {
      final response = await _dio.post<Object?>('/my/packages', data: data);
      final raw = _unwrap(response.data);
      if (raw is! Map) {
        throw const IspRepositoryException(
          'Invalid server response when creating package',
        );
      }
      return IspPackageModel.fromJson(Map<String, dynamic>.from(raw));
    } on DioException catch (e) {
      final msg = e.response?.data is Map
          ? (e.response?.data as Map)['error']?.toString()
          : null;
      throw IspRepositoryException(msg ?? 'Failed to create internet package');
    }
  }

  Future<void> updatePackage(String id, Map<String, dynamic> data) async {
    try {
      await _dio.put<Object?>(
        '/packages/${Uri.encodeComponent(id)}',
        data: data,
      );
    } on DioException catch (e) {
      final msg = e.response?.data is Map
          ? (e.response?.data as Map)['error']?.toString()
          : null;
      throw IspRepositoryException(msg ?? 'Failed to update package');
    }
  }

  Future<void> archivePackage(String id) async {
    try {
      await _dio.post<Object?>(
        '/my/packages/${Uri.encodeComponent(id)}/archive',
      );
    } on DioException catch (e) {
      final msg = e.response?.data is Map
          ? (e.response?.data as Map)['error']?.toString()
          : null;
      throw IspRepositoryException(msg ?? 'Failed to archive package');
    }
  }

  Future<void> deletePackage(String id) async {
    try {
      await _dio.delete<Object?>('/my/packages/${Uri.encodeComponent(id)}');
    } on DioException catch (e) {
      final msg = e.response?.data is Map
          ? (e.response?.data as Map)['error']?.toString()
          : null;
      throw IspRepositoryException(msg ?? 'Failed to delete package');
    }
  }

  /// Bulk populates starter packages (e.g. 5 Home or 5 Business or all 10).
  Future<int> populateStarterTemplates({
    bool includeHome = true,
    bool includeBusiness = true,
  }) async {
    int createdCount = 0;
    final templates = <Map<String, dynamic>>[
      if (includeHome) ...IspPackageModel.standardHomeTemplates,
      if (includeBusiness) ...IspPackageModel.standardBusinessTemplates,
    ];

    for (final template in templates) {
      try {
        await createPackage(template);
        createdCount++;
      } catch (_) {
        // Continue creating remaining templates
      }
    }
    return createdCount;
  }

  Future<Map<String, dynamic>> getMyProfile() async {
    try {
      final response = await _dio.get<Object?>('/my/profile');
      final data = _unwrap(response.data);
      if (data is Map) {
        return Map<String, dynamic>.from(data);
      }
      return const {};
    } on DioException catch (e) {
      final msg = e.response?.data is Map
          ? (e.response?.data as Map)['error']?.toString()
          : null;
      throw IspRepositoryException(msg ?? 'Failed to load ISP profile');
    }
  }

  Future<void> updateCoverage({
    required String mainCounty,
    String? subCounty,
    required List<String> workingCounties,
    String? name,
    String? description,
    String? customerCareNumber,
  }) async {
    try {
      final payload = <String, dynamic>{
        if (name != null && name.isNotEmpty) 'name': name,
        if (description != null && description.isNotEmpty)
          'description': description,
        if (customerCareNumber != null && customerCareNumber.isNotEmpty)
          'customer_care_number': customerCareNumber,
        'county': mainCounty,
        if (subCounty != null && subCounty.isNotEmpty) 'sub_county': subCounty,
        'working_counties': workingCounties,
      };

      await _dio.put<Object?>('/my/profile', data: payload);
    } on DioException catch (e) {
      final msg = e.response?.data is Map
          ? (e.response?.data as Map)['error']?.toString()
          : null;
      throw IspRepositoryException(
        msg ?? 'Failed to update coverage and profile',
      );
    }
  }

  Object? _unwrap(Object? raw) => raw is Map ? raw['data'] : null;
}
