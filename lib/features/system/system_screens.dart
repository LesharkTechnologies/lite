import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/system_state_view.dart';

/// Shown while local preferences and the first app frame are being prepared.
class LaunchFallbackScreen extends StatelessWidget {
  const LaunchFallbackScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    AppSpacing.md,
                    AppSpacing.screen,
                    AppSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      const BrandMark(),
                      const SizedBox(width: AppSpacing.md),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Ispilo', style: theme.textTheme.titleLarge),
                          Text(
                            'Preparing your workspace',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Expanded(child: HomeSkeleton()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class OfflineScreen extends StatelessWidget {
  const OfflineScreen({super.key, this.onRetry, this.onViewSaved, this.footer});

  final VoidCallback? onRetry;
  final VoidCallback? onViewSaved;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SystemStateView(
        variant: SystemStateVariant.offline,
        statusLabel: 'Offline',
        title: "You're offline",
        body: 'Check your connection and try again. We’ll keep your place while you reconnect.',
        primaryLabel: 'Try again',
        onPrimary: onRetry,
        secondaryLabel: 'View saved data',
        onSecondary: onViewSaved,
        footer: footer,
      ),
    );
  }
}

class MaintenanceScreen extends StatelessWidget {
  const MaintenanceScreen({
    super.key,
    this.onRetry,
    this.onStatusPage,
    this.footer,
  });

  final VoidCallback? onRetry;
  final VoidCallback? onStatusPage;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SystemStateView(
        variant: SystemStateVariant.maintenance,
        statusLabel: 'Maintenance',
        title: "We're doing a quick upgrade",
        body: 'Ispilo will be back shortly. Your requests and quotes are safe.',
        primaryLabel: 'Retry',
        onPrimary: onRetry,
        secondaryLabel: 'Status page',
        onSecondary: onStatusPage,
        footer: footer,
      ),
    );
  }
}

class ErrorScreen extends StatelessWidget {
  const ErrorScreen({super.key, this.onRetry, this.onGoHome, this.footer});

  final VoidCallback? onRetry;
  final VoidCallback? onGoHome;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SystemStateView(
        variant: SystemStateVariant.error,
        statusLabel: 'Error',
        title: 'Something went wrong',
        body: "We couldn't load this screen. Please try again.",
        primaryLabel: 'Try again',
        onPrimary: onRetry,
        secondaryLabel: 'Go home',
        onSecondary: onGoHome,
        footer: footer,
      ),
    );
  }
}

class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key, this.onGoHome, this.onGoBack, this.footer});

  final VoidCallback? onGoHome;
  final VoidCallback? onGoBack;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SystemStateView(
        variant: SystemStateVariant.notFound,
        statusLabel: 'Not found',
        title: "We couldn't find that",
        body: 'It may have been removed or the link is wrong.',
        primaryLabel: 'Go home',
        onPrimary: onGoHome,
        secondaryLabel: 'Go back',
        onSecondary: onGoBack,
        footer: footer,
      ),
    );
  }
}

class NoAccessScreen extends StatelessWidget {
  const NoAccessScreen({
    super.key,
    this.onGoHome,
    this.onSwitchAccount,
    this.footer,
  });

  final VoidCallback? onGoHome;
  final VoidCallback? onSwitchAccount;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SystemStateView(
        variant: SystemStateVariant.noAccess,
        statusLabel: 'No access',
        title: "You don't have access",
        body: 'This area is for a different account type.',
        primaryLabel: 'Go home',
        onPrimary: onGoHome,
        secondaryLabel: 'Switch account',
        onSecondary: onSwitchAccount,
        footer: footer,
      ),
    );
  }
}
