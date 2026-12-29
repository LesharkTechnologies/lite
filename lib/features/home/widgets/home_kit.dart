import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/security/url_allowlist.dart';
import '../../media/widgets/secure_media_image.dart';
import '../../../theme/app_tokens.dart';
import '../../../widgets/brand_mark.dart';
import '../../../widgets/theme_mode_toggle_button.dart';
import '../../auth/providers.dart';
import '../../chat/providers.dart';

/// Shared, theme-driven building blocks for every role's Home tab so the
/// customer, technician and ISP homes look and behave the same. Nothing here
/// hard-codes a colour: tones resolve through the active [ColorScheme], so
/// light, dark and system themes all stay consistent.

enum HomeTone { primary, secondary, tertiary, neutral, alert }

({Color bg, Color fg}) _toneColors(ColorScheme scheme, HomeTone tone) {
  switch (tone) {
    case HomeTone.primary:
      return (bg: scheme.primaryContainer, fg: scheme.onPrimaryContainer);
    case HomeTone.secondary:
      return (bg: scheme.secondaryContainer, fg: scheme.onSecondaryContainer);
    case HomeTone.tertiary:
      return (bg: scheme.tertiaryContainer, fg: scheme.onTertiaryContainer);
    case HomeTone.alert:
      return (bg: scheme.errorContainer, fg: scheme.onErrorContainer);
    case HomeTone.neutral:
      return (bg: scheme.surfaceContainerHighest, fg: scheme.onSurfaceVariant);
  }
}

/// One shortcut in the quick-action grid.
class HomeQuickItem {
  const HomeQuickItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tone = HomeTone.primary,
    this.badge,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final HomeTone tone;

  /// Optional small count shown on the icon (e.g. pending items).
  final int? badge;
}

/// One live number in the stat strip.
class HomeStat {
  const HomeStat({
    required this.value,
    required this.label,
    required this.icon,
    required this.onTap,
    this.highlighted = false,
  });

  final String value;
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool highlighted;
}

/// Greeting row: avatar, "Welcome" + role line, chats / notifications /
/// settings. Identical for customer, technician and ISP homes.
class HomeTopBar extends ConsumerWidget {
  const HomeTopBar({
    super.key,
    required this.title,
    required this.subtitle,
    required this.unreadCount,
    this.avatarUrl,
    this.showSettings = true,
    this.trailing,
    this.center,
    this.isGuest = false,
  });

  final String title;
  final String subtitle;
  final int unreadCount;
  final String? avatarUrl;
  final bool showSettings;
  final Widget? trailing;
  final Widget? center;
  final bool isGuest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final avatar = UrlAllowlist.parse(avatarUrl ?? '');
    final signedIn = ref.watch(hasSessionProvider).asData?.value ?? !isGuest;
    final unreadMessages = signedIn ? ref.watch(unreadChatCountProvider) : 0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final centerInHeader = center != null && constraints.maxWidth >= 720;
        final header = Row(
          children: [
            Container(
              width: AppSizes.avatarSm,
              height: AppSizes.avatarSm,
              clipBehavior: Clip.antiAlias,
              decoration: const BoxDecoration(shape: BoxShape.circle),
              child: avatar != null
                  ? SecureMediaImage(
                      url: avatar.toString(),
                      width: AppSizes.avatarSm,
                      height: AppSizes.avatarSm,
                      fit: BoxFit.cover,
                      error: const BrandMark(size: AppSizes.avatarSm),
                    )
                  : const BrandMark(size: AppSizes.avatarSm),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (centerInHeader) ...[
              const SizedBox(width: AppSpacing.md),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: center!,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
            ],
            ?trailing,
            const ThemeModeToggleButton(),
            if (isGuest)
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: TextButton(
                  onPressed: () => context.push('/sign-in'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    foregroundColor: scheme.primary,
                  ),
                  child: const Text(
                    'Sign in',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              )
            else ...[
              IconButton(
                tooltip: 'Chats',
                onPressed: () => context.push('/chats'),
                icon: unreadMessages > 0
                    ? Badge(
                        label: Text(
                          unreadMessages > 99 ? '99+' : '$unreadMessages',
                        ),
                        child: const Icon(Icons.forum_outlined),
                      )
                    : const Icon(Icons.forum_outlined),
              ),
              IconButton(
                tooltip: 'Notifications',
                onPressed: () => context.push('/notifications'),
                icon: unreadCount > 0
                    ? Badge(
                        label: Text(unreadCount > 9 ? '9+' : '$unreadCount'),
                        child: const Icon(Icons.notifications_outlined),
                      )
                    : const Icon(Icons.notifications_outlined),
              ),
            ],
            if (showSettings && !isGuest)
              IconButton(
                tooltip: 'Settings',
                onPressed: () => context.push('/settings'),
                icon: const Icon(Icons.settings_outlined),
              ),
          ],
        );
        if (center == null || centerInHeader) return header;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const SizedBox(height: AppSpacing.sm),
            center!,
          ],
        );
      },
    );
  }
}

