import 'package:dio/dio.dart';

import '../../../core/update/app_update_models.dart';

class ContentPage {
  const ContentPage({
    required this.id,
    required this.slug,
    required this.title,
    required this.summary,
    required this.body,
    required this.category,
    required this.sortOrder,
    required this.published,
    required this.showInApp,
    required this.updatedAt,
  });

  final String id;
  final String slug;
  final String title;
  final String summary;
  final String body;
  final String category;
  final int sortOrder;
  final bool published;
  final bool showInApp;
  final DateTime? updatedAt;

  factory ContentPage.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    final updated = json['updated_at'];
    return ContentPage(
      id: text('id'),
      slug: text('slug'),
      title: text('title').isEmpty ? 'Ispilo' : text('title'),
      summary: text('summary'),
      body: text('body'),
      category: text('category').isEmpty ? 'legal' : text('category'),
      sortOrder: json['sort_order'] is num
          ? (json['sort_order'] as num).toInt()
          : 0,
      published: json['is_published'] != false,
      showInApp: json['show_in_app'] != false,
      updatedAt: updated is String ? DateTime.tryParse(updated) : null,
    );
  }
}

class AppRelease {
  const AppRelease({
    required this.id,
    required this.platform,
    required this.versionName,
    required this.versionCode,
    required this.description,
    required this.downloadUrl,
    required this.fileSizeBytes,
    required this.sha256,
    required this.forceUpdate,
    required this.status,
    required this.current,
    required this.publishedAt,
    required this.createdAt,
  });

  final String id;
  final String platform;
  final String versionName;
  final int versionCode;
  final String description;
  final String downloadUrl;
  final int fileSizeBytes;
  final String sha256;
  final bool forceUpdate;
  final String status;
  final bool current;
  final DateTime? publishedAt;
  final DateTime? createdAt;

  factory AppRelease.fromJson(Map<String, dynamic> json) {
    String text(String key) =>
        json[key] is String ? (json[key] as String).trim() : '';
    int number(String key) => json[key] is num ? (json[key] as num).toInt() : 0;
    final published = json['published_at'];
    final created = json['created_at'];
    return AppRelease(
      id: text('id'),
      platform: text('platform').isEmpty ? 'android' : text('platform'),
      versionName: text('version_name'),
      versionCode: number('version_code'),
      description: text('update_description'),
      downloadUrl: text('download_url'),
      fileSizeBytes: number('file_size_bytes'),
      sha256: text('sha256'),
      forceUpdate: json['force_update'] == true,
      status: text('status'),
      current: json['is_current'] == true,
      publishedAt: published is String ? DateTime.tryParse(published) : null,
      createdAt: created is String ? DateTime.tryParse(created) : null,
    );
  }

  String get sizeLabel {
    if (fileSizeBytes <= 0) return '';
    final mb = fileSizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(mb >= 10 ? 0 : 1)} MB';
  }
}

class AppReleaseStatus {
  const AppReleaseStatus({
    required this.platform,
    required this.localVersionCode,
    required this.updateAvailable,
    required this.updateRequired,
    required this.release,
  });

  final String platform;
  final int localVersionCode;
  final bool updateAvailable;
  final bool updateRequired;
  final AppRelease? release;

  factory AppReleaseStatus.fromJson(Map<String, dynamic> json) {
    final raw = json['release'];
    return AppReleaseStatus(
      platform: json['platform'] is String ? json['platform'] as String : '',
      localVersionCode: json['local_version_code'] is num
          ? (json['local_version_code'] as num).toInt()
          : 0,
      updateAvailable: json['update_available'] == true,
      updateRequired: json['update_required'] == true,
      release: raw is Map
          ? AppRelease.fromJson(Map<String, dynamic>.from(raw))
          : null,
    );
  }
}

