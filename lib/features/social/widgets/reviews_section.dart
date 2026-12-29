import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../../auth/providers.dart';
import '../../auth/widgets/guest_browse_overlay.dart';
import '../../profile/providers.dart';
import '../data/social_repository.dart';
import '../providers.dart';

/// Follow & Favorite action row for ISP and Technician profile pages.
class FollowFavoriteBar extends ConsumerStatefulWidget {
  const FollowFavoriteBar({
    super.key,
    required this.targetUserId,
    required this.entityType,
    required this.entityId,
  });

  final String targetUserId;
  final String entityType; // 'isp' or 'technician'
  final String entityId;

  @override
  ConsumerState<FollowFavoriteBar> createState() => _FollowFavoriteBarState();
}

class _FollowFavoriteBarState extends ConsumerState<FollowFavoriteBar> {
  bool _busyFollow = false;
  bool _busyFav = false;
  bool? _localFav;

  @override
  Widget build(BuildContext context) {
    final hasSession = ref.watch(hasSessionProvider).asData?.value ?? false;
    final statsAsync = ref.watch(followStatsProvider(widget.targetUserId));
    final favsAsync = hasSession ? ref.watch(myFavoritesProvider) : null;

    final isFavFromServer =
        favsAsync?.asData?.value.any(
          (f) => f.targetId == widget.entityId && f.type == widget.entityType,
        ) ??
        false;
    final isFav = _localFav ?? isFavFromServer;

    final stats = statsAsync.asData?.value;
    final isFollowing = stats?.isFollowing ?? false;
    final followers = stats?.followersCount ?? 0;
    final profileRoute = widget.entityType == 'isp'
        ? '/isps/${Uri.encodeComponent(widget.entityId)}'
        : '/technicians/${Uri.encodeComponent(widget.entityId)}';

    if (!hasSession) {
      return Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Chip(
            visualDensity: VisualDensity.compact,
            avatar: const Icon(Icons.visibility_outlined, size: 16),
            label: Text(
              followers > 0
                  ? '$followers followers · Read-only profile'
                  : 'Read-only profile',
            ),
          ),
          TextButton.icon(
            onPressed: () => requireSignedIn(
              context,
              ref,
              next: profileRoute,
              reason:
                  'Sign in to follow or save this profile and return to it.',
            ),
            icon: const Icon(Icons.login_rounded, size: 17),
            label: const Text('Sign in to follow or save'),
          ),
        ],
      );
    }

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.tonalIcon(
          onPressed: _busyFollow
              ? null
              : () async {
                  setState(() => _busyFollow = true);
                  try {
                    final repo = ref.read(socialRepositoryProvider);
                    if (isFollowing) {
                      await repo.unfollow(widget.targetUserId);
                    } else {
                      await repo.follow(widget.targetUserId);
                    }
                    ref.invalidate(followStatsProvider(widget.targetUserId));
                    ref.invalidate(myFollowStatsProvider);
                    ref.invalidate(myFollowingProvider);
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Could not update follow: $e')),
                      );
                    }
                  } finally {
                    if (mounted) setState(() => _busyFollow = false);
                  }
                },
          icon: Icon(
            isFollowing
                ? Icons.person_remove_outlined
                : Icons.person_add_alt_1_outlined,
            size: 18,
          ),
          label: Text(
            isFollowing ? 'Following ($followers)' : 'Follow ($followers)',
          ),
        ),
        IconButton.filledTonal(
          tooltip: isFav ? 'Remove from favorites' : 'Save to favorites',
          onPressed: _busyFav
              ? null
              : () async {
                  setState(() => _busyFav = true);
                  try {
                    final repo = ref.read(socialRepositoryProvider);
                    if (isFav) {
                      await repo.removeFavorite(
                        widget.entityType,
                        widget.entityId,
                      );
                      _localFav = false;
                    } else {
                      await repo.addFavorite(
                        widget.entityType,
                        widget.entityId,
                      );
                      _localFav = true;
                    }
                    ref.invalidate(myFavoritesProvider);
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Could not update favorite: $e'),
                        ),
                      );
                    }
                  } finally {
                    if (mounted) setState(() => _busyFav = false);
                  }
                },
          icon: Icon(
            isFav ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
          ),
        ),
      ],
    );
  }
}

/// Customer reviews list + submit/delete/report controls for ISP or Technician.
class EntityReviewsSection extends ConsumerStatefulWidget {
  const EntityReviewsSection({
    super.key,
    required this.entityType, // 'isp' or 'technician'
    required this.entityId,
  });

  final String entityType;
  final String entityId;

  @override
  ConsumerState<EntityReviewsSection> createState() =>
      _EntityReviewsSectionState();
}

