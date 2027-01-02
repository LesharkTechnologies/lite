import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_providers.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/security/url_allowlist.dart';
import '../../../theme/app_tokens.dart';
import '../../../widgets/soft_surface.dart';
import '../../mall/data/mall_models.dart';
import '../../mall/mall_product_detail_screen.dart';
import '../../mall/providers.dart';
import '../../mall/widgets/mall_inline_ad_card.dart';
import '../../mall/widgets/mall_story_rings_rail.dart';
import '../../media/widgets/secure_media_image.dart';
import '../../social/providers.dart';
import '../../social/data/social_repository.dart';
import '../../social/social_feed_screen.dart';
import '../../social/social_video_pool.dart';
import 'home_feed.dart';
import 'home_kit.dart';

/// Seed bumped on every pull-to-refresh across all workspace homepages so
/// Sponsored, Mall products, ISPs, Technicians, and the Social+Stack mix
/// re-randomize (ISP Briefings stay in chronological noticeboard order).
class HomeRefreshSeedNotifier extends Notifier<int> {
  @override
  int build() => DateTime.now().microsecondsSinceEpoch;

  void bump() => state = DateTime.now().microsecondsSinceEpoch;
}

final homeRefreshSeedProvider = NotifierProvider<HomeRefreshSeedNotifier, int>(
  HomeRefreshSeedNotifier.new,
);

/// Deterministic shuffle seeded by refresh cycle so pull-to-refresh presents
/// fresh ordering on every home page (except ISP Briefings).
List<T> shuffleHomeItems<T>(List<T> source, int seed) {
  if (source.length <= 1) return source;
  final copy = List<T>.from(source);
  copy.shuffle(math.Random(seed));
  return copy;
}

/// Shared Stack question summary for homepage Community & Q&A mix.
class HomeStackQuestion {
  const HomeStackQuestion({
    required this.id,
    required this.title,
    required this.body,
    required this.answerCount,
    required this.authorName,
    this.authorUsername = '',
    this.authorAvatar = '',
    this.imageUrls = const [],
  });

  final String id;
  final String title;
  final String body;
  final int answerCount;
  final String authorName;
  final String authorUsername;
  final String authorAvatar;
  final List<String> imageUrls;

  String get displayHandle {
    final u = authorUsername.trim();
    if (u.isNotEmpty) return u.startsWith('@') ? u : '@$u';
    return authorName;
  }
}

final homeStackQuestionsProvider =
    FutureProvider.autoDispose<List<HomeStackQuestion>>((ref) async {
      try {
        final res = await ref
            .watch(safeDioProvider)
            .get<Object?>(
              '/stack/questions',
              queryParameters: const {'limit': 20},
            );
        final raw = res.data;
        List<dynamic> list = const [];
        if (raw is List) {
          list = raw;
        } else if (raw is Map) {
          final data = raw['data'];
          if (data is List) {
            list = data;
          } else if (data is Map && data['questions'] is List) {
            list = data['questions'] as List;
          } else if (data is Map && data['items'] is List) {
            list = data['items'] as List;
          }
        }
        return list
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .map(
              (m) {
                final rawAtts = m['attachments'];
                final imgs = <String>[];
                if (rawAtts is List) {
                  for (final att in rawAtts) {
                    if (att is String && att.trim().isNotEmpty) {
                      imgs.add(att.trim());
                    } else if (att is Map) {
                      final u = (att['media_url'] ?? att['url'] ?? '')
                          .toString()
                          .trim();
                      if (u.isNotEmpty) imgs.add(u);
                    }
                  }
                }
                return HomeStackQuestion(
                  id: '${m['id'] ?? ''}'.trim(),
                  title: '${m['title'] ?? ''}'.trim(),
                  body: '${m['body'] ?? ''}'.trim(),
                  answerCount: (m['answer_count'] as num?)?.toInt() ?? 0,
                  authorName: '${m['author_name'] ?? 'Community member'}'
                      .trim(),
                  authorUsername:
                      '${m['author_username'] ?? m['username'] ?? ''}'.trim(),
                  authorAvatar:
                      '${m['author_avatar'] ?? m['avatar_url'] ?? ''}'.trim(),
                  imageUrls: imgs,
                );
              },
            )
            .where((q) => q.id.isNotEmpty && q.title.isNotEmpty)
            .toList(growable: false);
      } catch (_) {
        return const [];
      }
    });

