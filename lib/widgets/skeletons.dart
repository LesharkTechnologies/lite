import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// A shimmering placeholder that mirrors real content. Reduce-motion users get
/// a static block instead of a pulse.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 16,
    this.radius = AppRadius.sm,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduceMotion =
        MediaQuery.of(context).disableAnimations ||
        !TickerMode.valuesOf(context).enabled;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final progress = reduceMotion
            ? 0.0
            : Curves.easeInOut.transform(_controller.value);
        final color = Color.lerp(
          scheme.surfaceContainerHighest,
          scheme.surface,
          0.04 + progress * 0.10,
        )!;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        );
      },
    );
  }
}

/// Mirrors [EntityCard] so a list does not jump when data arrives.
class EntityCardSkeleton extends StatelessWidget {
  const EntityCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 96),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SkeletonBox(
            width: AppSizes.avatarMd,
            height: AppSizes.avatarMd,
            radius: AppSizes.avatarMd / 2,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FractionallySizedBox(
                  widthFactor: 0.62,
                  child: SkeletonBox(height: 18),
                ),
                const SizedBox(height: AppSpacing.sm),
                const FractionallySizedBox(
                  widthFactor: 0.82,
                  child: SkeletonBox(height: 14),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: const [
                    SkeletonBox(width: 68, height: 24, radius: AppRadius.pill),
                    SizedBox(width: AppSpacing.xs),
                    SkeletonBox(width: 82, height: 24, radius: AppRadius.pill),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Launch/first-load skeleton for the home layout.
class HomeSkeleton extends StatelessWidget {
  const HomeSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.md,
        AppSpacing.screen,
        AppSpacing.xxl,
      ),
      children: const [
        Row(
          children: [
            SkeletonBox(width: 44, height: 44, radius: AppRadius.md),
            SizedBox(width: AppSpacing.md),
            Expanded(child: SkeletonBox(height: 16)),
            SizedBox(width: AppSpacing.xxl),
            SkeletonBox(width: 28, height: 28, radius: AppRadius.sm),
          ],
        ),
        SizedBox(height: AppSpacing.xxl),
        SkeletonBox(width: 250, height: 32),
        SizedBox(height: AppSpacing.sm),
        SkeletonBox(width: 300, height: 14),
        SizedBox(height: AppSpacing.xl),
        SkeletonBox(height: 52, radius: AppRadius.md),
        SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(child: SkeletonBox(height: 72, radius: AppRadius.md)),
            SizedBox(width: AppSpacing.sm),
            Expanded(child: SkeletonBox(height: 72, radius: AppRadius.md)),
            SizedBox(width: AppSpacing.sm),
            Expanded(child: SkeletonBox(height: 72, radius: AppRadius.md)),
          ],
        ),
        SizedBox(height: AppSpacing.xl),
        EntityCardSkeleton(),
        SizedBox(height: AppSpacing.sm),
        EntityCardSkeleton(),
      ],
    );
  }
}
