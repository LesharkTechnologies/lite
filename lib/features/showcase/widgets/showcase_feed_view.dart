import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../providers.dart';
import 'create_work_post_sheet.dart';
import 'showcase_post_card.dart';

class ShowcaseFeedView extends ConsumerWidget {
  const ShowcaseFeedView({
    super.key,
    required this.userId,
    this.title = 'Work Showcase & Projects',
    this.subtitle = 'Real installations, cable setups, and customer projects',
    this.canAddPost = false,
  });

  final String userId;
  final String title;
  final String subtitle;
  final bool canAddPost;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final postsAsync = ref.watch(userShowcasePostsProvider(userId));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (canAddPost)
              FilledButton.tonalIcon(
                onPressed: () => CreateWorkPostSheet.show(context, userId: userId),
                icon: const Icon(Icons.add_photo_alternate_rounded, size: 18),
                label: const Text('Add Work'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),

        postsAsync.when(
          loading: () => const _FeedSkeleton(),
          error: (_, _) => Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              children: [
                Icon(Icons.broken_image_outlined, color: scheme.error),
                const SizedBox(width: AppSpacing.sm),
                const Expanded(child: Text('Could not load work showcase posts.')),
                TextButton(
                  onPressed: () => ref.invalidate(userShowcasePostsProvider(userId)),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (posts) {
            if (posts.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(AppSpacing.xl),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.photo_library_outlined,
                      size: 42,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      canAddPost
                          ? 'Share your work with clients'
                          : 'No work posts published yet',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      canAddPost
                          ? 'Upload photos of your recent fiber installations, router setups, or field work.'
                          : 'This provider hasn’t posted any showcase photos yet.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    if (canAddPost) ...[
                      const SizedBox(height: AppSpacing.md),
                      FilledButton.icon(
                        onPressed: () => CreateWorkPostSheet.show(context, userId: userId),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add First Project Post'),
                      ),
                    ],
                  ],
                ),
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, post) in posts.indexed) ...[
                  if (index > 0) const SizedBox(height: AppSpacing.md),
                  ShowcasePostCard(
                    post: post,
                    onPostDeleted: () => ref.invalidate(userShowcasePostsProvider(userId)),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FeedSkeleton extends StatelessWidget {
  const _FeedSkeleton();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 220,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
    );
  }
}
