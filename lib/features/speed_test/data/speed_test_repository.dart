import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_providers.dart';

class SpeedTestIspOption {
  const SpeedTestIspOption({required this.id, required this.name});

  final String id;
  final String name;

  factory SpeedTestIspOption.fromJson(Map<String, dynamic> json) {
    return SpeedTestIspOption(
      id: (json['id'] ?? json['isp_id'] ?? '').toString(),
      name: (json['name'] ?? json['company_name'] ?? 'ISP').toString(),
    );
  }
}

class SpeedTestRecord {
  const SpeedTestRecord({
    required this.id,
    required this.ispName,
    required this.downloadMbps,
    required this.uploadMbps,
    required this.latencyMs,
    required this.county,
    required this.town,
    required this.createdAt,
    this.ispId = '',
  });

  final String id;
  final String ispId;
  final String ispName;
  final double downloadMbps;
  final double uploadMbps;
  final double latencyMs;
  final String county;
  final String town;
  final String createdAt;

  factory SpeedTestRecord.fromJson(Map<String, dynamic> json) {
    return SpeedTestRecord(
      id: (json['id'] ?? '').toString(),
      ispId: (json['isp_id'] ?? json['provider_id'] ?? '').toString(),
      ispName: (json['isp_name'] ?? json['provider_name'] ?? 'ISP').toString(),
      downloadMbps: _toDouble(json['download_mbps'] ?? json['download']),
      uploadMbps: _toDouble(json['upload_mbps'] ?? json['upload']),
      latencyMs: _toDouble(
        json['latency_ms'] ?? json['ping_ms'] ?? json['ping'],
      ),
      county: (json['county'] ?? '').toString(),
      town: (json['town'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }
}

class SpeedBenchmark {
  const SpeedBenchmark({
    required this.label,
    required this.avgDownloadMbps,
    required this.avgUploadMbps,
    required this.avgLatencyMs,
    required this.sampleCount,
  });

  final String label;
  final double avgDownloadMbps;
  final double avgUploadMbps;
  final double avgLatencyMs;
  final int sampleCount;

  factory SpeedBenchmark.fromJson(Map<String, dynamic> json) {
    final label =
        (json['isp_name'] ??
                json['town'] ??
                json['county'] ??
                json['name'] ??
                'Area Benchmark')
            .toString();
    return SpeedBenchmark(
      label: label,
      avgDownloadMbps: _toDouble(
        json['avg_download_mbps'] ?? json['download_mbps'],
      ),
      avgUploadMbps: _toDouble(json['avg_upload_mbps'] ?? json['upload_mbps']),
      avgLatencyMs: _toDouble(json['avg_latency_ms'] ?? json['latency_ms']),
      sampleCount: _toInt(
        json['sample_count'] ?? json['count'] ?? json['tests'],
      ),
    );
  }
}

class SpeedTestRepository {
  SpeedTestRepository(this._dio);

  final Dio _dio;

  Future<List<SpeedTestIspOption>> ispOptions({
    String? county,
    String? town,
  }) async {
    final res = await _dio.get<Object?>(
      '/speed-tests/isps',
      queryParameters: {
        if (county != null && county.isNotEmpty) 'county': county,
        if (town != null && town.isNotEmpty) 'town': town,
      },
    );
    return _unwrapList(res.data).map(SpeedTestIspOption.fromJson).toList();
  }

  Future<void> submitSpeedTest({
    required String ispId,
    required double downloadMbps,
    required double uploadMbps,
    required double latencyMs,
    String? county,
    String? town,
  }) async {
    await _dio.post<Object?>(
      '/speed-tests',
      data: {
        if (ispId.isNotEmpty) 'isp_id': ispId,
        'download_mbps': downloadMbps,
        'upload_mbps': uploadMbps,
        'latency_ms': latencyMs,
        if (county != null && county.isNotEmpty) 'county': county,
        if (town != null && town.isNotEmpty) 'town': town,
      },
    );
  }

  Future<List<SpeedTestRecord>> mySpeedTests() async {
    final res = await _dio.get<Object?>('/my/speed-tests');
    return _unwrapList(res.data).map(SpeedTestRecord.fromJson).toList();
  }

  Future<void> deleteMySpeedTest(String id) async {
    await _dio.delete<Object?>('/my/speed-tests/$id');
  }

  Future<List<SpeedBenchmark>> countyBenchmarks({String? county}) async {
    final res = await _dio.get<Object?>(
      '/geo/county-speed-benchmarks',
      queryParameters: {
        if (county != null && county.isNotEmpty) 'county': county,
      },
    );
    return _unwrapList(res.data).map(SpeedBenchmark.fromJson).toList();
  }

  Future<List<SpeedBenchmark>> townStats({String? county}) async {
    final res = await _dio.get<Object?>(
      '/geo/speed-stats/towns',
      queryParameters: {
        if (county != null && county.isNotEmpty) 'county': county,
      },
    );
    return _unwrapList(res.data).map(SpeedBenchmark.fromJson).toList();
  }

  Future<List<SpeedBenchmark>> analytics({String? county}) async {
    final res = await _dio.get<Object?>(
      '/speed-tests/analytics',
      queryParameters: {
        if (county != null && county.isNotEmpty) 'county': county,
      },
    );
    return _unwrapList(res.data).map(SpeedBenchmark.fromJson).toList();
  }

  Future<Map<String, dynamic>> myIspStats() async {
    final res = await _dio.get<Object?>('/my/speed-tests/stats');
    final raw = res.data;
    if (raw is Map) {
      final data = raw['data'];
      if (data is Map) return Map<String, dynamic>.from(data);
      return Map<String, dynamic>.from(raw);
    }
    return const {};
  }
}

final speedTestRepositoryProvider = Provider<SpeedTestRepository>((ref) {
  return SpeedTestRepository(ref.watch(safeDioProvider));
});

final mySpeedTestsProvider = FutureProvider.autoDispose<List<SpeedTestRecord>>((
  ref,
) {
  return ref.watch(speedTestRepositoryProvider).mySpeedTests();
});

final countyBenchmarksProvider = FutureProvider.autoDispose
    .family<List<SpeedBenchmark>, String?>((ref, county) {
      return ref
          .watch(speedTestRepositoryProvider)
          .countyBenchmarks(county: county);
    });

List<Map<String, dynamic>> _unwrapList(Object? raw) {
  if (raw is List) {
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
  if (raw is Map) {
    Object? inner = raw['data'] ?? raw['items'] ?? raw['benchmarks'];
    if (inner is Map) {
      inner = inner['items'] ?? inner['benchmarks'] ?? inner['results'];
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

double _toDouble(Object? v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? 0;
}

int _toInt(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? 0;
}
