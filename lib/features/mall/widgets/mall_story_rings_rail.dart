import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../../media/widgets/secure_media_image.dart';
import '../data/mall_models.dart';
import '../data/mall_story_progress_store.dart';
import 'mall_story_viewer_screen.dart';

const Color kMallStoryRingGreen = Color(0xFF25D366);

class MallShopStoryGroup {
  const MallShopStoryGroup({
    required this.shopId,
    required this.shopName,
    required this.shopSlug,
    required this.shopAvatarUrl,
    required this.ownerAvatarUrl,
    required this.stories,
    required this.latestTimestamp,
  });

  final String shopId;
  final String shopName;
  final String shopSlug;
  final String shopAvatarUrl;
  final String ownerAvatarUrl;
  final List<MallStory> stories;
  final DateTime latestTimestamp;
}

/// Groups active stories per shop (oldest -> newest within each shop so
/// resuming continues in order), prioritizing shops with unviewed stories.
List<MallShopStoryGroup> groupMallStoriesByShop(
  List<MallStory> stories, {
  MallStoryProgressStore? store,
}) {
  final progress = store ?? MallStoryProgressStore.instance;
  final byShop = <String, List<MallStory>>{};
  for (final s in stories) {
    final key = s.shopId.isNotEmpty ? s.shopId : s.shopName;
    byShop.putIfAbsent(key, () => <MallStory>[]).add(s);
  }

  final groups = <MallShopStoryGroup>[];
  for (final entry in byShop.entries) {
    final items = List<MallStory>.from(entry.value);
    items.sort((a, b) {
      final ta = a.publishedAt ?? a.expiresAt;
      final tb = b.publishedAt ?? b.expiresAt;
      if (ta == null && tb == null) return 0;
      if (ta == null) return -1;
      if (tb == null) return 1;
      return ta.compareTo(tb);
    });
    String shopName = '';
    String shopSlug = '';
    String shopAvatarUrl = '';
    String ownerAvatarUrl = '';
    DateTime latest = DateTime.fromMillisecondsSinceEpoch(0);
    for (final s in items) {
      if (shopName.isEmpty && s.shopName.isNotEmpty) shopName = s.shopName;
      if (shopSlug.isEmpty && s.shopSlug.isNotEmpty) shopSlug = s.shopSlug;
      if (shopAvatarUrl.isEmpty && s.shopAvatarUrl.isNotEmpty) {
        shopAvatarUrl = s.shopAvatarUrl;
      }
      if (ownerAvatarUrl.isEmpty && s.ownerAvatarUrl.isNotEmpty) {
        ownerAvatarUrl = s.ownerAvatarUrl;
      }
      final ts = s.publishedAt ?? s.expiresAt;
      if (ts != null && ts.isAfter(latest)) latest = ts;
    }
    groups.add(
      MallShopStoryGroup(
        shopId: entry.key,
        shopName: shopName.isNotEmpty ? shopName : 'Shop',
        shopSlug: shopSlug,
        shopAvatarUrl: shopAvatarUrl,
        ownerAvatarUrl: ownerAvatarUrl,
        stories: items,
        latestTimestamp: latest,
      ),
    );
  }

  groups.sort((a, b) {
    final aUnviewed = progress.hasUnviewed(a.stories);
    final bUnviewed = progress.hasUnviewed(b.stories);
    if (aUnviewed != bUnviewed) return aUnviewed ? -1 : 1;
    return b.latestTimestamp.compareTo(a.latestTimestamp);
  });
  return groups;
}

List<MallStory> flattenStoryGroups(List<MallShopStoryGroup> groups) {
  final out = <MallStory>[];
  for (final g in groups) {
    out.addAll(g.stories);
  }
  return out;
}

/// 3-tier circular avatar: shop logo -> shop owner profile pic -> letter backup.
class MallShopProfileAvatar extends StatelessWidget {
  const MallShopProfileAvatar({
    super.key,
    required this.shopName,
    this.shopAvatarUrl = '',
    this.ownerAvatarUrl = '',
    this.radius = 28,
  });

  final String shopName;
  final String shopAvatarUrl;
  final String ownerAvatarUrl;
  final double radius;

  static const List<Color> _palette = <Color>[
    Color(0xFF1B5E20),
    Color(0xFF00695C),
    Color(0xFF0277BD),
    Color(0xFF4527A0),
    Color(0xFFAD1457),
    Color(0xFFD84315),
    Color(0xFF4E342E),
    Color(0xFF37474F),
  ];

  String _initials(String raw) {
    final parts = raw
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'S';
    if (parts.length == 1) {
      return parts.first.characters.take(1).toString().toUpperCase();
    }
    return '${parts.first.characters.first}${parts[1].characters.first}'
        .toUpperCase();
  }

