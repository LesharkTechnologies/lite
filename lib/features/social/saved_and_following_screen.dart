import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/security/url_allowlist.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import '../auth/providers.dart';
import '../media/widgets/secure_media_image.dart';
import 'providers.dart';
import 'social_feed_screen.dart';

class SavedAndFollowingScreen extends ConsumerWidget {
  const SavedAndFollowingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(sessionRoleProvider).asData?.value?.toLowerCase();
    final savedPostsAsync = ref.watch(mySavedSocialPostsProvider);
    final favsAsync = ref.watch(myFavoritesProvider);
    final followingAsync = ref.watch(myFollowingProvider);
    final followersAsync = ref.watch(myFollowersProvider);
    final referralsAsync = role == 'customer'
        ? ref.watch(myReferralsProvider)
        : null;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return DefaultTabController(
      key: ValueKey(role == 'customer'),
      length: role == 'customer' ? 5 : 4,
      child: Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('Saved & Network'),
          bottom: TabBar(
            isScrollable: true,
            tabs: [
              const Tab(text: 'Saved posts'),
              const Tab(text: 'Saved providers'),
              const Tab(text: 'Following'),
              const Tab(text: 'Followers'),
              if (role == 'customer') const Tab(text: 'Referrals'),
            ],
          ),
        ),
        body: ResponsivePageFrame(
          child: TabBarView(
            children: [
              savedPostsAsync.when(
                loading: () => const _SocialListSkeleton(),
                error: (_, _) => SystemStateView(
                  variant: SystemStateVariant.offline,
                  statusLabel: 'Saved posts unavailable',
                  title: 'Could not load saved posts',
                  body: 'Check your connection and try again.',
                  primaryLabel: 'Try again',
                  onPrimary: () => ref.invalidate(mySavedSocialPostsProvider),
                ),
                data: (posts) => RefreshIndicator(
                  onRefresh: () =>
                      ref.refresh(mySavedSocialPostsProvider.future),
                  child: posts.isEmpty
                      ? _SocialEmptyState(
                          icon: Icons.bookmarks_outlined,
                          message: 'No saved Social posts or videos yet.',
                          ctaLabel: 'Explore ISPilo Social',
                          onCta: () => context.push('/social'),
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          itemCount: posts.length,
                          itemBuilder: (_, idx) => SocialPostCard(
                            post: posts[idx],
                            autoPlayVideos: false,
                            videoSurface: 'saved',
                            onChanged: () async =>
                                ref.invalidate(mySavedSocialPostsProvider),
                          ),
                        ),
                ),
              ),
              favsAsync.when(
                loading: () => const _SocialListSkeleton(),
                error: (_, _) => SystemStateView(
                  variant: SystemStateVariant.offline,
                  statusLabel: 'Saved unavailable',
                  title: 'Could not load saved items',
                  body: 'Check your connection and try again.',
                  primaryLabel: 'Try again',
                  onPrimary: () => ref.invalidate(myFavoritesProvider),
                ),
                data: (items) {
                  return RefreshIndicator(
                    onRefresh: () => ref.refresh(myFavoritesProvider.future),
                    child: items.isEmpty
                        ? _SocialEmptyState(
                            icon: Icons.bookmark_border_rounded,
                            message: 'No saved providers or technicians yet.',
                            ctaLabel: 'Explore marketplace',
                            onCta: () => context.go('/'),
                          )
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(AppSpacing.md),
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: AppSpacing.sm),
                            itemBuilder: (ctx, i) {
                              final item = items[i];
                              return Card(
                                child: ListTile(
                                  leading: Icon(
                                    item.type == 'technician'
                                        ? Icons.handyman_outlined
                                        : Icons.wifi_rounded,
                                  ),
                                  title: Text(item.name),
                                  subtitle: Text(item.subtitle),
                                  trailing: IconButton(
                                    tooltip: 'Remove',
                                    icon: const Icon(
                                      Icons.bookmark_remove_outlined,
                                    ),
                                    onPressed: () async {
                                      try {
                                        await ref
                                            .read(socialRepositoryProvider)
                                            .removeFavorite(
                                              item.type,
                                              item.targetId,
                                            );
                                        ref.invalidate(myFavoritesProvider);
                                      } catch (_) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Could not remove saved item.',
                                              ),
                                            ),
                                          );
                                        }
                                      }
                                    },
                                  ),
                                  onTap: () {
                                    if (item.type == 'technician') {
                                      context.push(
                                        '/technicians/${item.targetId}',
                                      );
                                    } else {
                                      context.push(
                                        '/providers/${item.targetId}',
                                      );
                                    }
                                  },
                                ),
                              );
                            },
                          ),
                  );
                },
              ),
              followingAsync.when(
                loading: () => const _SocialListSkeleton(),
                error: (_, _) => SystemStateView(
                  variant: SystemStateVariant.offline,
                  statusLabel: 'Network unavailable',
                  title: 'Could not load following',
                  body: 'Check your connection and try again.',
                  primaryLabel: 'Try again',
                  onPrimary: () => ref.invalidate(myFollowingProvider),
                ),
                data: (items) {
                  return RefreshIndicator(
                    onRefresh: () => ref.refresh(myFollowingProvider.future),
                    child: items.isEmpty
                        ? _SocialEmptyState(
                            icon: Icons.people_outline_rounded,
                            message: 'Not following anyone yet.',
                            ctaLabel: 'Browse providers',
                            onCta: () => context.go('/'),
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(AppSpacing.md),
                            itemCount: items.length,
                            itemBuilder: (ctx, i) {
                              final u = items[i];
                              final uri = UrlAllowlist.parse(u.avatarUrl ?? '');
                              final clean = u.displayHandle
                                  .replaceFirst('@', '')
                                  .trim();
                              final initial = clean.isEmpty
                                  ? '?'
                                  : clean[0].toUpperCase();
                              return ListTile(
                                leading: CircleAvatar(
                                  child: uri == null
                                      ? Text(initial)
                                      : SecureMediaAvatar(
                                          url: uri.toString(),
                                          radius: 20,
                                          fallback: Text(initial),
                                        ),
                                ),
                                title: Text(u.displayHandle),
                                subtitle: Text(u.subtitle),
                                trailing: OutlinedButton(
                                  onPressed: () async {
                                    try {
                                      await ref
                                          .read(socialRepositoryProvider)
                                          .unfollow(u.id);
                                      ref.invalidate(myFollowingProvider);
                                      ref.invalidate(myFollowStatsProvider);
                                    } catch (_) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Could not unfollow. Please try again.',
                                                ),
                                              ),
                                            );
                                      }
                                    }
                                  },
                                  child: const Text('Unfollow'),
                                ),
                              );
                            },
                          ),
                  );
                },
              ),
              followersAsync.when(
                loading: () => const _SocialListSkeleton(),
                error: (_, _) => SystemStateView(
                  variant: SystemStateVariant.offline,
                  statusLabel: 'Network unavailable',
                  title: 'Could not load followers',
                  body: 'Check your connection and try again.',
                  primaryLabel: 'Try again',
                  onPrimary: () => ref.invalidate(myFollowersProvider),
                ),
                data: (items) {
                  return RefreshIndicator(
                    onRefresh: () => ref.refresh(myFollowersProvider.future),
                    child: items.isEmpty
                        ? const _SocialEmptyState(
                            icon: Icons.group_outlined,
                            message: 'No followers yet.',
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(AppSpacing.md),
                            itemCount: items.length,
                            itemBuilder: (ctx, i) {
                              final u = items[i];
                              final uri = UrlAllowlist.parse(u.avatarUrl ?? '');
                              final clean = u.displayHandle
                                  .replaceFirst('@', '')
                                  .trim();
                              final initial = clean.isEmpty
                                  ? '?'
                                  : clean[0].toUpperCase();
                              return ListTile(
                                leading: CircleAvatar(
                                  child: uri == null
                                      ? Text(initial)
                                      : SecureMediaAvatar(
                                          url: uri.toString(),
                                          radius: 20,
                                          fallback: Text(initial),
                                        ),
                                ),
                                title: Text(u.displayHandle),
                                subtitle: Text(u.subtitle),
                              );
                            },
                          ),
                  );
                },
              ),
              if (role == 'customer' && referralsAsync != null)
                referralsAsync.when(
                  loading: () => const _SocialListSkeleton(),
                  error: (_, _) => SystemStateView(
                    variant: SystemStateVariant.offline,
                    statusLabel: 'Referrals unavailable',
                    title: 'Could not load referrals',
                    body: 'Check your connection and try again.',
                    primaryLabel: 'Try again',
                    onPrimary: () => ref.invalidate(myReferralsProvider),
                  ),
                  data: (summary) => RefreshIndicator(
                    onRefresh: () => ref.refresh(myReferralsProvider.future),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      children: [
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Invite Friends & Earn Rewards',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  'Share your referral code with neighbours looking for fast internet.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.md),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(
                                          AppSpacing.md,
                                        ),
                                        decoration: BoxDecoration(
                                          color: scheme.surfaceContainerHighest,
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.md,
                                          ),
                                        ),
                                        child: Text(
                                          summary.code.isEmpty
                                              ? 'N/A'
                                              : summary.code,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                                letterSpacing: 1.2,
                                              ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    FilledButton.icon(
                                      onPressed: summary.code.isEmpty
                                          ? null
                                          : () async {
                                              await Clipboard.setData(
                                                ClipboardData(
                                                  text: summary.code,
                                                ),
                                              );
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'Referral code copied.',
                                                    ),
                                                  ),
                                                );
                                              }
                                            },
                                      icon: const Icon(
                                        Icons.copy_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Copy'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceAround,
                                  children: [
                                    _StatChip(
                                      label: 'Referred',
                                      value: '${summary.referredCount}',
                                    ),
                                    _StatChip(
                                      label: 'Completed',
                                      value: '${summary.completedCount}',
                                    ),
                                    _StatChip(
                                      label: 'Points',
                                      value: '${summary.rewardPoints}',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SocialListSkeleton extends StatelessWidget {
  const _SocialListSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: 5,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (_, _) => const Row(
        children: [
          SkeletonBox(width: 44, height: 44, radius: 22),
          SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 150, height: 14),
                SizedBox(height: 8),
                SkeletonBox(width: 220, height: 12),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SocialEmptyState extends StatelessWidget {
  const _SocialEmptyState({
    required this.icon,
    required this.message,
    this.ctaLabel,
    this.onCta,
  });

  final IconData icon;
  final String message;
  final String? ctaLabel;
  final VoidCallback? onCta;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 80),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            children: [
              Icon(
                icon,
                size: 48,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(message, textAlign: TextAlign.center),
              if (ctaLabel != null && onCta != null) ...[
                const SizedBox(height: AppSpacing.md),
                OutlinedButton(onPressed: onCta, child: Text(ctaLabel!)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
