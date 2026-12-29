import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/app_tokens.dart';
import '../../../widgets/soft_surface.dart';
import '../../auth/providers.dart';
import '../../auth/widgets/guest_browse_overlay.dart';
import '../../profile/providers.dart';
import '../../media/widgets/secure_media_image.dart';
import '../data/showcase_post_model.dart';
import '../providers.dart';

class ShowcasePostCard extends ConsumerStatefulWidget {
  const ShowcasePostCard({super.key, required this.post, this.onPostDeleted});

  final ShowcasePost post;
  final VoidCallback? onPostDeleted;

  @override
  ConsumerState<ShowcasePostCard> createState() => _ShowcasePostCardState();
}

class _ShowcasePostCardState extends ConsumerState<ShowcasePostCard> {
  bool _expandedDescription = false;
  bool _showComments = false;
  late bool _hasLiked;
  late int _likeCount;
  late int _commentCount;
  late List<PostComment> _comments;
  final _commentController = TextEditingController();
  bool _submittingComment = false;

  @override
  void initState() {
    super.initState();
    _hasLiked = widget.post.hasLiked;
    _likeCount = widget.post.likeCount;
    _commentCount = widget.post.commentCount;
    _comments = List.of(widget.post.comments);
  }

  @override
  void didUpdateWidget(ShowcasePostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post != widget.post) {
      _hasLiked = widget.post.hasLiked;
      _likeCount = widget.post.likeCount;
      _commentCount = widget.post.commentCount;
      _comments = List.of(widget.post.comments);
    }
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  String get _authorProfileRoute =>
      '/social/user/${Uri.encodeComponent(widget.post.userId)}';

  Future<void> _toggleLike() async {
    final allowed = await requireSignedIn(
      context,
      ref,
      next: _authorProfileRoute,
      reason: 'Sign in to like work showcase posts and return to this profile.',
    );
    if (!allowed || !mounted) return;
    final prevLiked = _hasLiked;
    final prevCount = _likeCount;
    setState(() {
      _hasLiked = !_hasLiked;
      _likeCount = _hasLiked
          ? _likeCount + 1
          : (_likeCount - 1).clamp(0, 999999);
    });

    try {
      final res = await ref
          .read(showcaseRepositoryProvider)
          .toggleLike(widget.post.id);
      if (mounted) {
        setState(() {
          _hasLiked = res.liked;
          _likeCount = res.likeCount;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _hasLiked = prevLiked;
          _likeCount = prevCount;
        });
      }
    }
  }

  Future<void> _submitComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;
    final allowed = await requireSignedIn(
      context,
      ref,
      next: _authorProfileRoute,
      reason: 'Sign in to comment on work showcase posts and return to this profile.',
    );
    if (!allowed || !mounted) return;

