import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../chat/widgets/unified_chat_widgets.dart';
import '../../widgets/app_back_button.dart';
import 'data/chat_rooms_repository.dart';

class ChatRoomsScreen extends ConsumerStatefulWidget {
  const ChatRoomsScreen({super.key, this.initialQuery = ''});

  final String initialQuery;

  @override
  ConsumerState<ChatRoomsScreen> createState() => _ChatRoomsScreenState();
}

class _ChatRoomsScreenState extends ConsumerState<ChatRoomsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  late final TextEditingController _searchCtrl;
  String _query = '';
  String _selectedCategory = '';

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery.trim();
    _searchCtrl = TextEditingController(text: _query);
    _tabCtrl = TabController(
      length: 2,
      vsync: this,
      initialIndex: _query.isNotEmpty ? 1 : 0,
    );
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _joinAndOpen(ChatRoom room) async {
    if (room.isMember) {
      context.push('/rooms/${room.id}');
      return;
    }
    try {
      final status = await ref
          .read(chatRoomsRepositoryProvider)
          .joinRoom(room.id);
      if (!mounted) return;
      ref.invalidate(myChatRoomsProvider(_query));
      ref.invalidate(
        discoverChatRoomsProvider((query: _query, category: _selectedCategory)),
      );
      if (status == 'pending') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Join request sent to room admins.')),
        );
      } else {
        context.push('/rooms/${room.id}');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not join room: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final myRoomsAsync = ref.watch(myChatRoomsProvider(_query));
    final discoverAsync = ref.watch(
      discoverChatRoomsProvider((query: _query, category: _selectedCategory)),
    );

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Chat Rooms'),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: const [
            Tab(text: 'My Rooms'),
            Tab(text: 'Discover'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/rooms/create');
          if (!mounted) return;
          ref.invalidate(myChatRoomsProvider(_query));
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Room'),
      ),
      body: UnifiedChatContainer(
        child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search rooms (e.g. MikroTik Kenya)...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                myRoomsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(
                    child: Text('Could not load rooms: $e'),
                  ),
                  data: (rooms) {
                    if (rooms.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.groups_outlined,
                                size: 52,
                                color: cs.onSurfaceVariant,
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'No rooms yet. Create one or discover public rooms.',
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    return RefreshIndicator(
                      onRefresh: () async {
                        ref.invalidate(myChatRoomsProvider(_query));
                        await ref.read(myChatRoomsProvider(_query).future);
                      },
                      child: ListView.separated(
                        itemCount: rooms.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final room = rooms[i];
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: cs.primaryContainer,
                              child: Icon(
                                room.isPublic
                                    ? Icons.groups_rounded
                                    : Icons.lock_rounded,
                                color: cs.onPrimaryContainer,
                              ),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    room.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (room.isPending)
                                  const Chip(
                                    label: Text('Pending'),
                                    visualDensity: VisualDensity.compact,
                                  ),
                              ],
                            ),
                            subtitle: Text(
                              room.lastMessagePreview.isNotEmpty
                                  ? room.lastMessagePreview
                                  : '${room.category} • ${room.memberCount} members',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: room.unreadCount > 0
                                ? Badge(label: Text('${room.unreadCount}'))
                                : const Icon(Icons.chevron_right_rounded),
                            onTap: room.isPending
                                ? null
                                : () => context.push('/rooms/${room.id}'),
                          );
                        },
                      ),
                    );
                  },
                ),
                Column(
                  children: [
                    SizedBox(
                      height: 44,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: ChoiceChip(
                              label: const Text('All'),
                              selected: _selectedCategory.isEmpty,
                              onSelected: (_) =>
                                  setState(() => _selectedCategory = ''),
                            ),
                          ),
                          ...kChatRoomCategories.map(
                            (c) => Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: ChoiceChip(
                                label: Text(c),
                                selected: _selectedCategory == c,
                                onSelected: (_) =>
                                    setState(() => _selectedCategory = c),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: discoverAsync.when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (e, _) => Center(
                          child: Text('Could not search rooms: $e'),
                        ),
                        data: (rooms) {
                          if (rooms.isEmpty) {
                            return const Center(
                              child: Text('No matching public rooms found.'),
                            );
                          }
                          return ListView.separated(
                            itemCount: rooms.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (_, i) {
                              final room = rooms[i];
                              final label = room.isMember
                                  ? 'Open'
                                  : room.isPending
                                  ? 'Pending'
                                  : room.joinPolicy == 'approval'
                                  ? 'Request'
                                  : 'Join';
                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: cs.secondaryContainer,
                                  child: Icon(
                                    Icons.public_rounded,
                                    color: cs.onSecondaryContainer,
                                  ),
                                ),
                                title: Text(room.name),
                                subtitle: Text(
                                  '${room.category} • ${room.memberCount} members'
                                  '${room.description.isNotEmpty ? '\n${room.description}' : ''}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                isThreeLine: room.description.isNotEmpty,
                                trailing: FilledButton.tonal(
                                  onPressed: room.isPending
                                      ? null
                                      : () => _joinAndOpen(room),
                                  child: Text(label),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}
