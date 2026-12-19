import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../../../widgets/soft_surface.dart';
import '../data/briefing_repository.dart';

/// Noticeboard-style Kenya ISP Briefing card showing up to 5 latest briefs
/// (never randomized). Inside the card, users can scroll through each brief
/// shortened to ~17 words with a direct "Read more" link.
class IspBriefingCard extends ConsumerStatefulWidget {
  const IspBriefingCard({super.key});

  @override
  ConsumerState<IspBriefingCard> createState() => _IspBriefingCardState();
}

class _IspBriefingCardState extends ConsumerState<IspBriefingCard> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// Shortens [text] to at most [maxWords] words while keeping punctuation clean.
  String _truncateWords(String text, {int maxWords = 17}) {
    final cleaned = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isEmpty) return '';
    final words = cleaned.split(' ');
    if (words.length <= maxWords) return cleaned;
    return '${words.take(maxWords).join(' ')}…';
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(publicBriefingsProvider(''));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      decoration: SoftSurface.cardDecoration(context, radius: 20),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm + 2,
        AppSpacing.md,
        AppSpacing.sm + 2,
      ),
      child: async.when(
        loading: () => const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Kenya ISP Briefing'),
            SizedBox(height: AppSpacing.xs),
            LinearProgressIndicator(),
          ],
        ),
        error: (_, _) => Row(
          children: [
            Expanded(
              child: Text(
                'Kenya ISP Briefing',
                style: theme.textTheme.titleSmall?.copyWith(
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
          final briefs = items.take(5).toList(growable: false);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Compact header row
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.campaign_outlined,
                          size: 14,
                          color: scheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'ISP Briefings',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (briefs.isNotEmpty)
                    Text(
                      '${briefs.length} latest',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Add ISP briefing',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => context.push('/briefings?compose=1'),
                    icon: const Icon(Icons.edit_note_rounded, size: 20),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () => context.push('/briefings'),
                    child: const Text('All'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              if (briefs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'No published briefings yet. Tap the note icon to submit an ISP update.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: Scrollbar(
                    controller: _scrollController,
                    thumbVisibility: briefs.length > 2,
                    child: ListView.separated(
                      controller: _scrollController,
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(right: 6),
                      itemCount: briefs.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 14,
                        color: scheme.outlineVariant.withValues(alpha: 0.45),
                      ),
                      itemBuilder: (context, index) {
                        final brief = briefs[index];
                        final dateLabel = brief.displayDate == null
                            ? ''
                            : DateFormat('d MMM yyyy')
                                  .format(brief.displayDate!.toLocal());
                        // Use the actual summary/body content (not just title).
                        final bodySource = brief.firstParagraph.isNotEmpty
                            ? brief.firstParagraph
                            : (brief.body.isNotEmpty
                                  ? brief.body
                                  : brief.subject);
                        final snippet = _truncateWords(
                          bodySource.isNotEmpty ? bodySource : brief.title,
                          maxWords: 17,
                        );
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => context.push(
                            '/briefings/${Uri.encodeComponent(brief.id)}',
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        brief.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: scheme.onSurface,
                                            ),
                                      ),
                                    ),
                                    if (dateLabel.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      Text(
                                        dateLabel,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                              fontSize: 10.5,
                                            ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                RichText(
                                  text: TextSpan(
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      height: 1.38,
                                      fontStyle: FontStyle.italic,
                                      fontFamilyFallback: const [
                                        'Georgia',
                                        'serif',
                                      ],
                                    ),
                                    children: [
                                      TextSpan(text: '$snippet '),
                                      TextSpan(
                                        text: 'Read more',
                                        style: TextStyle(
                                          color: scheme.primary,
                                          fontWeight: FontWeight.w700,
                                          fontStyle: FontStyle.normal,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
