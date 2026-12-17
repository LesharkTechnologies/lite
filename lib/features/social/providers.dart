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

  @override
  Future<SocialFeedState> build() async {
    final repo = ref.watch(socialRepositoryProvider);
    final seenBefore = await FeedSeenStore.instance.seen('social_$tab');
    final cached = await repo.cachedFeed(tab: tab);
    if (cached != null && cached.items.isNotEmpty) {
      // Surface cached posts immediately, then replace with shuffled fresh feed.
      final cachedVisible = _prepare(cached.items, tab);
      state = AsyncData(
        SocialFeedState(posts: cachedVisible, nextCursor: cached.nextCursor),
      );
    }
    try {
      final page = await repo.feed(tab: tab);
      final randomized = FeedShuffler.shuffleForRefresh<SocialPost>(
        page.items,
        (p) => p.id,
        seenBefore,
      );
      return SocialFeedState(
        posts: _prepare(randomized, tab),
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
    final page = await ref.read(socialRepositoryProvider).feed(tab: tab);
    final randomized = FeedShuffler.shuffleForRefresh<SocialPost>(
      page.items,
      (p) => p.id,
      seenBefore,
    );
    state = AsyncData(
      SocialFeedState(
        posts: _prepare(randomized, tab),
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
        final page = await repo.feed(tab: tab, cursor: cursor);
        cursor = page.nextCursor;
        fresh = FeedShuffler.onlyNew<SocialPost>(
          page.items,
          (p) => p.id,
          onScreen,
        );
        if (fresh.isNotEmpty) break;
      }
      final nextPosts = [...current.posts, ..._prepare(fresh, tab)];
      state = AsyncData(
        SocialFeedState(posts: nextPosts, nextCursor: cursor, loadingMore: false),
      );
    } catch (_) {
      state = AsyncData(current.copyWith(loadingMore: false));
    }
  }

  static List<SocialPost> _prepare(List<SocialPost> items, String tab) {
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

class SocialChatSession {
  const SocialChatSession({
    required this.conversationId,
    required this.status,
    required this.isRecipient,
    required this.messages,
  });

  final String conversationId;
  final String status;
  final bool isRecipient;
  final List<Map<String, dynamic>> messages;

  SocialChatSession copyWith({
    String? status,
    List<Map<String, dynamic>>? messages,
  }) => SocialChatSession(
    conversationId: conversationId,
    status: status ?? this.status,
    isRecipient: isRecipient,
    messages: messages ?? this.messages,
  );
}

class SocialChatController extends AsyncNotifier<SocialChatSession> {
  SocialChatController(this.recipientId);
  final String recipientId;

  @override
  Future<SocialChatSession> build() async {
    final repo = ref.watch(socialRepositoryProvider);
    final data = await repo.openSocialConversation(recipientId);
    final id = '${data['id']}';
    await repo.markSocialConversationRead(id);
    final messages = await repo.socialMessages(id);
    return SocialChatSession(
      conversationId: id,
      status: '${data['status'] ?? 'pending'}',
      isRecipient: data['is_recipient'] == true,
      messages: messages,
    );
  }

  Future<void> refreshMessages() async {
    final current = state.asData?.value;
    if (current == null) return;
    final repo = ref.read(socialRepositoryProvider);
    final messages = await repo.socialMessages(current.conversationId);
    await repo.markSocialConversationRead(current.conversationId);
    state = AsyncData(current.copyWith(messages: messages));
  }

  void setStatus(String status) {
    final current = state.asData?.value;
    if (current != null) {
      state = AsyncData(current.copyWith(status: status));
    }
  }
}

final socialChatProvider = AsyncNotifierProvider.autoDispose
    .family<SocialChatController, SocialChatSession, String>(
      SocialChatController.new,
    );
