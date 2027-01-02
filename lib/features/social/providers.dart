import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import '../../core/utils/feed_shuffler.dart';
import 'data/social_repository.dart';

final socialRepositoryProvider = Provider<SocialRepository>((ref) {
  return SocialRepository(ref.watch(safeDioProvider));
});

final followStatsProvider = FutureProvider.autoDispose
    .family<FollowStats, String>((ref, userId) {
  return ref.watch(socialRepositoryProvider).followStats(userId);
});

final myFollowStatsProvider = FutureProvider.autoDispose<FollowStats>((ref) {
  return ref.watch(socialRepositoryProvider).myFollowStats();
});

final myFavoritesProvider = FutureProvider.autoDispose<List<FavoriteItem>>((
  ref,
) {
  return ref.watch(socialRepositoryProvider).myFavorites();
});

final myFollowersProvider =
    FutureProvider.autoDispose<List<SocialUserSummary>>((ref) {
  return ref.watch(socialRepositoryProvider).myFollowers();
});

final myFollowingProvider =
    FutureProvider.autoDispose<List<SocialUserSummary>>((ref) {
  return ref.watch(socialRepositoryProvider).myFollowing();
});

final ispReviewsProvider = FutureProvider.autoDispose
    .family<List<ReviewItem>, String>((ref, ispId) {
  return ref.watch(socialRepositoryProvider).ispReviews(ispId);
});

final technicianReviewsProvider = FutureProvider.autoDispose
    .family<List<ReviewItem>, String>((ref, techId) {
  return ref.watch(socialRepositoryProvider).technicianReviews(techId);
});

final myReferralsProvider = FutureProvider.autoDispose<ReferralSummary>((ref) {
  return ref.watch(socialRepositoryProvider).myReferrals();
});

final mySavedSocialPostsProvider =
    FutureProvider.autoDispose<List<SocialPost>>((ref) {
  return ref.watch(socialRepositoryProvider).mySavedPosts();
});

class SocialFeedState {
  const SocialFeedState({
    required this.posts,
    required this.nextCursor,
    this.loadingMore = false,
  });

  final List<SocialPost> posts;
  final String nextCursor;
  final bool loadingMore;

  SocialFeedState copyWith({
    List<SocialPost>? posts,
    String? nextCursor,
    bool? loadingMore,
  }) => SocialFeedState(
    posts: posts ?? this.posts,
    nextCursor: nextCursor ?? this.nextCursor,
    loadingMore: loadingMore ?? this.loadingMore,
  );
}

class SocialFeedController extends AsyncNotifier<SocialFeedState> {
  SocialFeedController(this.tab);
  final String tab;

  String get _effectiveTab => tab.startsWith('tag:') ? 'for_you' : tab;
  String? get _effectiveTag =>
      tab.startsWith('tag:') ? tab.substring(4).trim() : null;

  @override
  Future<SocialFeedState> build() async {
    final repo = ref.watch(socialRepositoryProvider);
    final seenBefore = await FeedSeenStore.instance.seen('social_$tab');
    final cached = await repo.cachedFeed(tab: _effectiveTab);
    if (cached != null && cached.items.isNotEmpty && _effectiveTag == null) {
      // Surface cached posts immediately, then replace with shuffled fresh feed.
      final cachedVisible = _prepare(cached.items, _effectiveTab);
      state = AsyncData(
        SocialFeedState(posts: cachedVisible, nextCursor: cached.nextCursor),
      );
    }
    try {
      final page = await repo.feed(tab: _effectiveTab, tag: _effectiveTag);
      final randomized = FeedShuffler.shuffleForRefresh<SocialPost>(
        page.items,
        (p) => p.id,
        seenBefore,
      );
      return SocialFeedState(
        posts: _prepare(randomized, _effectiveTab),
        nextCursor: page.nextCursor,
      );
    } catch (e) {
      final fallback = state.asData?.value;
      if (fallback != null && fallback.posts.isNotEmpty) return fallback;
      rethrow;
    }
  }

