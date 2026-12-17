import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';
import 'data/admin_repository.dart';

final socialReportsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>(
      (ref, status) =>
          ref.watch(adminRepositoryProvider).socialReports(status: status),
    );

class SocialReportsScreen extends ConsumerStatefulWidget {
  const SocialReportsScreen({super.key});
  @override
  ConsumerState<SocialReportsScreen> createState() =>
      _SocialReportsScreenState();
}

class _SocialReportsScreenState extends ConsumerState<SocialReportsScreen> {
  String _status = '';

  Future<void> _resolve(String id, String status) async {
    try {
      await ref.read(adminRepositoryProvider).resolveSocialReport(id, status);
      ref.invalidate(socialReportsProvider(_status));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update the report.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final reportsAsync = ref.watch(socialReportsProvider(_status));
    return Scaffold(
      appBar: AppBar(title: const Text('Social moderation')),
      body: ResponsivePageFrame(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  DropdownButton<String>(
                    value: _status,
                    items: const [
                      DropdownMenuItem(value: '', child: Text('All reports')),
                      DropdownMenuItem(value: 'open', child: Text('Open')),
                      DropdownMenuItem(
                        value: 'reviewing',
                        child: Text('Reviewing'),
                      ),
                      DropdownMenuItem(
                        value: 'resolved',
                        child: Text('Resolved'),
                      ),
                      DropdownMenuItem(
                        value: 'dismissed',
                        child: Text('Dismissed'),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() => _status = value ?? '');
                    },
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Refresh',
                    onPressed: () =>
                        ref.invalidate(socialReportsProvider(_status)),
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () =>
                    ref.refresh(socialReportsProvider(_status).future),
                child: reportsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 80),
                      Center(
                        child: TextButton.icon(
                          onPressed: () =>
                              ref.invalidate(socialReportsProvider(_status)),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Retry loading Social reports'),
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
                          Center(child: Text('No Social reports.')),
                        ],
                      );
                    }
                    return ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(AppSpacing.md),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (_, index) {
                        final item = items[index];
                        final id = '${item['id'] ?? ''}';
                        final status = '${item['status'] ?? ''}';
                        return Container(
                          decoration: SoftSurface.cardDecoration(
                            context,
                            radius: AppRadius.md,
                          ),
                          child: ListTile(
                            title: Text('${item['reason'] ?? 'Report'}'),
                            subtitle: Text(
                              'Post: ${item['post_id'] ?? ''}\nReporter: ${item['reporter_name'] ?? ''}\nStatus: $status',
                            ),
                            isThreeLine: true,
                            trailing: PopupMenuButton<String>(
                              onSelected: (value) => _resolve(id, value),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'reviewing',
                                  child: Text('Mark reviewing'),
                                ),
                                PopupMenuItem(
                                  value: 'resolved',
                                  child: Text('Resolve'),
                                ),
                                PopupMenuItem(
                                  value: 'dismissed',
                                  child: Text('Dismiss'),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
