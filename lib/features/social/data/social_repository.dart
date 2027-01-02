import 'package:dio/dio.dart';

class FollowStats {
  const FollowStats({
    required this.followersCount,
    required this.followingCount,
    required this.isFollowing,
  });

  final int followersCount;
  final int followingCount;
  final bool isFollowing;

  factory FollowStats.fromJson(Map<String, dynamic> json) {
    return FollowStats(
      followersCount: _asInt(
        json['followers_count'] ?? json['followers'] ?? json['follower_count'],
      ),
      followingCount: _asInt(json['following_count'] ?? json['following']),
      isFollowing: json['is_following'] == true || json['following'] == true,
    );
  }
}

String _cleanHandle(Object? raw) {
  final s = raw?.toString().trim() ?? '';
  if (s.isEmpty) return '';
  return s.startsWith('@') ? s : '@$s';
}

String _firstNonEmpty(List<Object?> values, {String fallback = 'ISPilo user'}) {
  for (final v in values) {
    final s = v?.toString().trim() ?? '';
    if (s.isNotEmpty) return s;
  }
  return fallback;
}

class SocialUserSummary {
  const SocialUserSummary({
    required this.id,
    required this.name,
    this.username = '',
    required this.role,
    required this.avatarUrl,
    required this.subtitle,
  });

  final String id;
  final String name;
  final String username;
  final String role;
  final String? avatarUrl;
  final String subtitle;

  /// Prefers `@username` when provided, otherwise falls back to display name.
  String get displayHandle =>
      username.isNotEmpty ? _cleanHandle(username) : name;

  factory SocialUserSummary.fromJson(Map<String, dynamic> json) {
    final uname = _firstNonEmpty([
      json['username'],
      json['author_username'],
    ], fallback: '');
    final role = (json['role'] ?? '').toString();
    final handleOrName = role == 'isp'
        ? _firstNonEmpty([
            json['display_name'],
            json['name'],
            uname.isNotEmpty ? _cleanHandle(uname) : '',
          ], fallback: 'Member')
        : _firstNonEmpty([
            uname.isNotEmpty ? _cleanHandle(uname) : '',
            json['display_name'],
            json['name'],
          ], fallback: 'Member');
    return SocialUserSummary(
      id: (json['user_id'] ?? json['id'] ?? '').toString(),
      name: handleOrName,
      username: uname,
      role: role,
      avatarUrl: json['avatar_url']?.toString(),
      subtitle: (json['county'] ?? json['town'] ?? json['role'] ?? '')
          .toString(),
    );
  }
}

class FavoriteItem {
  const FavoriteItem({
    required this.id,
    required this.type,
    required this.targetId,
    required this.name,
    required this.subtitle,
  });

  final String id;
  final String type;
  final String targetId;
  final String name;
  final String subtitle;

  factory FavoriteItem.fromJson(Map<String, dynamic> json) {
    final targetId =
        (json['target_id'] ?? json['entity_id'] ?? json['id'] ?? '').toString();
    final type = (json['type'] ?? json['entity_type'] ?? 'isp').toString();
    return FavoriteItem(
      id: (json['id'] ?? targetId).toString(),
      type: type,
      targetId: targetId,
      name: (json['name'] ?? json['display_name'] ?? json['title'] ?? targetId)
          .toString(),
      subtitle: (json['county'] ?? json['town'] ?? type).toString(),
    );
  }
}

class ReviewItem {
  const ReviewItem({
    required this.id,
    required this.authorId,
    required this.authorName,
    this.authorUsername = '',
    required this.rating,
    required this.comment,
    required this.createdAt,
  });

  final String id;
  final String authorId;
  final String authorName;
  final String authorUsername;
  String get displayHandle =>
      authorUsername.isNotEmpty ? _cleanHandle(authorUsername) : authorName;
  final double rating;
  final String comment;
  final String createdAt;

