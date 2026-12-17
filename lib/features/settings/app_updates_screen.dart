import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/update/app_update.dart';
import '../../core/update/app_update_models.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import 'data/content_repository.dart';
import 'providers.dart';

class AppUpdatesScreen extends ConsumerStatefulWidget {
  const AppUpdatesScreen({super.key});

  @override
  ConsumerState<AppUpdatesScreen> createState() => _AppUpdatesScreenState();
}

class _AppUpdatesScreenState extends ConsumerState<AppUpdatesScreen> {
  bool _downloading = false;
  double? _progress;

  @override
  Widget build(BuildContext context) {
    final local = ref.watch(localAppVersionProvider);
    final status = ref.watch(appReleaseStatusProvider);
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/settings'),
        title: const Text('App updates'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.md,
              AppSpacing.screen,
              AppSpacing.xxl,
            ),
            children: [
              local.when(
                loading: () =>
                    const SkeletonBox(height: 120, radius: AppRadius.lg),
                error: (_, _) => const SizedBox.shrink(),
                data: (version) => _InstalledCard(
                  version: version,
                  status: status.asData?.value,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              status.when(
                loading: () =>
                    const SkeletonBox(height: 160, radius: AppRadius.lg),
                error: (_, _) => const SoftSurface(
                  child: Text('Version information is unavailable right now.'),
                ),
                data: (value) => value == null
                    ? const SoftSurface(
                        child: Text('Version checks run in the Android app.'),
                      )
                    : _ReleaseCard(
                        status: value,
                        downloading: _downloading,
                        progress: _progress,
                        onUpdate: () => _startUpdate(value),
                      ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _SafetyNote(),
              const SizedBox(height: AppSpacing.xxl),
              Text(
                'Version history',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              _ReleaseHistory(),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _startUpdate(AppReleaseStatus status) async {
    final release = status.release;
    if (release == null || release.downloadUrl.isEmpty) {
      _message('This release has no download link yet.');
      return;
    }
    if (kIsWeb) {
      await openAppDownload(release.downloadUrl);
      return;
    }
    setState(() {
      _downloading = true;
      _progress = 0;
    });
    try {
      await downloadAndInstallApp(
        url: release.downloadUrl,
        versionName: release.versionName,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _progress = total > 0 ? (received / total).clamp(0, 1) : null;
          });
        },
      );
      if (!mounted) return;
      _message('Installer opened. Your account and data stay on this device.');
    } on AppUpdateFailure catch (error) {
      if (mounted) _message(error.message);
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
          _progress = null;
        });
      }
    }
  }

  void _message(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _InstalledCard extends StatelessWidget {
  const _InstalledCard({required this.version, required this.status});

  final LocalAppVersion version;
  final AppReleaseStatus? status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final update = status?.updateAvailable == true;
    final required = status?.updateRequired == true;
    return SoftSurface(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(
              Icons.phone_android_rounded,
              color: scheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Installed version', style: theme.textTheme.labelMedium),
                const SizedBox(height: 2),
                Text(version.label, style: theme.textTheme.headlineSmall),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Build ${version.versionCode} · ${version.platform.toUpperCase()}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(
                    required
                        ? Icons.priority_high_rounded
                        : update
                        ? Icons.system_update_alt_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 16,
                  ),
                  label: Text(
                    required
                        ? 'Update required'
                        : update
                        ? 'Update available'
                        : 'Up to date',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReleaseCard extends StatelessWidget {
  const _ReleaseCard({
    required this.status,
    required this.downloading,
    required this.progress,
    required this.onUpdate,
  });

  final AppReleaseStatus status;
  final bool downloading;
  final double? progress;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final release = status.release;
    if (release == null) {
      return const SoftSurface(
        child: Text('No published build is available yet.'),
      );
    }
    final published = release.publishedAt == null
        ? ''
        : DateFormat('d MMM yyyy').format(release.publishedAt!.toLocal());
    return SoftSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status.updateAvailable
                          ? 'New version ${release.versionName}'
                          : 'Latest version ${release.versionName}',
                      style: theme.textTheme.titleMedium,
                    ),
                    if (published.isNotEmpty || release.sizeLabel.isNotEmpty)
                      Text(
                        [
                          published,
                          release.sizeLabel,
                        ].where((value) => value.isNotEmpty).join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (release.forceUpdate)
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: const Text('Required'),
                ),
            ],
          ),
          if (release.description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(release.description, style: theme.textTheme.bodyMedium),
          ],
          if (status.updateAvailable) ...[
            const SizedBox(height: AppSpacing.md),
            if (downloading) ...[
              LinearProgressIndicator(value: progress),
              const SizedBox(height: AppSpacing.xs),
              Text(
                progress == null
                    ? 'Downloading update…'
                    : 'Downloading ${(progress! * 100).clamp(0, 100).toStringAsFixed(0)}%',
                style: theme.textTheme.labelSmall,
              ),
            ] else
              SizedBox(
                width: double.infinity,
                height: AppSizes.primaryButton,
                child: FilledButton.icon(
                  onPressed: onUpdate,
                  icon: const Icon(Icons.system_update_alt_rounded),
                  label: Text(
                    kIsWeb ? 'Open download' : 'Download and install',
                  ),
                ),
              ),
          ] else ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Icon(
                  Icons.verified_outlined,
                  size: 18,
                  color: AppStatusColors.of(context).success,
                ),
                const SizedBox(width: 6),
                const Text('You have the latest build.'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SafetyNote extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.lock_outline_rounded, size: 18, color: scheme.primary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            'Updates install over the existing Ispilo app. Signing in, requests, jobs, '
            'messages, and saved settings stay on this device. Do not uninstall the app '
            'before updating.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _ReleaseHistory extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final releases = ref.watch(appReleasesProvider);
    return releases.when(
      loading: () => const SkeletonBox(height: 120, radius: AppRadius.lg),
      error: (_, _) =>
          const SoftSurface(child: Text('Version history is unavailable.')),
      data: (items) => items.isEmpty
          ? const SoftSurface(child: Text('No published versions yet.'))
          : SoftSurface(
              child: Column(
                children: [
                  for (var index = 0; index < items.length; index++) ...[
                    _ReleaseRow(release: items[index]),
                    if (index != items.length - 1)
                      const Divider(height: AppSpacing.lg),
                  ],
                ],
              ),
            ),
    );
  }
}

class _ReleaseRow extends StatelessWidget {
  const _ReleaseRow({required this.release});

  final AppRelease release;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = release.publishedAt == null
        ? ''
        : DateFormat('d MMM yyyy').format(release.publishedAt!.toLocal());
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          release.current
              ? Icons.radio_button_checked_rounded
              : Icons.history_rounded,
          size: 20,
          color: release.current
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${release.versionName} · build ${release.versionCode}',
                style: theme.textTheme.titleSmall,
              ),
              if (release.description.isNotEmpty)
                Text(
                  release.description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              Text(
                [
                  date,
                  release.sizeLabel,
                ].where((value) => value.isNotEmpty).join(' · '),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
