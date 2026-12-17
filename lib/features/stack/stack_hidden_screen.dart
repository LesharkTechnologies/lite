import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/soft_surface.dart';
import 'stack_screen.dart';

final stackHiddenContributionsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>(
      (ref) => ref.watch(stackRepositoryProvider).hiddenContributions(),
    );

/// Private view of an author's hidden contributions. Hidden bodies are not
/// exposed here; the screen only shows the moderator reason and appeal state.
class StackHiddenScreen extends ConsumerStatefulWidget {
  const StackHiddenScreen({super.key});

  @override
  ConsumerState<StackHiddenScreen> createState() => _StackHiddenScreenState();
}

class _StackHiddenScreenState extends ConsumerState<StackHiddenScreen> {

  Future<void> _appeal(Map<String, dynamic> item) async {
    final reason = TextEditingController();
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Appeal moderation'),
          content: TextField(
            controller: reason,
            maxLength: 2000,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Why should this be restored?',
              hintText: 'Explain the technical context and any correction.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Submit appeal'),
            ),
          ],
        ),
      );
      if (confirmed != true || reason.text.trim().length < 10) return;
      await ref
          .read(stackRepositoryProvider)
          .appeal(
            kind: '${item['kind']}',
            id: '${item['id']}',
            reason: reason.text.trim(),
          );
      if (mounted) {
        ref.invalidate(stackHiddenContributionsProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Appeal submitted for review.')),
        );
      }
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data;
      final message = data is Map ? '${data['message'] ?? ''}'.trim() : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message.isEmpty ? 'Could not submit appeal.' : message),
        ),
      );
    } finally {
      reason.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(stackHiddenContributionsProvider);
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Hidden contributions'),
        actions: [
          IconButton(
            onPressed: () => ref.invalidate(stackHiddenContributionsProvider),
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: ResponsivePageFrame(
        child: RefreshIndicator(
          onRefresh: () =>
              ref.refresh(stackHiddenContributionsProvider.future),
          child: itemsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 80),
                Center(
                  child: TextButton(
                    onPressed: () =>
                        ref.invalidate(stackHiddenContributionsProvider),
                    child: const Text('Could not load hidden contributions. Retry'),
                  ),
                ),
              ],
            ),
            data: (items) {
              if (items.isEmpty) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: const [
                    SizedBox(height: 80),
                    Center(child: Text('You have no hidden contributions.')),
                  ],
                );
              }
              return ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AppSpacing.screen),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, index) {
                  final item = items[index];
                  final kind = '${item['kind'] ?? 'content'}';
                  final appealed = item['appealed'] == true;
                  final reason = '${item['reason'] ?? ''}'.trim();
                  return Container(
                    decoration: SoftSurface.cardDecoration(
                      context,
                      radius: AppRadius.md,
                    ),
                    child: ListTile(
                      leading: Icon(switch (kind) {
                        'question' => Icons.help_outline,
                        'answer' => Icons.forum_outlined,
                        _ => Icons.chat_bubble_outline,
                      }),
                      title: Text(
                        '${kind[0].toUpperCase()}${kind.substring(1)} · '
                        '${item['title'] ?? 'Hidden contribution'}',
                      ),
                      subtitle: Text(
                        reason.isEmpty
                            ? 'Removed from public view by a moderator.'
                            : 'Reason: $reason',
                      ),
                      trailing: appealed
                          ? const Chip(label: Text('Appeal pending'))
                          : TextButton(
                              onPressed: () => _appeal(item),
                              child: const Text('Appeal'),
                            ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