  factory ReviewItem.fromJson(Map<String, dynamic> json) {
    final rawRating = json['rating'];
    final rating = rawRating is num
        ? rawRating.toDouble()
        : double.tryParse(rawRating?.toString() ?? '') ?? 5.0;
    return ReviewItem(
      id: (json['id'] ?? '').toString(),
      authorId:
          (json['customer_id'] ?? json['user_id'] ?? json['author_id'] ?? '')
              .toString(),
      authorName:
          (json['customer_name'] ??
                  json['author_name'] ??
                  json['user_name'] ??
                  'Customer')
              .toString(),
      authorUsername: (json['author_username'] ?? json['username'] ?? '')
          .toString(),
      rating: rating,
      comment: (json['comment'] ?? json['review'] ?? json['body'] ?? '')
          .toString(),
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }
}

class ReferralSummary {
  const ReferralSummary({
    required this.code,
    required this.referredCount,
    required this.completedCount,
    required this.rewardPoints,
  });

  final String code;
  final int referredCount;
  final int completedCount;
  final num rewardPoints;

  factory ReferralSummary.fromJson(Map<String, dynamic> json) {
    final pts = json['reward_points'] ?? json['credits'] ?? json['points'] ?? 0;
    return ReferralSummary(
      code: (json['referral_code'] ?? json['code'] ?? '').toString(),
      referredCount: _asInt(json['referred_count'] ?? json['total_referred']),
      completedCount: _asInt(
        json['completed_count'] ?? json['qualified_count'],
      ),
      rewardPoints: pts is num ? pts : num.tryParse(pts.toString()) ?? 0,
    );
  }
}

class SocialRepository {
  SocialRepository(this._dio);

  final Dio _dio;

  /// Only media assets are cached locally; feed JSON always fetches live data.
  Future<SocialFeedPage?> cachedFeed({String tab = 'for_you'}) async => null;

