class ShowcasePost {
  const ShowcasePost({
    required this.id,
    required this.userId,
    required this.authorRole,
    required this.authorName,
    this.authorUsername = '',
    required this.authorAvatar,
    required this.title,
    required this.description,
    required this.mediaUrls,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.likeCount,
    required this.commentCount,
    required this.hasLiked,
    this.comments = const [],
  });

  final String id;
  final String userId;
  final String authorRole;
  final String authorName;
  final String authorUsername;
  String get displayHandle => authorUsername.trim().isNotEmpty
      ? (authorUsername.startsWith('@') ? authorUsername : '@$authorUsername')
      : authorName;
  final String authorAvatar;
  final String title;
  final String description;
  final List<String> mediaUrls;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int likeCount;
  final int commentCount;
  final bool hasLiked;
  final List<PostComment> comments;

  ShowcasePost copyWith({
    String? id,
    String? userId,
    String? authorRole,
    String? authorName,
    String? authorUsername,
    String? authorAvatar,
    String? title,
    String? description,
    List<String>? mediaUrls,
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? likeCount,
    int? commentCount,
    bool? hasLiked,
    List<PostComment>? comments,
  }) {
    return ShowcasePost(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      authorRole: authorRole ?? this.authorRole,
      authorName: authorName ?? this.authorName,
      authorUsername: authorUsername ?? this.authorUsername,
      authorAvatar: authorAvatar ?? this.authorAvatar,
      title: title ?? this.title,
      description: description ?? this.description,
      mediaUrls: mediaUrls ?? this.mediaUrls,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      likeCount: likeCount ?? this.likeCount,
      commentCount: commentCount ?? this.commentCount,
      hasLiked: hasLiked ?? this.hasLiked,
      comments: comments ?? this.comments,
    );
  }

  factory ShowcasePost.fromJson(Map<String, dynamic> json) {
    final rawMedia = json['media_urls'];
    final mediaList = <String>[];
    if (rawMedia is List) {
      for (final item in rawMedia) {
        if (item is String && item.trim().isNotEmpty) {
          mediaList.add(item.trim());
        }
      }
    }

    final rawComments = json['comments'];
    final commentsList = <PostComment>[];
    if (rawComments is List) {
      for (final item in rawComments) {
        if (item is Map) {
          commentsList.add(
            PostComment.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    return ShowcasePost(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      authorRole: json['author_role']?.toString() ?? 'isp',
      authorName: json['author_name']?.toString() ?? 'Provider',
      authorUsername:
          json['author_username']?.toString() ??
          json['username']?.toString() ??
          '',
      authorAvatar: json['author_avatar']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      mediaUrls: mediaList,
      status: json['status']?.toString() ?? 'published',
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.now(),
      likeCount: (json['like_count'] as num?)?.toInt() ?? 0,
      commentCount: (json['comment_count'] as num?)?.toInt() ?? 0,
      hasLiked: json['has_liked'] == true,
      comments: commentsList,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'author_role': authorRole,
    'author_name': authorName,
    'author_username': authorUsername,
    'author_avatar': authorAvatar,
    'title': title,
    'description': description,
    'media_urls': mediaUrls,
    'status': status,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'like_count': likeCount,
    'comment_count': commentCount,
    'has_liked': hasLiked,
  };
}

class PostComment {
  const PostComment({
    required this.id,
    required this.postId,
    required this.userId,
    required this.authorName,
    this.authorUsername = '',
    required this.authorAvatar,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String postId;
  final String userId;
  final String authorName;
  final String authorUsername;
  String get displayHandle => authorUsername.trim().isNotEmpty
      ? (authorUsername.startsWith('@') ? authorUsername : '@$authorUsername')
      : authorName;
  final String authorAvatar;
  final String content;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory PostComment.fromJson(Map<String, dynamic> json) {
    return PostComment(
      id: json['id']?.toString() ?? '',
      postId: json['post_id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      authorName: json['author_name']?.toString() ?? 'User',
      authorUsername:
          json['author_username']?.toString() ??
          json['username']?.toString() ??
          '',
      authorAvatar: json['author_avatar']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'post_id': postId,
    'user_id': userId,
    'author_name': authorName,
    'author_username': authorUsername,
    'author_avatar': authorAvatar,
    'content': content,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };
}
