import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../app/app_providers.dart';
import '../../core/cache/media_local_store.dart';
import '../../core/errors/app_error_mapper.dart';
import '../../core/network/connectivity_service.dart';
import '../../core/network/media_url_policy.dart';
import '../../core/security/url_allowlist.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/app_skeleton.dart';
import '../../widgets/media_viewer_sheet.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/theme_mode_toggle_button.dart';
import '../auth/providers.dart';
import '../auth/widgets/guest_browse_overlay.dart';
import '../chat/providers.dart';
import '../media/media_repository.dart';
import '../media/widgets/secure_media_image.dart';
import '../mall/providers.dart';
import '../mall/widgets/mall_inline_ad_card.dart';
import '../profile/providers.dart';
import 'data/social_repository.dart';
import 'providers.dart';
import '../../widgets/ispilo_share_sheet.dart';
import 'social_video_pool.dart';
import 'social_video_tile.dart';

class SocialFeedScreen extends ConsumerStatefulWidget {
  const SocialFeedScreen({super.key, this.initialPostId});
  final String? initialPostId;
  @override
  ConsumerState<SocialFeedScreen> createState() => _SocialFeedScreenState();
}

class _SocialFeedScreenState extends ConsumerState<SocialFeedScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  final Map<int, VoidCallback> _scrollToTopHandlers = {};
  int _currentTabIndex = 0;

  @override
  void initState() {
    super.initState();
    // Pause and reset any Home video playing underneath on the nav stack, and
    // start Social feeds cleanly from 0:00.
    SocialVideoPool.instance.clearViewportWinners();
    SocialVideoPool.instance.pauseAllExcept(null);
    SocialVideoPool.instance.pauseAndResetSurface('home');
    SocialVideoPool.instance.disposeSurface('feed');
    SocialVideoPool.instance.disposeSurface('reels');
    _tabs.addListener(_handleTabChange);
  }

  void _handleTabChange() {
    if (_tabs.index != _currentTabIndex) {
      _currentTabIndex = _tabs.index;
      // Clear inline feed winner & pause off-tab playback cleanly on tab switch.
      SocialVideoPool.instance.clearViewportWinners();
      SocialVideoPool.instance.pauseAllExcept(null);
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _tabs.removeListener(_handleTabChange);
    _tabs.dispose();
    // Leaving ISPilo Social: free its players so the next visit starts every
    // video from 0:00 (and nothing keeps playing in the background).
    SocialVideoPool.instance.clearViewportWinners();
    SocialVideoPool.instance.disposeSurface('feed');
    SocialVideoPool.instance.disposeSurface('reels');
    super.dispose();
  }

  String get _activeTabKey =>
      const ['for_you', 'following', 'videos'][_currentTabIndex];

  Future<void> _reloadActive() =>
      ref.read(socialFeedProvider(_activeTabKey).notifier).refresh();

  @override
  Widget build(BuildContext context) {
    final unreadChats = ref.watch(unreadChatCountProvider);
    ref.listen<int>(connectivityStateProvider.select((s) => s.recoveryTick), (
      prev,
      next,
    ) {
      if (prev != null && next != prev) {
        _reloadActive();
      }
    });
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('ISPilo Social'),
        actions: [
          const ThemeModeToggleButton(),
          IconButton(
            tooltip: 'Chats',
            onPressed: () => context.push('/chats'),
            icon: unreadChats > 0
                ? Badge(
                    label: Text(unreadChats > 9 ? '9+' : '$unreadChats'),
                    child: const Icon(Icons.chat_bubble_outline_rounded),
                  )
                : const Icon(Icons.chat_bubble_outline_rounded),
          ),
          IconButton(
            tooltip: 'Saved posts & network',
            onPressed: () => context.push('/saved'),
            icon: const Icon(Icons.bookmarks_outlined),
          ),
          IconButton(
            tooltip: 'Find people',
            onPressed: () => context.push('/social/search'),
            icon: const Icon(Icons.person_search_outlined),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          onTap: (tappedIndex) {
            if (tappedIndex == _currentTabIndex) {
              _scrollToTopHandlers[tappedIndex]?.call();
            }
          },
          tabs: const [
            Tab(text: 'For you'),
            Tab(text: 'Following'),
            Tab(text: 'Videos'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _SocialPostFeedTab(
            tabKey: 'for_you',
            initialPostId: widget.initialPostId,
            isActiveTab: _currentTabIndex == 0,
            onRegisterScrollTop: (cb) => _scrollToTopHandlers[0] = cb,
          ),
          _SocialPostFeedTab(
            tabKey: 'following',
            initialPostId: null,
            isActiveTab: _currentTabIndex == 1,
            onRegisterScrollTop: (cb) => _scrollToTopHandlers[1] = cb,
          ),
          _SocialVideosReelsTab(
            isActiveTab: _currentTabIndex == 2,
            onRegisterScrollTop: (cb) => _scrollToTopHandlers[2] = cb,
          ),
        ],
      ),
      floatingActionButton: _currentTabIndex == 2
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                if (!await requireSignedIn(
                  context,
                  ref,
                  next: '/social/create',
                  reason: 'Sign in to create a post and share it with the community.',
                )) {
                  return;
                }
                if (!context.mounted) return;
                final created = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => const SocialCreatePostScreen(),
                  ),
                );
                if (created == true) _reloadActive();
              },
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Post'),
            ),
    );
  }
}

class _SocialPostFeedTab extends ConsumerStatefulWidget {
  const _SocialPostFeedTab({
    required this.tabKey,
    required this.initialPostId,
    required this.isActiveTab,
    required this.onRegisterScrollTop,
  });

  final String tabKey;
  final String? initialPostId;
  final bool isActiveTab;
  final ValueChanged<VoidCallback> onRegisterScrollTop;

  @override
  ConsumerState<_SocialPostFeedTab> createState() => _SocialPostFeedTabState();
}