  Future<void> refresh() async {
    final current = state.asData?.value;
    if (current != null && current.posts.isNotEmpty) {
      await FeedSeenStore.instance.markSeen(
        'social_$tab',
        current.posts.map((p) => p.id),
      );
    }
    final seenBefore = await FeedSeenStore.instance.seen('social_$tab');
    final page = await ref
        .read(socialRepositoryProvider)
        .feed(tab: _effectiveTab, tag: _effectiveTag);
    final randomized = FeedShuffler.shuffleForRefresh<SocialPost>(
      page.items,
      (p) => p.id,
      seenBefore,
    );
    state = AsyncData(
      SocialFeedState(
        posts: _prepare(randomized, _effectiveTab),
        nextCursor: page.nextCursor,
      ),
    );
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || current.loadingMore || current.nextCursor.isEmpty) {
      return;
    }
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final repo = ref.read(socialRepositoryProvider);
      final onScreen = current.posts.map((p) => p.id).toSet();
      var cursor = current.nextCursor;
      var fresh = <SocialPost>[];
      for (var attempt = 0; attempt < 3 && cursor.isNotEmpty; attempt++) {
        final page = await repo.feed(
          tab: _effectiveTab,
          cursor: cursor,
          tag: _effectiveTag,
        );
        cursor = page.nextCursor;
        fresh = FeedShuffler.onlyNew<SocialPost>(
          page.items,
          (p) => p.id,
          onScreen,
        );
        if (fresh.isNotEmpty) break;
      }
      final nextPosts = [...current.posts, ..._prepare(fresh, _effectiveTab)];
      state = AsyncData(
        SocialFeedState(posts: nextPosts, nextCursor: cursor, loadingMore: false),
      );
    } catch (_) {
      state = AsyncData(current.copyWith(loadingMore: false));
    }
  }

  static List<SocialPost> _prepare(List<SocialPost> items, String tab) {
    // Never show the same post twice (backend page overlap / shuffle repeats).
    final seenIds = <String>{};
    items = items.where((p) => seenIds.add(p.id)).toList();
    if (tab == 'videos') {
      return items.where((p) => p.media.any((m) => m.isVideo)).toList();
    }
    final remaining = [...items];
    final mixed = <SocialPost>[];
    while (remaining.isNotEmpty) {
      final idx = remaining.indexWhere((post) {
        if (mixed.length < 2) return true;
        final type = _mediaClass(post);
        return _mediaClass(mixed[mixed.length - 1]) != type ||
            _mediaClass(mixed[mixed.length - 2]) != type;
      });
      mixed.add(remaining.removeAt(idx < 0 ? 0 : idx));
    }
    return mixed;
  }

  static String _mediaClass(SocialPost post) {
    if (post.media.any((m) => m.isVideo)) return 'video';
    if (post.media.isNotEmpty) return 'image';
    return 'text';
  }
}

final socialFeedProvider = AsyncNotifierProvider.autoDispose
    .family<SocialFeedController, SocialFeedState, String>(
      SocialFeedController.new,
    );

class SocialPinnedMessage {
  const SocialPinnedMessage({
    required this.id,
    required this.body,
    this.senderName = '',
  });

  final String id;
  final String body;
  final String senderName;

  factory SocialPinnedMessage.fromJson(Map<String, dynamic> json) =>
      SocialPinnedMessage(
        id: '${json['id'] ?? ''}'.trim(),
        body: '${json['body'] ?? ''}'.trim(),
        senderName: '${json['sender_name'] ?? ''}'.trim(),
      );
}

class SocialChatSession {
  const SocialChatSession({
    required this.conversationId,
    required this.status,
    required this.isRecipient,
    required this.messages,
    this.isSelf = false,
    this.peerHandle = '',
    this.peerName = '',
    this.peerAvatar = '',
    this.peerOnline = false,
    this.peerLastSeenAt,
    this.peerVerified = false,
    this.peerIdentityStatus = 'unverified',
    this.pinnedMessage,
    this.isPinned = false,
    this.isMuted = false,
    this.disappearingTtlSeconds = 0,
  });

  final String conversationId;
  final String status;
  final bool isRecipient;
  final List<Map<String, dynamic>> messages;
  final bool isSelf;
  final String peerHandle;
  final String peerName;
  final String peerAvatar;
  final bool peerOnline;
  final DateTime? peerLastSeenAt;
  final bool peerVerified;
  final String peerIdentityStatus;
  final SocialPinnedMessage? pinnedMessage;
  final bool isPinned;
  final bool isMuted;
  final int disappearingTtlSeconds;

