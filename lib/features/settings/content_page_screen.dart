import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import 'data/content_repository.dart';
import 'providers.dart';

class ContentPageScreen extends ConsumerWidget {
  const ContentPageScreen({super.key, required this.slug, this.initialTitle});

  final String slug;
  final String? initialTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(contentPageProvider(slug));
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/settings'),
        title: Text(initialTitle ?? 'Ispilo'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: page.when(
            loading: () => const _ContentSkeleton(),
            error: (_, _) => SystemStateView(
              variant: SystemStateVariant.offline,
              statusLabel: 'Unavailable',
              title: 'We couldn’t open this page',
              body: 'Check your connection and try again.',
              primaryLabel: 'Try again',
              onPrimary: () => ref.invalidate(contentPageProvider(slug)),
            ),
            data: (data) => _ContentBody(page: data),
          ),
        ),
      ),
    );
  }
}

class _ContentBody extends StatelessWidget {
  const _ContentBody({required this.page});

  final ContentPage page;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final updated = page.updatedAt == null
        ? ''
        : 'Updated ${DateFormat('d MMM yyyy').format(page.updatedAt!.toLocal())}';
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.md,
        AppSpacing.screen,
        AppSpacing.xxl,
      ),
      children: [
        Text(page.title, style: theme.textTheme.headlineMedium),
        if (page.summary.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            page.summary,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        if (updated.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            updated,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        SoftSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _blocks(context, page.body),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'This page is managed by Ispilo administration.',
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  List<Widget> _blocks(BuildContext context, String body) {
    final theme = Theme.of(context);
    final widgets = <Widget>[];
    for (final raw in body.split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        widgets.add(const SizedBox(height: AppSpacing.md));
        continue;
      }
      if (line.startsWith('# ')) {
        if (widgets.isNotEmpty) {
          widgets.add(const SizedBox(height: AppSpacing.md));
        }
        widgets.add(
          Text(line.substring(2).trim(), style: theme.textTheme.titleLarge),
        );
        continue;
      }
      if (line.startsWith('## ')) {
        if (widgets.isNotEmpty) {
          widgets.add(const SizedBox(height: AppSpacing.sm));
        }
        widgets.add(
          Text(line.substring(3).trim(), style: theme.textTheme.titleMedium),
        );
        continue;
      }
      if (line.startsWith('- ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2, right: 8),
                  child: Icon(Icons.circle, size: 7),
                ),
                Expanded(
                  child: Text(
                    line.substring(2).trim(),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Text(line, style: theme.textTheme.bodyMedium),
        ),
      );
    }
    return widgets;
  }
}

class _ContentSkeleton extends StatelessWidget {
  const _ContentSkeleton();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(AppSpacing.screen),
    children: const [
      SkeletonBox(height: 34, radius: AppRadius.sm),
      SizedBox(height: AppSpacing.md),
      SkeletonBox(height: 16, radius: AppRadius.xs),
      SizedBox(height: AppSpacing.lg),
      SkeletonBox(height: 220, radius: AppRadius.lg),
    ],
  );
}