  Future<SocialFeedPage> feed({
    String tab = 'for_you',
    String? cursor,
    String? tag,
  }) async {
    final isFirstPage = cursor == null || cursor.isEmpty;
    final cleanTag = tag?.replaceFirst('#', '').trim() ?? '';
    final res = await _dio.get<Object?>(
      '/social/feed',
      queryParameters: {
        'tab': tab,
        if (!isFirstPage) 'cursor': cursor,
        if (cleanTag.isNotEmpty) 'tag': cleanTag,
      },
    );
    final data = _unwrapMap(res.data);
    final rawItems = data['items'];
    return SocialFeedPage(
      items: rawItems is List
          ? rawItems
                .whereType<Map>()
                .map((e) => SocialPost.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : const [],
      nextCursor: (data['next_cursor'] ?? '').toString(),
    );
  }

  Future<List<SocialPost>> mySavedPosts() async {
    final page = await feed(tab: 'saved');
    return page.items;
  }

  Future<SocialPost> createPost({
    required String body,
    required String replyPolicy,
    required List<SocialMedia> media,
  }) async {
    final res = await _dio.post<Object?>(
      '/social/posts',
      data: {
        'body': body,
        'reply_policy': replyPolicy,
        'media': media.map((e) => e.toJson()).toList(),
      },
    );
    return SocialPost.fromJson(_unwrapMap(res.data));
  }

  Future<Map<String, dynamic>> togglePostLike(String postId) async {
    final res = await _dio.post<Object?>('/social/posts/$postId/like');
    return _unwrapMap(res.data);
  }

  Future<void> togglePostSave(String postId) async {
    await _dio.post<Object?>('/social/posts/$postId/save');
  }

  Future<SocialPost> updatePost({
    required String postId,
    String? body,
    String? replyPolicy,
  }) async {
    final res = await _dio.patch<Object?>(
      '/social/posts/${Uri.encodeComponent(postId)}',
      data: {
        if (body != null) 'body': body.trim(),
        if (replyPolicy != null) 'reply_policy': replyPolicy.trim(),
      },
    );
    return SocialPost.fromJson(_unwrapMap(res.data));
  }

  Future<void> deletePost(String postId) async {
    await _dio.delete<Object?>(
      '/social/posts/${Uri.encodeComponent(postId)}',
    );
  }

  Future<void> deleteComment(String commentId) async {
    await _dio.delete<Object?>(
      '/social/comments/${Uri.encodeComponent(commentId)}',
    );
  }

  Future<void> reportPost(String postId, String reason) async {
    await _dio.post<Object?>(
      '/social/posts/$postId/report',
      data: {'reason': reason},
    );
  }

  Future<void> reportComment(String commentId, String reason) async {
    await _dio.post<Object?>(
      '/social/comments/$commentId/report',
      data: {'reason': reason},
    );
  }

  Future<void> reportUser(String userId, String reason) async {
    await _dio.post<Object?>(
      '/social/users/$userId/report',
      data: {'reason': reason},
    );
  }

  Future<void> reportChatMessage(String messageId, String reason) async {
    await _dio.post<Object?>(
      '/social/messages/$messageId/report',
      data: {'reason': reason},
    );
  }

  Future<void> hidePost(String postId) async {
    await _dio.post<Object?>('/social/posts/$postId/hide');
  }

  Future<void> blockUser(String userId) async {
    await _dio.post<Object?>('/social/users/$userId/block');
  }

  Future<void> unblockUser(String userId) async {
    await _dio.delete<Object?>('/social/users/$userId/block');
  }

  Future<void> addPostComment(
    String postId,
    String body, {
    String? parentId,
  }) async {
    await _dio.post<Object?>(
      '/social/posts/$postId/comments',
      data: {
        'body': body,
        if (parentId != null && parentId.isNotEmpty) 'parent_id': parentId,
      },
    );
  }

  Future<List<SocialComment>> postComments(String postId) async {
    final res = await _dio.get<Object?>('/social/posts/$postId/comments');
    return _unwrapList(res.data).map(SocialComment.fromJson).toList();
  }

  Future<Map<String, dynamic>> toggleCommentLike(String commentId) async {
    final res = await _dio.post<Object?>('/social/comments/$commentId/like');
    return _unwrapMap(res.data);
  }

  Future<Map<String, dynamic>> openSocialConversation(
    String recipientId,
  ) async {
    final res = await _dio.post<Object?>(
      '/social/conversations',
      data: {'recipient_id': recipientId},
    );
    return _unwrapMap(res.data);
  }

  Future<List<Map<String, dynamic>>> socialMessages(
    String conversationId,
  ) async {
    final res = await _dio.get<Object?>(
      '/social/conversations/$conversationId/messages',
    );
    return _unwrapList(res.data);
  }

  Future<Map<String, dynamic>> sendSocialMessage(
    String conversationId,
    String body, {
    List<String> attachmentUrls = const [],
    String? replyToId,
    Map<String, String>? sharedCard,
    String? clientMessageId,
    bool viewOnce = false,
    int ttlSeconds = 0,
  }) async {
    final res = await _dio.post<Object?>(
      '/social/conversations/$conversationId/messages',
      data: {
        'body': body,
        if (attachmentUrls.isNotEmpty) 'attachment_urls': attachmentUrls,
        if (replyToId != null && replyToId.isNotEmpty) 'reply_to_id': replyToId,
        if (sharedCard != null && sharedCard.isNotEmpty)
          'shared_card': sharedCard,
        if (clientMessageId != null && clientMessageId.isNotEmpty)
          'client_message_id': clientMessageId,
        if (viewOnce) 'view_once': true,
        if (ttlSeconds > 0) 'ttl_seconds': ttlSeconds,
      },
    );
    return _unwrapMap(res.data);
  }

  Future<void> setSocialPinned(String conversationId, bool pinned) async {
    await _dio.put<Object?>(
      '/social/conversations/${Uri.encodeComponent(conversationId)}/pin',
      data: {'pinned': pinned},
    );
  }

  Future<void> setSocialMuted(String conversationId, bool muted) async {
    await _dio.put<Object?>(
      '/social/conversations/${Uri.encodeComponent(conversationId)}/mute',
      data: {'muted': muted},
    );
  }

  Future<void> toggleSocialReaction(
    String messageId,
    String emoji,
    bool currentlyMine,
  ) async {
    final encoded = Uri.encodeComponent(messageId);
    if (currentlyMine) {
      await _dio.delete<Object?>(
        '/social/messages/$encoded/reactions',
        queryParameters: {'emoji': emoji},
      );
    } else {
      await _dio.post<Object?>(
        '/social/messages/$encoded/reactions',
        data: {'emoji': emoji},
      );
    }
  }

  Future<List<Map<String, dynamic>>> listSocialReactions(
    String messageId,
  ) async {
    final res = await _dio.get<Object?>(
      '/social/messages/${Uri.encodeComponent(messageId)}/reactions',
    );
    final raw = res.data;
    final list = raw is Map && raw['data'] is List
        ? raw['data'] as List
        : const [];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }

  Future<void> clearSocialConversation(String conversationId) async {
    await _dio.delete<Object?>(
      '/social/conversations/${Uri.encodeComponent(conversationId)}',
    );
  }

  Future<void> pinSocialMessage(String conversationId, String messageId) async {
    await _dio.put<Object?>(
      '/social/conversations/${Uri.encodeComponent(conversationId)}/pin-message',
      data: {'message_id': messageId},
    );
  }

  Future<void> reactSocialMessage(String messageId, String emoji) async {
    await _dio.post<Object?>(
      '/social/messages/${Uri.encodeComponent(messageId)}/react',
      data: {'emoji': emoji},
    );
  }

  Future<void> editSocialMessage(String messageId, String body) async {
    await _dio.patch<Object?>(
      '/social/messages/${Uri.encodeComponent(messageId)}',
      data: {'body': body},
    );
  }

  Future<void> deleteSocialMessage(
    String messageId, {
    bool forMe = false,
  }) async {
    await _dio.delete<Object?>(
      '/social/messages/${Uri.encodeComponent(messageId)}',
      queryParameters: forMe ? {'scope': 'me'} : null,
    );
  }

  Future<void> setSocialArchived(String conversationId, bool archived) async {
    await _dio.put<Object?>(
      '/social/conversations/${Uri.encodeComponent(conversationId)}/archive',
      data: {'archived': archived},
    );
  }

  Future<List<Map<String, dynamic>>> archivedSocialConversations() async {
    final res = await _dio.get<Object?>('/social/conversations/archived');
    return _unwrapList(res.data);
  }

  Future<Map<String, dynamic>> getChatAutoReply() async {
    final res = await _dio.get<Object?>('/social/chat/auto-reply');
    return _unwrapMap(res.data);
  }

  Future<void> setChatAutoReply({
    required bool enabled,
    required String message,
  }) async {
    await _dio.put<Object?>(
      '/social/chat/auto-reply',
      data: {'enabled': enabled, 'message': message.trim()},
    );
  }

  Future<Map<String, dynamic>> backupSocialChats() async {
    final res = await _dio.get<Object?>('/social/chat/backup');
    return _unwrapMap(res.data);
  }

  Future<void> triggerChatSync() async {
    await _dio.post<Object?>('/social/chat/sync');
  }

  Future<List<Map<String, dynamic>>> listBroadcastChannels() async {
    final res = await _dio.get<Object?>('/social/channels');
    return _unwrapList(res.data);
  }

  Future<Map<String, dynamic>> createBroadcastChannel({
    required String name,
    String description = '',
    String category = 'general',
  }) async {
    final res = await _dio.post<Object?>(
      '/social/channels',
      data: {
        'name': name.trim(),
        'description': description.trim(),
        'category': category.trim(),
      },
    );
    return _unwrapMap(res.data);
  }

  Future<void> followBroadcastChannel(String channelId) async {
    await _dio.post<Object?>(
      '/social/channels/${Uri.encodeComponent(channelId)}/follow',
    );
  }

  Future<void> unfollowBroadcastChannel(String channelId) async {
    await _dio.delete<Object?>(
      '/social/channels/${Uri.encodeComponent(channelId)}/follow',
    );
  }

  Future<List<Map<String, dynamic>>> broadcastChannelMessages(
    String channelId,
  ) async {
    final res = await _dio.get<Object?>(
      '/social/channels/${Uri.encodeComponent(channelId)}/messages',
    );
    return _unwrapList(res.data);
  }

  Future<Map<String, dynamic>> postBroadcastMessage(
    String channelId,
    String body,
  ) async {
    final res = await _dio.post<Object?>(
      '/social/channels/${Uri.encodeComponent(channelId)}/messages',
      data: {'body': body.trim()},
    );
    return _unwrapMap(res.data);
  }

  Future<void> setSocialDisappearing(
    String conversationId,
    int ttlSeconds,
  ) async {
    await _dio.put<Object?>(
      '/social/conversations/${Uri.encodeComponent(conversationId)}/disappearing',
      data: {'ttl_seconds': ttlSeconds},
    );
  }

  Future<List<String>> openViewOnceMedia(String messageId) async {
    final res = await _dio.post<Object?>(
      '/social/messages/${Uri.encodeComponent(messageId)}/view-once',
    );
    final map = _unwrapMap(res.data);
    final raw = map['attachment_urls'];
    if (raw is List) {
      return raw.map((e) => e.toString()).where((s) => s.isNotEmpty).toList();
    }
    return const [];
  }

  /// Forwards an existing Social Chat or Job Chat message (reusing attachment
  /// URLs with zero re-upload) into 1..10 direct/self chats and/or job chats.
  Future<int> forwardChatMessage({
    required String sourceType,
    required String sourceMessageId,
    List<String> recipientUserIds = const [],
    List<String> targetJobIds = const [],
    bool hideOriginIfSelf = true,
    String comment = '',
  }) async {
    final res = await _dio.post<Object?>(
      '/chat/forward',
      data: {
        'source_type': sourceType,
        'source_message_id': sourceMessageId,
        if (recipientUserIds.isNotEmpty)
          'recipient_user_ids': recipientUserIds,
        if (targetJobIds.isNotEmpty) 'target_job_ids': targetJobIds,
        'hide_origin_if_self': hideOriginIfSelf,
        if (comment.trim().isNotEmpty) 'comment': comment.trim(),
      },
    );
    final map = _unwrapMap(res.data);
    return _asInt(map['forwarded_count']);
  }

  Future<void> acceptSocialConversation(String conversationId) async {
    await _dio.post<Object?>('/social/conversations/$conversationId/accept');
  }

  Future<void> declineSocialConversation(String conversationId) async {
    await _dio.post<Object?>('/social/conversations/$conversationId/decline');
  }

  Future<void> markSocialConversationRead(String conversationId) async {
    await _dio.post<Object?>('/social/conversations/$conversationId/read');
  }

  Future<List<SocialDirectoryUser>> searchUsers(String query) async {
    final res = await _dio.get<Object?>(
      '/chat/users/search',
      queryParameters: {'q': query},
    );
    return _unwrapList(res.data).map(SocialDirectoryUser.fromJson).toList();
  }

  Future<FollowStats> followStats(String userId) async {
    final res = await _dio.get<Object?>('/users/$userId/follow-stats');
    return FollowStats.fromJson(_unwrapMap(res.data));
  }

  Future<FollowStats> myFollowStats() async {
    final res = await _dio.get<Object?>('/my/follow-stats');
    return FollowStats.fromJson(_unwrapMap(res.data));
  }

  Future<void> follow(String userId) async {
    await _dio.post<Object?>('/users/$userId/follow');
  }

  Future<void> unfollow(String userId) async {
    await _dio.delete<Object?>('/users/$userId/follow');
  }

  Future<List<SocialUserSummary>> myFollowers() async {
    final res = await _dio.get<Object?>('/my/followers');
    return _unwrapList(res.data).map(SocialUserSummary.fromJson).toList();
  }

  Future<List<SocialUserSummary>> myFollowing() async {
    final res = await _dio.get<Object?>('/my/following');
    return _unwrapList(res.data).map(SocialUserSummary.fromJson).toList();
  }

  Future<List<FavoriteItem>> myFavorites({String? type}) async {
    final res = await _dio.get<Object?>(
      '/my/favorites',
      queryParameters: {if (type != null && type.isNotEmpty) 'type': type},
    );
    return _unwrapList(res.data).map(FavoriteItem.fromJson).toList();
  }

  Future<void> addFavorite(String type, String id) async {
    await _dio.post<Object?>('/favorites/$type/$id');
  }

  Future<void> removeFavorite(String type, String id) async {
    await _dio.delete<Object?>('/favorites/$type/$id');
  }

  Future<void> react(String type, String id, String reaction) async {
    await _dio.post<Object?>(
      '/reactions/$type/$id',
      data: {'reaction': reaction},
    );
  }

  Future<void> unreact(String type, String id) async {
    await _dio.delete<Object?>('/reactions/$type/$id');
  }

  Future<Map<String, dynamic>> getReactions(String type, String id) async {
    final res = await _dio.get<Object?>('/reactions/$type/$id');
    return _unwrapMap(res.data);
  }

  Future<List<ReviewItem>> ispReviews(String ispId) async {
    final res = await _dio.get<Object?>('/isps/$ispId/reviews');
    return _unwrapList(res.data).map(ReviewItem.fromJson).toList();
  }

  Future<void> createIspReview({
    required String ispId,
    required int rating,
    required String comment,
  }) async {
    await _dio.post<Object?>(
      '/isps/$ispId/reviews',
      data: {'rating': rating, 'comment': comment},
    );
  }

  Future<List<ReviewItem>> technicianReviews(String techId) async {
    final res = await _dio.get<Object?>('/technicians/$techId/reviews');
    return _unwrapList(res.data).map(ReviewItem.fromJson).toList();
  }

  Future<void> createTechnicianReview({
    required String techId,
    required int rating,
    required String comment,
  }) async {
    await _dio.post<Object?>(
      '/technicians/$techId/reviews',
      data: {'rating': rating, 'comment': comment},
    );
  }

  Future<void> deleteReview(String reviewId) async {
    await _dio.delete<Object?>('/reviews/$reviewId');
  }

  Future<void> reportReview(String reviewId, String reason) async {
    await _dio.post<Object?>(
      '/reviews/$reviewId/report',
      data: {'reason': reason},
    );
  }

  Future<ReferralSummary> myReferrals() async {
    final res = await _dio.get<Object?>('/my/referrals');
    return ReferralSummary.fromJson(_unwrapMap(res.data));
  }

  Future<void> registerDevice({
    required String platform,
    required String token,
  }) async {
    await _dio.post<Object?>(
      '/my/devices',
      data: {'platform': platform, 'token': token},
    );
  }

  Future<void> removeDevice(String token) async {
    await _dio.delete<Object?>('/my/devices/${Uri.encodeComponent(token)}');
  }

  Future<String> myPublicProfileUrl() async {
    final res = await _dio.get<Object?>('/my/public-profile');
    final map = _unwrapMap(res.data);
    return (map['url'] ?? map['share_url'] ?? map['slug'] ?? '').toString();
  }
}

class SocialFeedPage {
  const SocialFeedPage({required this.items, required this.nextCursor});
  final List<SocialPost> items;
  final String nextCursor;
}

class SocialPost {
  const SocialPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    this.authorUsername = '',
    required this.authorAvatar,
    required this.authorRole,
    required this.authorProfileId,
    required this.body,
    required this.replyPolicy,
    required this.media,
    required this.createdAt,
    required this.likeCount,
    required this.commentCount,
    required this.liked,
    this.saved = false,
  });

