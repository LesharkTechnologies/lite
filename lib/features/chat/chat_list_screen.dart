import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../core/security/url_allowlist.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import '../media/widgets/secure_media_image.dart';
import 'data/chat_realtime.dart';
import 'data/job_chat_repository.dart';
import 'providers.dart';

class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});
  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen>
    with WidgetsBindingObserver {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  bool _unreadOnly = false;
  UserChatRealtime? _realtime;
  StreamSubscription<ChatRealtimeEvent>? _liveSub;
  Timer? _liveRefresh;
  final Set<String> _selectedJobIds = <String>{};

  void _refreshConversations() {
    if (!mounted) return;
    ref.invalidate(chatConversationsProvider(_query));
    if (_query.isNotEmpty) {
      ref.invalidate(chatConversationsProvider(''));
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _liveRefresh = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _refreshConversations(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final realtime = UserChatRealtime(ref.read(safeDioProvider));
      _realtime = realtime;
      _liveSub = realtime.events.listen((event) {
        if (!mounted) return;
        if (event.type == 'chat_message' ||
            event.type == 'chat_read' ||
            event.type == 'chat_deleted') {
          _refreshConversations();
        }
      });
      realtime.connect();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshConversations();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _liveRefresh?.cancel();
    _debounce?.cancel();
    _liveSub?.cancel();
    _realtime?.close();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    final trimmed = value.trim();
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 260), () {
      if (mounted && _query != trimmed) {
        setState(() => _query = trimmed);
      }
    });
    setState(() {});
  }

  Future<void> _togglePinSelected(List<ChatConversation> all) async {
    final selected = all
        .where(
          (c) =>
              c.conversationType == 'job' && _selectedJobIds.contains(c.jobId),
        )
        .toList(growable: false);
    if (selected.isEmpty) return;
    final pinTarget = selected.any((c) => !c.isPinned);
    try {
      final repo = ref.read(jobChatRepositoryProvider);
      for (final conv in selected) {
        await repo.setPinned(conv.jobId, pinTarget);
      }
      if (mounted) setState(() => _selectedJobIds.clear());
      ref.invalidate(chatConversationsProvider(_query));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update pinned chat(s).')),
        );
      }
    }
  }

  Future<void> _deleteSelectedChats() async {
    if (_selectedJobIds.isEmpty) return;
    final count = _selectedJobIds.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Text(count == 1 ? 'Delete chat?' : 'Delete $count chats?'),
        content: const Text(
          'Messages in the selected chat(s) will be deleted for you only.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(jobChatRepositoryProvider)
          .deleteConversations(_selectedJobIds.toList(growable: false));
      if (mounted) setState(() => _selectedJobIds.clear());
      ref.invalidate(chatConversationsProvider(_query));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete chat(s).')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final conversations = ref.watch(chatConversationsProvider(_query));
    final allItems = conversations.asData?.value ?? const <ChatConversation>[];
    final isSelecting = _selectedJobIds.isNotEmpty;
    final selectedItems = allItems
        .where((c) => _selectedJobIds.contains(c.jobId))
        .toList(growable: false);
    final anyUnpinned = selectedItems.any((c) => !c.isPinned);

    return Scaffold(
      appBar: isSelecting
          ? AppBar(
              leading: IconButton(
                tooltip: 'Clear selection',
                onPressed: () => setState(() => _selectedJobIds.clear()),
                icon: const Icon(Icons.close_rounded),
              ),
              title: Text('${_selectedJobIds.length} selected'),
              actions: [
                IconButton(
                  tooltip: anyUnpinned ? 'Pin chat' : 'Unpin chat',
                  onPressed: () => _togglePinSelected(allItems),
                  icon: Icon(
                    anyUnpinned
                        ? Icons.push_pin_outlined
                        : Icons.push_pin_rounded,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete selected chats',
                  onPressed: _deleteSelectedChats,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            )
          : AppBar(leading: const AppBackButton(), title: const Text('Chats')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.xs,
                ),
                child: SearchBar(
                  controller: _search,
                  hintText: 'Search conversations or phone number',
                  leading: const Icon(Icons.search_rounded),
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
                  onChanged: _onSearchChanged,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('All'),
                      selected: !_unreadOnly,
                      onSelected: (_) => setState(() => _unreadOnly = false),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilterChip(
                      label: Text(
                        allItems.any((c) => c.unreadCount > 0)
                            ? 'Unread (${allItems.fold<int>(0, (s, c) => s + c.unreadCount)})'
                            : 'Unread',
                      ),
                      selected: _unreadOnly,
                      onSelected: (_) => setState(() => _unreadOnly = true),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: conversations.when(
                  loading: () => const _ChatListSkeleton(),
                  error: (_, _) => SystemStateView(
                    variant: SystemStateVariant.offline,
                    statusLabel: 'Chats unavailable',
                    title: 'We could not sync conversations',
                    body: 'Messages remain stored and will sync when you reconnect.',
                    primaryLabel: 'Try again',
                    onPrimary: () =>
                        ref.invalidate(chatConversationsProvider(_query)),
                  ),
                  data: (items) {
                    final filtered = _unreadOnly
                        ? items.where((c) => c.unreadCount > 0).toList()
                        : items;
                    return RefreshIndicator(
                      onRefresh: () =>
                          ref.refresh(chatConversationsProvider(_query).future),
                      child: filtered.isEmpty
                          ? _NoChats(
                              hasFilter: _query.isNotEmpty || _unreadOnly,
                              onClear: () {
                                _debounce?.cancel();
                                _search.clear();
                                setState(() {
                                  _query = '';
                                  _unreadOnly = false;
                                });
                              },
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.md,
                                AppSpacing.xs,
                                AppSpacing.md,
                                AppSpacing.xxl,
                              ),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppSpacing.sm),
                              itemBuilder: (_, index) {
                                final item = filtered[index];
                                final selected =
                                    item.conversationType == 'job' &&
                                    _selectedJobIds.contains(item.jobId);
                                return _ConversationTile(
                                  item: item,
                                  selected: selected,
                                  selecting: isSelecting,
                                  onToggleSelect: () => setState(() {
                                    if (item.conversationType != 'job') return;
                                    if (selected) {
                                      _selectedJobIds.remove(item.jobId);
                                    } else {
                                      _selectedJobIds.add(item.jobId);
                                    }
                                  }),
                                );
                              },
                            ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.item,
    required this.selected,
    required this.selecting,
    required this.onToggleSelect,
  });

  final ChatConversation item;
  final bool selected;
  final bool selecting;
  final VoidCallback onToggleSelect;

  String _formatChatTime(DateTime? dt) {
    if (dt == null) return '';
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final date = DateTime(local.year, local.month, local.day);
    final diffDays = today.difference(date).inDays;
    if (diffDays == 0) return DateFormat('h:mm a').format(local);
    if (diffDays == 1) return 'Yesterday';
    if (diffDays > 1 && diffDays < 7) return DateFormat('EEE').format(local);
    return DateFormat('d MMM').format(local);
  }

  @override
  Widget build(BuildContext context) {
    final uri = UrlAllowlist.parse(item.peerAvatar);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasUnread = item.unreadCount > 0;
    final time = _formatChatTime(item.lastMessageAt);
    final typeLabel = item.conversationType == 'social' ? 'Direct' : 'Job';
    return RaisedPanel(
      padding: EdgeInsets.zero,
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.4)
          : scheme.surface,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onLongPress: item.conversationType == 'job' ? onToggleSelect : null,
        onTap: selecting
            ? onToggleSelect
            : () {
                if (item.conversationType == 'social') {
                  context.push(
                    '/social/chat/${Uri.encodeComponent(item.peerId)}?name=${Uri.encodeQueryComponent(item.peerName)}',
                  );
                } else {
                  context.push('/jobs/${Uri.encodeComponent(item.jobId)}/chat');
                }
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 12,
          ),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  CircleAvatar(
                    radius: 22,
                    child: uri == null
                        ? const BrandMark(size: 38)
                        : SecureMediaAvatar(
                            url: uri.toString(),
                            radius: 22,
                            fallback: const BrandMark(size: 38),
                          ),
                  ),
                  if (selected)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: CircleAvatar(
                        radius: 10,
                        backgroundColor: scheme.primary,
                        child: Icon(
                          Icons.check_rounded,
                          size: 13,
                          color: scheme.onPrimary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.peerName.isEmpty ? item.title : item.peerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: hasUnread
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          child: Text(
                            typeLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.lastMessage.isEmpty ? item.title : item.lastMessage,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: hasUnread
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                        fontWeight: hasUnread
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    time,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: hasUnread
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                      fontWeight: hasUnread
                          ? FontWeight.w700
                          : FontWeight.normal,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (item.isPinned)
                        Padding(
                          padding: EdgeInsets.only(right: hasUnread ? 6 : 0),
                          child: Icon(
                            Icons.push_pin_rounded,
                            size: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      if (hasUnread) Badge(label: Text('${item.unreadCount}')),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatListSkeleton extends StatelessWidget {
  const _ChatListSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      itemCount: 6,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, _) => const Padding(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            SkeletonBox(width: 44, height: 44, radius: 22),
            SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 140, height: 14),
                  SizedBox(height: 8),
                  SkeletonBox(width: 220, height: 12),
                ],
              ),
            ),
            SizedBox(width: AppSpacing.md),
            SkeletonBox(width: 42, height: 12),
          ],
        ),
      ),
    );
  }
}

class _NoChats extends StatelessWidget {
  const _NoChats({required this.hasFilter, required this.onClear});

  final bool hasFilter;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => ListView(
    physics: const AlwaysScrollableScrollPhysics(),
    children: [
      const SizedBox(height: 80),
      Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          children: [
            Icon(
              hasFilter ? Icons.search_off_rounded : Icons.forum_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              hasFilter ? 'No conversations match your filter.' : 'No conversations yet. Open a job or request to start chatting.',
              textAlign: TextAlign.center,
            ),
            if (hasFilter) ...[
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(
                onPressed: onClear,
                child: const Text('Clear filters'),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}
