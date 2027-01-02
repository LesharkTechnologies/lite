import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_status_colors.dart';
import '../../../theme/app_tokens.dart';
import '../../media/widgets/secure_media_image.dart';
import '../../../widgets/soft_surface.dart';
import '../../discovery/data/isp_card.dart';
import '../../discovery/data/job_card.dart';
import '../../discovery/data/technician_card.dart';

/// A raised, tactile 3D sharp block used by the home feeds.
class HomeBlock extends StatelessWidget {
  const HomeBlock({
    super.key,
    required this.child,
    required this.onTap,
    this.padding = const EdgeInsets.all(14),
  });

  final Widget child;
  final VoidCallback onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return SharpBlock(onTap: onTap, padding: padding, child: child);
  }
}

/// A home feed section: a clean header, a capped list, and a "See more"
/// control that expands the same block instead of navigating away.
class HomeFeedSection<T> extends StatefulWidget {
  const HomeFeedSection({
    super.key,
    required this.title,
    required this.items,
    required this.initialCount,
    required this.itemBuilder,
    this.subtitle,
    this.onSeeAll,
    this.seeAllLabel = 'See all',
    this.emptyMessage = 'Nothing to show here yet.',
  });

  final String title;
  final String? subtitle;
  final List<T> items;
  final int initialCount;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final VoidCallback? onSeeAll;
  final String seeAllLabel;
  final String emptyMessage;

  @override
  State<HomeFeedSection<T>> createState() => _HomeFeedSectionState<T>();
}