    setState(() => _submittingComment = true);
    try {
      final newComment = await ref
          .read(showcaseRepositoryProvider)
          .addComment(widget.post.id, text);
      _commentController.clear();
      if (mounted) {
        setState(() {
          _comments.add(newComment);
          _commentCount = _comments.length;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _submittingComment = false);
    }
  }

  Future<void> _deletePost() async {
    final allowed = await requireSignedIn(
      context,
      ref,
      next: _authorProfileRoute,
      reason: 'Sign in to manage your work showcase posts.',
    );
    if (!allowed || !mounted) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete post?'),
        content: const Text(
          'This work showcase post will be permanently removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await ref.read(showcaseRepositoryProvider).deletePost(widget.post.id);
      widget.onPostDeleted?.call();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  void _previewImage(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: InteractiveViewer(
                child: SecureMediaImage(
                  url: url,
                  fit: BoxFit.contain,
                  error: const Center(
                    child: Icon(
                      Icons.broken_image_rounded,
                      size: 48,
                      color: Colors.white70,
                    ),
                  ),
                ),
              ),
            ),
            IconButton.filled(
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasSession = ref.watch(hasSessionProvider).asData?.value ?? false;
    final currentProfile = hasSession
        ? ref.watch(currentProfileProvider).asData?.value
        : null;
    final isAuthor =
        hasSession &&
        currentProfile != null &&
        currentProfile.userId == widget.post.userId;

    final dateStr = _formatDate(widget.post.createdAt);
    final description = widget.post.description.trim();
    final isLong = description.length > 220;
    final displayText = isLong && !_expandedDescription
        ? '${description.substring(0, 220)}...'
        : description;

    return Container(
      decoration: SoftSurface.cardDecoration(context, radius: AppRadius.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── 1. Author Header ──────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: scheme.primaryContainer,
                  child: widget.post.authorAvatar.isEmpty
                      ? Text(
                          widget.post.displayHandle
                                  .replaceFirst('@', '')
                                  .isNotEmpty
                              ? widget.post.displayHandle
                                    .replaceFirst('@', '')[0]
                                    .toUpperCase()
                              : 'P',
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.bold,
                          ),
                        )
                      : SecureMediaAvatar(
                          url: widget.post.authorAvatar,
                          radius: 20,
                          fallback: Text(
                            widget.post.displayHandle
                                    .replaceFirst('@', '')
                                    .isNotEmpty
                                ? widget.post.displayHandle
                                      .replaceFirst('@', '')[0]
                                      .toUpperCase()
                                : 'P',
                          ),
                        ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              widget.post.displayHandle,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: scheme.primary,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Text(
                            dateStr,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.public_rounded,
                            size: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (isAuthor)
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_horiz_rounded),
                    onSelected: (val) {
                      if (val == 'delete') _deletePost();
                    },
                    itemBuilder: (ctx) => const [
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline_rounded,
                              color: Colors.red,
                              size: 18,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Delete post',
                              style: TextStyle(color: Colors.red),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),

          // ── 2. Description (Truncates with Read more) ───────────────────
          if (description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayText,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.4,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (isLong)
                    GestureDetector(
                      onTap: () => setState(
                        () => _expandedDescription = !_expandedDescription,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          _expandedDescription ? 'Show less' : '... Read more',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

          // ── 3. Media Pictures Grid (1 to 3 images max) ─────────────────
          if (widget.post.mediaUrls.isNotEmpty)
            _buildMediaGrid(context, widget.post.mediaUrls),

          // ── 4. Social Counters Row ────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                if (_likeCount > 0) ...[
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.thumb_up_rounded,
                      size: 11,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$_likeCount',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
                const Spacer(),
                if (_commentCount > 0)
                  GestureDetector(
                    onTap: () => setState(() => _showComments = !_showComments),
                    child: Text(
                      '$_commentCount ${_commentCount == 1 ? 'comment' : 'comments'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          const Divider(height: 1, thickness: 0.5),

          // ── 5. Action Buttons (Like & Comment) ─────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                if (hasSession)
                  Expanded(
                    child: TextButton.icon(
                      onPressed: _toggleLike,
                      style: TextButton.styleFrom(
                        foregroundColor: _hasLiked
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                      icon: Icon(
                        _hasLiked
                            ? Icons.thumb_up_rounded
                            : Icons.thumb_up_outlined,
                        size: 18,
                      ),
                      label: Text(_hasLiked ? 'Liked' : 'Like'),
                    ),
                  ),
                Expanded(
                  child: TextButton.icon(
                    onPressed: () =>
                        setState(() => _showComments = !_showComments),
                    style: TextButton.styleFrom(
                      foregroundColor: _showComments
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 18,
                    ),
                    label: Text(
                      hasSession ? 'Comment' : 'View comments (read-only)',
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── 6. Expandable Comments Section ────────────────────────────
          if (_showComments) ...[
            const Divider(height: 1, thickness: 0.5),
            Container(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.25),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_comments.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        hasSession
                            ? 'No comments yet. Write the first comment!'
                            : 'No comments yet.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    for (final comment in _comments) ...[
                      _CommentTile(
                        comment: comment,
                        canDelete:
                            currentProfile != null &&
                            currentProfile.userId == comment.userId,
                        onDelete: () async {
                          await ref
                              .read(showcaseRepositoryProvider)
                              .deleteComment(comment.id);
                          if (mounted) {
                            setState(() {
                              _comments.removeWhere((c) => c.id == comment.id);
                              _commentCount = _comments.length;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 8),
                    ],
                  const SizedBox(height: 8),
                  // Comment input box (signed-in users) or read-only sign-in
                  // prompt for guests so public profiles never write data.
                  if (hasSession)
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: scheme.primaryContainer,
                          child: currentProfile?.avatarUrl.isNotEmpty == true
                              ? SecureMediaAvatar(
                                  url: currentProfile!.avatarUrl,
                                  radius: 16,
                                  fallback: const Text('U'),
                                )
                              : Text(
                                  currentProfile?.name.isNotEmpty == true
                                      ? currentProfile!.name[0].toUpperCase()
                                      : 'U',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onPrimaryContainer,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _commentController,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _submitComment(),
                            decoration: InputDecoration(
                              hintText: 'Write a comment...',
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              filled: true,
                              fillColor: scheme.surface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                                borderSide: BorderSide(
                                  color: scheme.outlineVariant,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                                borderSide: BorderSide(
                                  color: scheme.outlineVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          onPressed: _submittingComment ? null : _submitComment,
                          icon: _submittingComment
                              ? const SizedBox.square(
                                  dimension: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(Icons.send_rounded, color: scheme.primary),
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Icon(
                          Icons.visibility_outlined,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Comments are read-only for guests.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => requireSignedIn(
                            context,
                            ref,
                            next: _authorProfileRoute,
                            reason: 'Sign in to like or comment on work showcase posts.',
                          ),
                          child: const Text('Sign in'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMediaGrid(BuildContext context, List<String> urls) {
    final count = urls.length.clamp(1, 3);
    if (count == 1) {
      return GestureDetector(
        onTap: () => _previewImage(context, urls.first),
        child: Container(
          height: 250,
          color: Colors.black12,
          child: SecureMediaImage(
            url: urls.first,
            fit: BoxFit.cover,
            width: double.infinity,
            error: const Center(
              child: Icon(
                Icons.broken_image_rounded,
                size: 40,
                color: Colors.grey,
              ),
            ),
          ),
        ),
      );
    }

    if (count == 2) {
      return SizedBox(
        height: 200,
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => _previewImage(context, urls[0]),
                child: SecureMediaImage(
                  url: urls[0],
                  fit: BoxFit.cover,
                  height: 200,
                  error: const Icon(Icons.broken_image_rounded),
                ),
              ),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: GestureDetector(
                onTap: () => _previewImage(context, urls[1]),
                child: SecureMediaImage(
                  url: urls[1],
                  fit: BoxFit.cover,
                  height: 200,
                  error: const Icon(Icons.broken_image_rounded),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // 3 images: 1 large on top, 2 on bottom
    return SizedBox(
      height: 280,
      child: Column(
        children: [
          Expanded(
            flex: 6,
            child: GestureDetector(
              onTap: () => _previewImage(context, urls[0]),
              child: SizedBox(
                width: double.infinity,
                child: SecureMediaImage(
                  url: urls[0],
                  fit: BoxFit.cover,
                  error: const Icon(Icons.broken_image_rounded),
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Expanded(
            flex: 4,
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => _previewImage(context, urls[1]),
                    child: SecureMediaImage(
                      url: urls[1],
                      fit: BoxFit.cover,
                      height: double.infinity,
                      error: const Icon(Icons.broken_image_rounded),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: GestureDetector(
                    onTap: () => _previewImage(context, urls[2]),
                    child: SecureMediaImage(
                      url: urls[2],
                      fit: BoxFit.cover,
                      height: double.infinity,
                      error: const Icon(Icons.broken_image_rounded),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 60) {
      final m = diff.inMinutes.clamp(1, 60);
      return '$m ${m == 1 ? 'min' : 'mins'} ago';
    }
    if (diff.inHours < 24) {
      final h = diff.inHours;
      return '$h ${h == 1 ? 'hr' : 'hrs'} ago';
    }
    if (diff.inDays < 7) {
      final d = diff.inDays;
      return '$d ${d == 1 ? 'day' : 'days'} ago';
    }
    return DateFormat('MMM d, yyyy').format(dt);
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    this.canDelete = false,
    this.onDelete,
  });
  final PostComment comment;
  final bool canDelete;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: scheme.primaryContainer,
          child: comment.authorAvatar.isEmpty
              ? Text(
                  comment.displayHandle.replaceFirst('@', '').isNotEmpty
                      ? comment.displayHandle
                            .replaceFirst('@', '')[0]
                            .toUpperCase()
                      : 'U',
                  style: TextStyle(
                    fontSize: 10,
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.bold,
                  ),
                )
              : SecureMediaAvatar(
                  url: comment.authorAvatar,
                  radius: 14,
                  fallback: const Text('U'),
                ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      comment.displayHandle,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      DateFormat('MMM d').format(comment.createdAt),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  comment.content,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
                if (canDelete && onDelete != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: InkWell(
                      onTap: onDelete,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Delete',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.error,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
