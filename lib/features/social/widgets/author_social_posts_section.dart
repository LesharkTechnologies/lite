import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/security/url_allowlist.dart';
import '../../../theme/app_tokens.dart';
import '../../../widgets/soft_surface.dart';
import '../../media/widgets/secure_media_image.dart';
import '../data/social_repository.dart';
import '../providers.dart';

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
    final thumbUrl = firstMedia != null
        ? UrlAllowlist.parse(
            firstMedia.isVideo
                ? (firstMedia.thumbnailUrl ?? '')
                : firstMedia.url,
          )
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
              if (thumbUrl != null) ...[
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
              ] else if (firstMedia != null && firstMedia.isVideo) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.play_circle_outline_rounded,
                      size: 18,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Video post · Tap to watch',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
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