  final String id;
  final String authorId;
  final String authorName;
  final String authorUsername;
  final String authorAvatar;
  final String authorRole;
  final String authorProfileId;
  final String body;
  final String replyPolicy;
  final List<SocialMedia> media;
  final DateTime? createdAt;
  final int likeCount;
  final int commentCount;
  final bool liked;
  final bool saved;

  /// Shows `@username` when available, otherwise falls back to author name.
  String get displayHandle =>
      authorUsername.isNotEmpty ? _cleanHandle(authorUsername) : authorName;

  factory SocialPost.fromJson(Map<String, dynamic> json) {
    final uname = _firstNonEmpty([
      json['author_username'],
      json['username'],
    ], fallback: '');
    final name = _firstNonEmpty([
      json['author_name'],
      json['display_name'],
      json['name'],
      uname,
    ], fallback: 'ISPilo user');
    return SocialPost(
      id: '${json['id'] ?? ''}',
      authorId: '${json['author_id'] ?? ''}',
      authorName: name,
      authorUsername: uname,
      authorAvatar: '${json['author_avatar'] ?? ''}',
      authorRole: '${json['author_role'] ?? ''}',
      authorProfileId: '${json['author_profile_id'] ?? ''}',
      body: '${json['body'] ?? ''}',
      replyPolicy: '${json['reply_policy'] ?? 'everyone'}',
      media: (json['media'] is List)
          ? (json['media'] as List)
                .whereType<Map>()
                .map((e) => SocialMedia.fromJson(Map<String, dynamic>.from(e)))
                .toList()
          : const [],
      createdAt: DateTime.tryParse('${json['created_at'] ?? ''}')?.toLocal(),
      likeCount: _asInt(json['like_count']),
      commentCount: _asInt(json['comment_count']),
      liked: json['liked'] == true,
      saved: json['saved'] == true,
    );
  }
}

