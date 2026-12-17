import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/system_state_view.dart';
import 'data/support_report_repository.dart';

class AdminSupportReportsScreen extends ConsumerStatefulWidget {
  const AdminSupportReportsScreen({super.key});
  @override
  ConsumerState<AdminSupportReportsScreen> createState() =>
      _AdminSupportReportsScreenState();
}

class _AdminSupportReportsScreenState
    extends ConsumerState<AdminSupportReportsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _status = '';
  String _type = '';
  String _query = '';
  ({String status, String type, String query}) get _filter =>
      (status: _status, type: _type, query: _query);

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(adminSupportReportsProvider(_filter));
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/admin'),
        title: const Text('Reports and feature requests'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  children: [
                    SearchBar(
                      controller: _search,
                      hintText: 'Search title or description',
                      leading: const Icon(Icons.search),
                      trailing: [
                        if (_search.text.isNotEmpty || _query.isNotEmpty)
                          IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _debounce?.cancel();
                              _search.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                      ],
                      onChanged: (value) {
                        final trimmed = value.trim();
                        _debounce?.cancel();
                        _debounce = Timer(
                          const Duration(milliseconds: 280),
                          () {
                            if (mounted && _query != trimmed) {
                              setState(() => _query = trimmed);
                            }
                          },
                        );
                        setState(() {});
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _type,
                            decoration: const InputDecoration(
                              labelText: 'Type',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: '',
                                child: Text('All types'),
                              ),
                              DropdownMenuItem(
                                value: 'bug',
                                child: Text('Bugs'),
                              ),
                              DropdownMenuItem(
                                value: 'fraud',
                                child: Text('Fraud'),
                              ),
                              DropdownMenuItem(
                                value: 'feature',
                                child: Text('Features'),
                              ),
                            ],
                            onChanged: (value) =>
                                setState(() => _type = value ?? ''),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _status,
                            decoration: const InputDecoration(
                              labelText: 'Status',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: '',
                                child: Text('All statuses'),
                              ),
                              DropdownMenuItem(
                                value: 'submitted',
                                child: Text('Submitted'),
                              ),
                              DropdownMenuItem(
                                value: 'triaged',
                                child: Text('Triaged'),
                              ),
                              DropdownMenuItem(
                                value: 'in_progress',
                                child: Text('In progress'),
                              ),
                              DropdownMenuItem(
                                value: 'resolved',
                                child: Text('Resolved'),
                              ),
                              DropdownMenuItem(
                                value: 'rejected',
                                child: Text('Rejected'),
                              ),
                              DropdownMenuItem(
                                value: 'duplicate',
                                child: Text('Duplicate'),
                              ),
                            ],
                            onChanged: (value) =>
                                setState(() => _status = value ?? ''),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: reports.when(
                  loading: () => ListView.separated(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    itemCount: 4,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (_, _) =>
                        const SkeletonBox(height: 112, radius: 14),
                  ),
                  error: (_, _) => SystemStateView(
                    variant: SystemStateVariant.offline,
                    statusLabel: 'Reports unavailable',
                    title: 'Could not load reports',
                    body: 'Check your connection and try again.',
                    primaryLabel: 'Try again',
                    onPrimary: () =>
                        ref.invalidate(adminSupportReportsProvider(_filter)),
                  ),
                  data: (items) => RefreshIndicator(
                    onRefresh: () => ref.refresh(
                      adminSupportReportsProvider(_filter).future,
                    ),
                    child: items.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              const SizedBox(height: 80),
                              Center(
                                child: Column(
                                  children: [
                                    const Text('No matching reports.'),
                                    if (_query.isNotEmpty ||
                                        _status.isNotEmpty ||
                                        _type.isNotEmpty) ...[
                                      const SizedBox(height: AppSpacing.md),
                                      OutlinedButton(
                                        onPressed: () {
                                          _debounce?.cancel();
                                          _search.clear();
                                          setState(() {
                                            _query = '';
                                            _status = '';
                                            _type = '';
                                          });
                                        },
                                        child: const Text('Clear filters'),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(AppSpacing.md),
                            itemCount: items.length,
                            itemBuilder: (_, index) => _ReportCard(
                              item: items[index],
                              onAction: () => _review(items[index]),
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _review(Map<String, dynamic> item) async {
    var status = item['status']?.toString() ?? 'submitted';
    var action = item['admin_action']?.toString() ?? 'none';
    var priority = item['priority']?.toString() ?? 'normal';
    final note = TextEditingController(
      text: item['admin_note']?.toString() ?? '',
    );
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(item['title']?.toString() ?? 'Review report'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items:
                      const [
                            'submitted',
                            'triaged',
                            'in_progress',
                            'resolved',
                            'rejected',
                            'duplicate',
                          ]
                          .map(
                            (v) => DropdownMenuItem(
                              value: v,
                              child: Text(v.replaceAll('_', ' ')),
                            ),
                          )
                          .toList(),
                  onChanged: (v) => setDialogState(() => status = v!),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: action,
                  decoration: const InputDecoration(labelText: 'Action'),
                  items:
                      const [
                            'none',
                            'investigate',
                            'request_information',
                            'fix_scheduled',
                            'feature_planned',
                            'account_monitored',
                            'account_suspended',
                            'no_action',
                          ]
                          .map(
                            (v) => DropdownMenuItem(
                              value: v,
                              child: Text(v.replaceAll('_', ' ')),
                            ),
                          )
                          .toList(),
                  onChanged: (v) => setDialogState(() => action = v!),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: priority,
                  decoration: const InputDecoration(labelText: 'Priority'),
                  items: const ['low', 'normal', 'high', 'critical']
                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => priority = v!),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: note,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Admin note / response',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (save == true) {
      try {
        await ref
            .read(supportReportRepositoryProvider)
            .adminUpdate(
              item['id'].toString(),
              status: status,
              action: action,
              priority: priority,
              note: note.text,
            );
        ref.invalidate(adminSupportReportsProvider(_filter));
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Report updated.')));
        }
      } on SupportReportFailure catch (failure) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(failure.message)));
        }
      }
    }
    note.dispose();
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.item, required this.onAction});
  final Map<String, dynamic> item;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item['title']?.toString() ?? '',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Chip(label: Text(item['type']?.toString() ?? 'report')),
            ],
          ),
          Text(
            '${item['reporter_name'] ?? ''} · ${item['status'] ?? ''} · ${item['priority'] ?? ''}',
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(item['description']?.toString() ?? ''),
          if ((item['target_user_id']?.toString().isNotEmpty ?? false) ||
              (item['target_phone']?.toString().isNotEmpty ?? false)) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Target: ${item['target_user_id'] ?? ''} ${item['target_phone'] ?? ''}',
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              onPressed: onAction,
              icon: const Icon(Icons.admin_panel_settings_outlined),
              label: const Text('Review & action'),
            ),
          ),
        ],
      ),
    ),
  );
}
