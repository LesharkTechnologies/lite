import 'package:dio/dio.dart';

import 'isp_details.dart';

class IspDetailsUnavailable implements Exception {
  const IspDetailsUnavailable();
}

class IspDetailsRepository {
  IspDetailsRepository(this._dio);

  final Dio _dio;

  Future<IspProfile> loadProfile(String id) async {
    try {
      final response = await _dio.get<Object?>(
        '/isps/${Uri.encodeComponent(id)}',
      );
      final data = _unwrap(response.data);
      if (data is! Map) throw const IspDetailsUnavailable();
      return IspProfile.fromJson(Map<String, dynamic>.from(data));
    } on DioException {
      throw const IspDetailsUnavailable();
    }
  }

  Future<List<IspPackage>> loadPackages(String id) async {
    try {
      final response = await _dio.get<Object?>(
        '/isps/${Uri.encodeComponent(id)}/packages',
      );
      final data = _unwrap(response.data);
      if (data is! List) throw const IspDetailsUnavailable();
      return data
          .whereType<Map>()
          .map((item) => IspPackage.fromJson(Map<String, dynamic>.from(item)))
          .where((item) => item.id.isNotEmpty)
          .toList(growable: false);
    } on DioException {
      throw const IspDetailsUnavailable();
    }
  }

  Future<List<IspPackage>> loadAllPackages({
    String? county,
    String? category,
    int limit = 100,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        '/isp-packages',
        queryParameters: {
          if (county != null && county.isNotEmpty) 'county': county,
          if (category != null && category.isNotEmpty) 'category': category,
          'limit': limit.clamp(1, 100),
        },
      );
      final data = _unwrap(response.data);
      final items = data is Map ? data['packages'] : data;
      if (items is! List) throw const IspDetailsUnavailable();
      return items
          .whereType<Map>()
          .map((item) => IspPackage.fromJson(Map<String, dynamic>.from(item)))
          .where((item) => item.id.isNotEmpty && item.isActive)
          .toList(growable: false);
    } on DioException {
      throw const IspDetailsUnavailable();
    }
  }

  Object? _unwrap(Object? raw) => raw is Map ? raw['data'] : null;
}
