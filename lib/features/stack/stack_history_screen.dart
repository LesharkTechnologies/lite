import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/soft_surface.dart';
import 'stack_screen.dart';

/// Immutable edit history for a question or one of its answers. Owners and
/// administrators can restore an older revision; restoration creates a new
/// revision instead of rewriting history.
class StackHistoryScreen extends ConsumerWidget {
  const StackHistoryScreen({
    super.key,
    required this.id,
    this.questionID,
    this.answer = false,
    this.canRestore = false,
    this.currentRevision,
  });

  final String id;
  final String? questionID;
  final bool answer;
  final bool canRestore;
  final int? currentRevision;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(stackRevisionsProvider((id: id, answer: answer)));
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(answer ? 'Answer history' : 'Question history'),
      ),
      body: ResponsivePageFrame(
        child: history.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(
              stackRevisionsProvider((id: id, answer: answer)),
            ),
            child: const Text('Could not load history. Retry'),
          ),
        ),
        data: (revisions) {
          if (revisions.isEmpty) {
            return const Center(
              child: Text('No revisions have been published yet.'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.screen),
            itemCount: revisions.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, index) {
              final item = revisions[index];
              final title = '${item['title'] ?? ''}'.trim();
              final reason = '${item['reason'] ?? ''}'.trim();
              final revision = (item['revision'] as num?)?.toInt() ?? index + 1;
              final canRestoreThis =
                  canRestore &&
                  (currentRevision == null || revision != currentRevision);
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Revision $revision',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          Text(
                            _historyDate(item['created_at']),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Edited by ${item['editor_name'] ?? 'Ispilo member'}',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      if (title.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.sm),
                      SelectableText('${item['body'] ?? ''}'),
                      if (reason.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'Reason: $reason',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      if (canRestoreThis) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () =>
                                _restore(context, ref, revision: revision),
                            icon: const Icon(Icons.restore),
                            label: const Text('Restore this revision'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      ),
    );
  }

  Future<void> _restore(
    BuildContext context,
    WidgetRef ref, {
    required int revision,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Restore this revision?'),
        content: Text(
          'Revision $revision will become the current content. A new revision '
          'will be recorded so the change remains auditable.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(stackRepositoryProvider)
          .restoreRevision(id: id, revision: revision, answer: answer);
      ref.invalidate(stackRevisionsProvider((id: id, answer: answer)));
      if (questionID != null) {
        ref.invalidate(stackQuestionProvider(questionID!));
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Revision restored.')));
      }
    } on DioException catch (error) {
      if (!context.mounted) return;
      final data = error.response?.data;
      final message = data is Map ? '${data['message'] ?? ''}'.trim() : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message.isEmpty ? 'Could not restore this revision.' : message,
          ),
        ),
      );
    }
  }
}

String _historyDate(Object? value) {
  final parsed = DateTime.tryParse('${value ?? ''}');
  if (parsed == null) return '';
  final local = parsed.toLocal();
  String two(int part) => part.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}