/// Shared prominent Universal Search bar shown on every workspace homepage.
class HomeUniversalSearchBar extends ConsumerWidget {
  const HomeUniversalSearchBar({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return TextField(
      readOnly: true,
      onTap: () => context.push('/search'),
      decoration: InputDecoration(
        hintText: ref.strings.universalSearch,
        prefixIcon: const Icon(Icons.search_rounded),
        filled: true,
        fillColor: scheme.surfaceContainerLow,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        contentPadding: EdgeInsets.symmetric(vertical: compact ? 7 : 11),
      ),
    );
  }
}

/// Horizontal sponsored deals carousel. Renders nothing if there are no ads.
class HomeSponsoredStrip extends ConsumerWidget {
  const HomeSponsoredStrip({super.key, required this.seed});

  final int seed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(mallEnabledProvider)) return const SizedBox.shrink();
    final mallAsync = ref.watch(mallDiscoveryProvider);
    final items = shuffleHomeItems(
      mallAsync.asData?.value.sponsored ?? const <MallSponsoredItem>[],
      seed ^ 11,
    );
    if (items.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: SizedBox(
        height: 92,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: items.length.clamp(0, 6),
          separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
          itemBuilder: (context, index) =>
              SizedBox(width: 300, child: MallInlineAdCard(ad: items[index])),
        ),
      ),
    );
  }
}

/// Horizontal Mall product rail (up to 20 randomized items). Renders nothing
/// when Mall is disabled or no products are uploaded yet.
class HomeMallProductsRail extends ConsumerWidget {
  const HomeMallProductsRail({super.key, required this.seed});

