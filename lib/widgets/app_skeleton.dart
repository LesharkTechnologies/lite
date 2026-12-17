import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'soft_surface.dart';

/// Theme-aware pulsing skeleton placeholder for feeds and lists.
class AppSkeletonBox extends StatefulWidget {
  const AppSkeletonBox({
    super.key,
    required this.width,
    required this.height,
    this.radius = 10,
  });

  final double width;
  final double height;
  final double radius;

  @override
  State<AppSkeletonBox> createState() => _AppSkeletonBoxState();
}

class _AppSkeletonBoxState extends State<AppSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.35, end: 0.75).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FadeTransition(
      opacity: _opacity,
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// Reusable skeleton list for Social Feed, ISPilo Stack, and Directory screens.
class AppSkeletonList extends StatelessWidget {
  const AppSkeletonList({
    super.key,
    this.itemCount = 4,
    this.showMediaBox = false,
  });

  final int itemCount;
  final bool showMediaBox;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading content',
      child: ListView.separated(
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: itemCount,
        separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
        itemBuilder: (_, _) => SoftSurface(
          radius: 20,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  AppSkeletonBox(width: 40, height: 40, radius: 999),
                  SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppSkeletonBox(width: 140, height: 14),
                        SizedBox(height: 6),
                        AppSkeletonBox(width: 90, height: 10),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              const AppSkeletonBox(width: double.infinity, height: 14),
              const SizedBox(height: 8),
              const AppSkeletonBox(width: 240, height: 14),
              if (showMediaBox) ...[
                const SizedBox(height: AppSpacing.md),
                const AppSkeletonBox(
                  width: double.infinity,
                  height: 180,
                  radius: 14,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
