import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/soft_surface.dart';
import 'providers.dart';

class BroadcastChannelsScreen extends ConsumerStatefulWidget {
  const BroadcastChannelsScreen({super.key});

  @override
  ConsumerState<BroadcastChannelsScreen> createState() =>
      _BroadcastChannelsScreenState();
}

class _BroadcastChannelsScreenState
    extends ConsumerState<BroadcastChannelsScreen> {
  List<Map<String, dynamic>> _channels = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list =
          await ref.read(socialRepositoryProvider).listBroadcastChannels();
      if (mounted) setState(() => _channels = list);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createChannelDialog() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String category = 'deals';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setModalState) => AlertDialog(
          title: const Text('Create Broadcast Channel'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Channel Name',
                  hintText: 'e.g. Nairobi Fiber Deals',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: const [
                  DropdownMenuItem(value: 'deals', child: Text('Mall Deals')),
                  DropdownMenuItem(value: 'isp', child: Text('ISP Updates')),
                  DropdownMenuItem(
                    value: 'technicians',
                    child: Text('Technician Tips'),
                  ),
                  DropdownMenuItem(value: 'general', child: Text('General')),
                ],
                onChanged: (v) => setModalState(() => category = v ?? 'deals'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    final name = nameCtrl.text.trim();
    final desc = descCtrl.text.trim();
    nameCtrl.dispose();
    descCtrl.dispose();
    if (ok != true || name.length < 3) return;
    try {
      await ref.read(socialRepositoryProvider).createBroadcastChannel(
            name: name,
            description: desc,
            category: category,
          );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not create channel: $e')),
        );
      }
    }
  }

  Future<void> _openChannelFeed(Map<String, dynamic> channel) async {
    final id = (channel['id'] ?? '').toString();
    final name = (channel['name'] ?? 'Channel').toString();
    final isOwner = channel['is_owner'] == true;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _BroadcastChannelFeedScreen(
          channelId: id,
          channelName: name,
          isOwner: isOwner,
        ),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Broadcast Channels'),
        actions: [
          IconButton(
            tooltip: 'Create channel',
            onPressed: _createChannelDialog,
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _channels.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      children: [
                        SoftSurface(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            children: [
                              Icon(
                                Icons.campaign_outlined,
                                size: 44,
                                color: scheme.primary,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                'No broadcast channels yet',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              const Text(
                                'Create one to broadcast deals, stock alerts, or service updates to followers.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: AppSpacing.md),
                              FilledButton.icon(
                                onPressed: _createChannelDialog,
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Create Channel'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      itemCount: _channels.length,
                      itemBuilder: (_, i) {
                        final ch = _channels[i];
                        final id = (ch['id'] ?? '').toString();
                        final following = ch['is_following'] == true;
                        return Card(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: scheme.primaryContainer,
                              foregroundColor: scheme.onPrimaryContainer,
                              child: const Icon(Icons.campaign_rounded),
                            ),
                            title: Text(
                              (ch['name'] ?? 'Channel').toString(),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              '${ch['follower_count'] ?? 0} followers · ${ch['category'] ?? 'general'}'
                              '${(ch['description'] ?? '').toString().isNotEmpty ? '\n${ch['description']}' : ''}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: ch['is_owner'] == true
                                ? const Chip(label: Text('Owner'))
                                : (following
                                      ? OutlinedButton(
                                          onPressed: () async {
                                            await ref
                                                .read(socialRepositoryProvider)
                                                .unfollowBroadcastChannel(id);
                                            await _load();
                                          },
                                          child: const Text('Following'),
                                        )
                                      : FilledButton.tonal(
                                          onPressed: () async {
                                            await ref
                                                .read(socialRepositoryProvider)
                                                .followBroadcastChannel(id);
                                            await _load();
                                          },
                                          child: const Text('Follow'),
                                        )),
                            onTap: () => _openChannelFeed(ch),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

class _BroadcastChannelFeedScreen extends ConsumerStatefulWidget {
  const _BroadcastChannelFeedScreen({
    required this.channelId,
    required this.channelName,
    required this.isOwner,
  });

  final String channelId;
  final String channelName;
  final bool isOwner;

  @override
  ConsumerState<_BroadcastChannelFeedScreen> createState() =>
      _BroadcastChannelFeedScreenState();
}

class _BroadcastChannelFeedScreenState
    extends ConsumerState<_BroadcastChannelFeedScreen> {
  final _postCtrl = TextEditingController();
  List<Map<String, dynamic>> _messages = const [];
  bool _loading = true;
  bool _posting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _postCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await ref
          .read(socialRepositoryProvider)
          .broadcastChannelMessages(widget.channelId);
      if (mounted) setState(() => _messages = list);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _post() async {
    final text = _postCtrl.text.trim();
    if (text.isEmpty || _posting) return;
    setState(() => _posting = true);
    try {
      await ref
          .read(socialRepositoryProvider)
          .postBroadcastMessage(widget.channelId, text);
      _postCtrl.clear();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not broadcast: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.channelName)),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                ? const Center(child: Text('No broadcasts yet.'))
                : ListView.builder(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    itemCount: _messages.length,
                    itemBuilder: (_, i) {
                      final m = _messages[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (m['body'] ?? '').toString(),
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                (m['created_at'] ?? '')
                                    .toString()
                                    .split('T')
                                    .first,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (widget.isOwner)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _postCtrl,
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: 'Broadcast an update to followers…',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _posting ? null : _post,
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