class _HomeFeedSectionState<T> extends State<HomeFeedSection<T>> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final canExpand = widget.items.length > widget.initialCount;
    final visible = _expanded
        ? widget.items
        : widget.items.take(widget.initialCount).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (widget.subtitle != null && widget.subtitle!.isNotEmpty)
                    Text(
                      widget.subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            if (widget.onSeeAll != null)
              TextButton(
                onPressed: widget.onSeeAll,
                child: Text(widget.seeAllLabel),
              )
            else if (canExpand)
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(_expanded ? 'Show less' : 'See more'),
              )
            else if (widget.items.isNotEmpty)
              Text(
                '${widget.items.length}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        if (widget.items.isEmpty)
          _FeedEmpty(message: widget.emptyMessage)
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 960
                  ? 3
                  : constraints.maxWidth >= 620
                  ? 2
                  : 1;
              if (cols == 1) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, item) in visible.indexed) ...[
                      if (index > 0) const SizedBox(height: AppSpacing.sm),
                      widget.itemBuilder(context, item, index),
                    ],
                  ],
                );
              }
              final gap = AppSpacing.sm;
              final tileWidth =
                  (constraints.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final (index, item) in visible.indexed)
                    SizedBox(
                      width: tileWidth,
                      child: widget.itemBuilder(context, item, index),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

/// Horizontal scrolling feed section showing up to [maxItems] items
/// (optionally pinning [includeLatest] newest items + random remainder)
/// and an optional trailing "See all" card.
class HomeHorizontalSection<T> extends StatefulWidget {
  const HomeHorizontalSection({
    super.key,
    required this.title,
    required this.items,
    required this.itemBuilder,
    this.subtitle,
    this.maxItems = 10,
    this.includeLatest = 0,
    this.height = 205,
    this.cardWidth = 290,
    this.onSeeAll,
    this.seeAllLabel = 'See all',
    this.emptyMessage = 'Nothing to show here yet.',
  });

  final String title;
  final String? subtitle;
  final List<T> items;
  final int maxItems;
  final int includeLatest;
  final double height;
  final double cardWidth;
  final VoidCallback? onSeeAll;
  final String seeAllLabel;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final String emptyMessage;

  @override
  State<HomeHorizontalSection<T>> createState() =>
      _HomeHorizontalSectionState<T>();
}

class _HomeHorizontalSectionState<T> extends State<HomeHorizontalSection<T>> {
  late List<T> _sampled;

  @override
  void initState() {
    super.initState();
    _sampled = _pickItems(widget.items, widget.maxItems, widget.includeLatest);
  }

  @override
  void didUpdateWidget(covariant HomeHorizontalSection<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length ||
        oldWidget.items != widget.items) {
      _sampled = _pickItems(
        widget.items,
        widget.maxItems,
        widget.includeLatest,
      );
    }
  }

  List<T> _pickItems(List<T> source, int maxCount, int includeLatest) {
    if (source.length <= maxCount) return List<T>.of(source);
    final pinnedCount = includeLatest.clamp(0, maxCount);
    final pinned = source.take(pinnedCount).toList();
    final rest = source.skip(pinnedCount).toList()..shuffle(Random());
    final combined = [...pinned, ...rest.take(maxCount - pinnedCount)];
    if (pinnedCount > 0) {
      combined.shuffle(Random());
    }
    return combined;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasSeeAll = widget.onSeeAll != null && _sampled.isNotEmpty;
    final totalCount = _sampled.length + (hasSeeAll ? 1 : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (widget.subtitle != null &&
                      widget.subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (widget.onSeeAll != null)
              TextButton(
                onPressed: widget.onSeeAll,
                child: Text(widget.seeAllLabel),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (_sampled.isEmpty)
          _FeedEmpty(message: widget.emptyMessage)
        else
          SizedBox(
            height: widget.height,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: totalCount,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, index) {
                if (hasSeeAll && index == _sampled.length) {
                  return SizedBox(
                    width: 130,
                    child: InkWell(
                      onTap: widget.onSeeAll,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer.withValues(
                            alpha: 0.45,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.arrow_forward_rounded,
                              color: scheme.primary,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              widget.seeAllLabel,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return SizedBox(
                  width: widget.cardWidth,
                  child: widget.itemBuilder(context, _sampled[index], index),
                );
              },
            ),
          ),
      ],
    );
  }
}

class IspCarouselIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setIndex(int index) => state = index;
}

final ispCarouselIndexProvider =
    NotifierProvider<IspCarouselIndexNotifier, int>(
      IspCarouselIndexNotifier.new,
    );

/// Auto-scrolling (7s) horizontal ISP carousel driven by Riverpod.
/// Center card renders at full size (1.0x) while peeking left/right cards
/// scale to ~3/4 size (0.76x) for a clean status-like focus effect.
class HomeIspZoomCarousel extends ConsumerStatefulWidget {
  const HomeIspZoomCarousel({
    super.key,
    required this.title,
    required this.items,
    required this.onTapItem,
    this.subtitle,
    this.onSeeAll,
    this.seeAllLabel = 'See all',
    this.height = 178,
  });

  final String title;
  final String? subtitle;
  final List<IspCard> items;
  final ValueChanged<IspCard> onTapItem;
  final VoidCallback? onSeeAll;
  final String seeAllLabel;
  final double height;

  @override
  ConsumerState<HomeIspZoomCarousel> createState() =>
      _HomeIspZoomCarouselState();
}

class _HomeIspZoomCarouselState extends ConsumerState<HomeIspZoomCarousel> {
  late final PageController _pageCtrl;
  Timer? _autoTimer;
  bool _userDragging = false;

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController(viewportFraction: 0.72, initialPage: 0);
    _startAutoScroll();
  }

  void _startAutoScroll() {
    _autoTimer?.cancel();
    if (widget.items.length < 2) return;
    _autoTimer = Timer.periodic(const Duration(seconds: 7), (_) {
      if (!mounted || _userDragging || !_pageCtrl.hasClients) return;
      final total = widget.items.length;
      final cur = ref.read(ispCarouselIndexProvider);
      final next = (cur + 1) % total;
      _pageCtrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
      );
      ref.read(ispCarouselIndexProvider.notifier).setIndex(next);
    });
  }

  @override
  void didUpdateWidget(covariant HomeIspZoomCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _startAutoScroll();
    }
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final activeIdx = ref.watch(ispCarouselIndexProvider);
    final count = widget.items.length;
    if (count == 0) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (widget.subtitle != null &&
                      widget.subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (widget.onSeeAll != null)
              TextButton(
                onPressed: widget.onSeeAll,
                child: Text(widget.seeAllLabel),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          height: widget.height,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n is ScrollStartNotification) {
                _userDragging = true;
              } else if (n is ScrollEndNotification) {
                _userDragging = false;
              }
              return false;
            },
            child: PageView.builder(
              controller: _pageCtrl,
              itemCount: count,
              onPageChanged: (idx) =>
                  ref.read(ispCarouselIndexProvider.notifier).setIndex(idx),
              itemBuilder: (context, index) {
                final card = widget.items[index];
                return AnimatedBuilder(
                  animation: _pageCtrl,
                  builder: (context, child) {
                    double page = activeIdx.toDouble();
                    if (_pageCtrl.position.haveDimensions &&
                        _pageCtrl.page != null) {
                      page = _pageCtrl.page!;
                    }
                    final dist = (page - index).abs().clamp(0.0, 1.0);
                    final scale = 1.0 - (dist * 0.24); // center=1.0, side~0.76
                    final opacity = 1.0 - (dist * 0.24);
                    return Center(
                      child: Opacity(
                        opacity: opacity,
                        child: Transform.scale(scale: scale, child: child),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: IspHomeCard(
                      card: card,
                      compact: false,
                      onTap: () => widget.onTapItem(card),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (count > 1) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(count.clamp(0, 8), (i) {
              final selected = i == (activeIdx % count);
              return AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: selected ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: selected ? scheme.primary : scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(999),
                ),
              );
            }),
          ),
        ],
      ],
    );
  }
}

