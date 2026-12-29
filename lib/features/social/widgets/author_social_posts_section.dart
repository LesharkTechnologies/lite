import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../app/app_providers.dart';
import '../../../core/network/media_url_policy.dart';
import '../../../core/security/url_allowlist.dart';
import '../../../theme/app_tokens.dart';
import '../../../widgets/soft_surface.dart';
import '../../media/widgets/secure_media_image.dart';
import '../data/social_repository.dart';
import '../providers.dart';
import '../social_video_pool.dart';

/// Displays recent Social Feed posts authored by a specific ISP or Technician
/// on their profile detail page. Clicking any post opens `/social?post_id=<id>`
/// with that post at the top and all other posts right below it.
class AuthorSocialPostsSection extends ConsumerStatefulWidget {
  const AuthorSocialPostsSection({
    super.key,
    required this.authorUserId,
    this.authorProfileId = '',
    required this.authorName,
  });

  final String authorUserId;
  final String authorProfileId;
  final String authorName;

  @override
  ConsumerState<AuthorSocialPostsSection> createState() =>
      _AuthorSocialPostsSectionState();
}

class _AuthorSocialPostsSectionState
    extends ConsumerState<AuthorSocialPostsSection> {
  List<SocialPost> _posts = const [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AuthorSocialPostsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.authorUserId != widget.authorUserId ||
        oldWidget.authorProfileId != widget.authorProfileId) {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final page = await ref
          .read(socialRepositoryProvider)
          .feed(tab: 'for_you');
      if (!mounted) return;
      final filtered = page.items
          .where(
            (p) =>
                p.authorId == widget.authorUserId ||
                (widget.authorProfileId.isNotEmpty &&
                    p.authorProfileId == widget.authorProfileId),
          )
          .take(5)
          .toList(growable: false);
      setState(() {
        _posts = filtered;
        _loaded = true;
      });
      final videos = filtered
          .expand((post) => post.media)
          .where((media) => media.isVideo && media.url.isNotEmpty)
          .map((media) => media.url)
          .toList(growable: false);
      if (videos.isNotEmpty) SocialVideoPool.instance.setFeedOrder(videos);
    } catch (_) {
      if (mounted) {
        setState(() {
          _posts = const [];
          _loaded = true;
        });
      }
    }
  }

  String _relative(DateTime? value) {
    if (value == null) return '';
    final d = DateTime.now().difference(value);
    if (d.inMinutes < 1) return 'now';
    if (d.inHours < 1) return '${d.inMinutes}m ago';
    if (d.inDays < 1) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || _posts.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SoftSurface(
      radius: AppRadius.lg,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.dynamic_feed_rounded, color: scheme.primary, size: 20),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Posts by ${widget.authorName}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => context.push('/social'),
                child: const Text('See feed'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (int i = 0; i < _posts.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.sm),
            _buildPostCard(context, _posts[i], theme, scheme),
          ],
        ],
      ),
    );
  }

  Widget _buildPostCard(
    BuildContext context,
    SocialPost post,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    final firstMedia = post.media.isNotEmpty ? post.media.first : null;
    final thumbUrl = firstMedia != null && !firstMedia.isVideo
        ? UrlAllowlist.parse(firstMedia.url)
        : null;

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () =>
            context.push('/social?post_id=${Uri.encodeComponent(post.id)}'),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      post.displayHandle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (post.createdAt != null)
                    Text(
                      _relative(post.createdAt),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              if (post.body.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  post.body,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
              if (firstMedia != null && firstMedia.isVideo) ...[
                const SizedBox(height: 8),
                _ProfileAutoPlayVideo(media: firstMedia),
              ] else if (thumbUrl != null) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: SecureMediaImage(
                      url: thumbUrl.toString(),
                      fit: BoxFit.cover,
                      error: const SizedBox.shrink(),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.favorite_border_rounded,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${post.likeCount}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${post.commentCount}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Open post',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Inline profile video that starts once most of it reaches the central
/// viewport and pauses as soon as the user scrolls it away.
class _ProfileAutoPlayVideo extends ConsumerStatefulWidget {
  const _ProfileAutoPlayVideo({required this.media});

  final SocialMedia media;

  @override
  ConsumerState<_ProfileAutoPlayVideo> createState() =>
      _ProfileAutoPlayVideoState();
}

class _ProfileAutoPlayVideoState extends ConsumerState<_ProfileAutoPlayVideo> {
  VideoPlayerController? _controller;
  ScrollPosition? _scrollPosition;
  Object? _error;
  bool _shouldPlay = false;
  bool _recovering = false;
  bool _autoRecoveryUsed = false;
  int _loadGeneration = 0;
  Duration _recoveryBaselinePosition = Duration.zero;
  bool _muted = SocialVideoPool.instance.userMuted;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context)?.position;
    if (!identical(next, _scrollPosition)) {
      _scrollPosition?.removeListener(_updatePlaybackForViewport);
      _scrollPosition = next;
      _scrollPosition?.addListener(_updatePlaybackForViewport);
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _updatePlaybackForViewport(),
    );
  }

  Future<void> _load({bool recover = false, bool manualRetry = false}) async {
    if (recover && _recovering && !manualRetry) return;
    if (manualRetry) {
      _autoRecoveryUsed = false;
    }
    final parsed = MediaUrlPolicy.parse(widget.media.url);
    if (parsed == null) {
      if (mounted) setState(() => _error = 'Video unavailable');
      return;
    }
    final gen = ++_loadGeneration;
    if (recover) {
      _recovering = true;
    }
    try {
      final controller = recover
          ? await SocialVideoPool.instance.recover(
              parsed.original,
              ref.read(mediaTicketManagerProvider),
              wantPlaying: _shouldPlay,
              muted: _muted,
            )
          : await SocialVideoPool.instance.acquire(
              parsed.original,
              ref.read(mediaTicketManagerProvider),
            );
      if (!mounted || gen != _loadGeneration) return;
      _controller?.removeListener(_playerChanged);
      controller.addListener(_playerChanged);
      _recoveryBaselinePosition = controller.value.position;
      setState(() {
        _controller = controller;
        _error = null;
      });
      await _syncPlayback();
    } catch (error) {
      if (mounted && gen == _loadGeneration) {
        setState(() => _error = error);
      }
    } finally {
      if (gen == _loadGeneration) {
        _recovering = false;
      }
    }
  }

  void _playerChanged() {
    if (!mounted || _recovering) return;
    final value = _controller?.value;
    if (value?.hasError == true) {
      if (_error != null) return;
      if (!_autoRecoveryUsed) {
        _autoRecoveryUsed = true;
        unawaited(_load(recover: true));
      } else {
        setState(() => _error = value?.errorDescription ?? 'Playback error');
      }
    } else {
      if (_autoRecoveryUsed &&
          value != null &&
          value.isInitialized &&
          value.isPlaying &&
          value.position >=
              _recoveryBaselinePosition + const Duration(seconds: 2)) {
        _autoRecoveryUsed = false;
      }
      setState(() {});
    }
  }

  void _updatePlaybackForViewport() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || box.size.height <= 0) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final bottom = top + box.size.height;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final visibleHeight =
        (bottom.clamp(0.0, viewportHeight) - top.clamp(0.0, viewportHeight))
            .clamp(0.0, box.size.height);
    final visibleFraction = visibleHeight / box.size.height;
    final center = top + box.size.height / 2;
    final shouldPlay =
        visibleFraction >= .60 &&
        center >= viewportHeight * .22 &&
        center <= viewportHeight * .78;
    if (_shouldPlay == shouldPlay) return;
    _shouldPlay = shouldPlay;
    _syncPlayback();
  }

  Future<void> _syncPlayback() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (_shouldPlay) {
      SocialVideoPool.instance.pauseAllExcept(widget.media.url);
      await controller.setVolume(_muted ? 0 : 1);
      await controller.play();
      SocialVideoPool.instance.preloadNextFor(
        widget.media.url,
        ref.read(mediaTicketManagerProvider),
      );
    } else if (controller.value.isPlaying) {
      await controller.pause();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    ++_loadGeneration;
    _scrollPosition?.removeListener(_updatePlaybackForViewport);
    final controller = _controller;
    controller?.removeListener(_playerChanged);
    if (controller?.value.isPlaying == true) controller?.pause();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ratio = widget.media.width > 0 && widget.media.height > 0
        ? (widget.media.width / widget.media.height).clamp(.75, 1.78)
        : 16 / 9;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: ratio.toDouble(),
        child: ColoredBox(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if ((widget.media.thumbnailUrl ?? '').isNotEmpty)
                SecureMediaImage(
                  url: widget.media.thumbnailUrl!,
                  fit: BoxFit.cover,
                  error: const SizedBox.shrink(),
                ),
              if (_error != null)
                Center(
                  child: FilledButton.tonalIcon(
                    onPressed: () {
                      setState(() => _error = null);
                      _load(recover: true, manualRetry: true);
                    },
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Retry video'),
                  ),
                )
              else if (controller == null || !controller.value.isInitialized)
                const Center(child: CircularProgressIndicator(strokeWidth: 2))
              else ...[
                Center(
                  child: AspectRatio(
                    aspectRatio: controller.value.aspectRatio > 0
                        ? controller.value.aspectRatio
                        : ratio.toDouble(),
                    child: VideoPlayer(controller),
                  ),
                ),
                if (controller.value.isBuffering)
                  const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                Center(
                  child: IconButton.filled(
                    tooltip: controller.value.isPlaying
                        ? 'Pause video'
                        : 'Play video',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black45,
                    ),
                    onPressed: () {
                      _shouldPlay = !controller.value.isPlaying;
                      _syncPlayback();
                    },
                    icon: Icon(
                      controller.value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: IconButton.filled(
                    tooltip: _muted ? 'Unmute video' : 'Mute video',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                    ),
                    onPressed: () {
                      setState(() => _muted = !_muted);
                      SocialVideoPool.instance.setUserMuted(_muted);
                      controller.setVolume(_muted ? 0 : 1);
                    },
                    icon: Icon(
                      _muted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      color: Colors.white,
                      size: 19,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