class ContentFailure implements Exception {
  const ContentFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class ContentRepository {
  ContentRepository(this._dio);

  final Dio _dio;

  Future<List<ContentPage>> loadPages() async {
    try {
      final response = await _dio.get<Object?>('/content/pages');
      final data = _data(response.data);
      if (data is! List) throw const ContentFailure('Content is unavailable.');
      return data
          .whereType<Map>()
          .map((item) => ContentPage.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false);
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<ContentPage> loadPage(String slug) async {
    try {
      final response = await _dio.get<Object?>(
        '/content/pages/${Uri.encodeComponent(slug)}',
      );
      final data = _data(response.data);
      if (data is! Map) throw const ContentFailure('Page is unavailable.');
      return ContentPage.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<AppReleaseStatus> checkRelease({
    required String platform,
    required int versionCode,
  }) async {
    try {
      final response = await _dio.get<Object?>(
        '/app/release',
        queryParameters: {'platform': platform, 'version_code': versionCode},
      );
      final data = _data(response.data);
      if (data is! Map) throw const ContentFailure('Version check failed.');
      return AppReleaseStatus.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<AppRelease>> loadReleases({String platform = 'android'}) async {
    try {
      final response = await _dio.get<Object?>(
        '/app/releases',
        queryParameters: {'platform': platform, 'limit': 10},
      );
      final data = _data(response.data);
      if (data is! List) {
        throw const ContentFailure('Releases are unavailable.');
      }
      return data
          .whereType<Map>()
          .map((item) => AppRelease.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false);
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<ContentPage>> adminListPages() async {
    try {
      final response = await _dio.get<Object?>('/admin/content/pages');
      final data = _data(response.data);
      if (data is! List) throw const ContentFailure('Pages are unavailable.');
      return data
          .whereType<Map>()
          .map((item) => ContentPage.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false);
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> savePage({
    String? id,
    required String slug,
    required String title,
    required String summary,
    required String body,
    required String category,
    required int sortOrder,
    required bool published,
    required bool showInApp,
  }) async {
    final payload = {
      'slug': slug.trim(),
      'title': title.trim(),
      'summary': summary.trim(),
      'body': body.trim(),
      'category': category,
      'sort_order': sortOrder,
      'is_published': published,
      'show_in_app': showInApp,
    };
    try {
      if (id == null || id.isEmpty) {
        await _dio.post<Object?>('/admin/content/pages', data: payload);
      } else {
        await _dio.put<Object?>(
          '/admin/content/pages/${Uri.encodeComponent(id)}',
          data: payload,
        );
      }
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> deletePage(String id) async {
    try {
      await _dio.delete<Object?>(
        '/admin/content/pages/${Uri.encodeComponent(id)}',
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<List<AppRelease>> adminListReleases() async {
    try {
      final response = await _dio.get<Object?>('/admin/app-releases');
      final data = _data(response.data);
      if (data is! List) {
        throw const ContentFailure('Releases are unavailable.');
      }
      return data
          .whereType<Map>()
          .map((item) => AppRelease.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false);
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<AppRelease> adminCreateRelease({
    required String platform,
    required String versionName,
    required int versionCode,
    required String description,
    required bool forceUpdate,
    required bool publish,
    PickedReleaseFile? releaseFile,
    String? filePath,
    String? downloadUrl,
  }) async {
    try {
      final fields = <String, Object?>{
        'platform': platform,
        'version_name': versionName.trim(),
        'version_code': '$versionCode',
        'update_description': description.trim(),
        'force_update': publishBool(forceUpdate),
        'publish': publishBool(publish),
      };
      if (releaseFile != null &&
          releaseFile.bytes != null &&
          releaseFile.bytes!.isNotEmpty) {
        fields['file'] = MultipartFile.fromBytes(
          releaseFile.bytes!,
          filename: releaseFile.name,
        );
      } else if (releaseFile?.path != null && releaseFile!.path!.isNotEmpty) {
        fields['file'] = await MultipartFile.fromFile(
          releaseFile.path!,
          filename: releaseFile.name,
        );
      } else if (filePath != null && filePath.isNotEmpty) {
        fields['file'] = await MultipartFile.fromFile(
          filePath,
          filename: filePath.split(RegExp(r'[\\/]')).last,
        );
      } else {
        fields['download_url'] = (downloadUrl ?? '').trim();
      }
      final response = await _dio.post<Object?>(
        '/admin/app-releases',
        data: FormData.fromMap(fields),
        options: Options(
          sendTimeout: const Duration(minutes: 10),
          receiveTimeout: const Duration(minutes: 10),
        ),
      );
      final data = _data(response.data);
      if (data is! Map) throw const ContentFailure('Release was not saved.');
      return AppRelease.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> adminPublishRelease(String id) async {
    try {
      await _dio.post<Object?>(
        '/admin/app-releases/${Uri.encodeComponent(id)}/publish',
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<AppRelease> adminUpdateRelease({
    required String id,
    required String description,
    required bool forceUpdate,
  }) async {
    try {
      final response = await _dio.put<Object?>(
        '/admin/app-releases/${Uri.encodeComponent(id)}',
        data: {
          'update_description': description.trim(),
          'force_update': forceUpdate,
        },
      );
      final data = _data(response.data);
      if (data is! Map) throw const ContentFailure('Release was not updated.');
      return AppRelease.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  Future<void> adminArchiveRelease(String id) async {
    try {
      await _dio.post<Object?>(
        '/admin/app-releases/${Uri.encodeComponent(id)}/archive',
      );
    } on DioException catch (error) {
      throw _failure(error);
    }
  }

  static String publishBool(bool value) => value ? 'true' : 'false';

  dynamic _data(Object? body) => body is Map ? body['data'] : null;

  ContentFailure _failure(DioException error) {
    final data = error.response?.data;
    final message = data is Map && data['message'] is String
        ? (data['message'] as String).trim()
        : '';
    if (message.isNotEmpty) return ContentFailure(message);
    if (error.response?.statusCode == 401) {
      return const ContentFailure('Sign in again to continue.');
    }
    return const ContentFailure(
      'We could not reach Ispilo. Check your connection and try again.',
    );
  }
}
