import 'package:material_ui/material_ui.dart';

import '../theme/app_status_colors.dart';
import '../theme/app_tokens.dart';

enum SystemStateVariant {
  launch,
  offline,
  maintenance,
  error,
  notFound,
  noAccess,
}

/// One reusable full-screen state layout for launch fallback, connectivity,
/// maintenance, errors, not-found, and no-access.
///
/// The caller supplies the scaffold/background. The component stays within a
/// 360px content column and never exposes a raw error or stack trace.
class SystemStateView extends StatelessWidget {
  const SystemStateView({
    super.key,
    required this.variant,
    required this.title,
    required this.body,
    this.statusLabel,
    this.primaryLabel,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.footer,
    this.icon,
  });

  final SystemStateVariant variant;
  final String title;
  final String body;
  final String? statusLabel;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final String? footer;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tone = _toneFor(context, variant);

    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Semantics(
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: tone.container,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      icon ?? _iconFor(variant),
                      size: 32,
                      color: tone.onContainer,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (statusLabel != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: tone.container,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _iconFor(variant),
                            size: 16,
                            color: tone.onContainer,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            statusLabel!,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: tone.onContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                  Text(
                    title,
                    style: theme.textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    body,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (primaryLabel != null && onPrimary != null) ...[
                    const SizedBox(height: AppSpacing.xxl),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton(
                        onPressed: onPrimary,
                        child: Text(primaryLabel!),
                      ),
                    ),
                  ],
                  if (secondaryLabel != null && onSecondary != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        onPressed: onSecondary,
                        child: Text(secondaryLabel!),
                      ),
                    ),
                  ],
                  if (footer != null) ...[
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      footer!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  IconData _iconFor(SystemStateVariant value) {
    return switch (value) {
      SystemStateVariant.launch => Icons.wifi_rounded,
      SystemStateVariant.offline => Icons.cloud_off_outlined,
      SystemStateVariant.maintenance => Icons.build_circle_outlined,
      SystemStateVariant.error => Icons.error_outline_rounded,
      SystemStateVariant.notFound => Icons.search_off_rounded,
      SystemStateVariant.noAccess => Icons.lock_outline_rounded,
    };
  }

  _StateTone _toneFor(BuildContext context, SystemStateVariant value) {
    final scheme = Theme.of(context).colorScheme;
    final status = AppStatusColors.of(context);
    return switch (value) {
      SystemStateVariant.launch => _StateTone(
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      SystemStateVariant.offline => _StateTone(
        status.warningContainer,
        status.onWarningContainer,
      ),
      SystemStateVariant.maintenance => _StateTone(
        status.infoContainer,
        status.onInfoContainer,
      ),
      SystemStateVariant.error => _StateTone(
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
      SystemStateVariant.notFound => _StateTone(
        scheme.surfaceContainerHigh,
        scheme.onSurfaceVariant,
      ),
      SystemStateVariant.noAccess => _StateTone(
        scheme.surfaceContainerHigh,
        scheme.onSurfaceVariant,
      ),
    };
  }
}

class _StateTone {
  const _StateTone(this.container, this.onContainer);

  final Color container;
  final Color onContainer;
}