class SocialMedia {
  const SocialMedia({
    required this.url,
    required this.type,
    this.thumbnailUrl,
    this.durationMs = 0,
    this.width = 0,
    this.height = 0,
  });
  final String url;
  final String type;
  final String? thumbnailUrl;
  final int durationMs;
  final int width;
  final int height;

  factory SocialMedia.fromJson(Map<String, dynamic> json) => SocialMedia(
    url: '${json['url'] ?? ''}',
    type: '${json['type'] ?? ''}',
    thumbnailUrl: json['thumbnail_url']?.toString(),
    durationMs: _asInt(json['duration_ms']),
    width: _asInt(json['width']),
    height: _asInt(json['height']),
  );

  Map<String, dynamic> toJson() => {
    'url': url,
    'type': type,
    if (thumbnailUrl != null && thumbnailUrl!.isNotEmpty)
      'thumbnail_url': thumbnailUrl,
    if (durationMs > 0) 'duration_ms': durationMs,
    if (width > 0) 'width': width,
    if (height > 0) 'height': height,
  };
  bool get isVideo => type.startsWith('video/');
}

class SocialComment {
  const SocialComment({
    required this.id,
    required this.parentId,
    required this.authorId,
    required this.authorName,
    this.authorUsername = '',
    required this.body,
    required this.createdAt,
    required this.likeCount,
    required this.liked,
  });
  final String id;
  final String parentId;
  final String authorId;
  final String authorName;
  final String authorUsername;
  final String body;
  final DateTime? createdAt;
  final int likeCount;
  final bool liked;

