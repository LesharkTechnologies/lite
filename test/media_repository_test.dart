import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ispilo_lite/features/media/media_repository.dart';

class _ApiAdapter implements HttpClientAdapter {
  RequestOptions? request;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    final payload = options.path.endsWith('/media/finalize')
        ? {
            'success': true,
            'data': {
              'state': 'uploaded',
              'upload_id': '00000000-0000-4000-8000-000000000001',
            },
          }
        : {
            'success': true,
            'data': {
              'method': 'PUT',
              'upload_id': '00000000-0000-4000-8000-000000000001',
              'object_key': 'ispilolite/profiles/user/key.jpg',
              'upload_url': 'https://account.r2.cloudflarestorage.com/bucket/key?X-Amz-Signature=test',
              'public_url':
                  'https://media.ispilo.co.ke/ispilolite/profiles/user/key.jpg',
              'headers': {'Content-Type': 'image/jpeg'},
            },
          };
    return ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _R2Adapter implements HttpClientAdapter {
  RequestOptions? request;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    return ResponseBody.fromString('', 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'Flutter uploads directly to R2 and returns only the delivery URL',
    () async {
      final apiAdapter = _ApiAdapter();
      final r2Adapter = _R2Adapter();
      final api = Dio(BaseOptions(baseUrl: 'https://lite.ispilo.co.ke/api/v1'))
        ..httpClientAdapter = apiAdapter;
      final direct = Dio()..httpClientAdapter = r2Adapter;
      final repository = MediaRepository(api, direct: direct);
      final file = XFile.fromData(
        Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0]),
        name: 'avatar.jpg',
        mimeType: 'image/jpeg',
      );

      final url = await repository.upload(file, MediaKind.profile);

      expect(
        url,
        'https://media.ispilo.co.ke/ispilolite/profiles/user/key.jpg',
      );
      expect(apiAdapter.request?.path, '/media/finalize');
      expect(
        apiAdapter.request?.data,
        containsPair('upload_id', '00000000-0000-4000-8000-000000000001'),
      );
      expect(r2Adapter.request?.method, 'PUT');
      expect(r2Adapter.request?.uri.host, 'account.r2.cloudflarestorage.com');
      expect(r2Adapter.request?.headers.containsKey('Authorization'), isFalse);
      expect(r2Adapter.request?.headers['Content-Type'], 'image/jpeg');
    },
  );
}