/// A single-row strip of up to four live stat cards.
class HomeStatStrip extends StatelessWidget {
  const HomeStatStrip({super.key, required this.stats});

  final List<HomeStat> stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 350 && stats.length > 2;
        if (narrow) {
          const gap = AppSpacing.sm;
          final tileWidth = (constraints.maxWidth - gap) / 2;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final stat in stats)
                SizedBox(
                  width: tileWidth,
                  child: _buildStatCard(stat, scheme, theme),
                ),
            ],
          );
        }
        return Row(
          children: [
            for (var i = 0; i < stats.length; i++) ...[
              if (i > 0) const SizedBox(width: AppSpacing.sm),
              Expanded(child: _buildStatCard(stats[i], scheme, theme)),
            ],
          ],
        );
      },
    );
  }

  Widget _buildStatCard(HomeStat stat, ColorScheme scheme, ThemeData theme) {
    return Material(
      color: stat.highlighted ? scheme.primary : scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(
          color: stat.highlighted ? scheme.primary : scheme.outlineVariant,
        ),
      ),
      child: InkWell(
        onTap: stat.onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm + 2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                stat.icon,
                size: AppSizes.iconSmall,
                color: stat.highlighted ? scheme.onPrimary : scheme.primary,
              ),
              const SizedBox(height: AppSpacing.xs + 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  stat.value,
                  maxLines: 1,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: stat.highlighted
                        ? scheme.onPrimary
                        : scheme.onSurface,
                  ),
                ),
              ),
              Text(
                stat.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: stat.highlighted
                      ? scheme.onPrimary.withValues(alpha: 0.85)
                      : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Responsive grid of compact tonal shortcut tiles (5 per row on phones so
/// 10 actions form a tight 2x5 grid, up to 8 per row on wide screens).
class HomeQuickGrid extends StatelessWidget {
  const HomeQuickGrid({super.key, required this.items, this.minTileWidth = 68});

  final List<HomeQuickItem> items;
  final double minTileWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final isUltraNarrow = w < 350;
        final isPhone = w < 600;
        final gap = isPhone ? 6.0 : AppSpacing.sm;
        final columns = isUltraNarrow
            ? 4
            : isPhone
            ? 5
            : w < 900
            ? 6
            : (w / (minTileWidth + gap)).floor().clamp(6, 10);
        final tileWidth = (w - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final item in items)
              SizedBox(
                width: tileWidth,
                child: _QuickTile(
                  item: item,
                  scheme: scheme,
                  theme: theme,
                  compact: isPhone,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({
    required this.item,
    required this.scheme,
    required this.theme,
    this.compact = false,
  });

  final HomeQuickItem item;
  final ColorScheme scheme;
  final ThemeData theme;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tone = _toneColors(scheme, item.tone);
    final iconSize = compact ? 24.0 : 28.0;
    final icon = Container(
      width: iconSize,
      height: iconSize,
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: BorderRadius.circular(compact ? 8 : 9),
      ),
      child: Icon(item.icon, color: tone.fg, size: compact ? 14 : 16),
    );
    final isDark = theme.brightness == Brightness.dark;
    return Material(
      color: isDark ? scheme.surfaceContainer : scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(compact ? 10 : 12),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: isDark ? 0.65 : 0.9),
        ),
      ),
      child: InkWell(
        onTap: item.onTap,
        borderRadius: BorderRadius.circular(compact ? 10 : 12),
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: compact ? 4 : 6,
            horizontal: compact ? 2 : AppSpacing.xs,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              (item.badge ?? 0) > 0
                  ? Badge(label: Text('${item.badge}'), child: icon)
                  : icon,
              SizedBox(height: compact ? 3 : 4),
              Text(
                item.label,
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: compact ? 9.0 : 10.5,
                  fontWeight: FontWeight.w600,
                  height: 1.05,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Consistent section heading with an optional trailing action.
class HomeSectionHeader extends StatelessWidget {
  const HomeSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}
