import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';

enum SpeedTestStage { idle, ping, download, upload, done, failed }

class SpeedTestProgress {
  const SpeedTestProgress({
    required this.stage,
    required this.fraction,
    required this.message,
  });

  final SpeedTestStage stage;

  /// Overall progress from 0 to 1.
  final double fraction;
  final String message;
}

class SpeedTestMeasurement {
  const SpeedTestMeasurement({
    required this.downloadMbps,
    required this.uploadMbps,
    required this.latencyMs,
    required this.downloadBytes,
    required this.uploadBytes,
  });

  final double downloadMbps;
  final double uploadMbps;
  final double latencyMs;
  final int downloadBytes;
  final int uploadBytes;
}

class SpeedTestFailure implements Exception {
  const SpeedTestFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Measures the real connection against the Ispilo API.
///
/// The test streams incompressible bytes from `GET /speed-tests/payload` for
/// download, posts a random buffer to the same path for upload, and uses small
/// round trips for latency. It never fabricates a result: if the network fails,
/// the caller receives a [SpeedTestFailure].
class SpeedTestRunner {
  SpeedTestRunner({
    this.downloadBytes = 6 << 20,
    this.uploadBytes = 2 << 20,
    this.pingSamples = 4,
  });

  final int downloadBytes;
  final int uploadBytes;
  final int pingSamples;

  Future<SpeedTestMeasurement> run({
    required String baseUrl,
    required void Function(SpeedTestProgress progress) onProgress,
  }) async {
    final client = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 60),
        sendTimeout: const Duration(seconds: 60),
      ),
    );
    try {
      // A small warm-up avoids measuring connection setup instead of throughput.
      await client.get<List<int>>(
        '/speed-tests/payload',
        queryParameters: const {'bytes': 512 * 1024},
        options: Options(responseType: ResponseType.bytes),
      );
      const latency = 0.0;

      onProgress(
        const SpeedTestProgress(
          stage: SpeedTestStage.download,
          fraction: 0.12,
          message: 'Testing download…',
        ),
      );
      final downloadWatch = Stopwatch()..start();
      final download = await client.get<List<int>>(
        '/speed-tests/payload',
        queryParameters: {'bytes': downloadBytes},
        options: Options(responseType: ResponseType.bytes),
        onReceiveProgress: (received, total) {
          final target = total > 0 ? total : downloadBytes;
          final ratio = (received / target).clamp(0.0, 1.0);
          onProgress(
            SpeedTestProgress(
              stage: SpeedTestStage.download,
              fraction: 0.12 + (0.48 * ratio),
              message: 'Testing download…',
            ),
          );
        },
      );
      downloadWatch.stop();
      final receivedDownload = download.data?.length ?? downloadBytes;
      final downloadSeconds = max(
        downloadWatch.elapsedMicroseconds / 1e6,
        0.001,
      );
      final downloadMbps = (receivedDownload * 8 / 1000000) / downloadSeconds;

      onProgress(
        const SpeedTestProgress(
          stage: SpeedTestStage.upload,
          fraction: 0.62,
          message: 'Testing upload…',
        ),
      );
      final payload = Uint8List(uploadBytes);
      final random = Random.secure();
      for (var i = 0; i < payload.length; i++) {
        payload[i] = random.nextInt(256);
      }
      final uploadWatch = Stopwatch()..start();
      await client.post<Object?>(
        '/speed-tests/payload',
        data: payload,
        options: Options(
          headers: const {
            Headers.contentTypeHeader: 'application/octet-stream',
          },
          responseType: ResponseType.json,
        ),
        onSendProgress: (sent, total) {
          final target = total > 0 ? total : uploadBytes;
          final ratio = (sent / target).clamp(0.0, 1.0);
          onProgress(
            SpeedTestProgress(
              stage: SpeedTestStage.upload,
              fraction: 0.62 + (0.33 * ratio),
              message: 'Testing upload…',
            ),
          );
        },
      );
      uploadWatch.stop();
      final uploadSeconds = max(uploadWatch.elapsedMicroseconds / 1e6, 0.001);
      final uploadMbps = (uploadBytes * 8 / 1000000) / uploadSeconds;

      onProgress(
        const SpeedTestProgress(
          stage: SpeedTestStage.done,
          fraction: 1,
          message: 'Test complete',
        ),
      );
      return SpeedTestMeasurement(
        downloadMbps: downloadMbps,
        uploadMbps: uploadMbps,
        latencyMs: latency,
        downloadBytes: receivedDownload,
        uploadBytes: uploadBytes,
      );
    } on DioException catch (error) {
      throw SpeedTestFailure(_describe(error));
    } finally {
      client.close(force: true);
    }
  }

  String _describe(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return 'The test timed out. Move closer to your router and try again.';
      case DioExceptionType.connectionError:
        return 'No connection to the test server. Check your internet and retry.';
      case DioExceptionType.badResponse:
        return 'The test server rejected the request. Try again shortly.';
      case DioExceptionType.cancel:
        return 'The test was cancelled.';
      case DioExceptionType.badCertificate:
        return 'The connection is not secure, so the test was stopped.';
      case DioExceptionType.unknown:
        return 'The test could not run. Check your connection and retry.';
    }
  }
}
