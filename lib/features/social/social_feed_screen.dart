import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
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
import '../media/media_repository.dart';
import '../media/widgets/secure_media_image.dart';
import '../mall/providers.dart';
import '../mall/widgets/mall_inline_ad_card.dart';
import '../profile/providers.dart';
import 'data/social_repository.dart';
import 'providers.dart';
import '../../widgets/ispilo_share_sheet.dart';
import 'social_video_pool.dart';

class SocialFeedScreen extends ConsumerStatefulWidget {
  const SocialFeedScreen({super.key, this.initialPostId});
  final String? initialPostId;
  @override
  ConsumerState<SocialFeedScreen> createState() => _SocialFeedScreenState();
}

class _SocialFeedScreenState extends ConsumerState<SocialFeedScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  final ScrollController _scroll = ScrollController();
  int _activeVideoIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging && mounted) setState(() {});
    });
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 500) {
        ref.read(socialFeedProvider(_tab).notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String get _tab => const ['for_you', 'following', 'videos'][_tabs.index];

  List<SocialPost> _prioritizeInitialPost(List<SocialPost> items) {
    final targetId = widget.initialPostId?.trim() ?? '';
    if (targetId.isEmpty) return items;
    final idx = items.indexWhere((p) => p.id == targetId);
    if (idx <= 0) return items;
    return [items[idx], ...items.take(idx), ...items.skip(idx + 1)];
  }

  Future<void> _reload() =>
      ref.read(socialFeedProvider(_tab).notifier).refresh();

  void _syncVideoPreloadOrder(List<SocialPost> posts) {
    final urls = <String>[];
    for (final post in posts) {
      for (final item in post.media) {
        if (item.isVideo && item.url.isNotEmpty) {
          urls.add(item.url);
        }
      }
    }
    SocialVideoPool.instance.setFeedOrder(urls);
    if (urls.isNotEmpty) {
      final first = MediaUrlPolicy.parse(urls.first);
      if (first != null && first.access == MediaAccess.protected) {
        SocialVideoPool.instance
            .acquire(first.original, ref.read(mediaTicketManagerProvider))
            .then((_) {}, onError: (_) {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(connectivityStateProvider.select((s) => s.recoveryTick), (
      prev,
      next,
    ) {
      if (prev != null && next != prev) {
        _reload();
      }
    });
    final feedAsync = ref.watch(socialFeedProvider(_tab));
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('ISPilo Social'),
        actions: [
          const ThemeModeToggleButton(),
          IconButton(
            tooltip: 'Find people',
            onPressed: () => context.push('/social/search'),
            icon: const Icon(Icons.person_search_outlined),
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'For you'),
            Tab(text: 'Following'),
            Tab(text: 'Videos'),
          ],
        ),
      ),
      body: feedAsync.when(
        loading: () => const AppSkeletonList(itemCount: 4, showMediaBox: true),
        error: (err, _) => AppErrorView(
          title: 'Feed unavailable',
          error: err,
          onRetry: () => ref.invalidate(socialFeedProvider(_tab)),
        ),
        data: (feedState) {
          final posts = _prioritizeInitialPost(feedState.posts);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _syncVideoPreloadOrder(posts);
          });
          return RefreshIndicator(
            onRefresh: _reload,
            child: posts.isEmpty
                ? ListView(
                    children: const [
                      SizedBox(height: 220),
                      Center(
                        child: Text('No posts yet. Start the conversation.'),
                      ),
                    ],
                  )
                : _tab == 'videos'
                ? Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: PageView.builder(
                        scrollDirection: Axis.vertical,
                        itemCount: posts.length,
                        onPageChanged: (index) {
                          setState(() => _activeVideoIndex = index);
                          if (index >= posts.length - 2) {
                            ref
                                .read(socialFeedProvider(_tab).notifier)
                                .loadMore();
                          }
                        },
                        itemBuilder: (context, index) => _SocialReelPage(
                          post: posts[index],
                          active: index == _activeVideoIndex,
                        ),
                      ),
                    ),
                  )
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: ListView.separated(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(
                          top: AppSpacing.sm,
                          bottom: 96,
                        ),
                        itemCount:
                            posts.length + (feedState.loadingMore ? 1 : 0),
                        separatorBuilder: (_, _) => const SizedBox(height: 2),
                        itemBuilder: (context, index) {
                          if (index >= posts.length) {
                            return const Padding(
                              padding: EdgeInsets.all(AppSpacing.lg),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          final feedAds =
                              ref
                                  .watch(mallFeedAdsProvider('social_feed'))
                                  .asData
                                  ?.value ??
                              const [];
                          final showAdAfter =
                              feedAds.isNotEmpty && (index + 1) % 5 == 0;
                          if (!showAdAfter) {
                            return SocialPostCard(
                              post: posts[index],
                              onChanged: _reload,
                              autoPlayVideos: _tab == 'for_you',
                            );
                          }
                          final ad =
                              feedAds[((index + 1) ~/ 5 - 1) % feedAds.length];
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SocialPostCard(
                                post: posts[index],
                                onChanged: _reload,
                                autoPlayVideos: _tab == 'for_you',
                              ),
                              MallInlineAdCard(ad: ad),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final created = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => const SocialCreatePostScreen()),
          );
          if (created == true) _reload();
        },
        icon: const Icon(Icons.edit_outlined),
        label: const Text('Post'),
      ),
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
        SocialPostCard(post: post, onChanged: () async {}, detailMode: true),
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
  });
  final SocialPost post;
  final Future<void> Function() onChanged;
  final bool detailMode;
  final bool autoPlayVideos;
  @override
  ConsumerState<SocialPostCard> createState() => _SocialPostCardState();
}

class _SocialPostCardState extends ConsumerState<SocialPostCard> {
  late bool _liked = widget.post.liked;
  late int _likes = widget.post.likeCount;
  bool _busy = false;
  bool _saved = false;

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
      await ref.read(socialRepositoryProvider).updatePost(
        postId: post.id,
        body: nextBody,
        replyPolicy: policy,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Post updated.')),
        );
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
    setState(() => _saved = !_saved);
    try {
      await ref.read(socialRepositoryProvider).togglePostSave(widget.post.id);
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
    setState(() {
      _busy = true;
      _liked = !_liked;
      _likes += _liked ? 1 : -1;
    });
    try {
      await ref.read(socialRepositoryProvider).togglePostLike(widget.post.id);
    } catch (_) {
      if (mounted)
        setState(() {
          _liked = !_liked;
          _likes += _liked ? 1 : -1;
        });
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
                    final meId =
                        ref
                            .watch(currentProfileProvider)
                            .asData
                            ?.value
                            .userId ??
                        '';
                    final isOwner = meId.isNotEmpty && meId == post.authorId;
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
                          final meId =
                              ref
                                  .read(currentProfileProvider)
                                  .asData
                                  ?.value
                                  .userId ??
                              '';
                          _openAuthorProfile(
                            context,
                            post,
                            meId.isNotEmpty && meId == post.authorId,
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
                        Text(
                          post.body,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (action) async {
                    if (action == 'chat')
                      context.push(
                        '/social/chat/${post.authorId}?name=${Uri.encodeQueryComponent(post.displayHandle)}',
                      );
                    if (action == 'profile' || action == 'request')
                      context.push(
                        post.authorRole == 'technician' &&
                                post.authorProfileId.isNotEmpty
                            ? '/technicians/${post.authorProfileId}'
                            : '/isps/${post.authorId}',
                      );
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
                        if (context.mounted)
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Could not save this post.'),
                            ),
                          );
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
                    final me = ref.read(currentProfileProvider).asData?.value;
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
              ),
            if (post.media.isNotEmpty && post.body.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(post.body, style: Theme.of(context).textTheme.bodyLarge),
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
    if (mounted)
      setState(() {
        _loading = true;
        _loadError = null;
      });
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
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Comment could not be sent.')),
        );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _like(int index) async {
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
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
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
                                backgroundColor: commentScheme.primaryContainer,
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
                                  crossAxisAlignment: CrossAxisAlignment.start,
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
                                            final reason =
                                                await _askReportReason(context);
                                            if (reason == null ||
                                                reason.isEmpty) {
                                              return;
                                            }
                                            await ref
                                                .read(socialRepositoryProvider)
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
                                          icon: const Icon(Icons.flag_outlined),
                                        ),
                                        if (comment.authorId !=
                                            (ref
                                                    .read(
                                                      currentProfileProvider,
                                                    )
                                                    .asData
                                                    ?.value
                                                    .userId ??
                                                ''))
                                          IconButton(
                                            tooltip: 'Block author',
                                            iconSize: 18,
                                            onPressed: () async {
                                              try {
                                                await ref
                                                    .read(
                                                      socialRepositoryProvider,
                                                    )
                                                    .blockUser(
                                                      comment.authorId,
                                                    );
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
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
                                                (ref
                                                        .read(
                                                          currentProfileProvider,
                                                        )
                                                        .asData
                                                        ?.value
                                                        .userId ??
                                                    '') ||
                                            (ref
                                                    .read(
                                                      currentProfileProvider,
                                                    )
                                                    .asData
                                                    ?.value
                                                    .role
                                                    .toLowerCase() ==
                                                'admin'))
                                          IconButton(
                                            tooltip: 'Delete comment',
                                            iconSize: 18,
                                            onPressed: () async {
                                              try {
                                                await ref
                                                    .read(
                                                      socialRepositoryProvider,
                                                    )
                                                    .deleteComment(comment.id);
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
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                        SnackBar(
                                                          content: Text(
                                                            AppErrorMapper.message(
                                                              e,
                                                              fallback:
                                                                  'Could not delete comment.',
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

class _SocialReelPage extends ConsumerStatefulWidget {
  const _SocialReelPage({required this.post, required this.active});

  final SocialPost post;
  final bool active;

  @override
  ConsumerState<_SocialReelPage> createState() => _SocialReelPageState();
}

class _SocialReelPageState extends ConsumerState<_SocialReelPage> {
  late bool _liked = widget.post.liked;
  late int _likes = widget.post.likeCount;
  bool _liking = false;

  Future<void> _toggleLike() async {
    if (_liking) return;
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
      if (mounted)
        setState(() {
          _liked = previousLiked;
          _likes = previousLikes;
        });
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
    return ColoredBox(
      color: Colors.black,
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Row(
                children: [
                  _SocialAuthorAvatar(
                    avatarUrl: post.authorAvatar,
                    displayHandle: post.displayHandle,
                    radius: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      post.displayHandle,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Open post',
                    color: Colors.white,
                    onPressed: () => context.push(
                      '/social/posts/${Uri.encodeComponent(post.id)}',
                      extra: post,
                    ),
                    icon: const Icon(Icons.open_in_full_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _SocialVideoTile(
                media: video,
                reel: true,
                autoPlay: active,
                onOpen: () => context.push(
                  '/social/posts/${Uri.encodeComponent(post.id)}',
                  extra: post,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Text(
                post.body.isEmpty ? 'Video post' : post.body,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Row(
                children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: _liking ? null : _toggleLike,
                    icon: Icon(
                      _liked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: _liked ? Colors.redAccent : Colors.white,
                    ),
                    label: Text('$_likes'),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: _openComments,
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: Text('${post.commentCount}'),
                  ),
                  IconButton(
                    tooltip: 'Share video',
                    color: Colors.white,
                    onPressed: () {
                      final shareUrl =
                          'https://ispilo.co.ke/social/posts/${Uri.encodeComponent(post.id)}';
                      IspiloShareSheet.show(
                        context,
                        category: 'VIDEO POST',
                        title: post.displayHandle,
                        subtitle: post.body.isEmpty ? 'ISPilo Social Video' : post.body,
                        url: shareUrl,
                        badge: 'ISPilo Social',
                      );
                    },
                    icon: const Icon(Icons.share_outlined, size: 20),
                  ),
                  const Spacer(),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    onPressed: () => context.push(
                      '/social/posts/${Uri.encodeComponent(post.id)}',
                      extra: post,
                    ),
                    child: const Text('View post'),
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

class _SocialMediaGallery extends StatefulWidget {
  const _SocialMediaGallery({
    required this.media,
    required this.post,
    required this.detailMode,
    required this.autoPlayVideos,
  });

  final List<SocialMedia> media;
  final SocialPost post;
  final bool detailMode;
  final bool autoPlayVideos;

  @override
  State<_SocialMediaGallery> createState() => _SocialMediaGalleryState();
}

class _SocialMediaGalleryState extends State<_SocialMediaGallery> {
  int _page = 0;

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
                    child: PageView.builder(
                      itemCount: media.length,
                      onPageChanged: (value) => setState(() => _page = value),
                      itemBuilder: (context, index) {
                        final item = media[index];
                        if (item.isVideo) {
                          return _SocialVideoTile(
                            media: item,
                            autoPlay: widget.autoPlayVideos,
                            onOpen: widget.detailMode
                                ? null
                                : () => context.push(
                                    '/social/posts/${Uri.encodeComponent(widget.post.id)}',
                                    extra: widget.post,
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
                              _ResilientImage(url: item.url),
                              Positioned(
                                right: 10,
                                bottom: 10,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.62),
                                    borderRadius: BorderRadius.circular(999),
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
      final scheme = Theme.of(sheetContext).colorScheme;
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
            if (post.authorName.isNotEmpty &&
                post.authorName.toLowerCase() !=
                    post.displayHandle.replaceFirst('@', '').toLowerCase()) ...[
              const SizedBox(height: 2),
              Text(
                post.authorName,
                style: Theme.of(sheetContext).textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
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
  const _ResilientImage({required this.url});
  final String url;
  @override
  Widget build(BuildContext context) {
    return SecureMediaImage(
      url: url,
      fit: BoxFit.contain,
      error: const _UnavailableMedia(label: 'Image unavailable'),
    );
  }
}

class _SocialVideoTile extends ConsumerStatefulWidget {
  const _SocialVideoTile({
    required this.media,
    this.onOpen,
    this.autoPlay = false,
    this.reel = false,
  });
  final SocialMedia media;
  final VoidCallback? onOpen;
  final bool autoPlay;
  final bool reel;
  @override
  ConsumerState<_SocialVideoTile> createState() => _SocialVideoTileState();
}

class _SocialVideoTileState extends ConsumerState<_SocialVideoTile> {
  VideoPlayerController? _controller;
  Object? _error;
  bool _muted = SocialVideoPool.instance.userMuted;
  bool _wantPlaying = false;
  ScrollPosition? _scrollPosition;
  Timer? _bufferTimer;
  Timer? _controlsTimer;
  bool _showControls = true;

  @override
  void initState() {
    super.initState();
    _wantPlaying = widget.autoPlay && widget.reel;
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextPosition = widget.reel
        ? null
        : Scrollable.maybeOf(context)?.position;
    if (!identical(nextPosition, _scrollPosition)) {
      _scrollPosition?.removeListener(_updateViewportPlayback);
      _scrollPosition = nextPosition;
      _scrollPosition?.addListener(_updateViewportPlayback);
    }
    if (widget.autoPlay && !widget.reel) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _updateViewportPlayback(),
      );
    }
  }

  @override
  void didUpdateWidget(covariant _SocialVideoTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay == widget.autoPlay) return;
    if (!widget.reel) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _updateViewportPlayback(),
      );
      return;
    }
    _wantPlaying = widget.autoPlay;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (widget.autoPlay) {
      SocialVideoPool.instance.pauseAllExcept(widget.media.url);
      controller.setVolume(_muted ? 0 : 1);
      controller.play();
      _scheduleControlsHide();
    } else {
      controller.pause();
    }
  }

  void _updateViewportPlayback() {
    if (!mounted || !widget.autoPlay || widget.reel) return;
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) return;
    final top = renderObject.localToGlobal(Offset.zero).dy;
    final bottom = top + renderObject.size.height;
    final viewport = MediaQuery.sizeOf(context).height;
    final visible = bottom > viewport * .18 && top < viewport * .78;
    if (visible == _wantPlaying) return;
    _wantPlaying = visible;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (visible) {
      SocialVideoPool.instance.pauseAllExcept(widget.media.url);
      controller.setVolume(_muted ? 0 : 1);
      controller.play();
      _scheduleControlsHide();
      SocialVideoPool.instance.preloadNextFor(
        widget.media.url,
        ref.read(mediaTicketManagerProvider),
      );
    } else {
      controller.pause();
    }
    if (mounted) setState(() {});
  }

  Future<void> _load({bool recover = false}) async {
    final media = MediaUrlPolicy.parse(widget.media.url);
    if (media == null) {
      if (mounted) setState(() => _error = 'unavailable');
      return;
    }
    try {
      final controller = recover
          ? await SocialVideoPool.instance.recover(
              media.original,
              ref.read(mediaTicketManagerProvider),
            )
          : await SocialVideoPool.instance.acquire(
              media.original,
              ref.read(mediaTicketManagerProvider),
            );
      if (!mounted) return;
      controller.addListener(_onPlayerUpdate);
      setState(() {
        _controller = controller;
        _error = null;
        _muted = SocialVideoPool.instance.userMuted;
      });
      if (_wantPlaying && !controller.value.isPlaying) {
        SocialVideoPool.instance.pauseAllExcept(media.original.toString());
        await controller.setVolume(_muted ? 0 : 1);
        await controller.play();
        _scheduleControlsHide();
      }
      // Once current video is ready, silently preload the next video in the feed.
      SocialVideoPool.instance.preloadNextFor(
        widget.media.url,
        ref.read(mediaTicketManagerProvider),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _onPlayerUpdate() {
    if (!mounted) return;
    final c = _controller;
    if (c == null) return;
    if (c.value.hasError && _error == null) {
      setState(() => _error = c.value.errorDescription ?? 'Playback error');
    } else if (c.value.isBuffering && _wantPlaying) {
      _bufferTimer ??= Timer(const Duration(seconds: 8), () {
        _bufferTimer = null;
        if (mounted && (_controller?.value.isBuffering ?? false)) {
          _load(recover: true);
        }
      });
    } else {
      _bufferTimer?.cancel();
      _bufferTimer = null;
      setState(() {});
    }
  }

  void _togglePlayback() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    _controlsTimer?.cancel();
    if (controller.value.isPlaying) {
      _wantPlaying = false;
      controller.pause();
      setState(() => _showControls = true);
      return;
    }
    _wantPlaying = true;
    _showControls = true;
    SocialVideoPool.instance.pauseAllExcept(widget.media.url);
    controller.setVolume(_muted ? 0 : 1);
    controller.play();
    SocialVideoPool.instance.preloadNextFor(
      widget.media.url,
      ref.read(mediaTicketManagerProvider),
    );
    setState(() {});
    _scheduleControlsHide();
  }

  String _formatVideoClock(Duration d) {
    final total = d.inSeconds < 0 ? 0 : d.inSeconds;
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _scheduleControlsHide() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 2), () {
      if (mounted && (_controller?.value.isPlaying ?? false)) {
        setState(() => _showControls = false);
      }
    });
  }

  @override
  void dispose() {
    _bufferTimer?.cancel();
    _controlsTimer?.cancel();
    _scrollPosition?.removeListener(_updateViewportPlayback);
    final c = _controller;
    if (c != null) {
      c.removeListener(_onPlayerUpdate);
      if (c.value.isPlaying) {
        c.pause();
      }
    }
    // Keep controller in SocialVideoPool so resume position & buffer survive scroll.
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Auto-recover & resume from the exact saved position when internet returns.
    ref.listen<int>(connectivityStateProvider.select((s) => s.recoveryTick), (
      prev,
      next,
    ) {
      if (prev != null && next != prev) {
        final c = _controller;
        if (_error != null ||
            c == null ||
            c.value.hasError ||
            c.value.isBuffering) {
          _load(recover: true);
        }
      }
    });

    final c = _controller;
    if (_error != null) {
      return _UnavailableMedia(
        label: 'Video paused (slow or offline network)',
        onRetry: () {
          setState(() => _error = null);
          _load(recover: true);
        },
      );
    }
    if (c == null || !c.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }
    final isBuffering = c.value.isBuffering;
    final hasFirstFrame =
        c.value.position > Duration.zero ||
        (c.value.isPlaying && !c.value.isBuffering);
    final showThumbnail =
        !hasFirstFrame && (widget.media.thumbnailUrl ?? '').trim().isNotEmpty;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _togglePlayback,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (showThumbnail) _ResilientImage(url: widget.media.thumbnailUrl!),
          if (hasFirstFrame)
            widget.reel
                ? FittedBox(
                    fit: BoxFit.contain,
                    child: SizedBox(
                      width: c.value.size.width > 0 ? c.value.size.width : 16,
                      height: c.value.size.height > 0 ? c.value.size.height : 9,
                      child: VideoPlayer(c),
                    ),
                  )
                : Center(
                    child: AspectRatio(
                      aspectRatio: c.value.aspectRatio > 0
                          ? c.value.aspectRatio
                          : 16 / 9,
                      child: VideoPlayer(c),
                    ),
                  ),
          if (isBuffering)
            Container(
              color: Colors.black.withValues(alpha: showThumbnail ? 0.12 : 0.3),
              alignment: Alignment.center,
              child: const SizedBox.square(
                dimension: 34,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              ),
            )
          else if (!c.value.isPlaying || _showControls)
            Center(
              child: AnimatedOpacity(
                opacity: _showControls || !c.value.isPlaying ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: IgnorePointer(
                  ignoring: c.value.isPlaying && !_showControls,
                  child: Container(
                    width: widget.reel ? 64 : 54,
                    height: widget.reel ? 64 : 54,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.52),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.75),
                      ),
                      boxShadow: const [
                        BoxShadow(color: Colors.black26, blurRadius: 16),
                      ],
                    ),
                    child: Icon(
                      c.value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: widget.reel ? 38 : 32,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 10,
            top: 10,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.play_circle_outline_rounded,
                      color: Colors.white,
                      size: 14,
                    ),
                    SizedBox(width: 5),
                    Text(
                      'VIDEO',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (widget.onOpen != null)
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filledTonal(
                tooltip: 'Open post details',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.48),
                  foregroundColor: Colors.white,
                ),
                onPressed: widget.onOpen,
                icon: const Icon(Icons.open_in_full_rounded, size: 19),
              ),
            ),
          if (c.value.duration > Duration.zero)
            Positioned(
              left: 10,
              bottom: 14,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${_formatVideoClock(c.value.position)} / ${_formatVideoClock(c.value.duration)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            right: 8,
            bottom: 14,
            child: Semantics(
              button: true,
              label: _muted ? 'Unmute video' : 'Mute video',
              child: InkWell(
                onTap: () {
                  _muted = !_muted;
                  SocialVideoPool.instance.setUserMuted(_muted);
                  c.setVolume(_muted ? 0 : 1);
                  setState(() {});
                },
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: Colors.black54,
                  child: Icon(
                    _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              height: 5,
              color: Colors.black.withValues(alpha: 0.35),
              alignment: Alignment.center,
              child: VideoProgressIndicator(
                c,
                allowScrubbing: true,
                padding: EdgeInsets.zero,
                colors: VideoProgressColors(
                  playedColor: Theme.of(context).colorScheme.primary,
                  bufferedColor: Colors.white.withValues(alpha: 0.6),
                  backgroundColor: Colors.white.withValues(alpha: 0.22),
                ),
              ),
            ),
          ),
        ],
      ),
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
  const _UnavailableMedia({required this.label, this.onRetry});
  final String label;
  final VoidCallback? onRetry;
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
          if (onRetry != null)
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Retry'),
            ),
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
  final _body = TextEditingController();
  final List<XFile> _files = [];
  final Map<String, int> _videoDurationsMs = {};
  final Map<String, String> _uploadedMedia = {};
  static const _maxVideoDuration = Duration(minutes: 3);
  bool _busy = false;
  MediaTransferProgress? _uploadProgress;
  int _uploadIndex = 0;
  int? _failedFileIndex;
  Timer? _retryTimer;
  String _replyPolicy = 'everyone';
  @override
  void dispose() {
    _retryTimer?.cancel();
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
    if (mounted)
      setState(() {
        _files.addAll(accepted.take(4 - _files.length));
      });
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
      if (mounted) Navigator.pop(context, true);
    } on MediaUploadFailure catch (e) {
      if (mounted) {
        setState(() => _failedFileIndex ??= _uploadIndex - 1);
        _scheduleMediaRetry();
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } on DioException {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not publish. Check your connection and retry.',
            ),
          ),
        );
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
