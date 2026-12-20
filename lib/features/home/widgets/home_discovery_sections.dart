import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_providers.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../theme/app_tokens.dart';
import '../../../widgets/soft_surface.dart';
import '../../mall/data/mall_models.dart';
import '../../mall/mall_product_detail_screen.dart';
import '../../mall/providers.dart';
import '../../mall/widgets/mall_inline_ad_card.dart';
import '../../media/widgets/secure_media_image.dart';
import '../../social/providers.dart';
import '../../social/data/social_repository.dart';
import '../../social/social_feed_screen.dart';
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
  });

  final String id;
  final String title;
  final String body;
  final int answerCount;
  final String authorName;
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
              (m) => HomeStackQuestion(
                id: '${m['id'] ?? ''}'.trim(),
                title: '${m['title'] ?? ''}'.trim(),
                body: '${m['body'] ?? ''}'.trim(),
                answerCount: (m['answer_count'] as num?)?.toInt() ?? 0,
                authorName: '${m['author_name'] ?? 'Community member'}'.trim(),
              ),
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
                          Text(
                            listing.shopName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontSize: 10,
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
    required this.subtitle,
    required this.route,
    required this.badge,
    this.socialPost,
  });

  final bool isSocial;
  final String title;
  final String subtitle;
  final String route;
  final String badge;
  final SocialPost? socialPost;
}

/// Bottom mixed feed: 5 random Social posts + 5 random Stack questions shuffled
/// together. Renders nothing when both sources are empty.
class HomeCommunityMixSection extends ConsumerWidget {
  const HomeCommunityMixSection({super.key, required this.seed});

  final int seed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final socialPosts = shuffleHomeItems(
      ref.watch(socialFeedProvider('for_you')).asData?.value.posts ?? const [],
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
          subtitle: p.authorName.isNotEmpty
              ? p.authorName
              : 'ISPilo Social member',
          badge: 'Social',
          route: '/social/posts/${Uri.encodeComponent(p.id)}',
          socialPost: p,
        ),
      for (final q in stackQuestions)
        _MixedCommunityItem(
          isSocial: false,
          title: q.title,
          subtitle: '${q.answerCount} answers · ${q.authorName}',
          badge: 'Stack Q&A',
          route: '/stack/questions/${Uri.encodeComponent(q.id)}',
        ),
    ], seed ^ 101);

    if (mixed.isEmpty) return const SizedBox.shrink();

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
                post: item.socialPost!,
                onChanged: () async {
                  ref.invalidate(socialFeedProvider('for_you'));
                },
              )
            else
              RaisedPanel(
                padding: EdgeInsets.zero,
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: item.isSocial
                        ? scheme.secondaryContainer
                        : scheme.primaryContainer,
                    child: Icon(
                      item.isSocial
                          ? Icons.dynamic_feed_outlined
                          : Icons.forum_outlined,
                      size: 19,
                      color: item.isSocial
                          ? scheme.onSecondaryContainer
                          : scheme.onPrimaryContainer,
                    ),
                  ),
                  title: Text(
                    item.title.isNotEmpty ? item.title : item.badge,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    item.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: Chip(
                    label: Text(
                      item.badge,
                      style: const TextStyle(fontSize: 10.5),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  onTap: () => context.push(item.route),
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}
