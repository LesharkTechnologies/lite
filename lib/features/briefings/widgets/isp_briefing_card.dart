import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../../../widgets/soft_surface.dart';
import '../data/briefing_repository.dart';

class IspBriefingCard extends ConsumerWidget {
  const IspBriefingCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(publicBriefingsProvider(''));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      decoration: SoftSurface.cardDecoration(context, radius: 24),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: async.when(
        loading: () => const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Kenya ISP Briefing'),
            SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(),
          ],
        ),
        error: (_, _) => Row(
          children: [
            Expanded(
              child: Text(
                'Kenya ISP Briefing',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () => context.push('/briefings'),
              child: const Text('Open history'),
            ),
          ],
        ),
        data: (items) {
          final latest = items.isNotEmpty ? items.first : null;
          final dateLabel = latest?.displayDate == null
              ? ''
              : DateFormat('d MMMM yyyy').format(latest!.displayDate!.toLocal());

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      'Kenya ISP briefing',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (dateLabel.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '· $dateLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ] else
                    const Spacer(),
                  TextButton(
                    onPressed: () => context.push('/briefings'),
                    child: const Text('History'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              if (latest == null)
                Text(
                  'No published briefings yet. Submit an ISP or regulatory update for admin review.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                    fontFamilyFallback: const ['Georgia', 'serif'],
                  ),
                )
              else ...[
                Text(
                  latest.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontStyle: FontStyle.italic,
                    fontFamilyFallback: const ['Georgia', 'serif'],
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  latest.firstParagraph,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.55,
                    fontStyle: FontStyle.italic,
                    fontFamilyFallback: const ['Georgia', 'serif'],
                    color: scheme.onSurface,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  if (latest != null)
                    FilledButton.tonalIcon(
                      onPressed: () => context.push(
                        '/briefings/${Uri.encodeComponent(latest.id)}',
                      ),
                      icon: const Icon(Icons.menu_book_rounded, size: 18),
                      label: const Text('Read more'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/briefings?compose=1'),
                    icon: const Icon(Icons.edit_note_rounded, size: 18),
                    label: const Text('Add ISP briefing'),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
