import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/soft_surface.dart';

final stackAdminQueueProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, path) async {
      final response = await ref
          .watch(safeDioProvider)
          .get<Object?>('/stack/admin/$path');
      final raw = (response.data as Map?)?['data'];
      return raw is List
          ? raw.whereType<Map>().map((v) => Map<String, dynamic>.from(v)).toList()
          : const [];
    });

class StackAdminScreen extends ConsumerStatefulWidget {
  const StackAdminScreen({super.key});
  @override
  ConsumerState<StackAdminScreen> createState() => _StackAdminScreenState();
}

class _StackAdminScreenState extends ConsumerState<StackAdminScreen> {
  static const _queues = [
    'reports',
    'reports/history',
    'hidden',
    'hidden-answers',
    'hidden-comments',
    'tags',
    'outbox/dead',
  ];

  void _reload() {
    for (final path in _queues) {
      ref.invalidate(stackAdminQueueProvider(path));
    }
  }

  String _plural(String kind) => switch (kind) {
    'question' => 'questions',
    'answer' => 'answers',
    _ => 'comments',
  };

  Future<void> _resolve(String id, String state) async {
    final note = TextEditingController();
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(
            state == 'resolved' ? 'Resolve report' : 'Dismiss report',
          ),
          content: TextField(
            controller: note,
            maxLength: 2000,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Resolution note (optional)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(state == 'resolved' ? 'Resolve' : 'Dismiss'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await ref
          .read(safeDioProvider)
          .patch<Object?>(
            '/stack/admin/reports/$id',
            data: {'state': state, 'note': note.text.trim()},
          );
      if (mounted) _reload();
    } on DioException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Report resolution failed. Retry.')),
        );
      }
    } finally {
      note.dispose();
    }
  }

  Future<void> _moderate(String kind, String id, String action) async {
    final reason = TextEditingController();
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text('$action $kind'),
          content: TextField(
            controller: reason,
            maxLength: 1000,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Moderation reason (required)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      );
      if (confirmed != true || reason.text.trim().length < 10) return;
      await ref
          .read(safeDioProvider)
          .post<Object?>(
            '/stack/admin/${_plural(kind)}/$id/moderate',
            data: {'action': action, 'reason': reason.text.trim()},
          );
      if (mounted) _reload();
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data;
      final message = data is Map ? '${data['message'] ?? ''}'.trim() : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message.isEmpty ? 'Moderation failed. Retry.' : message,
          ),
        ),
      );
    } finally {
      reason.dispose();
    }
  }

  Future<void> _setTagActive(String id, bool active) async {
    try {
      await ref
          .read(safeDioProvider)
          .patch<Object?>('/stack/admin/tags/$id', data: {'active': active});
      if (mounted) _reload();
    } on DioException {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Could not update tag.')));
      }
    }
  }

  Future<void> _createTag() async {
    final slug = TextEditingController();
    final name = TextEditingController();
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Create tag'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: slug,
                maxLength: 40,
                decoration: const InputDecoration(
                  labelText: 'Slug',
                  hintText: 'fiber-splicing',
                ),
              ),
              TextField(
                controller: name,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'Display name'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Create'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await ref
          .read(safeDioProvider)
          .post<Object?>(
            '/stack/admin/tags',
            data: {'slug': slug.text.trim(), 'name': name.text.trim()},
          );
      if (mounted) _reload();
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data;
      final message = data is Map ? '${data['message'] ?? ''}'.trim() : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message.isEmpty ? 'Could not create tag.' : message),
        ),
      );
    } finally {
      slug.dispose();
      name.dispose();
    }
  }

  Future<void> _reconcileReputation() async {
    try {
      final response = await ref
          .read(safeDioProvider)
          .post<Object?>('/stack/admin/reputation/reconcile');
      final data = (response.data as Map?)?['data'];
      final count = data is Map ? data['reconciled_users'] ?? 0 : 0;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Reconciled $count contributor totals.')),
        );
      }
    } on DioException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not reconcile reputation.')),
        );
      }
    }
  }

  Future<void> _replayOutbox(String id) async {
    try {
      await ref
          .read(safeDioProvider)
          .post<Object?>('/stack/admin/outbox/$id/replay');
      if (mounted) _reload();
    } on DioException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not replay event.')),
        );
      }
    }
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  );

  Widget _queueList(
    String path, {
    required String error,
    required String empty,
    required Widget Function(Map<String, dynamic>) item,
  }) => ref
      .watch(stackAdminQueueProvider(path))
      .when(
        loading: () => const LinearProgressIndicator(),
        error: (_, _) => Text(error),
        data: (list) => list.isEmpty
            ? Text(empty)
            : Column(children: [for (final value in list) item(value)]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const AppBackButton(),
      title: const Text('Stack moderation'),
      actions: [
        IconButton(
          onPressed: _reload,
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh queues',
        ),
      ],
    ),
    body: ResponsivePageFrame(
      maxWidth: 940,
      child: ListView(
      padding: const EdgeInsets.all(AppSpacing.screen),
      children: [
        Text('Pending reports', style: Theme.of(context).textTheme.titleLarge),
        _queueList(
          'reports',
          error: 'Reports unavailable. Retry.',
          empty: 'No pending reports.',
          item: (report) => ListTile(
            title: Text('${report['reason_code']} · ${report['target_type']}'),
            subtitle: Text('${report['details'] ?? ''}'),
            onTap: () {
              final questionID = report['question_id'] ?? report['target_id'];
              if (report['target_type'] != 'question' &&
                  report['question_id'] == null) {
                return;
              }
              context.push('/stack/$questionID');
            },
            trailing: PopupMenuButton<String>(
              tooltip: 'Report actions',
              onSelected: (value) {
                if (value == 'hide') {
                  _moderate(
                    '${report['target_type']}',
                    '${report['target_id']}',
                    'hide',
                  );
                } else if (value == 'resolve') {
                  _resolve('${report['id']}', 'resolved');
                } else if (value == 'dismiss') {
                  _resolve('${report['id']}', 'rejected');
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'hide',
                  child: Text('Hide ${report['target_type']}'),
                ),
                const PopupMenuItem(
                  value: 'resolve',
                  child: Text('Resolve report'),
                ),
                const PopupMenuItem(
                  value: 'dismiss',
                  child: Text('Dismiss report'),
                ),
              ],
            ),
          ),
        ),
        _heading('Recent report decisions'),
        _queueList(
          'reports/history',
          error: 'Report history unavailable. Retry.',
          empty: 'No resolved reports yet.',
          item: (report) {
            final note = '${report['resolution_note'] ?? ''}'.trim();
            final resolvedBy = '${report['resolved_by'] ?? ''}'.trim();
            return ListTile(
              title: Text(
                '${report['reason_code']} · ${report['target_type']} · '
                '${report['state']}',
              ),
              subtitle: Text(
                resolvedBy.isEmpty ? note : '$note · Resolved by $resolvedBy',
              ),
            );
          },
        ),
        _heading('Hidden questions'),
        _queueList(
          'hidden',
          error: 'Hidden questions unavailable. Retry.',
          empty: 'No hidden questions.',
          item: (item) => ListTile(
            title: Text('${item['title']}'),
            subtitle: Text('${item['author_name']}'),
            trailing: TextButton(
              onPressed: () =>
                  _moderate('question', '${item['id']}', 'restore'),
              child: const Text('Restore'),
            ),
          ),
        ),
        _heading('Hidden answers'),
        _queueList(
          'hidden-answers',
          error: 'Hidden answers unavailable. Retry.',
          empty: 'No hidden answers.',
          item: (item) => ListTile(
            title: Text('Answer on: ${item['question_title']}'),
            subtitle: Text('${item['author_name']}'),
            trailing: TextButton(
              onPressed: () => _moderate('answer', '${item['id']}', 'restore'),
              child: const Text('Restore'),
            ),
          ),
        ),
        _heading('Hidden comments'),
        _queueList(
          'hidden-comments',
          error: 'Hidden comments unavailable. Retry.',
          empty: 'No hidden comments.',
          item: (item) => ListTile(
            title: Text(
              '${item['body']}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${item['author_name']} · ${item['question_title']}',
            ),
            trailing: TextButton(
              onPressed: () => _moderate('comment', '${item['id']}', 'restore'),
              child: const Text('Restore'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(
            top: AppSpacing.lg,
            bottom: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Tags',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              TextButton.icon(
                onPressed: _createTag,
                icon: const Icon(Icons.add),
                label: const Text('Create'),
              ),
            ],
          ),
        ),
        _queueList(
          'tags',
          error: 'Tags unavailable. Retry.',
          empty: 'No tags.',
          item: (tag) => SwitchListTile(
            title: Text('${tag['name']}'),
            subtitle: Text(
              '${tag['slug']} · ${tag['question_count'] ?? 0} questions',
            ),
            value: tag['active'] == true,
            onChanged: (value) => _setTagActive('${tag['id']}', value),
          ),
        ),
        _heading('Reputation'),
        ListTile(
          title: const Text('Reconcile from ledger'),
          subtitle: const Text(
            'Rebuild contributor reputation totals from immutable events.',
          ),
          trailing: TextButton(
            onPressed: _reconcileReputation,
            child: const Text('Reconcile'),
          ),
        ),
        _heading('Dead-letter delivery events'),
        _queueList(
          'outbox/dead',
          error: 'Dead-letter events unavailable. Retry.',
          empty: 'No dead-letter events.',
          item: (event) => ListTile(
            title: Text('${event['event_type']}'),
            subtitle: Text(
              '${event['aggregate_id']} · ${event['attempts'] ?? 0} attempts',
            ),
            trailing: TextButton(
              onPressed: () => _replayOutbox('${event['id']}'),
              child: const Text('Replay'),
            ),
          ),
        ),
      ],
    ),
    ),
  );
}