  final int seed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(mallEnabledProvider)) return const SizedBox.shrink();
    final mallAsync = ref.watch(mallDiscoveryProvider);
    final listings = shuffleHomeItems(
      mallAsync.asData?.value.listings ?? const <MallListingSummary>[],
      seed ^ 29,
    ).take(20).toList(growable: false);
    if (listings.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: HomeHorizontalSection<MallListingSummary>(
        title: 'Mall products (${listings.length})',
        subtitle: 'Fresh picks across shops',
        items: listings,
        maxItems: 20,
        height: 186,
        cardWidth: 146,
        onSeeAll: () => context.push('/mall'),
        seeAllLabel: 'See all',
        emptyMessage: '',
        itemBuilder: (context, item, _) => _HomeMallProductCard(
          listing: item,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => MallProductDetailScreen(initialListing: item),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeMallProductCard extends StatelessWidget {
  const _HomeMallProductCard({required this.listing, required this.onTap});

  final MallListingSummary listing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final img = listing.primaryImageUrl.trim();
    return Container(
      decoration: SoftSurface.cardDecoration(context, radius: 16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 92,
              width: double.infinity,
              child: img.isNotEmpty
                  ? SecureMediaImage(url: img, fit: BoxFit.cover)
                  : Container(
                      color: scheme.surfaceContainerHighest,
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.storefront_outlined,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      listing.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          listing.formattedPrice,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (listing.shopName.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                MallShopProfileAvatar(
                                  shopName: listing.shopName,
                                  shopAvatarUrl: listing.shopLogoUrl,
                                  ownerAvatarUrl: listing.shopOwnerAvatarUrl,
                                  radius: 7,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    listing.shopName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                              ],
                            ),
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
    );
  }
}

class _MixedCommunityItem {
  const _MixedCommunityItem({
    required this.isSocial,
    required this.title,
    this.body = '',
    required this.subtitle,
    required this.route,
    required this.badge,
    this.authorHandle = '',
    this.authorAvatar = '',
    this.imageUrls = const [],
    this.socialPost,
  });

  final bool isSocial;
  final String title;
  final String body;
  final String subtitle;
  final String route;
  final String badge;
  final String authorHandle;
  final String authorAvatar;
  final List<String> imageUrls;
  final SocialPost? socialPost;
}

/// Bottom mixed feed: 5 random Social posts + 5 random Stack questions shuffled
/// together. Renders nothing when both sources are empty.
///
/// Removes duplicate posts (same id) and re-uploads of the same video file so
/// a video is never shown twice on Home.
List<SocialPost> _uniqueHomePosts(List<SocialPost> posts) {
  final seenIds = <String>{};
  final seenMedia = <String>{};
  final out = <SocialPost>[];
  for (final post in posts) {
    if (!seenIds.add(post.id)) continue;
    final video = post.media.where((m) => m.isVideo && m.url.isNotEmpty);
    if (video.isNotEmpty) {
      final key = video.first.url.split('?').first;
      if (!seenMedia.add(key)) continue;
    }
    out.add(post);
  }
  return out;
}

/// Bottom mixed feed (see [_uniqueHomePosts]).
class HomeCommunityMixSection extends ConsumerWidget {
  const HomeCommunityMixSection({super.key, required this.seed});

  final int seed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final socialPosts = shuffleHomeItems(
      _uniqueHomePosts(
        ref.watch(socialFeedProvider('for_you')).asData?.value.posts ??
            const <SocialPost>[],
      ),
      seed ^ 47,
    ).take(5);
    final stackQuestions = shuffleHomeItems(
      ref.watch(homeStackQuestionsProvider).asData?.value ??
          const <HomeStackQuestion>[],
      seed ^ 73,
    ).take(5);

    final mixed = shuffleHomeItems(<_MixedCommunityItem>[
      for (final p in socialPosts)
        _MixedCommunityItem(
          isSocial: true,
          title: p.body.replaceAll(RegExp(r'\s+'), ' ').trim(),
          subtitle: p.displayHandle.isNotEmpty
              ? p.displayHandle
              : 'ISPilo Social member',
          badge: 'Social',
          route: '/social/posts/${Uri.encodeComponent(p.id)}',
          socialPost: p,
        ),
      for (final q in stackQuestions)
        _MixedCommunityItem(
          isSocial: false,
          title: q.title,
          body: q.body.replaceAll(RegExp(r'\s+'), ' ').trim(),
          subtitle: '${q.answerCount} answers · ${q.displayHandle}',
          badge: 'Stack Q&A',
          authorHandle: q.displayHandle,
          authorAvatar: q.authorAvatar,
          imageUrls: q.imageUrls,
          route: '/stack/questions/${Uri.encodeComponent(q.id)}',
        ),
    ], seed ^ 101);

    if (mixed.isEmpty) return const SizedBox.shrink();

    final homeVideoUrls = <String>[
      for (final item in mixed)
        if (item.socialPost != null)
          for (final m in item.socialPost!.media)
            if (m.isVideo && m.url.isNotEmpty) m.url,
    ];
    if (homeVideoUrls.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        SocialVideoPool.instance.setFeedOrder(homeVideoUrls, surface: 'home');
      });
    }

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HomeSectionHeader(
            title: 'Community & Q&A',
            subtitle: 'Random picks from Social & Stack',
            actionLabel: 'Explore',
            onAction: () => context.push('/social'),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final item in mixed) ...[
            if (item.socialPost != null)
              SocialPostCard(
                key: ValueKey('home-social-${item.socialPost!.id}'),
                post: item.socialPost!,
                autoPlayVideos: true,
                videoSurface: 'home',
                onChanged: () async {
                  ref.invalidate(socialFeedProvider('for_you'));
                },
              )
            else
              RaisedPanel(
                padding: EdgeInsets.zero,
                child: Builder(
                  builder: (context) {
                    final avatarUri = UrlAllowlist.parse(item.authorAvatar);
                    final clean = item.authorHandle.replaceFirst('@', '').trim();
                    final initial = clean.isEmpty ? 'Q' : clean[0].toUpperCase();
                    final hasBody = item.body.isNotEmpty;
                    final showSeparateTitle =
                        hasBody &&
                        item.title.isNotEmpty &&
                        item.title.toLowerCase() != item.body.toLowerCase();
                    return InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      onTap: () => context.push(item.route),
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: scheme.primaryContainer,
                              foregroundColor: scheme.onPrimaryContainer,
                              child: avatarUri == null
                                  ? Text(
                                      initial,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    )
                                  : SecureMediaAvatar(
                                      url: avatarUri.toString(),
                                      radius: 20,
                                      fallback: Text(
                                        initial,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.subtitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Chip(
                                        label: Text(
                                          item.badge,
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                          ),
                                        ),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    ],
                                  ),
                                  if (showSeparateTitle) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      item.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ],
                                  const SizedBox(height: 4),
                                  Text(
                                    hasBody
                                        ? item.body
                                        : (item.title.isNotEmpty
                                              ? item.title
                                              : item.badge),
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: showSeparateTitle
                                          ? FontWeight.w500
                                          : FontWeight.w600,
                                      height: 1.35,
                                    ),
                                  ),
                                  if (item.imageUrls.isNotEmpty) ...[
                                    const SizedBox(height: AppSpacing.sm),
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 420,
                                        maxHeight: 220,
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: AspectRatio(
                                          aspectRatio: 16 / 10,
                                          child: SecureMediaImage(
                                            url: item.imageUrls.first,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}
