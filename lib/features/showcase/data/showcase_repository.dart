import 'package:dio/dio.dart';
import 'showcase_post_model.dart';

class ShowcaseFailure implements Exception {
  const ShowcaseFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

class ShowcaseRepository {
  ShowcaseRepository(this._dio);

  final Dio _dio;

  Future<List<ShowcasePost>> getPostsForUser(String userId) async {
    try {
      final response = await _dio.get<Object?>('/posts/user/$userId');
      final data = response.data;
      if (data is Map) {
        final innerData = data['data'];
        if (innerData is Map && innerData['posts'] is List) {
          return (innerData['posts'] as List)
              .whereType<Map>()
              .map((item) => ShowcasePost.fromJson(Map<String, dynamic>.from(item)))
              .toList(growable: false);
        }
      }
      return const [];
    } on DioException catch (e) {
      final msg = _extractErrorMessage(e) ?? 'Failed to load showcase posts.';
      throw ShowcaseFailure(msg);
    }
  }

  Future<ShowcasePost> createPost({
    required String description,
    required List<String> mediaUrls,
    String? title,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        '/posts',
        data: {
          if (title != null && title.isNotEmpty) 'title': title,
          'description': description,
          'media_urls': mediaUrls,
        },
      );
      final data = response.data;
      if (data is Map && data['data'] is Map) {
        return ShowcasePost.fromJson(Map<String, dynamic>.from(data['data'] as Map));
      }
      throw const ShowcaseFailure('Invalid response from server.');
    } on DioException catch (e) {
      final msg = _extractErrorMessage(e) ?? 'Failed to create showcase post.';
      throw ShowcaseFailure(msg);
    }
  }

  Future<void> deletePost(String postId) async {
    try {
      await _dio.delete<Object?>('/posts/$postId');
    } on DioException catch (e) {
      final msg = _extractErrorMessage(e) ?? 'Failed to delete post.';
      throw ShowcaseFailure(msg);
    }
  }

  Future<({bool liked, int likeCount})> toggleLike(String postId) async {
    try {
      final response = await _dio.post<Object?>('/posts/$postId/like');
      final data = response.data;
      if (data is Map && data['data'] is Map) {
        final inner = data['data'] as Map;
        return (
          liked: inner['liked'] == true,
          likeCount: (inner['like_count'] as num?)?.toInt() ?? 0,
        );
      }
      throw const ShowcaseFailure('Invalid response from server.');
    } on DioException catch (e) {
      final msg = _extractErrorMessage(e) ?? 'Failed to update like.';
      throw ShowcaseFailure(msg);
    }
  }

  Future<List<PostComment>> getComments(String postId) async {
    try {
      final response = await _dio.get<Object?>('/posts/$postId/comments');
      final data = response.data;
      if (data is Map && data['data'] is Map && data['data']['comments'] is List) {
        return (data['data']['comments'] as List)
            .whereType<Map>()
            .map((item) => PostComment.fromJson(Map<String, dynamic>.from(item)))
            .toList(growable: false);
      }
      return const [];
    } on DioException catch (e) {
      final msg = _extractErrorMessage(e) ?? 'Failed to load comments.';
      throw ShowcaseFailure(msg);
    }
  }

  Future<PostComment> addComment(String postId, String content) async {
    try {
      final response = await _dio.post<Object?>(
        '/posts/$postId/comments',
        data: {'content': content},
      );
      final data = response.data;
      if (data is Map && data['data'] is Map) {
        return PostComment.fromJson(Map<String, dynamic>.from(data['data'] as Map));
      }
      throw const ShowcaseFailure('Invalid response from server.');
    } on DioException catch (e) {
      final msg = _extractErrorMessage(e) ?? 'Failed to post comment.';
      throw ShowcaseFailure(msg);
    }
  }

  Future<void> deleteComment(String commentId) async {
    try {
      await _dio.delete<Object?>('/posts/comments/$commentId');
    } on DioException catch (e) {
      final msg = _extractErrorMessage(e) ?? 'Failed to delete comment.';
      throw ShowcaseFailure(msg);
    }
  }

  String? _extractErrorMessage(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final error = data['error'];
      if (error is String && error.isNotEmpty) return error;
      final msg = data['message'];
      if (msg is String && msg.isNotEmpty) return msg;
    }
    return null;
  }
}