  String get displayHandle =>
      authorUsername.isNotEmpty ? _cleanHandle(authorUsername) : authorName;

  SocialComment copyWith({int? likeCount, bool? liked}) => SocialComment(
    id: id,
    parentId: parentId,
    authorId: authorId,
    authorName: authorName,
    authorUsername: authorUsername,
    body: body,
    createdAt: createdAt,
    likeCount: likeCount ?? this.likeCount,
    liked: liked ?? this.liked,
  );

  factory SocialComment.fromJson(Map<String, dynamic> json) {
    final uname = _firstNonEmpty([
      json['author_username'],
      json['username'],
    ], fallback: '');
    final name = _firstNonEmpty([
      json['author_name'],
      json['display_name'],
      json['name'],
      uname,
    ], fallback: 'ISPilo user');
    return SocialComment(
      id: '${json['id'] ?? ''}',
      parentId: '${json['parent_id'] ?? ''}',
      authorId: '${json['author_id'] ?? ''}',
      authorName: name,
      authorUsername: uname,
      body: '${json['body'] ?? ''}',
      createdAt: DateTime.tryParse('${json['created_at'] ?? ''}')?.toLocal(),
      likeCount: _asInt(json['like_count']),
      liked: json['liked'] == true,
    );
  }
}

class SocialDirectoryUser {
  const SocialDirectoryUser({
    required this.id,
    required this.name,
    this.username = '',
    required this.avatarUrl,
    required this.role,
    required this.technicianId,
    this.isSelf = false,
  });
  final String id;
  final String name;
  final String username;
  final String avatarUrl;
  final String role;
  final String technicianId;
  final bool isSelf;