  SocialChatSession copyWith({
    String? status,
    List<Map<String, dynamic>>? messages,
    bool? isSelf,
    String? peerHandle,
    String? peerName,
    String? peerAvatar,
    bool? peerOnline,
    DateTime? peerLastSeenAt,
    bool? peerVerified,
    String? peerIdentityStatus,
    SocialPinnedMessage? pinnedMessage,
    bool clearPinnedMessage = false,
    bool? isPinned,
    bool? isMuted,
    int? disappearingTtlSeconds,
  }) => SocialChatSession(
    conversationId: conversationId,
    status: status ?? this.status,
    isRecipient: isRecipient,
    messages: messages ?? this.messages,
    isSelf: isSelf ?? this.isSelf,
    peerHandle: peerHandle ?? this.peerHandle,
    peerName: peerName ?? this.peerName,
    peerAvatar: peerAvatar ?? this.peerAvatar,
    peerOnline: peerOnline ?? this.peerOnline,
    peerLastSeenAt: peerLastSeenAt ?? this.peerLastSeenAt,
    peerVerified: peerVerified ?? this.peerVerified,
    peerIdentityStatus: peerIdentityStatus ?? this.peerIdentityStatus,
    pinnedMessage: clearPinnedMessage
        ? null
        : (pinnedMessage ?? this.pinnedMessage),
    isPinned: isPinned ?? this.isPinned,
    isMuted: isMuted ?? this.isMuted,
    disappearingTtlSeconds:
        disappearingTtlSeconds ?? this.disappearingTtlSeconds,
  );
}

class SocialChatController extends AsyncNotifier<SocialChatSession> {
  SocialChatController(this.recipientId);
  final String recipientId;

  SocialChatSession _parseSession(
    Map<String, dynamic> data,
    List<Map<String, dynamic>> messages,
  ) {
    final rawPinned = data['pinned_message'];
    final pinned = rawPinned is Map
        ? SocialPinnedMessage.fromJson(Map<String, dynamic>.from(rawPinned))
        : null;
    return SocialChatSession(
      conversationId: '${data['id']}',
      status: '${data['status'] ?? 'accepted'}',
      isRecipient: data['is_recipient'] == true,
      isSelf: data['is_self'] == true,
      messages: messages,
      peerHandle: '${data['peer_handle'] ?? ''}'.trim(),
      peerName: '${data['peer_name'] ?? ''}'.trim(),
      peerAvatar: '${data['peer_avatar'] ?? ''}'.trim(),
      peerOnline: data['peer_online'] == true,
      peerLastSeenAt: DateTime.tryParse(
        '${data['peer_last_seen_at'] ?? ''}',
      )?.toLocal(),
      peerVerified: data['peer_verified'] == true,
      peerIdentityStatus:
          (data['peer_identity_status'] ?? 'unverified').toString(),
      pinnedMessage: (pinned != null && pinned.id.isNotEmpty) ? pinned : null,
      isPinned: data['is_pinned'] == true,
      isMuted: data['is_muted'] == true,
      disappearingTtlSeconds:
          (data['disappearing_ttl_seconds'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<SocialChatSession> build() async {
    final repo = ref.watch(socialRepositoryProvider);
    final data = await repo.openSocialConversation(recipientId);
    final id = '${data['id']}';
    await repo.markSocialConversationRead(id);
    final messages = await repo.socialMessages(id);
    return _parseSession(data, messages);
  }

  Future<void> refreshMessages({bool markRead = true}) async {
    final current = state.asData?.value;
    if (current == null) return;
    final repo = ref.read(socialRepositoryProvider);
    final messages = await repo.socialMessages(current.conversationId);
    if (markRead) {
      await repo.markSocialConversationRead(current.conversationId);
    }
    state = AsyncData(current.copyWith(messages: messages));
  }

  Future<void> refreshSessionMetadata() async {
    final current = state.asData?.value;
    if (current == null) return;
    final repo = ref.read(socialRepositoryProvider);
    final data = await repo.openSocialConversation(recipientId);
    state = AsyncData(_parseSession(data, current.messages));
  }

  void setStatus(String status) {
    final current = state.asData?.value;
    if (current != null) {
      state = AsyncData(current.copyWith(status: status));
    }
  }

  void setMuted(bool muted) {
    final current = state.asData?.value;
    if (current != null) {
      state = AsyncData(current.copyWith(isMuted: muted));
    }
  }

  void setDisappearingTtl(int seconds) {
    final current = state.asData?.value;
    if (current != null) {
      state = AsyncData(current.copyWith(disappearingTtlSeconds: seconds));
    }
  }
}

final socialChatProvider = AsyncNotifierProvider.autoDispose
    .family<SocialChatController, SocialChatSession, String>(
      SocialChatController.new,
    );