  Widget _letterFallback() {
    final label = _initials(shopName);
    final color = _palette[shopName.hashCode.abs() % _palette.length];
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white,
          fontSize: radius * 0.72,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _ownerOrLetter() {
    final owner = ownerAvatarUrl.trim();
    if (owner.isEmpty) return _letterFallback();
    final size = radius * 2;
    return ClipOval(
      child: SecureMediaImage(
        url: owner,
        width: size,
        height: size,
        fit: BoxFit.cover,
        loading: _letterFallback(),
        error: _letterFallback(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shop = shopAvatarUrl.trim();
    if (shop.isEmpty) return _ownerOrLetter();
    final size = radius * 2;
    return ClipOval(
      child: SecureMediaImage(
        url: shop,
        width: size,
        height: size,
        fit: BoxFit.cover,
        loading: _ownerOrLetter(),
        error: _ownerOrLetter(),
      ),
    );
  }
}

/// Horizontal circular WhatsApp-style green rings rail for Mall 24h stories.
///
/// Clicking any shop opens [MallStoryViewerScreen] at that shop's first
/// unviewed story so users always continue from where they left off.
class MallStoryRingsRail extends StatefulWidget {
  const MallStoryRingsRail({
    super.key,
    required this.stories,
    this.listings = const [],
    this.onOpenListing,
    this.ringDiameter = 68,
  });

  final List<MallStory> stories;
  final List<MallListingSummary> listings;
  final ValueChanged<MallListingSummary>? onOpenListing;
  final double ringDiameter;

  @override
  State<MallStoryRingsRail> createState() => _MallStoryRingsRailState();
}

class _MallStoryRingsRailState extends State<MallStoryRingsRail> {
  final MallStoryProgressStore _progress = MallStoryProgressStore.instance;

  @override
  void initState() {
    super.initState();
    _progress.ensureLoaded();
  }

  void _openGroup(
    BuildContext context,
    List<MallShopStoryGroup> groups,
    int groupIndex,
  ) {
    final flat = flattenStoryGroups(groups);
    var offset = 0;
    for (var i = 0; i < groupIndex; i++) {
      offset += groups[i].stories.length;
    }
    final resumeLocal = _progress.firstUnviewedIndex(
      groups[groupIndex].stories,
    );
    final startIndex = (offset + resumeLocal).clamp(0, flat.length - 1);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MallStoryViewerScreen(
          stories: flat,
          initialIndex: startIndex,
          listings: widget.listings,
          onOpenListing: widget.onOpenListing,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.stories.isEmpty) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;
    final viewedColor = Colors.grey.shade400;

    return ListenableBuilder(
      listenable: _progress,
      builder: (context, _) {
        final groups = groupMallStoriesByShop(widget.stories, store: _progress);
        return SizedBox(
          height: widget.ringDiameter + 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: groups.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
            itemBuilder: (context, index) {
              final group = groups[index];
              final viewedFlags = group.stories
                  .map((s) => _progress.isViewed(s.id))
                  .toList(growable: false);
              return InkWell(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                onTap: () => _openGroup(context, groups, index),
                child: SizedBox(
                  width: widget.ringDiameter + 14,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: widget.ringDiameter,
                        height: widget.ringDiameter,
                        child: CustomPaint(
                          painter: _StoryStatusRingPainter(
                            viewedFlags: viewedFlags,
                            unviewedColor: kMallStoryRingGreen,
                            viewedColor: viewedColor,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(4.5),
                            child: MallShopProfileAvatar(
                              shopName: group.shopName,
                              shopAvatarUrl: group.shopAvatarUrl,
                              ownerAvatarUrl: group.ownerAvatarUrl,
                              radius: (widget.ringDiameter - 9) / 2,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        group.shopName,
                        style: textTheme.labelSmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _StoryStatusRingPainter extends CustomPainter {
  const _StoryStatusRingPainter({
    required this.viewedFlags,
    required this.unviewedColor,
    required this.viewedColor,
  });

  final List<bool> viewedFlags;
  final Color unviewedColor;
  final Color viewedColor;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = 3.0;
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final count = viewedFlags.isEmpty ? 1 : viewedFlags.length;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    if (count == 1) {
      paint.color = (viewedFlags.isNotEmpty && viewedFlags.first)
          ? viewedColor
          : unviewedColor;
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2, false, paint);
      return;
    }

    const gapRadians = 0.14;
    final segmentSweep = (math.pi * 2) / count;
    final drawSweep = math.max(0.08, segmentSweep - gapRadians);
    for (var i = 0; i < count; i++) {
      paint.color = viewedFlags[i] ? viewedColor : unviewedColor;
      final start = -math.pi / 2 + i * segmentSweep + gapRadians / 2;
      canvas.drawArc(rect, start, drawSweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StoryStatusRingPainter oldDelegate) {
    if (oldDelegate.unviewedColor != unviewedColor ||
        oldDelegate.viewedColor != viewedColor ||
        oldDelegate.viewedFlags.length != viewedFlags.length) {
      return true;
    }
    for (var i = 0; i < viewedFlags.length; i++) {
      if (oldDelegate.viewedFlags[i] != viewedFlags[i]) return true;
    }
    return false;
  }
}