class _EntityReviewsSectionState extends ConsumerState<EntityReviewsSection> {
  final _commentCtrl = TextEditingController();
  int _rating = 5;
  bool _submitting = false;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitReview() async {
    final comment = _commentCtrl.text.trim();
    if (comment.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a review comment.')),
      );
      return;
    }
    final profileRoute = widget.entityType == 'isp'
        ? '/isps/${Uri.encodeComponent(widget.entityId)}'
        : '/technicians/${Uri.encodeComponent(widget.entityId)}';
    final allowed = await requireSignedIn(
      context,
      ref,
      next: profileRoute,
      reason: 'Sign in to post a review and return to this profile.',
    );
    if (!allowed || !mounted) return;
    setState(() => _submitting = true);
    try {
      final repo = ref.read(socialRepositoryProvider);
      if (widget.entityType == 'isp') {
        await repo.createIspReview(
          ispId: widget.entityId,
          rating: _rating,
          comment: comment,
        );
        ref.invalidate(ispReviewsProvider(widget.entityId));
      } else {
        await repo.createTechnicianReview(
          techId: widget.entityId,
          rating: _rating,
          comment: comment,
        );
        ref.invalidate(technicianReviewsProvider(widget.entityId));
      }
      _commentCtrl.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Review submitted. Thank you!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not submit review: $e')));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _reportReview(ReviewItem item) async {
    final profileRoute = widget.entityType == 'isp'
        ? '/isps/${Uri.encodeComponent(widget.entityId)}'
        : '/technicians/${Uri.encodeComponent(widget.entityId)}';
    final allowed = await requireSignedIn(
      context,
      ref,
      next: profileRoute,
      reason: 'Sign in to report a review and return to this profile.',
    );
    if (!allowed || !mounted) return;
    final ctrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Report review'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Reason',
            hintText: 'Spam, abusive language, false info...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Report'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (reason == null || reason.isEmpty) return;
    try {
      await ref.read(socialRepositoryProvider).reportReview(item.id, reason);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Review reported for moderation.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Report failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasSession = ref.watch(hasSessionProvider).asData?.value ?? false;
    final role = hasSession
        ? ref.watch(sessionRoleProvider).asData?.value?.toLowerCase()
        : null;
    final currentProfile = hasSession
        ? ref.watch(currentProfileProvider).asData?.value
        : null;
    final reviewsAsync = widget.entityType == 'isp'
        ? ref.watch(ispReviewsProvider(widget.entityId))
        : ref.watch(technicianReviewsProvider(widget.entityId));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Customer Reviews',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (role == 'customer') ...[
              Row(
                children: [
                  const Text('Your rating: '),
                  for (var star = 1; star <= 5; star++)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _rating = star),
                      icon: Icon(
                        star <= _rating
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: Colors.amber.shade700,
                      ),
                    ),
                ],
              ),
              TextField(
                controller: _commentCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'Share your experience with speed, reliability, or service...',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: _submitting ? null : _submitReview,
                  child: _submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Post Review'),
                ),
              ),
              const Divider(height: AppSpacing.xl),
            ],
            reviewsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Text(
                'Reviews unavailable right now.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              data: (reviews) {
                if (reviews.isEmpty) {
                  return Text(
                    'No reviews yet. Be the first to share feedback.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final r in reviews)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          child: Text(
                            r.displayHandle.replaceFirst('@', '').isNotEmpty
                                ? r.displayHandle
                                      .replaceFirst('@', '')[0]
                                      .toUpperCase()
                                : 'C',
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(child: Text(r.displayHandle)),
                            Icon(
                              Icons.star_rounded,
                              size: 16,
                              color: Colors.amber.shade700,
                            ),
                            const SizedBox(width: 2),
                            Text(r.rating.toStringAsFixed(1)),
                          ],
                        ),
                        subtitle: Text(r.comment),
                        trailing: !hasSession
                            ? null
                            : PopupMenuButton<String>(
                                itemBuilder: (ctx) => [
                                  const PopupMenuItem(
                                    value: 'helpful',
                                    child: Text('Mark helpful'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'unhelpful',
                                    child: Text('Remove helpful'),
                                  ),
                                  if (currentProfile != null &&
                                      currentProfile.userId == r.authorId)
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Delete review'),
                                    ),
                                  const PopupMenuItem(
                                    value: 'report',
                                    child: Text('Report review'),
                                  ),
                                ],
                                onSelected: (action) async {
                                  final profileRoute =
                                      widget.entityType == 'isp'
                                      ? '/isps/${Uri.encodeComponent(widget.entityId)}'
                                      : '/technicians/${Uri.encodeComponent(widget.entityId)}';
                                  final allowed = await requireSignedIn(
                                    context,
                                    ref,
                                    next: profileRoute,
                                    reason: 'Sign in to manage reviews and return to this profile.',
                                  );
                                  if (!allowed) return;
                                  final repo = ref.read(
                                    socialRepositoryProvider,
                                  );
                                  if (action == 'helpful') {
                                    await repo.react('review', r.id, 'helpful');
                                  } else if (action == 'unhelpful') {
                                    await repo.unreact('review', r.id);
                                  } else if (action == 'delete') {
                                    await repo.deleteReview(r.id);
                                    if (widget.entityType == 'isp') {
                                      ref.invalidate(
                                        ispReviewsProvider(widget.entityId),
                                      );
                                    } else {
                                      ref.invalidate(
                                        technicianReviewsProvider(
                                          widget.entityId,
                                        ),
                                      );
                                    }
                                  } else if (action == 'report') {
                                    await _reportReview(r);
                                  }
                                },
                              ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
