import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/security/secure_screen.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/brand_mark.dart';

/// Demonstrates the sensitive-screen treatment without containing real PII.
class SecurePreviewScreen extends StatelessWidget {
  const SecurePreviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = AppStatusColors.of(context);

    return SecureScreen(
      child: Scaffold(
        appBar: AppBar(title: const Text('Protected screen')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.screen),
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: status.infoContainer,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.visibility_off_outlined,
                        color: status.onInfoContainer,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          'This is how a sensitive screen is treated. Android blocks '
                          'screenshots; iOS covers the app-switcher snapshot.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: status.onInfoContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('Installation proof', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                AppSection(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                            ),
                            child: Icon(
                              Icons.receipt_long_outlined,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Proof submitted',
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  'Device serial •••• 4821',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.verified_rounded, color: status.success),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Divider(height: 1, color: scheme.outlineVariant),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Identity document',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'ID number •••• 9137',
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Only the verification team can review this document.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xxl),
                Center(
                  child: Text(
                    'Nothing on this screen is cached or shared.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                FilledButton.icon(
                  onPressed: () => context.pop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: const Text('Back to settings'),
                ),
                const SizedBox(height: AppSpacing.xxl),
                const Center(child: BrandMark(size: 40)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