class _SocialPostFeedTabState extends ConsumerState<_SocialPostFeedTab>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _scroll = ScrollController();
  bool _showBackToTop = false;
  String _lastPreloadSignature = '';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.onRegisterScrollTop(_scrollToTop);
    _scroll.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 650) {
      ref.read(socialFeedProvider(widget.tabKey).notifier).loadMore();
    }
    final shouldShow = _scroll.offset > 900;
    if (shouldShow != _showBackToTop && mounted) {
      setState(() => _showBackToTop = shouldShow);
    }
  }

  void _scrollToTop() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  List<SocialPost> _prioritizeInitialPost(List<SocialPost> items) {
    final targetId = widget.initialPostId?.trim() ?? '';
    if (targetId.isEmpty) return items;
    final idx = items.indexWhere((p) => p.id == targetId);
    if (idx <= 0) return items;
    return [items[idx], ...items.take(idx), ...items.skip(idx + 1)];
  }

  Future<void> _reload() =>
      ref.read(socialFeedProvider(widget.tabKey).notifier).refresh();

  void _syncVideoPreloadOrder(List<SocialPost> posts) {
    if (!widget.isActiveTab) return;
    final urls = <String>[];
    for (final post in posts) {
      for (final item in post.media) {
        if (item.isVideo && item.url.isNotEmpty) {
          urls.add(item.url);
        }
      }
    }
    final sig = '${urls.length}:${urls.isEmpty ? '' : urls.first}';
    if (sig == _lastPreloadSignature) return;
    _lastPreloadSignature = sig;
    SocialVideoPool.instance.setFeedOrder(urls, surface: 'feed');
    if (urls.isNotEmpty) {
      final first = MediaUrlPolicy.parse(urls.first);
      if (first != null && first.access == MediaAccess.protected) {
        SocialVideoPool.instance
            .acquire(
              first.original,
              ref.read(mediaTicketManagerProvider),
              surface: 'feed',
            )
            .then((_) {}, onError: (_) {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final feedAsync = ref.watch(socialFeedProvider(widget.tabKey));
    final feedAds =
        ref.watch(mallFeedAdsProvider('social_feed')).asData?.value ?? const [];
    return feedAsync.when(
      loading: () => const AppSkeletonList(itemCount: 4, showMediaBox: true),
      error: (err, _) => AppErrorView(
        title: 'Feed unavailable',
        error: err,
        onRetry: () => ref.invalidate(socialFeedProvider(widget.tabKey)),
      ),
      data: (feedState) {
        final posts = _prioritizeInitialPost(feedState.posts);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _syncVideoPreloadOrder(posts);
        });
        if (posts.isEmpty) {
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 220),
                Center(child: Text('No posts yet. Start the conversation.')),
              ],
            ),
          );
        }
        return Stack(
          children: [
            RefreshIndicator(
              onRefresh: _reload,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: ListView.separated(
                    key: PageStorageKey<String>('social-feed-${widget.tabKey}'),
                    controller: _scroll,
                    scrollCacheExtent: const ScrollCacheExtent.pixels(900),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(
                      top: AppSpacing.sm,
                      bottom: 96,
                    ),
                    itemCount: posts.length + (feedState.loadingMore ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: 2),
                    itemBuilder: (context, index) {
                      if (index >= posts.length) {
                        return const Padding(
                          padding: EdgeInsets.all(AppSpacing.lg),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      final post = posts[index];
                      final showAdAfter =
                          feedAds.isNotEmpty && (index + 1) % 5 == 0;
                      if (!showAdAfter) {
                        return SocialPostCard(
                          key: ValueKey('post-${widget.tabKey}-${post.id}'),
                          post: post,
                          onChanged: _reload,
                          autoPlayVideos: widget.isActiveTab,
                          videoSurface: 'feed',
                        );
                      }
                      final ad =
                          feedAds[((index + 1) ~/ 5 - 1) % feedAds.length];
                      return Column(
                        key: ValueKey('post-ad-${widget.tabKey}-${post.id}'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SocialPostCard(
                            post: post,
                            onChanged: _reload,
                            autoPlayVideos: widget.isActiveTab,
                            videoSurface: 'feed',
                          ),
                          MallInlineAdCard(ad: ad),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
            Positioned(
              top: 10,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: !_showBackToTop,
                child: AnimatedSlide(
                  offset: _showBackToTop ? Offset.zero : const Offset(0, -1.5),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: _showBackToTop ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Center(
                      child: ActionChip(
                        avatar: const Icon(
                          Icons.arrow_upward_rounded,
                          size: 16,
                        ),
                        label: const Text('Back to top'),
                        onPressed: _scrollToTop,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SocialVideosReelsTab extends ConsumerStatefulWidget {
  const _SocialVideosReelsTab({
    required this.isActiveTab,
    required this.onRegisterScrollTop,
  });

  final bool isActiveTab;
  final ValueChanged<VoidCallback> onRegisterScrollTop;

  @override
  ConsumerState<_SocialVideosReelsTab> createState() =>
      _SocialVideosReelsTabState();
}

class _SocialVideosReelsTabState extends ConsumerState<_SocialVideosReelsTab>
    with AutomaticKeepAliveClientMixin {
  final PageController _pageController = PageController();
  final FocusNode _keyboardFocus = FocusNode();
  int _activeVideoIndex = 0;
  String _lastPreloadSignature = '';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.onRegisterScrollTop(() {
      if (_pageController.hasClients) {
        _pageController.animateToPage(
          0,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    _keyboardFocus.dispose();
    super.dispose();
  }

  void _stepPage(int delta, int total) {
    if (!_pageController.hasClients) return;
    final next = (_activeVideoIndex + delta).clamp(0, total - 1);
    if (next == _activeVideoIndex) return;
    _pageController.animateToPage(
      next,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _syncVideoPreloadOrder(List<SocialPost> posts) {
    if (!widget.isActiveTab) return;
    final urls = <String>[];
    for (final post in posts) {
      for (final item in post.media) {
        if (item.isVideo && item.url.isNotEmpty) {
          urls.add(item.url);
          break;
        }
      }
    }
    final sig = '${urls.length}:${urls.isEmpty ? '' : urls.first}';
    if (sig == _lastPreloadSignature) return;
    _lastPreloadSignature = sig;
    SocialVideoPool.instance.setFeedOrder(urls, surface: 'reels');
    if (urls.isNotEmpty) {
      final idx = _activeVideoIndex.clamp(0, urls.length - 1);
      final current = MediaUrlPolicy.parse(urls[idx]);
      if (current != null && current.access == MediaAccess.protected) {
        SocialVideoPool.instance
            .acquire(
              current.original,
              ref.read(mediaTicketManagerProvider),
              surface: 'reels',
            )
            .then((_) {}, onError: (_) {});
      }
      SocialVideoPool.instance.preloadNextFor(
        urls[idx],
        ref.read(mediaTicketManagerProvider),
        surface: 'reels',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final feedAsync = ref.watch(socialFeedProvider('videos'));
    return feedAsync.when(
      loading: () => const ColoredBox(
        color: Colors.black,
        child: Center(child: CircularProgressIndicator(color: Colors.white)),
      ),
      error: (err, _) => AppErrorView(
        title: 'Videos unavailable',
        error: err,
        onRetry: () => ref.invalidate(socialFeedProvider('videos')),
      ),
      data: (feedState) {
        final posts = feedState.posts
            .where((p) => p.media.any((m) => m.isVideo))
            .toList(growable: false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _syncVideoPreloadOrder(posts);
        });
        if (posts.isEmpty) {
          return RefreshIndicator(
            onRefresh: () =>
                ref.read(socialFeedProvider('videos').notifier).refresh(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 220),
                Center(child: Text('No video posts yet.')),
              ],
            ),
          );
        }
        return ColoredBox(
          color: Colors.black,
          child: Focus(
            focusNode: _keyboardFocus,
            autofocus: widget.isActiveTab,
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
                  event.logicalKey == LogicalKeyboardKey.pageDown) {
                _stepPage(1, posts.length);
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.arrowUp ||
                  event.logicalKey == LogicalKeyboardKey.pageUp) {
                _stepPage(-1, posts.length);
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: PageView.builder(
                  key: const PageStorageKey<String>('social-reels-pageview'),
                  controller: _pageController,
                  scrollDirection: Axis.vertical,
                  allowImplicitScrolling: true,
                  physics: const PageScrollPhysics(),
                  itemCount: posts.length,
                  onPageChanged: (index) {
                    setState(() => _activeVideoIndex = index);
                    final video = posts[index].media.firstWhere(
                      (m) => m.isVideo,
                    );
                    SocialVideoPool.instance.preloadNextFor(
                      video.url,
                      ref.read(mediaTicketManagerProvider),
                      surface: 'reels',
                    );
                    if (index >= posts.length - 2) {
                      ref
                          .read(socialFeedProvider('videos').notifier)
                          .loadMore();
                    }
                  },
                  itemBuilder: (context, index) => _SocialReelPage(
                    key: ValueKey('reel-${posts[index].id}'),
                    post: posts[index],
                    active: widget.isActiveTab && index == _activeVideoIndex,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class SocialPostDetailScreen extends StatelessWidget {
  const SocialPostDetailScreen({super.key, required this.post});

  final SocialPost post;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const AppBackButton(fallback: '/social'),
      title: Text(
        post.media.any((item) => item.isVideo) ? 'Video post' : 'Post',
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: 32),
      children: [
        SocialPostCard(
          post: post,
          onChanged: () async {},
          detailMode: true,
          videoSurface: 'detail',
        ),
      ],
    ),
  );
}

class SocialPostCard extends ConsumerStatefulWidget {
  const SocialPostCard({
    super.key,
    required this.post,
    required this.onChanged,
    this.detailMode = false,
    this.autoPlayVideos = false,
    this.videoSurface = 'misc',
  });
  final SocialPost post;
  final Future<void> Function() onChanged;
  final bool detailMode;
  final bool autoPlayVideos;

  /// Isolates native video players per screen family (`feed`, `home`, …).
  final String videoSurface;
  @override
  ConsumerState<SocialPostCard> createState() => _SocialPostCardState();
}

class _SocialPostCardState extends ConsumerState<SocialPostCard> {
  late bool _liked = widget.post.liked;
  late int _likes = widget.post.likeCount;
  bool _busy = false;
  late bool _saved = widget.post.saved;

  @override
  void didUpdateWidget(covariant SocialPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id) {
      _liked = widget.post.liked;
      _likes = widget.post.likeCount;
      _saved = widget.post.saved;
    } else if (!_busy &&
        (oldWidget.post.liked != widget.post.liked ||
            oldWidget.post.likeCount != widget.post.likeCount ||
            oldWidget.post.saved != widget.post.saved)) {
      _liked = widget.post.liked;
      _likes = widget.post.likeCount;
      _saved = widget.post.saved;
    }
  }

  void _likeFromDoubleTap() {
    if (!_liked) {
      _like();
    }
  }

  Future<void> _showEditPostDialog(
    BuildContext context,
    SocialPost post,
  ) async {
    final bodyCtrl = TextEditingController(text: post.body);
    var policy = post.replyPolicy.isNotEmpty ? post.replyPolicy : 'everyone';
    final saved = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setModalState) => AlertDialog(
          title: const Text('Edit post'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: bodyCtrl,
                maxLines: 5,
                maxLength: 5000,
                decoration: const InputDecoration(
                  labelText: 'Caption',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: policy,
                decoration: const InputDecoration(
                  labelText: 'Who can reply',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'everyone', child: Text('Everyone')),
                  DropdownMenuItem(
                    value: 'following',
                    child: Text('People you follow'),
                  ),
                  DropdownMenuItem(
                    value: 'mentioned',
                    child: Text('Mentioned only'),
                  ),
                ],
                onChanged: (v) => setModalState(() => policy = v ?? policy),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final nextBody = bodyCtrl.text.trim();
    bodyCtrl.dispose();
    if (saved != true || !context.mounted) return;
    try {
      await ref
          .read(socialRepositoryProvider)
          .updatePost(postId: post.id, body: nextBody, replyPolicy: policy);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Post updated.')));
        await widget.onChanged();
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppErrorMapper.message(e, fallback: 'Could not update post.'),
            ),
          ),
        );
      }
    }
  }

  Future<void> _toggleSave() async {
    if (!await requireSignedIn(
      context,
      ref,
      next: '/social/posts/${widget.post.id}',
      reason: 'Sign in to save this post and come right back to it.',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saved = !_saved);
    try {
      await ref.read(socialRepositoryProvider).togglePostSave(widget.post.id);
      ref.invalidate(mySavedSocialPostsProvider);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saved = !_saved);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save this post.')),
      );
    }
  }

  Future<void> _like() async {
    if (_busy) return;
    if (!await requireSignedIn(
      context,
      ref,
      next: '/social/posts/${widget.post.id}',
      reason: 'Sign in to like this post and return to it.',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _liked = !_liked;
      _likes += _liked ? 1 : -1;
    });
    try {
      await ref.read(socialRepositoryProvider).togglePostLike(widget.post.id);
    } catch (_) {
      if (mounted) {
        setState(() {
          _liked = !_liked;
          _likes += _liked ? 1 : -1;
        });
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _comment() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _SocialCommentsSheet(
        postId: widget.post.id,
        initialComments: const [],
        onChanged: widget.onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final post = widget.post;
    final signedIn = ref.watch(hasSessionProvider).asData?.value ?? false;
    final myProfile = signedIn
        ? ref.watch(currentProfileProvider).asData?.value
        : null;
    final myUserId = myProfile?.userId ?? '';
    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      decoration: SoftSurface.cardDecoration(context, radius: 20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Builder(
                  builder: (context) {
                    final isOwner =
                        myUserId.isNotEmpty && myUserId == post.authorId;
                    return GestureDetector(
                      onTap: UrlAllowlist.parse(post.authorAvatar) != null
                          ? () => MediaViewer.showProfilePhoto(
                              context,
                              url: post.authorAvatar,
                              displayName: post.displayHandle,
                              isOwner: isOwner,
                            )
                          : () => _openAuthorProfile(context, post, isOwner),
                      child: _SocialAuthorAvatar(
                        avatarUrl: post.authorAvatar,
                        displayHandle: post.displayHandle,
                        radius: 22,
                      ),
                    );
                  },
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: () {
                          _openAuthorProfile(
                            context,
                            post,
                            myUserId.isNotEmpty && myUserId == post.authorId,
                          );
                        },
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                post.displayHandle,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: scheme.onSurface,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                post.authorRole.isEmpty
                                    ? 'member'
                                    : post.authorRole,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _relative(post.createdAt),
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (post.body.isNotEmpty && post.media.isEmpty)
                        _CollapsiblePostText(
                          text: post.body,
                          detailMode: widget.detailMode,
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (action) async {
                    const authActions = {
                      'chat',
                      'edit',
                      'delete',
                      'save',
                      'hide',
                      'report',
                      'block',
                    };
                    if (authActions.contains(action)) {
                      if (!await requireSignedIn(
                        context,
                        ref,
                        next: '/social/posts/${post.id}',
                        reason: 'Sign in to continue and return to this post.',
                      )) {
                        return;
                      }
                      if (!context.mounted) return;
                    }
                    if (action == 'chat') {
                      context.push(
                        '/social/chat/${post.authorId}?name=${Uri.encodeQueryComponent(post.displayHandle)}',
                      );
                    }
                    if (action == 'profile' || action == 'request') {
                      context.push(
                        post.authorRole == 'technician' &&
                                post.authorProfileId.isNotEmpty
                            ? '/technicians/${post.authorProfileId}'
                            : '/isps/${post.authorId}',
                      );
                    }
                    if (action == 'edit') {
                      if (!context.mounted) return;
                      await _showEditPostDialog(context, post);
                      return;
                    }
                    if (action == 'delete') {
                      if (!context.mounted) return;
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (dCtx) => AlertDialog(
                          title: const Text('Delete post?'),
                          content: const Text(
                            'This will permanently remove your post and its comments.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dCtx, false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(dCtx, true),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed != true || !context.mounted) return;
                      try {
                        await ref
                            .read(socialRepositoryProvider)
                            .deletePost(post.id);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Post deleted.')),
                          );
                          await widget.onChanged();
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                AppErrorMapper.message(
                                  e,
                                  fallback: 'Could not delete this post.',
                                ),
                              ),
                            ),
                          );
                        }
                      }
                      return;
                    }
                    if (action == 'save') {
                      try {
                        await ref
                            .read(socialRepositoryProvider)
                            .togglePostSave(post.id);
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Could not save this post.'),
                            ),
                          );
                        }
                      }
                    }
                    if (action == 'hide') {
                      try {
                        await ref
                            .read(socialRepositoryProvider)
                            .hidePost(post.id);
                        if (context.mounted) await widget.onChanged();
                      } catch (_) {}
                    }
                    if (action == 'block') {
                      try {
                        await ref
                            .read(socialRepositoryProvider)
                            .blockUser(post.authorId);
                        if (context.mounted) await widget.onChanged();
                      } catch (_) {}
                    }
                    if (action == 'report') {
                      if (!context.mounted) return;
                      final reason = await _askReportReason(context);
                      if (reason != null && reason.isNotEmpty) {
                        try {
                          await ref
                              .read(socialRepositoryProvider)
                              .reportPost(post.id, reason);
                        } catch (_) {}
                      }
                    }
                  },
                  itemBuilder: (_) {
                    final me = signedIn ? myProfile : null;
                    final canManage =
                        me != null &&
                        (me.userId == post.authorId ||
                            me.role.toLowerCase() == 'admin');
                    return [
                      if (canManage)
                        const PopupMenuItem(
                          value: 'edit',
                          child: ListTile(
                            leading: Icon(Icons.edit_outlined),
                            title: Text('Edit post'),
                          ),
                        ),
                      if (canManage)
                        const PopupMenuItem(
                          value: 'delete',
                          child: ListTile(
                            leading: Icon(Icons.delete_outline),
                            title: Text('Delete post'),
                          ),
                        ),
                      const PopupMenuItem(
                        value: 'chat',
                        child: ListTile(
                          leading: Icon(Icons.chat_bubble_outline),
                          title: Text('Message'),
                        ),
                      ),
                      if (post.authorRole == 'isp' ||
                          post.authorRole == 'technician')
                        const PopupMenuItem(
                          value: 'profile',
                          child: ListTile(
                            leading: Icon(Icons.person_outline),
                            title: Text('View profile'),
                          ),
                        ),
                      if (post.authorRole == 'isp' ||
                          post.authorRole == 'technician')
                        const PopupMenuItem(
                          value: 'request',
                          child: ListTile(
                            leading: Icon(Icons.assignment_outlined),
                            title: Text('Request installation'),
                          ),
                        ),
                      const PopupMenuItem(
                        value: 'save',
                        child: ListTile(
                          leading: Icon(Icons.bookmark_border),
                          title: Text('Save post'),
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'hide',
                        child: ListTile(
                          leading: Icon(Icons.visibility_off_outlined),
                          title: Text('Not interested'),
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'report',
                        child: ListTile(
                          leading: Icon(Icons.flag_outlined),
                          title: Text('Report post'),
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'block',
                        child: ListTile(
                          leading: Icon(Icons.block_outlined),
                          title: Text('Block author'),
                        ),
                      ),
                    ];
                  },
                  icon: const Icon(Icons.more_horiz),
                ),
              ],
            ),
            if (post.media.isNotEmpty)
              _SocialMediaGallery(
                media: post.media,
                post: post,
                detailMode: widget.detailMode,
                autoPlayVideos: widget.autoPlayVideos,
                videoSurface: widget.videoSurface,
                onDoubleTapLike: _likeFromDoubleTap,
              ),
            if (post.media.isNotEmpty && post.body.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              _CollapsiblePostText(
                text: post.body,
                detailMode: widget.detailMode,
              ),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                IconButton(
                  tooltip: 'Comment',
                  onPressed: _comment,
                  icon: const Icon(Icons.chat_bubble_outline),
                ),
                Text('${post.commentCount}'),
                const SizedBox(width: 12),
                IconButton(
                  tooltip: _liked ? 'Unlike' : 'Like',
                  onPressed: _like,
                  icon: Icon(
                    _liked ? Icons.favorite : Icons.favorite_border,
                    color: _liked ? scheme.error : null,
                  ),
                ),
                Text('$_likes'),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Share post',
                  onPressed: () {
                    final shareUrl =
                        'https://ispilo.co.ke/social/posts/${Uri.encodeComponent(post.id)}';
                    final preview = _socialSharePreview(post);
                    IspiloShareSheet.show(
                      context,
                      category: post.media.any((m) => m.isVideo)
                          ? 'VIDEO POST'
                          : 'SOCIAL POST',
                      title: post.displayHandle,
                      subtitle: post.body.isEmpty
                          ? 'ISPilo Social post'
                          : post.body,
                      url: shareUrl,
                      badge: 'ISPilo Social',
                      previewImageUrl: preview.previewUrl,
                      previewIsVideo: preview.isVideo,
                    );
                  },
                  icon: const Icon(Icons.share_outlined, size: 20),
                ),
                const Spacer(),
                IconButton(
                  tooltip: _saved ? 'Remove from saved' : 'Save post',
                  onPressed: _toggleSave,
                  icon: Icon(
                    _saved ? Icons.bookmark : Icons.bookmark_border,
                    color: _saved ? scheme.primary : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CollapsiblePostText extends ConsumerStatefulWidget {
  const _CollapsiblePostText({required this.text, required this.detailMode});

  final String text;
  final bool detailMode;

  @override
  ConsumerState<_CollapsiblePostText> createState() =>
      _CollapsiblePostTextState();
}

class _CollapsiblePostTextState extends ConsumerState<_CollapsiblePostText> {
  static final RegExp _tokenPattern = RegExp(r'([#@][A-Za-z0-9_]{2,40})');
  final List<TapGestureRecognizer> _recognizers = [];
  bool _expanded = false;

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _onTapMention(String handle) async {
    final clean = handle.replaceFirst('@', '').trim();
    if (clean.isEmpty) return;
    try {
      final users = await ref.read(socialRepositoryProvider).searchUsers(clean);
      if (!mounted) return;
      SocialDirectoryUser? match;
      for (final u in users) {
        if (u.username.toLowerCase() == clean.toLowerCase()) {
          match = u;
          break;
        }
      }
      match ??= users.isNotEmpty ? users.first : null;
      if (match != null) {
        if (match.role == 'technician' && match.technicianId.isNotEmpty) {
          context.push('/technicians/${match.technicianId}');
        } else if (match.role == 'isp') {
          context.push('/isps/${match.id}');
        } else {
          context.push(
            '/social/user/${Uri.encodeComponent(match.id)}?name=${Uri.encodeQueryComponent(match.displayHandle)}&role=${Uri.encodeQueryComponent(match.role)}&avatar=${Uri.encodeQueryComponent(match.avatarUrl)}',
          );
        }
        return;
      }
    } catch (_) {}
    if (mounted) {
      context.push('/social/search');
    }
  }

  void _onTapHashtag(String rawTag) {
    final clean = rawTag.replaceFirst('#', '').trim();
    if (clean.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _HashtagFeedSheet(tag: clean),
    );
  }

  TextSpan _buildRichSpan(TextStyle? baseStyle, Color accent) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _tokenPattern.allMatches(widget.text)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(
            text: widget.text.substring(cursor, match.start),
            style: baseStyle,
          ),
        );
      }
      final token = match.group(0)!;
      final rec = TapGestureRecognizer()
        ..onTap = () {
          if (token.startsWith('#')) {
            _onTapHashtag(token);
          } else {
            _onTapMention(token);
          }
        };
      _recognizers.add(rec);
      spans.add(
        TextSpan(
          text: token,
          recognizer: rec,
          style: (baseStyle ?? const TextStyle()).copyWith(
            color: accent,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      cursor = match.end;
    }
    if (cursor < widget.text.length) {
      spans.add(
        TextSpan(text: widget.text.substring(cursor), style: baseStyle),
      );
    }
    return TextSpan(style: baseStyle, children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge;
    final scheme = Theme.of(context).colorScheme;
    final lineCount = '\n'.allMatches(widget.text).length + 1;
    final isLong =
        !widget.detailMode && (widget.text.length > 220 || lineCount > 4);
    final richSpan = _buildRichSpan(style, scheme.primary);
    if (!isLong) {
      return Text.rich(richSpan);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          richSpan,
          maxLines: _expanded ? null : 4,
          overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Text(
            _expanded ? 'Show less' : '…more',
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _HashtagFeedSheet extends ConsumerWidget {
  const _HashtagFeedSheet({required this.tag});

  final String tag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedAsync = ref.watch(socialFeedProvider('tag:$tag'));
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.82,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Icon(Icons.tag_rounded, color: scheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '#$tag',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: feedAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(
                child: FilledButton.tonal(
                  onPressed: () =>
                      ref.invalidate(socialFeedProvider('tag:$tag')),
                  child: const Text('Retry'),
                ),
              ),
              data: (state) => state.posts.isEmpty
                  ? Center(child: Text('No posts found for #$tag yet.'))
                  : ListView.builder(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      itemCount: state.posts.length,
                      itemBuilder: (_, idx) => SocialPostCard(
                        post: state.posts[idx],
                        videoSurface: 'detail',
                        autoPlayVideos: false,
                        onChanged: () => ref
                            .read(socialFeedProvider('tag:$tag').notifier)
                            .refresh(),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SocialCommentsSheet extends ConsumerStatefulWidget {
  const _SocialCommentsSheet({
    required this.postId,
    required this.initialComments,
    required this.onChanged,
  });
  final String postId;
  final List<SocialComment> initialComments;
  final Future<void> Function() onChanged;
  @override
  ConsumerState<_SocialCommentsSheet> createState() =>
      _SocialCommentsSheetState();
}

class _SocialCommentsSheetState extends ConsumerState<_SocialCommentsSheet> {
  late List<SocialComment> _comments = [...widget.initialComments];
  final _input = TextEditingController();
  SocialComment? _replyTo;
  bool _sending = false;
  bool _loading = true;
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  Future<void> _loadComments() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final comments = await ref
          .read(socialRepositoryProvider)
          .postComments(widget.postId);
      if (mounted) setState(() => _comments = comments);
    } catch (error) {
      if (mounted) setState(() => _loadError = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    if (body.isEmpty || _sending) return;
    if (!await requireSignedIn(
      context,
      ref,
      next: '/social/posts/${widget.postId}',
      reason: 'Sign in to join the conversation and return to this post.',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(socialRepositoryProvider)
          .addPostComment(widget.postId, body, parentId: _replyTo?.id);
      _input.clear();
      _replyTo = null;
      _comments = await ref
          .read(socialRepositoryProvider)
          .postComments(widget.postId);
      if (mounted) {
        setState(() {});
        await widget.onChanged();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppErrorMapper.message(
                error,
                fallback: 'Comment could not be sent.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _like(int index) async {
    if (!await requireSignedIn(
      context,
      ref,
      next: '/social/posts/${widget.postId}',
      reason: 'Sign in to like comments and return to this post.',
    )) {
      return;
    }
    if (!mounted) return;
    final current = _comments[index];
    final nextLiked = !current.liked;
    setState(
      () => _comments[index] = current.copyWith(
        liked: nextLiked,
        likeCount: current.likeCount + (nextLiked ? 1 : -1),
      ),
    );
    try {
      await ref.read(socialRepositoryProvider).toggleCommentLike(current.id);
    } catch (_) {
      if (mounted) setState(() => _comments[index] = current);
    }
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(hasSessionProvider).asData?.value ?? false;
    final myProfile = signedIn
        ? ref.watch(currentProfileProvider).asData?.value
        : null;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .72,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Text(
                  'Comments',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _loadError != null && _comments.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('Comments could not load.'),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: _loadComments,
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Try again'),
                            ),
                          ],
                        ),
                      )
                    : _comments.isEmpty
                    ? const Center(child: Text('Be the first to comment.'))
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        itemCount: _comments.length,
                        itemBuilder: (_, index) {
                          final comment = _comments[index];
                          final isReply = comment.parentId.isNotEmpty;
                          final commentScheme = Theme.of(context).colorScheme;
                          final cleanInitial = comment.displayHandle
                              .replaceFirst('@', '')
                              .trim();
                          return Container(
                            margin: EdgeInsets.only(
                              left: isReply ? 28 : 0,
                              bottom: 10,
                            ),
                            padding: const EdgeInsets.all(AppSpacing.sm),
                            decoration: BoxDecoration(
                              color: commentScheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: commentScheme.outlineVariant.withValues(
                                  alpha: 0.55,
                                ),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 16,
                                  backgroundColor:
                                      commentScheme.primaryContainer,
                                  child: Text(
                                    cleanInitial.isEmpty
                                        ? '?'
                                        : cleanInitial[0].toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: commentScheme.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        comment.displayHandle,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: commentScheme.onSurface,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        comment.body,
                                        style: TextStyle(
                                          color: commentScheme.onSurface,
                                        ),
                                      ),
                                      Row(
                                        children: [
                                          TextButton(
                                            onPressed: () => setState(
                                              () => _replyTo = comment,
                                            ),
                                            child: const Text('Reply'),
                                          ),
                                          IconButton(
                                            onPressed: () => _like(index),
                                            icon: Icon(
                                              comment.liked
                                                  ? Icons.favorite
                                                  : Icons.favorite_border,
                                              color: comment.liked
                                                  ? commentScheme.error
                                                  : null,
                                              size: 18,
                                            ),
                                          ),
                                          if (comment.likeCount > 0)
                                            Text('${comment.likeCount}'),
                                          IconButton(
                                            tooltip: 'Report comment',
                                            iconSize: 18,
                                            onPressed: () async {
                                              if (!await requireSignedIn(
                                                context,
                                                ref,
                                                next:
                                                    '/social/posts/${widget.postId}',
                                                reason: 'Sign in to report comments and return to this post.',
                                              )) {
                                                return;
                                              }
                                              if (!context.mounted) return;
                                              final reason =
                                                  await _askReportReason(
                                                    context,
                                                  );
                                              if (reason == null ||
                                                  reason.isEmpty) {
                                                return;
                                              }
                                              await ref
                                                  .read(
                                                    socialRepositoryProvider,
                                                  )
                                                  .reportComment(
                                                    comment.id,
                                                    reason,
                                                  );
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                      const SnackBar(
                                                        content: Text(
                                                          'Comment reported for moderation.',
                                                        ),
                                                      ),
                                                    );
                                              }
                                            },
                                            icon: const Icon(
                                              Icons.flag_outlined,
                                            ),
                                          ),
                                          if (comment.authorId !=
                                              (myProfile?.userId ?? ''))
                                            IconButton(
                                              tooltip: 'Block author',
                                              iconSize: 18,
                                              onPressed: () async {
                                                if (!await requireSignedIn(
                                                  context,
                                                  ref,
                                                  next:
                                                      '/social/posts/${widget.postId}',
                                                  reason: 'Sign in to block accounts and return to this post.',
                                                )) {
                                                  return;
                                                }
                                                if (!context.mounted) return;
                                                try {
                                                  await ref
                                                      .read(
                                                        socialRepositoryProvider,
                                                      )
                                                      .blockUser(
                                                        comment.authorId,
                                                      );
                                                  if (context.mounted) {
                                                    ScaffoldMessenger.of(
                                                      context,
                                                    ).showSnackBar(
                                                      const SnackBar(
                                                        content: Text(
                                                          'Author blocked.',
                                                        ),
                                                      ),
                                                    );
                                                    await widget.onChanged();
                                                  }
                                                } catch (_) {}
                                              },
                                              icon: const Icon(
                                                Icons.block_outlined,
                                              ),
                                            ),
                                          if (comment.authorId ==
                                                  (myProfile?.userId ?? '') ||
                                              myProfile?.role.toLowerCase() ==
                                                  'admin')
                                            IconButton(
                                              tooltip: 'Delete comment',
                                              iconSize: 18,
                                              onPressed: () async {
                                                if (!await requireSignedIn(
                                                  context,
                                                  ref,
                                                  next:
                                                      '/social/posts/${widget.postId}',
                                                  reason: 'Sign in to manage comments and return to this post.',
                                                )) {
                                                  return;
                                                }
                                                if (!mounted) return;
                                                try {
                                                  await ref
                                                      .read(
                                                        socialRepositoryProvider,
                                                      )
                                                      .deleteComment(
                                                        comment.id,
                                                      );
                                                  if (mounted) {
                                                    setState(
                                                      () => _comments.removeAt(
                                                        index,
                                                      ),
                                                    );
                                                    await widget.onChanged();
                                                  }
                                                } catch (e) {
                                                  if (context.mounted) {
                                                    ScaffoldMessenger.of(
                                                      context,
                                                    ).showSnackBar(
                                                      SnackBar(
                                                        content: Text(
                                                          AppErrorMapper.message(
                                                            e,
                                                            fallback: 'Could not delete comment.',
                                                          ),
                                                        ),
                                                      ),
                                                    );
                                                  }
                                                }
                                              },
                                              icon: const Icon(
                                                Icons.delete_outline,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              if (_replyTo != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: Text(
                      'Replying to ${_replyTo!.displayHandle}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          hintText: 'Write a comment',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SocialReelPage extends ConsumerStatefulWidget {
  const _SocialReelPage({super.key, required this.post, required this.active});

  final SocialPost post;
  final bool active;

  @override
  ConsumerState<_SocialReelPage> createState() => _SocialReelPageState();
}

class _SocialReelPageState extends ConsumerState<_SocialReelPage> {
  late bool _liked = widget.post.liked;
  late int _likes = widget.post.likeCount;
  late bool _saved = widget.post.saved;
  bool _liking = false;
  bool _captionExpanded = false;
  bool _showHeartBurst = false;
  Timer? _heartTimer;

  @override
  void didUpdateWidget(covariant _SocialReelPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id) {
      _liked = widget.post.liked;
      _likes = widget.post.likeCount;
      _saved = widget.post.saved;
      _captionExpanded = false;
    }
  }

  Future<void> _toggleSaveReel() async {
    if (!await requireSignedIn(
      context,
      ref,
      next: '/social/posts/${widget.post.id}',
      reason: 'Sign in to save videos and return to this one.',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _saved = !_saved);
    try {
      await ref.read(socialRepositoryProvider).togglePostSave(widget.post.id);
      ref.invalidate(mySavedSocialPostsProvider);
    } catch (_) {
      if (mounted) setState(() => _saved = !_saved);
    }
  }

  @override
  void dispose() {
    _heartTimer?.cancel();
    super.dispose();
  }

  void _handleDoubleTapLike() {
    _heartTimer?.cancel();
    setState(() => _showHeartBurst = true);
    _heartTimer = Timer(const Duration(milliseconds: 680), () {
      if (mounted) setState(() => _showHeartBurst = false);
    });
    if (!_liked) {
      _toggleLike();
    }
  }

  Future<void> _toggleLike() async {
    if (_liking) return;
    if (!await requireSignedIn(
      context,
      ref,
      next: '/social/posts/${widget.post.id}',
      reason: 'Sign in to like videos and return to this one.',
    )) {
      return;
    }
    if (!mounted) return;
    final previousLiked = _liked;
    final previousLikes = _likes;
    setState(() {
      _liking = true;
      _liked = !_liked;
      _likes = (_likes + (_liked ? 1 : -1)).clamp(0, 1 << 30);
    });
    try {
      await ref.read(socialRepositoryProvider).togglePostLike(widget.post.id);
    } catch (_) {
      if (mounted) {
        setState(() {
          _liked = previousLiked;
          _likes = previousLikes;
        });
      }
    } finally {
      if (mounted) setState(() => _liking = false);
    }
  }

  Future<void> _openComments() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _SocialCommentsSheet(
      postId: widget.post.id,
      initialComments: const [],
      onChanged: () async {},
    ),
  );

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final active = widget.active;
    final video = post.media.firstWhere((item) => item.isVideo);
    final signedIn = ref.watch(hasSessionProvider).asData?.value ?? false;
    final meId = signedIn
        ? ref.watch(currentProfileProvider).asData?.value.userId ?? ''
        : '';
    final isOwner = meId.isNotEmpty && meId == post.authorId;
    final longCaption = post.body.length > 90 || post.body.contains('\n');

    return ColoredBox(
      color: Colors.black,
      child: SafeArea(
        top: false,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Full-bleed immersive video canvas
            SocialVideoTile(
              media: video,
              surface: 'reels',
              reel: true,
              autoPlay: active,
              onDoubleTap: _handleDoubleTapLike,
            ),

            // Top subtle legibility gradient
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 76,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.55),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Bottom subtle legibility gradient for caption & controls
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 220,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.82),
                        Colors.black.withValues(alpha: 0.35),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Animated double-tap heart burst
            if (_showHeartBurst)
              const Center(
                child: IgnorePointer(
                  child: Icon(
                    Icons.favorite_rounded,
                    color: Colors.redAccent,
                    size: 92,
                    shadows: [Shadow(color: Colors.black45, blurRadius: 24)],
                  ),
                ),
              ),

            // Bottom-left author handle + expandable caption
            Positioned(
              left: 14,
              right: 78,
              bottom: 36,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    onTap: () => _openAuthorProfile(context, post, isOwner),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _SocialAuthorAvatar(
                          avatarUrl: post.authorAvatar,
                          displayHandle: post.displayHandle,
                          radius: 17,
                        ),
                        const SizedBox(width: 9),
                        Flexible(
                          child: Text(
                            post.displayHandle,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              shadows: [
                                Shadow(color: Colors.black54, blurRadius: 6),
                              ],
                            ),
                          ),
                        ),
                        if (post.authorRole.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              post.authorRole,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (post.body.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: longCaption
                          ? () => setState(
                              () => _captionExpanded = !_captionExpanded,
                            )
                          : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post.body,
                            maxLines: _captionExpanded ? 8 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              height: 1.35,
                              shadows: [
                                Shadow(color: Colors.black54, blurRadius: 6),
                              ],
                            ),
                          ),
                          if (longCaption)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                _captionExpanded ? 'less' : '…more',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Right-side vertical floating action rail
            Positioned(
              right: 10,
              bottom: 48,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _ReelRailButton(
                    icon: _liked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    iconColor: _liked ? Colors.redAccent : Colors.white,
                    label: '$_likes',
                    tooltip: _liked ? 'Unlike' : 'Like',
                    onTap: _liking ? null : _toggleLike,
                  ),
                  const SizedBox(height: 14),
                  _ReelRailButton(
                    icon: Icons.chat_bubble_outline_rounded,
                    label: '${post.commentCount}',
                    tooltip: 'Comments',
                    onTap: _openComments,
                  ),
                  const SizedBox(height: 14),
                  _ReelRailButton(
                    icon: _saved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    iconColor: _saved ? Colors.amberAccent : Colors.white,
                    label: _saved ? 'Saved' : 'Save',
                    tooltip: _saved ? 'Remove from saved' : 'Save video',
                    onTap: _toggleSaveReel,
                  ),
                  const SizedBox(height: 14),
                  _ReelRailButton(
                    icon: Icons.share_outlined,
                    label: 'Share',
                    tooltip: 'Share video',
                    onTap: () {
                      final shareUrl =
                          'https://ispilo.co.ke/social/posts/${Uri.encodeComponent(post.id)}';
                      final preview = _socialSharePreview(post);
                      IspiloShareSheet.show(
                        context,
                        category: 'VIDEO POST',
                        title: post.displayHandle,
                        subtitle: post.body.isEmpty
                            ? 'ISPilo Social Video'
                            : post.body,
                        url: shareUrl,
                        badge: 'ISPilo Social',
                        previewImageUrl: preview.previewUrl,
                        previewIsVideo: preview.isVideo,
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  _ReelRailButton(
                    icon: Icons.open_in_full_rounded,
                    label: 'Post',
                    tooltip: 'Open post details',
                    onTap: () => context.push(
                      '/social/posts/${Uri.encodeComponent(post.id)}',
                      extra: post,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReelRailButton extends StatelessWidget {
  const _ReelRailButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    this.iconColor = Colors.white,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final Color iconColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.42),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SocialMediaGallery extends StatefulWidget {
  const _SocialMediaGallery({
    required this.media,
    required this.post,
    required this.detailMode,
    this.autoPlayVideos = false,
    this.videoSurface = 'misc',
    this.onDoubleTapLike,
  });

  final List<SocialMedia> media;
  final SocialPost post;
  final bool detailMode;
  final bool autoPlayVideos;
  final String videoSurface;
  final VoidCallback? onDoubleTapLike;

  @override
  State<_SocialMediaGallery> createState() => _SocialMediaGalleryState();
}

class _SocialMediaGalleryState extends State<_SocialMediaGallery> {
  int _page = 0;
  bool _showHeartBurst = false;
  Timer? _heartTimer;

  @override
  void dispose() {
    _heartTimer?.cancel();
    super.dispose();
  }

  void _triggerDoubleTapLike() {
    widget.onDoubleTapLike?.call();
    _heartTimer?.cancel();
    setState(() => _showHeartBurst = true);
    _heartTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _showHeartBurst = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = widget.media.take(4).toList(growable: false);
    final first = media.first;
    final isDesktop = MediaQuery.sizeOf(context).width >= 760;
    final ratio = first.width > 0 && first.height > 0
        ? (first.width / first.height).clamp(.8, 1.78)
        : first.isVideo
        ? (isDesktop ? 16 / 10 : 9 / 14)
        : 4 / 3;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isDesktop ? 620 : double.infinity,
                maxHeight: isDesktop ? 460 : 520,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: ColoredBox(
                  color: Colors.black,
                  child: AspectRatio(
                    aspectRatio: widget.detailMode
                        ? ratio
                        : ratio.clamp(.9, 1.6),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        PageView.builder(
                          itemCount: media.length,
                          onPageChanged: (value) =>
                              setState(() => _page = value),
                          itemBuilder: (context, index) {
                            final item = media[index];
                            if (item.isVideo) {
                              return SocialVideoTile(
                                media: item,
                                surface: widget.videoSurface,
                                autoPlay:
                                    widget.autoPlayVideos && index == _page,
                                onDoubleTap: widget.onDoubleTapLike != null
                                    ? _triggerDoubleTapLike
                                    : null,
                                onOpen: () => _openSocialVideoViewer(
                                  context,
                                  widget.post,
                                  item,
                                ),
                              );
                            }
                            if (MediaViewer.isPdfUrl(item.url)) {
                              return Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: MediaPreviewCard(
                                    url: item.url,
                                    title: widget.post.body.isNotEmpty
                                        ? widget.post.body
                                        : 'Post PDF attachment',
                                    width: 260,
                                    height: 150,
                                    allowDownload: true,
                                  ),
                                ),
                              );
                            }
                            return GestureDetector(
                              onDoubleTap: widget.onDoubleTapLike != null
                                  ? _triggerDoubleTapLike
                                  : null,
                              onTap: () => MediaViewer.showPhoto(
                                context,
                                url: item.url,
                                title: widget.post.displayHandle,
                                subtitle: widget.post.body.isNotEmpty
                                    ? widget.post.body
                                    : null,
                                allowDownload: true,
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  _ResilientImage(
                                    url: item.url,
                                    fit: widget.detailMode
                                        ? BoxFit.contain
                                        : BoxFit.cover,
                                  ),
                                  Positioned(
                                    right: 10,
                                    bottom: 10,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: 0.62,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.open_in_full_rounded,
                                            size: 13,
                                            color: Colors.white,
                                          ),
                                          SizedBox(width: 5),
                                          Text(
                                            'View · Download',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        if (media.length > 1)
                          Positioned(
                            top: 10,
                            right: 10,
                            child: IgnorePointer(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '${_page + 1} / ${media.length}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (_showHeartBurst)
                          const Center(
                            child: IgnorePointer(
                              child: Icon(
                                Icons.favorite_rounded,
                                color: Colors.redAccent,
                                size: 80,
                                shadows: [
                                  Shadow(color: Colors.black45, blurRadius: 20),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (media.length > 1) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var index = 0; index < media.length; index++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: index == _page ? 18 : 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: index == _page
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

({String previewUrl, bool isVideo}) _socialSharePreview(SocialPost post) {
  var imageUrl = '';
  var videoThumb = '';
  var hasVideo = false;
  for (final media in post.media) {
    if (media.isVideo) {
      hasVideo = true;
      if (videoThumb.isEmpty) {
        videoThumb = (media.thumbnailUrl ?? '').trim();
      }
    } else if (imageUrl.isEmpty) {
      imageUrl = media.url.trim();
    }
  }
  if (videoThumb.isNotEmpty) {
    return (previewUrl: videoThumb, isVideo: true);
  }
  return (previewUrl: imageUrl, isVideo: imageUrl.isEmpty && hasVideo);
}

Future<void> _openSocialVideoViewer(
  BuildContext context,
  SocialPost post,
  SocialMedia media,
) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black,
    useSafeArea: false,
    builder: (_) => _SocialVideoViewerDialog(post: post, media: media),
  );
}

class _SocialVideoViewerDialog extends ConsumerStatefulWidget {
  const _SocialVideoViewerDialog({required this.post, required this.media});

  final SocialPost post;
  final SocialMedia media;

  @override
  ConsumerState<_SocialVideoViewerDialog> createState() =>
      _SocialVideoViewerDialogState();
}

class _SocialVideoViewerDialogState
    extends ConsumerState<_SocialVideoViewerDialog> {
  @override
  void initState() {
    super.initState();
    SocialVideoPool.instance.disposeSurface('viewer');
  }

  @override
  void dispose() {
    SocialVideoPool.instance.disposeSurface('viewer');
    super.dispose();
  }

  void _share() {
    final post = widget.post;
    final preview = _socialSharePreview(post);
    IspiloShareSheet.show(
      context,
      category: post.media.any((m) => m.isVideo) ? 'VIDEO POST' : 'SOCIAL POST',
      title: post.displayHandle,
      subtitle: post.body.isEmpty ? 'ISPilo Social Video' : post.body,
      url: 'https://ispilo.co.ke/social/posts/${Uri.encodeComponent(post.id)}',
      badge: 'ISPilo Social',
      previewImageUrl: preview.previewUrl,
      previewIsVideo: preview.isVideo,
    );
  }

  void _comments() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _SocialCommentsSheet(
        postId: widget.post.id,
        initialComments: const [],
        onChanged: () async {},
      ),
    );
  }

  void _openPost() {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.push(
      '/social/posts/${Uri.encodeComponent(widget.post.id)}',
      extra: widget.post,
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          SocialVideoTile(
            media: widget.media,
            surface: 'viewer',
            reel: true,
            autoPlay: true,
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.72),
                    Colors.transparent,
                  ],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconButton(
                        tooltip: 'Close full screen',
                        onPressed: () => Navigator.of(context).pop(),
                        color: Colors.white,
                        icon: const Icon(Icons.close_rounded),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                post.displayHandle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              if (post.body.trim().isNotEmpty)
                                Text(
                                  post.body.trim(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Comments',
                        onPressed: _comments,
                        color: Colors.white,
                        icon: const Icon(Icons.chat_bubble_outline_rounded),
                      ),
                      IconButton(
                        tooltip: 'Share video',
                        onPressed: _share,
                        color: Colors.white,
                        icon: const Icon(Icons.share_outlined),
                      ),
                      IconButton(
                        tooltip: 'Open post details',
                        onPressed: _openPost,
                        color: Colors.white,
                        icon: const Icon(Icons.article_outlined),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void _openAuthorProfile(BuildContext context, SocialPost post, bool isOwner) {
  if (post.authorRole == 'technician' && post.authorProfileId.isNotEmpty) {
    context.push('/technicians/${post.authorProfileId}');
    return;
  }
  if (post.authorRole == 'isp' && post.authorId.isNotEmpty) {
    context.push('/isps/${post.authorId}');
    return;
  }
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (sheetContext) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          0,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: UrlAllowlist.parse(post.authorAvatar) != null
                  ? () => MediaViewer.showProfilePhoto(
                      sheetContext,
                      url: post.authorAvatar,
                      displayName: post.displayHandle,
                      isOwner: isOwner,
                    )
                  : null,
              child: _SocialAuthorAvatar(
                avatarUrl: post.authorAvatar,
                displayHandle: post.displayHandle,
                radius: 38,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              post.displayHandle,
              style: Theme.of(sheetContext).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: AppSpacing.xs),
            Chip(
              label: Text(
                post.authorRole.isEmpty
                    ? 'Community Member'
                    : post.authorRole.toUpperCase(),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (!isOwner && post.authorId.isNotEmpty)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    context.push(
                      '/social/chat/${post.authorId}?name=${Uri.encodeQueryComponent(post.displayHandle)}',
                    );
                  },
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  label: const Text('Message'),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _ResilientImage extends StatelessWidget {
  const _ResilientImage({required this.url, this.fit = BoxFit.contain});
  final String url;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) {
    return SecureMediaImage(
      url: url,
      fit: fit,
      error: const _UnavailableMedia(label: 'Image unavailable'),
    );
  }
}

class _SocialAuthorAvatar extends StatelessWidget {
  const _SocialAuthorAvatar({
    required this.avatarUrl,
    required this.displayHandle,
    required this.radius,
  });

  final String avatarUrl;
  final String displayHandle;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final clean = displayHandle.replaceFirst('@', '').trim();
    final initial = clean.isEmpty ? '?' : clean[0].toUpperCase();
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primaryContainer,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: radius * 0.72,
          fontWeight: FontWeight.w800,
          color: scheme.onPrimaryContainer,
        ),
      ),
    );
    final trusted = UrlAllowlist.parse(avatarUrl);
    if (trusted == null) return fallback;
    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: SecureMediaImage(
          url: avatarUrl,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          loading: fallback,
          error: fallback,
        ),
      ),
    );
  }
}

class _UnavailableMedia extends StatelessWidget {
  const _UnavailableMedia({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.broken_image_outlined),
          const SizedBox(height: 6),
          Text(label),
        ],
      ),
    ),
  );
}

class SocialCreatePostScreen extends ConsumerStatefulWidget {
  const SocialCreatePostScreen({super.key});
  @override
  ConsumerState<SocialCreatePostScreen> createState() =>
      _SocialCreatePostScreenState();
}

class _SocialCreatePostScreenState
    extends ConsumerState<SocialCreatePostScreen> {
  static const _kDraftBodyKey = 'ispilo_social_post_draft_body_v1';
  static const _kDraftPolicyKey = 'ispilo_social_post_draft_policy_v1';
  final _body = TextEditingController();
  final List<XFile> _files = [];
  final Map<String, int> _videoDurationsMs = {};
  final Map<String, String> _uploadedMedia = {};
  static const _maxVideoDuration = Duration(minutes: 3);
  bool _busy = false;
  bool _restoredDraft = false;
  MediaTransferProgress? _uploadProgress;
  int _uploadIndex = 0;
  int? _failedFileIndex;
  Timer? _retryTimer;
  Timer? _draftSaveDebounce;
  String _replyPolicy = 'everyone';

  @override
  void initState() {
    super.initState();
    _loadSavedDraft();
    _body.addListener(_scheduleDraftSave);
  }

  Future<void> _loadSavedDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedBody = prefs.getString(_kDraftBodyKey) ?? '';
      final savedPolicy = prefs.getString(_kDraftPolicyKey) ?? '';
      if (!mounted) return;
      if (savedBody.trim().isNotEmpty && _body.text.isEmpty) {
        _body.text = savedBody;
        _body.selection = TextSelection.collapsed(offset: savedBody.length);
        setState(() {
          _restoredDraft = true;
          if (const {
            'everyone',
            'following',
            'mentioned',
          }.contains(savedPolicy)) {
            _replyPolicy = savedPolicy;
          }
        });
      }
    } catch (_) {}
  }

  void _scheduleDraftSave() {
    _draftSaveDebounce?.cancel();
    _draftSaveDebounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final prefs = await SharedPreferences.getInstance();
        final trimmed = _body.text.trim();
        if (trimmed.isEmpty) {
          await prefs.remove(_kDraftBodyKey);
        } else {
          await prefs.setString(_kDraftBodyKey, _body.text);
          await prefs.setString(_kDraftPolicyKey, _replyPolicy);
        }
      } catch (_) {}
    });
  }

  Future<void> _clearSavedDraft({bool clearField = false}) async {
    _draftSaveDebounce?.cancel();
    if (clearField) _body.clear();
    if (mounted) setState(() => _restoredDraft = false);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kDraftBodyKey);
      await prefs.remove(_kDraftPolicyKey);
    } catch (_) {}
  }

  @override
  void dispose() {
    _draftSaveDebounce?.cancel();
    _retryTimer?.cancel();
    _body.removeListener(_scheduleDraftSave);
    _body.dispose();
    super.dispose();
  }

  String _fileKey(XFile file) => '${file.path}|${file.name}';

  void _scheduleMediaRetry() {
    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 30), () {
      if (mounted && !_busy && _failedFileIndex != null) _post();
    });
  }

  Future<void> _images() async {
    final files = await ImagePicker().pickMultiImage(
      imageQuality: 85,
      maxWidth: 2400,
    );
    final accepted = <XFile>[];
    for (final file in files) {
      final type = _type(file);
      final length = await file.length();
      if (!type.startsWith('image/') ||
          !const {'image/jpeg', 'image/png', 'image/webp'}.contains(type) ||
          length <= 0 ||
          length > 10 * 1024 * 1024) {
        continue;
      }
      accepted.add(file);
    }
    if (!mounted) return;
    if (accepted.length != files.length) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Use JPEG, PNG, or WebP images up to 10 MB.'),
        ),
      );
    }
    if (mounted) {
      setState(() {
        _files.addAll(accepted.take(4 - _files.length));
      });
    }
  }

  Future<void> _video() async {
    if (_files.length >= 4) return;
    final file = await ImagePicker().pickVideo(
      source: ImageSource.gallery,
      maxDuration: _maxVideoDuration,
    );
    if (file == null || !mounted) return;
    final type = _type(file);
    final length = await file.length();
    if (!const {'video/mp4', 'video/quicktime'}.contains(type) ||
        length <= 0 ||
        length > 100 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Use an MP4 or MOV video up to 100 MB.'),
          ),
        );
      }
      return;
    }

    // Probe actual duration so gallery picks over 3 minutes are rejected before upload.
    int durationMs = 0;
    VideoPlayerController? probe;
    try {
      probe = kIsWeb
          ? VideoPlayerController.networkUrl(Uri.parse(file.path))
          : VideoPlayerController.contentUri(Uri.file(file.path));
      await probe.initialize();
      final dur = probe.value.duration;
      durationMs = dur.inMilliseconds;
      if (dur > _maxVideoDuration) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Videos must be 3 minutes (180s) or shorter.'),
            ),
          );
        }
        return;
      }
    } catch (_) {
      // If duration probing is unsupported on this codec/platform, let server enforce.
    } finally {
      await probe?.dispose();
    }

    if (mounted) {
      setState(() {
        _files.add(file);
        if (durationMs > 0) {
          _videoDurationsMs[file.path] = durationMs;
        }
      });
    }
  }

  String _type(XFile file) {
    final name = file.name.toLowerCase();
    if (name.endsWith('.mp4')) return 'video/mp4';
    if (name.endsWith('.mov')) return 'video/quicktime';
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    if (name.endsWith('.jpg') || name.endsWith('.jpeg')) return 'image/jpeg';
    final supplied = file.mimeType?.split(';').first.toLowerCase();
    if (supplied == 'image/jpg') return 'image/jpeg';
    if (supplied != null && supplied.isNotEmpty) return supplied;
    return 'image/jpeg';
  }

  Future<void> _post() async {
    if (_busy || (_body.text.trim().isEmpty && _files.isEmpty)) return;
    setState(() {
      _busy = true;
      _uploadProgress = null;
      _uploadIndex = 0;
      _failedFileIndex = null;
    });
    try {
      final media = <SocialMedia>[];
      for (var i = 0; i < _files.length; i++) {
        final file = _files[i];
        if (mounted) setState(() => _uploadIndex = i + 1);
        final type = _type(file);
        final key = _fileKey(file);
        final url = _uploadedMedia[key] ??= await ref
            .read(mediaRepositoryProvider)
            .upload(
              file,
              type.startsWith('video/')
                  ? MediaKind.socialVideo
                  : MediaKind.socialImage,
              onTransferProgress: (p) {
                if (mounted) setState(() => _uploadProgress = p);
              },
            );
        media.add(
          SocialMedia(
            url: url,
            type: type,
            durationMs: _videoDurationsMs[file.path] ?? 0,
          ),
        );
      }
      await ref
          .read(socialRepositoryProvider)
          .createPost(
            body: _body.text.trim(),
            replyPolicy: _replyPolicy,
            media: media,
          );
      await _clearSavedDraft();
      if (mounted) Navigator.pop(context, true);
    } on MediaUploadFailure catch (e) {
      if (mounted) {
        setState(() => _failedFileIndex ??= _uploadIndex - 1);
        _scheduleMediaRetry();
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } on DioException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not publish. Check your connection and retry.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const AppBackButton(fallback: '/social'),
      title: const Text('Create post'),
      actions: [
        TextButton(onPressed: _busy ? null : _post, child: const Text('Post')),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
        if (_restoredDraft)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Material(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.restore_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Restored your unsent draft',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _clearSavedDraft(clearField: true),
                      child: const Text('Discard'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_busy && _uploadProgress != null) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: _uploadProgress!.totalBytes > 0
                      ? _uploadProgress!.fraction
                      : null,
                ),
                const SizedBox(height: 4),
                Text(
                  _files.length > 1
                      ? 'Uploading $_uploadIndex/${_files.length}: ${_uploadProgress!.formatLabel(isUpload: true)}'
                      : 'Uploading: ${_uploadProgress!.formatLabel(isUpload: true)}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ],
        TextField(
          controller: _body,
          maxLength: 5000,
          minLines: 4,
          maxLines: 12,
          decoration: const InputDecoration(
            hintText: 'What is happening?',
            border: InputBorder.none,
          ),
        ),
        if (_files.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _files.length; i++)
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: _LocalAttachmentPreview(
                        file: _files[i],
                        type: _type(_files[i]),
                      ),
                    ),
                    Positioned(
                      right: -8,
                      top: -8,
                      child: IconButton(
                        onPressed: () => setState(() {
                          final removed = _files.removeAt(i);
                          _uploadedMedia.remove(_fileKey(removed));
                          if (_failedFileIndex == i) _failedFileIndex = null;
                        }),
                        icon: const Icon(Icons.cancel),
                      ),
                    ),
                    if (_failedFileIndex == i)
                      Positioned.fill(
                        child: Center(
                          child: IconButton.filled(
                            tooltip: 'Retry video/image upload',
                            onPressed: _busy ? null : _post,
                            style: IconButton.styleFrom(
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .error,
                              foregroundColor: Theme.of(context)
                                  .colorScheme
                                  .onError,
                            ),
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            IconButton(
              onPressed: _files.length >= 4 ? null : _images,
              icon: const Icon(Icons.photo_library_outlined),
            ),
            IconButton(
              onPressed: _files.length >= 4 ? null : _video,
              icon: const Icon(Icons.video_library_outlined),
            ),
            const Text('Add photos or a video (max 3 min)'),
            const Spacer(),
            DropdownButton<String>(
              value: _replyPolicy,
              items: const [
                DropdownMenuItem(
                  value: 'everyone',
                  child: Text('Everyone can reply'),
                ),
                DropdownMenuItem(
                  value: 'following',
                  child: Text('Following can reply'),
                ),
                DropdownMenuItem(
                  value: 'mentioned',
                  child: Text('Mentioned only'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _replyPolicy = value);
              },
            ),
          ],
        ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    ),
  );
}

class _LocalAttachmentPreview extends StatelessWidget {
  const _LocalAttachmentPreview({required this.file, required this.type});

  final XFile file;
  final String type;

  @override
  Widget build(BuildContext context) {
    if (type.startsWith('video/')) {
      return _LocalVideoPreview(file: file);
    }
    return SizedBox(
      width: 132,
      height: 132,
      child: FutureBuilder<Uint8List>(
        future: file.readAsBytes(),
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return Image.memory(
              snapshot.data!,
              fit: BoxFit.cover,
              cacheWidth: 400,
              errorBuilder: (_, _, _) =>
                  const Icon(Icons.broken_image_outlined),
            );
          }
          if (snapshot.hasError) {
            return const Center(child: Icon(Icons.broken_image_outlined));
          }
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        },
      ),
    );
  }
}

class _LocalVideoPreview extends StatefulWidget {
  const _LocalVideoPreview({required this.file});

  final XFile file;

  @override
  State<_LocalVideoPreview> createState() => _LocalVideoPreviewState();
}

class _LocalVideoPreviewState extends State<_LocalVideoPreview> {
  VideoPlayerController? _controller;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    final controller = kIsWeb
        ? VideoPlayerController.networkUrl(Uri.parse(widget.file.path))
        : VideoPlayerController.contentUri(Uri.file(widget.file.path));
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(0);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (error) {
      await controller.dispose();
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return SizedBox(
      width: 132,
      height: 132,
      child: _error != null
          ? const Center(child: Icon(Icons.videocam_off_outlined))
          : controller == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : Stack(
              fit: StackFit.expand,
              children: [
                FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: controller.value.size.width,
                    height: controller.value.size.height,
                    child: VideoPlayer(controller),
                  ),
                ),
                Center(
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                    ),
                    onPressed: () {
                      setState(() {
                        controller.value.isPlaying
                            ? controller.pause()
                            : controller.play();
                      });
                    },
                    icon: Icon(
                      controller.value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

Future<String?> _askReportReason(BuildContext context) async {
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Report post'),
      content: TextField(
        controller: controller,
        maxLines: 3,
        decoration: const InputDecoration(hintText: 'Tell us what is wrong'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
          child: const Text('Report'),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}

String _relative(DateTime? value) {
  if (value == null) return '';
  final d = DateTime.now().difference(value);
  if (d.inMinutes < 1) return 'now';
  if (d.inHours < 1) return '${d.inMinutes}m';
  if (d.inDays < 1) return '${d.inHours}h';
  return '${d.inDays}d';
}
