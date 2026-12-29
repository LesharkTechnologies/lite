import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_providers.dart';
import '../../../core/cache/media_local_store.dart';
import '../../../core/network/media_url_policy.dart';
import '../../../theme/app_tokens.dart';
import '../../../widgets/ispilo_share_sheet.dart';
import '../../auth/providers.dart';
import '../../auth/widgets/guest_browse_overlay.dart';
import '../../media/widgets/secure_media_image.dart';
import '../data/mall_models.dart';
import '../data/mall_story_progress_store.dart';
import '../mall_shop_chat_screen.dart';
import '../mall_shop_storefront_screen.dart';
import '../providers.dart';
import 'mall_cached_video_player.dart';
import 'mall_story_rings_rail.dart';

/// Full-screen, auto-advancing 24-hour Product Story viewer:
/// - Images play for **5 seconds**; videos play up to **1 minute (60s)**.
/// - Preloads the next 2 upcoming stories (images & videos) in the background.
/// - Tap left (35%) for previous, right (65%) for next, hold to pause & release to continue.
/// - Records viewed stories in [MallStoryProgressStore] so rings turn grey and resume.
class MallStoryViewerScreen extends ConsumerStatefulWidget {
  const MallStoryViewerScreen({
    super.key,
    required this.stories,
    this.initialIndex = 0,
    this.listings = const [],
    this.onOpenListing,
    this.imageDuration = const Duration(seconds: 5),
    this.maxVideoDuration = const Duration(seconds: 60),
  });

  final List<MallStory> stories;
  final int initialIndex;
  final List<MallListingSummary> listings;
  final ValueChanged<MallListingSummary>? onOpenListing;
  final Duration imageDuration;
  final Duration maxVideoDuration;

  @override
  ConsumerState<MallStoryViewerScreen> createState() =>
      _MallStoryViewerScreenState();
}