  String get displayHandle =>
      username.isNotEmpty ? _cleanHandle(username) : name;

  String get displayTitle => isSelf ? 'You ($displayHandle)' : displayHandle;

  factory SocialDirectoryUser.fromJson(Map<String, dynamic> json) {
    final uname = _firstNonEmpty([json['username']], fallback: '');
    final role = '${json['role'] ?? ''}';
    final handleOrName = role == 'isp'
        ? _firstNonEmpty([
            json['display_name'],
            json['name'],
            uname.isNotEmpty ? _cleanHandle(uname) : '',
          ], fallback: 'ISPilo user')
        : _firstNonEmpty([
            uname.isNotEmpty ? _cleanHandle(uname) : '',
            json['display_name'],
            json['name'],
          ], fallback: 'ISPilo user');
    return SocialDirectoryUser(
      id: '${json['id'] ?? ''}',
      name: handleOrName,
      username: uname,
      avatarUrl: '${json['avatar_url'] ?? ''}',
      role: role,
      technicianId: '${json['technician_id'] ?? ''}',
      isSelf: json['is_self'] == true,
    );
  }
}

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
    final inner = raw['data'] ?? raw['items'] ?? raw['reviews'];
    if (inner is List) {
      return inner
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (inner is Map) {
      final items = inner['items'] ?? inner['reviews'] ?? inner['data'];
      if (items is List) {
        return items
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }
  }
  return const [];
}

int _asInt(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? 0;
}