class _FeedEmpty extends StatelessWidget {
  const _FeedEmpty({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: scheme.outlineVariant),
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.25),
      ),
      child: Text(
        message,
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Provider block: logo, name, verification, area, rating, and starting price.
class IspHomeCard extends StatelessWidget {
  const IspHomeCard({
    super.key,
    required this.card,
    required this.onTap,
    this.compact = false,
  });

  final IspCard card;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final location = [
      card.town,
      card.county,
    ].where((value) => value.trim().isNotEmpty).toSet().join(' · ');

    if (compact) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  _BlockAvatar(
                    imageUrl: card.imageUrl,
                    fallbackIcon: Icons.wifi_rounded,
                    rounded: true,
                  ),
                  if (card.identityStatus.toLowerCase().contains('verified'))
                    Positioned(
                      right: -3,
                      bottom: -3,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.verified_rounded,
                          size: 14,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                card.publicName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                location.isNotEmpty ? location : 'Kenya ISP',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (card.rating > 0) ...[
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.star_rounded,
                      size: 13,
                      color: AppStatusColors.of(context).warning,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      card.rating.toStringAsFixed(1),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    }

    return HomeBlock(
      onTap: onTap,
      child: Row(
        children: [
          _BlockAvatar(
            imageUrl: card.imageUrl,
            fallbackIcon: Icons.wifi_rounded,
            rounded: true,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        card.publicName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (card.isVerified) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.verified_rounded,
                        size: 15,
                        color: scheme.primary,
                      ),
                    ],
                  ],
                ),
                if (location.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    location,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.star_rounded, size: 14, color: scheme.tertiary),
                    const SizedBox(width: 2),
                    Text(
                      card.rating > 0 ? card.rating.toStringAsFixed(1) : 'New',
                      style: theme.textTheme.labelSmall,
                    ),
                    if (card.reviewCount > 0) ...[
                      const SizedBox(width: 4),
                      Text(
                        '(${card.reviewCount})',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (card.techniciansCount > 0) ...[
                      const SizedBox(width: 10),
                      Text(
                        '${card.techniciansCount} installers',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (card.startingPrice > 0)
                Text(
                  'KES ${card.startingPrice.toStringAsFixed(0)}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              if (card.startingPrice > 0)
                Text(
                  'from / month',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              const SizedBox(height: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Technician block: avatar, skills, area, availability, and daily job rate.
class TechnicianHomeCard extends StatelessWidget {
  const TechnicianHomeCard({
    super.key,
    required this.technician,
    required this.onTap,
    this.compact = false,
  });

  final TechnicianDirectoryCard technician;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final location = [
      technician.town,
      technician.county,
    ].where((value) => value.trim().isNotEmpty).toSet().join(' · ');
    final detail = [
      if (technician.skills.isNotEmpty) technician.skills.first,
      if (location.isNotEmpty) location,
    ].join(' · ');
    if (compact) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  _BlockAvatar(
                    imageUrl: technician.imageUrl,
                    fallbackIcon: Icons.handyman_rounded,
                    rounded: false,
                  ),
                  if (technician.verified)
                    Positioned(
                      right: -3,
                      bottom: -3,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.verified_rounded,
                          size: 14,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                technician.publicName.isEmpty
                    ? 'Technician'
                    : technician.publicName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                detail.isNotEmpty
                    ? detail
                    : (technician.available ? 'Available' : 'Field tech'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (technician.pricePerHour > 0) ...[
                const SizedBox(height: 4),
                Text(
                  'KES ${technician.pricePerHour.toStringAsFixed(0)}/day',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return HomeBlock(
      onTap: onTap,
      child: Row(
        children: [
          _BlockAvatar(
            imageUrl: technician.imageUrl,
            fallbackIcon: Icons.handyman_rounded,
            rounded: false,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        technician.publicName.isEmpty
                            ? 'Technician'
                            : technician.publicName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (technician.verified) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.verified_rounded,
                        size: 15,
                        color: scheme.primary,
                      ),
                    ],
                  ],
                ),
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: technician.available
                            ? scheme.primary
                            : scheme.outline,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      technician.available ? 'Available' : 'Unavailable',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: technician.available
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    if (technician.jobsDone > 0) ...[
                      const SizedBox(width: 10),
                      Text(
                        '${technician.jobsDone} jobs',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (technician.pricePerHour > 0)
                Text(
                  'KES ${technician.pricePerHour.toStringAsFixed(0)}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              if (technician.pricePerHour > 0)
                Text(
                  '/ day job',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              const SizedBox(height: 2),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Job block: service icon, title, budget, area, and request count.
class JobHomeCard extends StatelessWidget {
  const JobHomeCard({super.key, required this.job, required this.onTap});

  final PublicJobCard job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final budget = job.budget > 0
        ? '${job.currency} ${job.budget.toStringAsFixed(0)}'
        : 'Budget open';
    return HomeBlock(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(
              _jobIcon(job.serviceType.isEmpty ? job.title : job.serviceType),
              size: 20,
              color: scheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (job.customerName.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Customer: ${job.customerName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  job.displayLocation,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _MiniChip(label: budget, highlight: true),
                    _MiniChip(
                      label: job.applicationsCount == 0
                          ? '0 offers'
                          : '${job.applicationsCount} offers',
                    ),
                    _MiniChip(label: job.postedDay),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }

  static IconData _jobIcon(String value) {
    final text = value.toLowerCase();
    if (text.contains('install')) return Icons.router_rounded;
    if (text.contains('repair') || text.contains('fix')) {
      return Icons.build_rounded;
    }
    if (text.contains('cctv') || text.contains('camera')) {
      return Icons.videocam_rounded;
    }
    if (text.contains('network') || text.contains('wifi')) {
      return Icons.wifi_rounded;
    }
    return Icons.work_outline_rounded;
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.label, this.highlight = false});

  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: highlight
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 10.5,
          color: highlight
              ? scheme.onPrimaryContainer
              : scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _BlockAvatar extends StatelessWidget {
  const _BlockAvatar({
    required this.imageUrl,
    required this.fallbackIcon,
    required this.rounded,
  });

  final String? imageUrl;
  final IconData fallbackIcon;
  final bool rounded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = rounded
        ? BorderRadius.circular(AppRadius.sm)
        : BorderRadius.circular(AppRadius.pill);
    return Container(
      width: 44,
      height: 44,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: radius,
      ),
      child: imageUrl == null || imageUrl!.isEmpty
          ? Icon(fallbackIcon, size: 22, color: scheme.onPrimaryContainer)
          : SecureMediaImage(
              url: imageUrl!,
              width: 44,
              height: 44,
              fit: BoxFit.cover,
              error: Icon(
                fallbackIcon,
                size: 22,
                color: scheme.onPrimaryContainer,
              ),
            ),
    );
  }
}

/// Compact accent strip that replaces the large marketing hero on home
/// screens. One line of context and one optional action.
class HomeAccentStrip extends StatelessWidget {
  const HomeAccentStrip({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.onPrimaryContainer),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onPrimaryContainer.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: scheme.onPrimaryContainer,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(actionLabel!),
            ),
        ],
      ),
    );
  }
}

/// Small inline loader that matches the block shape.
class HomeFeedSkeleton extends StatelessWidget {
  const HomeFeedSkeleton({super.key, this.count = 3});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.sm),
          Container(
            height: 76,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
          ),
        ],
      ],
    );
  }
}

/// Compact retry row for a feed that could not load.
class HomeFeedError extends StatelessWidget {
  const HomeFeedError({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: scheme.error),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: Text(message, style: theme.textTheme.bodySmall)),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