class _MallStoryViewerScreenState extends ConsumerState<MallStoryViewerScreen>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController;
  late final AnimationController _progress;
  final Set<String> _preloadedUrls = <String>{};
  late List<MallStory> _stories;
  late int _currentIndex;
  bool _paused = false;
  bool _muted = false;
  bool _advancing = false;
  bool _loadingMoreStories = false;
  bool _hasMoreStories = true;
  String? _reactionBurstEmoji;
  Timer? _reactionBurstTimer;

  @override
  void initState() {
    super.initState();
    _stories = List<MallStory>.from(widget.stories);
    final maxIdx = _stories.isEmpty ? 0 : _stories.length - 1;
    _currentIndex = widget.initialIndex.clamp(0, maxIdx);
    _pageController = PageController(initialPage: _currentIndex);
    _progress = AnimationController(vsync: this, duration: widget.imageDuration)
      ..addStatusListener(_handleProgressStatus);

    if (_stories.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _activateStory(_currentIndex);
      });
    }
  }

  @override
  void dispose() {
    _reactionBurstTimer?.cancel();
    _progress.removeStatusListener(_handleProgressStatus);
    _progress.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _triggerReactionBurst(String emoji) {
    _reactionBurstTimer?.cancel();
    setState(() => _reactionBurstEmoji = emoji);
    _reactionBurstTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _reactionBurstEmoji = null);
    });
  }

  void _handleProgressStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted && !_paused) {
      _goNext();
    }
  }

  void _activateStory(int index) {
    if (!mounted || index < 0 || index >= _stories.length) return;
    final story = _stories[index];
    MallStoryProgressStore.instance.markViewed(story.id);
    _preloadUpcoming(index);
    if (index >= _stories.length - 2) {
      unawaited(_fetchMoreStories());
    }
    _advancing = false;

    if (story.isVideo && story.mediaUrl.trim().isNotEmpty) {
      // Wait for MallCachedVideoPlayer's onReady callback to start the progress
      // bar with the video's actual duration (capped at 1 minute).
      _progress.stop();
      _progress.value = 0;
      _progress.duration = widget.maxVideoDuration;
    } else {
      _progress.duration = widget.imageDuration;
      _progress.forward(from: 0);
    }
  }

  /// Auto-fetches the next page of active 24h stories when nearing the end.
  Future<void> _fetchMoreStories() async {
    if (_loadingMoreStories || !_hasMoreStories) return;
    _loadingMoreStories = true;
    try {
      final fetched = await ref
          .read(mallRepositoryProvider)
          .fetchActiveStories(limit: 24, offset: _stories.length);
      if (!mounted) return;
      if (fetched.isEmpty) {
        _hasMoreStories = false;
        return;
      }
      final existing = _stories.map((s) => s.id).toSet();
      final additions = fetched
          .where((s) => s.id.isNotEmpty && existing.add(s.id))
          .toList(growable: false);
      if (additions.isEmpty) {
        _hasMoreStories = false;
        return;
      }
      setState(() {
        _stories.addAll(additions);
      });
      if (fetched.length < 24) {
        _hasMoreStories = false;
      }
      _preloadUpcoming(_currentIndex);
    } on Object {
      // Silently stop paging on offline/network errors without disrupting playback.
    } finally {
      _loadingMoreStories = false;
    }
  }

  void _onVideoReady(int storyIndex, Duration actualDuration) {
    if (!mounted || storyIndex != _currentIndex) return;
    final capped =
        actualDuration > Duration.zero &&
            actualDuration < widget.maxVideoDuration
        ? actualDuration
        : widget.maxVideoDuration;
    _progress.duration = capped;
    if (!_paused) {
      _progress.forward(from: 0);
    } else {
      _progress.value = 0;
    }
  }

  void _onVideoEnded(int storyIndex) {
    if (!mounted || storyIndex != _currentIndex || _paused) return;
    _goNext();
  }

  /// Preloads the next 2 stories (both images and videos) into local cache
  /// while the current story is playing.
  void _preloadUpcoming(int index) {
    final tickets = ref.read(mediaTicketManagerProvider);
    for (final offset in const [1, 2]) {
      final nextIdx = index + offset;
      if (nextIdx < 0 || nextIdx >= _stories.length) continue;
      final story = _stories[nextIdx];
      final rawUrl = story.mediaUrl.trim();
      if (rawUrl.isEmpty || !_preloadedUrls.add(rawUrl)) continue;
      final parsed = MediaUrlPolicy.parse(rawUrl);
      if (parsed == null) continue;

      if (story.isVideo) {
        if (MediaLocalStore.instance.isMarkedUnplayable(rawUrl)) continue;
        unawaited(() async {
          try {
            final uri = parsed.access == MediaAccess.protected
                ? (await tickets.resolveDetailed(parsed.original)).uri
                : (parsed.access == MediaAccess.publicMedia
                      ? MediaUrlPolicy.deliveryUri(parsed.objectKey!)
                      : parsed.original);
            await MediaLocalStore.instance.downloadToFile(
              rawUrl,
              uri,
              tier: MediaStorageTier.ephemeralCache,
            );
          } on Object {
            // Best-effort preload; ignore errors.
          }
        }());
      } else if (parsed.access == MediaAccess.protected) {
        unawaited(
          tickets
              .fetchImage(parsed.original)
              .then<void>((_) {}, onError: (_) {}),
        );
      } else {
        final uri = parsed.access == MediaAccess.publicMedia
            ? MediaUrlPolicy.deliveryUri(parsed.objectKey!)
            : parsed.original;
        if (mounted) {
          unawaited(
            precacheImage(
              NetworkImage(uri.toString()),
              context,
            ).catchError((_) {}),
          );
        }
      }
    }
  }

  void _onPageChanged(int index) {
    if (!mounted) return;
    setState(() {
      _currentIndex = index;
      _paused = false;
    });
    _activateStory(index);
  }

  void _goNext() {
    if (_advancing) return;
    _advancing = true;
    if (_currentIndex + 1 < _stories.length) {
      _pageController
          .animateToPage(
            _currentIndex + 1,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() => _advancing = false);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _goPrev() {
    if (_advancing) return;
    if (_currentIndex > 0) {
      _advancing = true;
      _pageController
          .animateToPage(
            _currentIndex - 1,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() => _advancing = false);
    } else {
      setState(() => _paused = false);
      _activateStory(0);
    }
  }

  void _pause() {
    if (_paused) return;
    setState(() => _paused = true);
    _progress.stop();
  }

  void _resume() {
    if (!_paused) return;
    setState(() => _paused = false);
    if (mounted) _progress.forward();
  }

  MallListingSummary? _linkedListingFor(MallStory story) {
    final id = story.listingId;
    if (id == null || id.isEmpty) return null;
    for (final item in widget.listings) {
      if (item.id == id) return item;
    }
    return null;
  }

  void _openLinkedListing(MallListingSummary listing) {
    _progress.stop();
    final cb = widget.onOpenListing;
    Navigator.of(context).pop();
    if (cb != null) cb(listing);
  }

  String _formatStoryAge(DateTime publishedAt) {
    final diff = DateTime.now().difference(publishedAt.toLocal());
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  Future<void> _sendStoryReply(
    MallStory story,
    String text, {
    bool openChatAfter = true,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || story.shopSlug.isEmpty) return;
    final shopRoute = story.shopSlug.isNotEmpty
        ? '/mall/shop/${Uri.encodeComponent(story.shopSlug)}'
        : '/mall';
    final allowed = await requireSignedIn(
      context,
      ref,
      next: shopRoute,
      reason: 'Sign in to reply or react to this shop story.',
    );
    if (!allowed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final repo = ref.read(mallRepositoryProvider);
    final contextLabel = story.listingTitle.isNotEmpty
        ? story.listingTitle
        : (story.caption.isNotEmpty ? story.caption : 'your story');
    try {
      final convId = await repo.openShopChat(story.shopSlug);
      await repo.sendShopChatMessage(
        conversationId: convId,
        body: 'Re: Story ($contextLabel)\n$trimmed',
        referencedListingId: story.listingId,
      );
      if (!mounted) return;
      if (openChatAfter) {
        nav.pop();
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => MallShopChatScreen(
              shopSlug: story.shopSlug,
              shopName: story.shopName.isNotEmpty
                  ? story.shopName
                  : 'Shop Chat',
            ),
          ),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(
            duration: const Duration(milliseconds: 1100),
            content: Text('Sent "$trimmed" to ${story.shopName}'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Sign in to reply or react to this shop story.'),
          ),
        );
      }
    }
  }

  Future<void> _showReplySheet(MallStory story) async {
    final allowed = await requireSignedIn(
      context,
      ref,
      next: story.shopSlug.isNotEmpty
          ? '/mall/shop/${Uri.encodeComponent(story.shopSlug)}'
          : '/mall',
      reason: 'Sign in to reply to this shop story.',
    );
    if (!allowed || !mounted) return;
    _pause();
    final ctrl = TextEditingController();
    final sent = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          MediaQuery.viewInsetsOf(sheetCtx).bottom + AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Reply to ${story.shopName.isNotEmpty ? story.shopName : 'shop'}',
              style: Theme.of(sheetCtx).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              controller: ctrl,
              autofocus: true,
              textInputAction: TextInputAction.send,
              maxLines: 3,
              minLines: 1,
              decoration: const InputDecoration(
                hintText: 'Ask price, availability, or delivery…',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (v) => Navigator.pop(sheetCtx, v),
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              onPressed: () => Navigator.pop(sheetCtx, ctrl.text),
              icon: const Icon(Icons.send_rounded, size: 17),
              label: const Text('Send reply'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (sent != null && sent.trim().isNotEmpty && mounted) {
      await _sendStoryReply(story, sent, openChatAfter: true);
    } else if (mounted) {
      _resume();
    }
  }

  void _openShopStorefront(MallStory story) {
    _progress.stop();
    final nav = Navigator.of(context);
    nav.pop();
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => MallShopStorefrontScreen(
          shopSlug: story.shopSlug,
          shopName: story.shopName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_stories.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
        ),
        body: const Center(
          child: Text(
            'No active stories',
            style: TextStyle(color: Colors.white70),
          ),
        ),
      );
    }

    final story = _stories[_currentIndex];
    final linked = _linkedListingFor(story);
    final signedIn = ref.watch(hasSessionProvider).asData?.value ?? false;
    final nextStory = _currentIndex + 1 < _stories.length
        ? _stories[_currentIndex + 1]
        : null;
    final nextLabel = nextStory == null
        ? ''
        : (nextStory.listingTitle.isNotEmpty
              ? nextStory.listingTitle
              : (nextStory.shopName.isNotEmpty ? nextStory.shopName : 'Story'));

    // Group progress segments for the active shop into one clear timeline.
    final activeShopKey = story.shopId.isNotEmpty
        ? story.shopId
        : story.shopName;
    final shopIndices = <int>[];
    for (var i = 0; i < _stories.length; i++) {
      final s = _stories[i];
      final key = s.shopId.isNotEmpty ? s.shopId : s.shopName;
      if (key == activeShopKey) shopIndices.add(i);
    }
    final localPos = shopIndices.indexOf(_currentIndex);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Swipeable / tappable media layer (pre-builds adjacent page)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) {
              final width = MediaQuery.sizeOf(context).width;
              if (details.globalPosition.dx < width * 0.35) {
                _goPrev();
              } else {
                _goNext();
              }
            },
            onLongPressStart: (_) => _pause(),
            onLongPressEnd: (_) => _resume(),
            onLongPressCancel: _resume,
            onVerticalDragEnd: (details) {
              if ((details.primaryVelocity ?? 0) > 350) {
                Navigator.of(context).maybePop();
              }
            },
            child: PageView.builder(
              controller: _pageController,
              allowImplicitScrolling: true,
              itemCount: _stories.length,
              onPageChanged: _onPageChanged,
              itemBuilder: (context, index) => _StoryMediaCanvas(
                story: _stories[index],
                isActive: index == _currentIndex,
                isPaused: _paused,
                isMuted: _muted,
                onVideoReady: (dur) => _onVideoReady(index, dur),
                onVideoEnded: () => _onVideoEnded(index),
              ),
            ),
          ),

          // 2. Top & bottom gradient scrims for crisp overlay text
          const IgnorePointer(
            child: Column(
              children: [
                SizedBox(
                  height: 150,
                  width: double.infinity,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black87, Colors.transparent],
                      ),
                    ),
                  ),
                ),
                Spacer(),
                SizedBox(
                  height: 220,
                  width: double.infinity,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Colors.black87, Colors.transparent],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 3. Top segmented progress bars & header (above gesture detector)
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    0,
                  ),
                  child: AnimatedBuilder(
                    animation: _progress,
                    builder: (context, _) {
                      return Row(
                        children: List.generate(shopIndices.length, (i) {
                          final value = i < localPos
                              ? 1.0
                              : (i == localPos ? _progress.value : 0.0);
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: i == shopIndices.length - 1 ? 0 : 4,
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: LinearProgressIndicator(
                                  value: value,
                                  minHeight: 3,
                                  backgroundColor: Colors.white30,
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                        Colors.white,
                                      ),
                                ),
                              ),
                            ),
                          );
                        }),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.xs,
                    0,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: kMallStoryRingGreen,
                            width: 2,
                          ),
                        ),
                        child: MallShopProfileAvatar(
                          shopName: story.shopName.isNotEmpty
                              ? story.shopName
                              : 'Shop',
                          shopAvatarUrl: story.shopAvatarUrl,
                          ownerAvatarUrl: story.ownerAvatarUrl,
                          radius: 17,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    story.shopName.isNotEmpty
                                        ? story.shopName
                                        : 'Shop Story',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 15,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (story.publishedAt != null) ...[
                                  const SizedBox(width: 6),
                                  Text(
                                    _formatStoryAge(story.publishedAt!),
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (story.listingTitle.isNotEmpty)
                              Text(
                                story.listingTitle,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      if (story.isVideo)
                        IconButton(
                          onPressed: () => setState(() => _muted = !_muted),
                          icon: Icon(
                            _muted
                                ? Icons.volume_off_outlined
                                : Icons.volume_up_outlined,
                            color: Colors.white,
                            size: 20,
                          ),
                          tooltip: _muted ? 'Unmute' : 'Mute',
                        ),
                      IconButton(
                        onPressed: () {
                          _pause();
                          final slug = story.shopSlug.isNotEmpty
                              ? story.shopSlug
                              : story.shopId;
                          IspiloShareSheet.show(
                            context,
                            category: 'PRODUCT STORY',
                            title: story.shopName.isNotEmpty
                                ? story.shopName
                                : 'ISPilo Mall Story',
                            subtitle: story.listingTitle.isNotEmpty
                                ? story.listingTitle
                                : story.caption,
                            url:
                                'https://mall.ispilo.co.ke/shops/${Uri.encodeComponent(slug)}',
                            inAppRoute:
                                '/mall/shop/${Uri.encodeComponent(slug)}',
                            badge: 'ISPilo Mall',
                          ).whenComplete(_resume);
                        },
                        icon: const Icon(
                          Icons.share_outlined,
                          color: Colors.white,
                          size: 20,
                        ),
                        tooltip: 'Share story',
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          _paused ? 'Paused' : (story.isVideo ? 'VIDEO' : '5s'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${localPos + 1}/${shopIndices.length}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close, color: Colors.white),
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                // 4. Bottom caption, "Up next" hint, and CTA button
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (story.caption.isNotEmpty) ...[
                        Text(
                          story.caption,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                      // Quick reaction & reply bar (signed-in shoppers only)
                      if (signedIn)
                        Row(
                          children: [
                            for (final emoji in const ['❤️', '🔥', '👍', '💰'])
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(999),
                                  onTap: () {
                                    _triggerReactionBurst(emoji);
                                    _sendStoryReply(
                                      story,
                                      emoji,
                                      openChatAfter: false,
                                    );
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.16,
                                      ),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      emoji,
                                      style: const TextStyle(fontSize: 15),
                                    ),
                                  ),
                                ),
                              ),
                            const Spacer(),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.16,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () => _showReplySheet(story),
                              icon: const Icon(
                                Icons.chat_bubble_outline,
                                size: 15,
                              ),
                              label: const Text('Reply'),
                            ),
                          ],
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.visibility_outlined,
                                size: 15,
                                color: Colors.white70,
                              ),
                              SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Read-only story preview · Sign in to reply or react',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: AppSpacing.sm),
                      if (nextStory != null) ...[
                        Row(
                          children: [
                            const Icon(
                              Icons.skip_next_rounded,
                              color: Colors.white70,
                              size: 16,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'Up next: $nextLabel',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      if (linked != null && widget.onOpenListing != null)
                        FilledButton.icon(
                          onPressed: () => _openLinkedListing(linked),
                          icon: const Icon(Icons.open_in_new),
                          label: Text(
                            'View ${linked.title} (${linked.formattedPrice})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        )
                      else if (story.shopSlug.isNotEmpty)
                        FilledButton.icon(
                          onPressed: () => _openShopStorefront(story),
                          icon: const Icon(Icons.storefront_outlined),
                          label: Text(
                            'Visit ${story.shopName.isNotEmpty ? story.shopName : 'Shop'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_reactionBurstEmoji != null)
            IgnorePointer(
              child: Center(
                child: TweenAnimationBuilder<double>(
                  key: ValueKey('$_currentIndex-$_reactionBurstEmoji'),
                  tween: Tween(begin: 0.5, end: 1.35),
                  duration: const Duration(milliseconds: 520),
                  curve: Curves.elasticOut,
                  builder: (_, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      _reactionBurstEmoji!,
                      style: const TextStyle(fontSize: 54),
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

class _StoryMediaCanvas extends StatelessWidget {
  const _StoryMediaCanvas({
    required this.story,
    required this.isActive,
    required this.isPaused,
    required this.isMuted,
    required this.onVideoReady,
    required this.onVideoEnded,
  });

  final MallStory story;
  final bool isActive;
  final bool isPaused;
  final bool isMuted;
  final void Function(Duration actualDuration) onVideoReady;
  final VoidCallback onVideoEnded;

  @override
  Widget build(BuildContext context) {
    if (story.mediaUrl.isNotEmpty && story.isVideo) {
      return MallCachedVideoPlayer(
        key: ValueKey('story-vid-${story.id}-${story.mediaUrl}'),
        url: story.mediaUrl,
        isActive: isActive,
        isPaused: isPaused,
        isMuted: isMuted,
        maxDuration: const Duration(seconds: 60),
        onReady: onVideoReady,
        onEnded: onVideoEnded,
      );
    }

    if (story.mediaUrl.isNotEmpty) {
      return Center(
        child: SecureMediaImage(
          url: story.mediaUrl,
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          loading: const Center(
            child: CircularProgressIndicator(color: Colors.white70),
          ),
          error: const Center(
            child: Icon(
              Icons.broken_image_outlined,
              color: Colors.white54,
              size: 48,
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1E3A2F), Color(0xFF141824)],
        ),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MallShopProfileAvatar(
            shopName: story.shopName.isNotEmpty ? story.shopName : 'Shop',
            shopAvatarUrl: story.shopAvatarUrl,
            ownerAvatarUrl: story.ownerAvatarUrl,
            radius: 42,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            story.listingTitle.isNotEmpty
                ? story.listingTitle
                : (story.shopName.isNotEmpty ? story.shopName : 'Shop Story'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
