import 'package:material_ui/material_ui.dart';

import '../core/security/url_allowlist.dart';
import '../features/media/widgets/secure_media_image.dart';

/// Shared, restrained depth: a lit edge and a soft shadow, never heavy glass
/// effects that obscure text or compete with the primary action.
class SoftSurface extends StatelessWidget {
  const SoftSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(24),
    this.radius = 4,
    this.tint = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool tint;

  /// Shared theme-aware card decoration for InkWell / Container cards so
  /// light and dark modes have balanced borders and shadows.
  static BoxDecoration cardDecoration(
    BuildContext context, {
    double radius = 16,
    Color? color,
    Color? borderColor,
    double borderWidth = 1,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return BoxDecoration(
      color: color ?? (isDark ? scheme.surfaceContainerLow : scheme.surface),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color:
            borderColor ??
            scheme.outlineVariant.withValues(alpha: isDark ? 0.72 : 0.9),
        width: borderWidth,
      ),
      boxShadow: [
        BoxShadow(
          color: isDark
              ? Colors.black.withValues(alpha: 0.34)
              : scheme.shadow.withValues(alpha: 0.06),
          blurRadius: isDark ? 16 : 18,
          offset: const Offset(0, 6),
        ),
        if (!isDark)
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.025),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: tint ? scheme.primaryContainer : scheme.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: isDark ? 0.78 : 0.9),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.34)
                : scheme.shadow.withValues(alpha: 0.06),
            blurRadius: isDark ? 18 : 16,
            offset: const Offset(0, 6),
          ),
          if (!isDark)
            BoxShadow(
              color: scheme.shadow.withValues(alpha: 0.03),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(radius),
        child: child,
      ),
    );
  }
}

/// Interactive 3D sharp block with crisp border, offset shadow, and tactile
/// press-down click effect for lists and grids.
class SharpBlock extends StatefulWidget {
  const SharpBlock({
    super.key,
    required this.child,
    this.onTap,
    this.padding = EdgeInsets.zero,
    this.radius = 4,
    this.color,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;

  @override
  State<SharpBlock> createState() => _SharpBlockState();
}

class _SharpBlockState extends State<SharpBlock> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final interactive = widget.onTap != null;
    final isDown = interactive && _pressed;
    final radius = BorderRadius.circular(widget.radius);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0.0, isDown ? 2.0 : 0.0, 0.0),
      decoration: BoxDecoration(
        color: widget.color ?? scheme.surface,
        borderRadius: radius,
        border: Border.all(
          color: isDown
              ? scheme.primary
              : scheme.outlineVariant.withValues(alpha: isDark ? 0.78 : 0.9),
          width: 1.1,
        ),
        boxShadow: isDown
            ? const []
            : [
                BoxShadow(
                  color: isDark
                      ? Colors.black.withValues(
                          alpha: interactive ? 0.34 : 0.24,
                        )
                      : scheme.shadow.withValues(
                          alpha: interactive ? 0.07 : 0.04,
                        ),
                  blurRadius: interactive ? 14 : 10,
                  offset: Offset(0, interactive ? 5 : 3),
                ),
              ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: interactive
            ? InkWell(
                onTap: widget.onTap,
                onHighlightChanged: (value) {
                  if (value != _pressed) setState(() => _pressed = value);
                },
                child: Padding(padding: widget.padding, child: widget.child),
              )
            : Padding(padding: widget.padding, child: widget.child),
      ),
    );
  }
}

/// One clear, accessible navigation action for task-based dashboards.
class TaskTile extends StatelessWidget {
  const TaskTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.imageUrl,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final trustedImage = imageUrl == null
        ? null
        : UrlAllowlist.parse(imageUrl!);
    return SoftSurface(
      padding: EdgeInsets.zero,
      radius: 22,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: trustedImage == null
                      ? Icon(icon, color: scheme.onPrimaryContainer)
                      : SecureMediaImage(
                          url: trustedImage.toString(),
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          error: Icon(icon, color: scheme.onPrimaryContainer),
                        ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_rounded,
                  color: scheme.primary,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Physical 3D grouped panel with a crisp rim, solid bottom ledge, and subtle
/// ambient shadow. Designed for Profile and Settings sections without gradients
/// or heavy glass blur.
class RaisedPanel extends StatelessWidget {
  const RaisedPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = 18,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final borderRadius = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(
        color: color ?? (isDark ? scheme.surfaceContainerLow : scheme.surface),
        borderRadius: borderRadius,
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: isDark ? 0.7 : 0.9),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.3)
                : scheme.shadow.withValues(alpha: 0.06),
            blurRadius: isDark ? 18 : 14,
            offset: const Offset(0, 6),
          ),
          if (!isDark)
            BoxShadow(
              color: scheme.shadow.withValues(alpha: 0.03),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Framed action row for [RaisedPanel] groups, with a recessed 36x36 icon well.
class TactileActionTile extends StatelessWidget {
  const TactileActionTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = destructive ? scheme.error : scheme.onSurface;
    final wellBg = destructive
        ? scheme.errorContainer.withValues(alpha: 0.55)
        : scheme.primaryContainer.withValues(
            alpha: theme.brightness == Brightness.dark ? 0.55 : 0.8,
          );
    final wellFg = destructive ? scheme.error : scheme.onPrimaryContainer;

    return InkWell(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.5,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: wellBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: destructive
                        ? scheme.error.withValues(alpha: 0.3)
                        : scheme.primary.withValues(alpha: 0.18),
                  ),
                ),
                child: Icon(icon, size: 19, color: wellFg),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing ??
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared responsive container for tablet and desktop screens so content never
/// stretches edge-to-edge on wide displays while remaining full-width on phones.
class ResponsivePageFrame extends StatelessWidget {
  const ResponsivePageFrame({
    super.key,
    required this.child,
    this.maxWidth = 880,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
