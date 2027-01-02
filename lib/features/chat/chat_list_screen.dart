import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../core/security/url_allowlist.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import '../mall/mall_shop_chat_screen.dart';
import '../chat_rooms/data/chat_rooms_repository.dart';
import '../media/widgets/secure_media_image.dart';
import '../profile/providers.dart';
import '../social/broadcast_channels_screen.dart';
import '../social/providers.dart';
import 'data/chat_realtime.dart';
import 'data/job_chat_repository.dart';
import 'providers.dart';

final _chatListChannelsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      return ref.read(socialRepositoryProvider).listBroadcastChannels();
    });

enum _InboxFilter { all, users, groups, channels, unread, jobs, shops }

enum _InboxSort { recent, unreadFirst, nameAsc }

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
  _InboxFilter _filter = _InboxFilter.all;
  _InboxSort _usersSort = _InboxSort.recent;
  _InboxSort _groupsSort = _InboxSort.recent;
  UserChatRealtime? _realtime;
  StreamSubscription<ChatRealtimeEvent>? _liveSub;
  Timer? _liveRefresh;
  final Set<String> _selectedJobIds = <String>{};

  List<ChatConversation> _sortConversations(List<ChatConversation> list) {
    final out = List<ChatConversation>.from(list);
    switch (_usersSort) {
      case _InboxSort.unreadFirst:
        out.sort((a, b) {
          final byUnread = b.unreadCount.compareTo(a.unreadCount);
          if (byUnread != 0) return byUnread;
          return (b.lastMessageAt ?? DateTime(0)).compareTo(
            a.lastMessageAt ?? DateTime(0),
          );
        });
      case _InboxSort.nameAsc:
        out.sort((a, b) {
          final an = (a.peerName.isEmpty ? a.title : a.peerName).toLowerCase();
          final bn = (b.peerName.isEmpty ? b.title : b.peerName).toLowerCase();
          return an.compareTo(bn);
        });
      case _InboxSort.recent:
        out.sort((a, b) {
          if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
          return (b.lastMessageAt ?? DateTime(0)).compareTo(
            a.lastMessageAt ?? DateTime(0),
          );
        });
    }
    return out;
  }

  List<ChatRoom> _sortRooms(List<ChatRoom> list) {
    final out = List<ChatRoom>.from(list);
    switch (_groupsSort) {
      case _InboxSort.unreadFirst:
        out.sort((a, b) {
          final byUnread = b.unreadCount.compareTo(a.unreadCount);
          if (byUnread != 0) return byUnread;
          return (b.lastActivity ?? DateTime(0)).compareTo(
            a.lastActivity ?? DateTime(0),
          );
        });
      case _InboxSort.nameAsc:
        out.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      case _InboxSort.recent:
        out.sort(
          (a, b) => (b.lastActivity ?? DateTime(0)).compareTo(
            a.lastActivity ?? DateTime(0),
          ),
        );
    }
    return out;
  }

  String _extractRoomInviteToken(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.pathSegments.isNotEmpty) {
      final joinIdx = uri.pathSegments.indexOf('join');
      if (joinIdx >= 0 && joinIdx + 1 < uri.pathSegments.length) {
        return uri.pathSegments[joinIdx + 1].trim();
      }
      if (uri.hasScheme && uri.pathSegments.isNotEmpty) {
        return uri.pathSegments.last.trim();
      }
    }
    return trimmed;
  }

  Future<void> _openStartChatByPhoneDialog() async {
    final ctrl = TextEditingController();
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('New Chat by Phone'),
          content: TextField(
            controller: ctrl,
            keyboardType: TextInputType.phone,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Phone number',
              hintText: 'e.g. 0712345678 or +254712345678',
              prefixIcon: Icon(Icons.phone_outlined),
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      final phone = ctrl.text.trim();
                      if (phone.length < 7) return;
                      setDialog(() => busy = true);
                      try {
                        final res = await ref
                            .read(safeDioProvider)
                            .get(
                              '/users/lookup',
                              queryParameters: {'phone': phone},
                            );
                        final raw = res.data;
                        final data = raw is Map && raw['data'] is Map
                            ? Map<String, dynamic>.from(raw['data'] as Map)
                            : raw is Map
                            ? Map<String, dynamic>.from(raw)
                            : const <String, dynamic>{};
                        final uid =
                            (data['id'] ?? data['user_id'] ?? '').toString();
                        final name =
                            (data['full_name'] ??
                                    data['name'] ??
                                    data['display_name'] ??
                                    phone)
                                .toString();
                        final avatar = (data['avatar_url'] ?? '').toString();
                        if (uid.isNotEmpty) {
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (!mounted) return;
                          context.push(
                            '/social/chat/${Uri.encodeComponent(uid)}?name=${Uri.encodeQueryComponent(name)}&avatar=${Uri.encodeQueryComponent(avatar)}',
                          );
                          return;
                        }
                        throw Exception('User not found');
                      } catch (_) {
                        setDialog(() => busy = false);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'No ISPilo user found with that phone number.',
                              ),
                            ),
                          );
                        }
                      }
                    },
              child: Text(busy ? 'Searching...' : 'Start Chat'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openJoinGroupDialog() async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Join Group'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Group URL or invite code',
            hintText: 'https://ispilo.co.ke/rooms/join/...',
            prefixIcon: Icon(Icons.link_rounded),
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final token = _extractRoomInviteToken(ctrl.text);
              if (token.isEmpty) return;
              Navigator.pop(ctx);
              context.push('/rooms/join/${Uri.encodeComponent(token)}');
            },
            child: const Text('Open Invite'),
          ),
        ],
      ),
    );
  }

  Future<void> _openNewActionSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.phone_outlined),
              ),
              title: const Text('New Chat (Phone Number)'),
              subtitle: const Text('Paste a phone number to message a user'),
              onTap: () {
                Navigator.pop(ctx);
                _openStartChatByPhoneDialog();
              },
            ),
            ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.link_rounded),
              ),
              title: const Text('Join Group (URL or Code)'),
              subtitle: const Text('Paste a group invite link or code'),
              onTap: () {
                Navigator.pop(ctx);
                _openJoinGroupDialog();
              },
            ),
            ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.group_add_outlined),
              ),
              title: const Text('Create Group'),
              subtitle: const Text('You become the Owner and can add Admins'),
              onTap: () {
                Navigator.pop(ctx);
                context.push('/rooms/create');
              },
            ),
            const Divider(height: 1),
            ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.person_search_outlined),
              ),
              title: const Text('Find Users'),
              subtitle: const Text('Search by name or @username'),
              onTap: () {
                Navigator.pop(ctx);
                context.push('/social/search');
              },
            ),
          ],
        ),
      ),
    );
  }

  String _sortLabel(_InboxSort s) => switch (s) {
    _InboxSort.recent => 'Recent',
    _InboxSort.unreadFirst => 'Unread first',
    _InboxSort.nameAsc => 'Name A–Z',
  };

  void _refreshConversations() {
    if (!mounted) return;
    ref.invalidate(chatConversationsProvider(_query));
    ref.invalidate(myChatRoomsProvider(_query));
    if (_query.isNotEmpty) {
      ref.invalidate(chatConversationsProvider(''));
      ref.invalidate(myChatRoomsProvider(''));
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
              (c.conversationType == 'job' || c.conversationType == 'social') &&
              _selectedJobIds.contains(c.jobId),
        )
        .toList(growable: false);
    if (selected.isEmpty) return;
    final pinTarget = selected.any((c) => !c.isPinned);
    try {
      final jobRepo = ref.read(jobChatRepositoryProvider);
      final socialRepo = ref.read(socialRepositoryProvider);
      for (final conv in selected) {
        if (conv.conversationType == 'social') {
          await socialRepo.setSocialPinned(conv.jobId, pinTarget);
        } else {
          await jobRepo.setPinned(conv.jobId, pinTarget);
        }
      }
      if (mounted) setState(() => _selectedJobIds.clear());
      _refreshConversations();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update pinned chat(s).')),
        );
      }
    }
  }

  Future<void> _toggleMuteSelected(List<ChatConversation> all) async {
    final selectedSocial = all
        .where(
          (c) =>
              c.conversationType == 'social' &&
              _selectedJobIds.contains(c.jobId),
        )
        .toList(growable: false);
    if (selectedSocial.isEmpty) return;
    final muteTarget = selectedSocial.any((c) => !c.isMuted);
    try {
      final socialRepo = ref.read(socialRepositoryProvider);
      for (final conv in selectedSocial) {
        await socialRepo.setSocialMuted(conv.jobId, muteTarget);
      }
      if (mounted) setState(() => _selectedJobIds.clear());
      _refreshConversations();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update mute state.')),
        );
      }
    }
  }

  Future<void> _deleteSelectedChats(List<ChatConversation> all) async {
    if (_selectedJobIds.isEmpty) return;
    final selected = all
        .where((c) => _selectedJobIds.contains(c.jobId))
        .toList(growable: false);
    final count = selected.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Text(count == 1 ? 'Delete chat?' : 'Delete $count chats?'),
        content: const Text(
          'Messages in the selected chat(s) will be cleared/deleted for you only.',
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
      final jobIds = selected
          .where((c) => c.conversationType == 'job')
          .map((c) => c.jobId)
          .toList(growable: false);
      final socialIds = selected
          .where((c) => c.conversationType == 'social')
          .map((c) => c.jobId)
          .toList(growable: false);
      if (jobIds.isNotEmpty) {
        await ref.read(jobChatRepositoryProvider).deleteConversations(jobIds);
      }
      if (socialIds.isNotEmpty) {
        final socialRepo = ref.read(socialRepositoryProvider);
        for (final sid in socialIds) {
          await socialRepo.clearSocialConversation(sid);
        }
      }
      if (mounted) setState(() => _selectedJobIds.clear());
      _refreshConversations();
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
    final myProfile = ref.watch(currentProfileProvider).asData?.value;
    final conversations = ref.watch(chatConversationsProvider(_query));
    final myRoomsAsync = ref.watch(myChatRoomsProvider(_query));
    final allItems = conversations.asData?.value ?? const <ChatConversation>[];
    final allRooms = _sortRooms(
      myRoomsAsync.asData?.value ?? const <ChatRoom>[],
    );
    final isSelecting = _selectedJobIds.isNotEmpty;
    final selectedItems = allItems
        .where((c) => _selectedJobIds.contains(c.jobId))
        .toList(growable: false);
    final anyUnpinned = selectedItems.any((c) => !c.isPinned);
    final selectedSocial = selectedItems
        .where((c) => c.conversationType == 'social')
        .toList(growable: false);
    final anyUnmuted = selectedSocial.any((c) => !c.isMuted);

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
                if (selectedSocial.isNotEmpty)
                  IconButton(
                    tooltip: anyUnmuted ? 'Mute chat' : 'Unmute chat',
                    onPressed: () => _toggleMuteSelected(allItems),
                    icon: Icon(
                      anyUnmuted
                          ? Icons.notifications_off_outlined
                          : Icons.notifications_active_outlined,
                    ),
                  ),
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
                  onPressed: () => _deleteSelectedChats(allItems),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            )
          : AppBar(
              leading: const AppBackButton(),
              title: const Text('Chats'),
              actions: [
                IconButton(
                  tooltip: 'Chat Rooms',
                  onPressed: () => context.push('/rooms'),
                  icon: const Icon(Icons.groups_outlined),
                ),
                IconButton(
                  tooltip: 'Broadcast channels',
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const BroadcastChannelsScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.campaign_outlined),
                ),
                IconButton(
                  tooltip: 'Backup & sync across devices',
                  onPressed: () async {
                    final repo = ref.read(socialRepositoryProvider);
                    final roomsRepo = ref.read(chatRoomsRepositoryProvider);
                    try {
                      await repo.triggerChatSync();
                      final backup = await repo.backupSocialChats();
                      final rooms = await roomsRepo.listMyRooms();
                      final roomBackups = <Map<String, dynamic>>[];
                      var groupMsgs = 0;
                      for (final r in rooms.where((r) => r.isMember)) {
                        try {
                          final rb = await roomsRepo.backupRoom(r.id);
                          roomBackups.add(rb);
                          groupMsgs += (rb['count'] as num?)?.toInt() ?? 0;
                        } catch (_) {}
                      }
                      final combined = <String, dynamic>{
                        'social': backup,
                        'groups': roomBackups,
                        'group_count': roomBackups.length,
                        'group_message_count': groupMsgs,
                      };
                      await Clipboard.setData(
                        ClipboardData(text: jsonEncode(combined)),
                      );
                      ref.invalidate(chatConversationsProvider);
                      ref.invalidate(myChatRoomsProvider(''));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Synced & copied backup (${backup['message_count'] ?? 0} direct + $groupMsgs group messages).',
                            ),
                          ),
                        );
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Backup/sync failed: $e')),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.cloud_sync_outlined),
                ),
                IconButton(
                  tooltip: 'Archived chats',
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const _ArchivedChatsScreen(),
                      ),
                    );
                    if (!mounted) return;
                    _refreshConversations();
                  },
                  icon: const Icon(Icons.archive_outlined),
                ),
                if (myProfile != null && myProfile.userId.isNotEmpty)
                  IconButton(
                    tooltip: 'Chat with yourself',
                    onPressed: () => context.push(
                      '/social/chat/${Uri.encodeComponent(myProfile.userId)}?name=${Uri.encodeQueryComponent('You (${myProfile.displayHandle})')}&avatar=${Uri.encodeQueryComponent(myProfile.avatarUrl)}',
                    ),
                    icon: const Icon(Icons.bookmark_added_outlined),
                  ),
                IconButton(
                  tooltip: 'Start new chat',
                  onPressed: () => context.push('/social/search'),
                  icon: const Icon(Icons.person_search_outlined),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'New chat or group',
        onPressed: _openNewActionSheet,
        child: const Icon(Icons.add_rounded),
      ),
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
                  hintText: 'Search chats, name, @username, or phone',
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
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label: const Text('All'),
                        selected: _filter == _InboxFilter.all,
                        onSelected: (_) =>
                            setState(() => _filter = _InboxFilter.all),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      FilterChip(
                        label: const Text('Users'),
                        selected: _filter == _InboxFilter.users,
                        onSelected: (_) =>
                            setState(() => _filter = _InboxFilter.users),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      FilterChip(
                        label: Text(
                          allRooms.isNotEmpty
                              ? 'Groups (${allRooms.length})'
                              : 'Groups',
                        ),
                        selected: _filter == _InboxFilter.groups,
                        onSelected: (_) =>
                            setState(() => _filter = _InboxFilter.groups),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      FilterChip(
                        label: const Text('Channels'),
                        selected: _filter == _InboxFilter.channels,
                        onSelected: (_) =>
                            setState(() => _filter = _InboxFilter.channels),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      FilterChip(
                        label: Text(
                          allItems.any((c) => c.unreadCount > 0)
                              ? 'Unread (${allItems.fold<int>(0, (s, c) => s + c.unreadCount)})'
                              : 'Unread',
                        ),
                        selected: _filter == _InboxFilter.unread,
                        onSelected: (_) =>
                            setState(() => _filter = _InboxFilter.unread),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      FilterChip(
                        label: const Text('Jobs'),
                        selected: _filter == _InboxFilter.jobs,
                        onSelected: (_) =>
                            setState(() => _filter = _InboxFilter.jobs),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      FilterChip(
                        label: const Text('Mall Shops'),
                        selected: _filter == _InboxFilter.shops,
                        onSelected: (_) =>
                            setState(() => _filter = _InboxFilter.shops),
                      ),
                      if (myProfile != null && myProfile.userId.isNotEmpty) ...[
                        const SizedBox(width: AppSpacing.xs),
                        ActionChip(
                          avatar: const Icon(
                            Icons.bookmark_outline_rounded,
                            size: 16,
                          ),
                          label: Text(
                            'You (${myProfile.displayHandle})',
                            overflow: TextOverflow.ellipsis,
                          ),
                          tooltip: 'Save notes & messages to yourself',
                          onPressed: () => context.push(
                            '/social/chat/${Uri.encodeComponent(myProfile.userId)}?name=${Uri.encodeQueryComponent('You (${myProfile.displayHandle})')}&avatar=${Uri.encodeQueryComponent(myProfile.avatarUrl)}',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 2,
                ),
                child: Row(
                  children: [
                    if (_filter != _InboxFilter.groups)
                      PopupMenuButton<_InboxSort>(
                        tooltip: 'Sort user chats',
                        initialValue: _usersSort,
                        onSelected: (v) => setState(() => _usersSort = v),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: _InboxSort.recent,
                            child: Text('Users: Recent'),
                          ),
                          PopupMenuItem(
                            value: _InboxSort.unreadFirst,
                            child: Text('Users: Unread first'),
                          ),
                          PopupMenuItem(
                            value: _InboxSort.nameAsc,
                            child: Text('Users: Name A–Z'),
                          ),
                        ],
                        child: Chip(
                          avatar: const Icon(Icons.sort_rounded, size: 16),
                          label: Text('Users: ${_sortLabel(_usersSort)}'),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    if (_filter == _InboxFilter.all)
                      const SizedBox(width: AppSpacing.xs),
                    if (_filter == _InboxFilter.all ||
                        _filter == _InboxFilter.groups)
                      PopupMenuButton<_InboxSort>(
                        tooltip: 'Sort group rooms',
                        initialValue: _groupsSort,
                        onSelected: (v) => setState(() => _groupsSort = v),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: _InboxSort.recent,
                            child: Text('Groups: Recent'),
                          ),
                          PopupMenuItem(
                            value: _InboxSort.unreadFirst,
                            child: Text('Groups: Unread first'),
                          ),
                          PopupMenuItem(
                            value: _InboxSort.nameAsc,
                            child: Text('Groups: Name A–Z'),
                          ),
                        ],
                        child: Chip(
                          avatar: const Icon(Icons.groups_outlined, size: 16),
                          label: Text('Groups: ${_sortLabel(_groupsSort)}'),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: _filter == _InboxFilter.channels
                    ? Consumer(
                        builder: (context, ref, _) {
                          final chAsync = ref.watch(_chatListChannelsProvider);
                          return chAsync.when(
                            loading: () => const _ChatListSkeleton(),
                            error: (_, _) => SystemStateView(
                              variant: SystemStateVariant.offline,
                              statusLabel: 'Channels unavailable',
                              title: 'Could not load broadcast channels',
                              body: 'Tap retry to refresh channels.',
                              primaryLabel: 'Try again',
                              onPrimary: () =>
                                  ref.invalidate(_chatListChannelsProvider),
                            ),
                            data: (channels) {
                              final q = _query.toLowerCase();
                              final list = q.isEmpty
                                  ? channels
                                  : channels
                                        .where(
                                          (c) =>
                                              (c['name'] ?? '')
                                                  .toString()
                                                  .toLowerCase()
                                                  .contains(q) ||
                                              (c['description'] ?? '')
                                                  .toString()
                                                  .toLowerCase()
                                                  .contains(q),
                                        )
                                        .toList(growable: false);
                              return RefreshIndicator(
                                onRefresh: () async {
                                  final _ = await ref.refresh(
                                    _chatListChannelsProvider.future,
                                  );
                                },
                                child: list.isEmpty
                                    ? ListView(
                                        physics:
                                            const AlwaysScrollableScrollPhysics(),
                                        children: [
                                          const SizedBox(height: 80),
                                          Center(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Text('No channels yet.'),
                                                const SizedBox(height: 12),
                                                FilledButton.tonalIcon(
                                                  onPressed: () =>
                                                      Navigator.of(
                                                        context,
                                                      ).push(
                                                        MaterialPageRoute<void>(
                                                          builder: (_) =>
                                                              const BroadcastChannelsScreen(),
                                                        ),
                                                      ),
                                                  icon: const Icon(
                                                    Icons.campaign_outlined,
                                                  ),
                                                  label: const Text(
                                                    'Browse / Create Channel',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      )
                                    : ListView.separated(
                                        physics:
                                            const AlwaysScrollableScrollPhysics(),
                                        padding: const EdgeInsets.fromLTRB(
                                          AppSpacing.md,
                                          AppSpacing.xs,
                                          AppSpacing.md,
                                          AppSpacing.xxl,
                                        ),
                                        itemCount: list.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(
                                              height: AppSpacing.sm,
                                            ),
                                        itemBuilder: (_, index) {
                                          final ch = list[index];
                                          final name =
                                              (ch['name'] ?? 'Channel')
                                                  .toString();
                                          final cat =
                                              (ch['category'] ?? 'general')
                                                  .toString();
                                          final followers =
                                              (ch['follower_count'] as num?)
                                                  ?.toInt() ??
                                              0;
                                          final following =
                                              ch['is_following'] == true;
                                          return RaisedPanel(
                                            padding: EdgeInsets.zero,
                                            child: ListTile(
                                              leading: const CircleAvatar(
                                                child: Icon(
                                                  Icons.campaign_outlined,
                                                ),
                                              ),
                                              title: Text(
                                                name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              subtitle: Text(
                                                '$cat • $followers followers',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              trailing: following
                                                  ? const Chip(
                                                      label: Text('Following'),
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                    )
                                                  : const Icon(
                                                      Icons
                                                          .chevron_right_rounded,
                                                    ),
                                              onTap: () =>
                                                  Navigator.of(context).push(
                                                    MaterialPageRoute<void>(
                                                      builder: (_) =>
                                                          const BroadcastChannelsScreen(),
                                                    ),
                                                  ),
                                            ),
                                          );
                                        },
                                      ),
                              );
                            },
                          );
                        },
                      )
                    : _filter == _InboxFilter.groups
                    ? myRoomsAsync.when(
                        loading: () => const _ChatListSkeleton(),
                        error: (e, _) => SystemStateView(
                          variant: SystemStateVariant.offline,
                          statusLabel: 'Groups unavailable',
                          title: 'Could not load chat rooms',
                          body: 'Pull down or tap retry to reload your groups.',
                          primaryLabel: 'Try again',
                          onPrimary: () =>
                              ref.invalidate(myChatRoomsProvider(_query)),
                        ),
                        data: (rooms) {
                          final sortedRooms = _sortRooms(rooms);
                          return RefreshIndicator(
                            onRefresh: () =>
                                ref.refresh(myChatRoomsProvider(_query).future),
                            child: sortedRooms.isEmpty
                                ? _NoChats(
                                    hasFilter: _query.isNotEmpty,
                                    onClear: () {
                                      _debounce?.cancel();
                                      _search.clear();
                                      setState(() {
                                        _query = '';
                                        _filter = _InboxFilter.all;
                                      });
                                    },
                                  )
                                : ListView.separated(
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    padding: const EdgeInsets.fromLTRB(
                                      AppSpacing.md,
                                      AppSpacing.xs,
                                      AppSpacing.md,
                                      AppSpacing.xxl,
                                    ),
                                    itemCount: sortedRooms.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: AppSpacing.sm),
                                    itemBuilder: (_, index) {
                                      final room = sortedRooms[index];
                                      return RaisedPanel(
                                        padding: EdgeInsets.zero,
                                        child: ListTile(
                                          leading: CircleAvatar(
                                            child: Icon(
                                              room.isPublic
                                                  ? Icons.groups_rounded
                                                  : Icons.lock_rounded,
                                            ),
                                          ),
                                          title: Text(
                                            room.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          subtitle: Text(
                                            room.lastMessagePreview.isNotEmpty
                                                ? room.lastMessagePreview
                                                : '${room.category} • ${room.memberCount} members',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          trailing: room.unreadCount > 0
                                              ? Badge(
                                                  label: Text(
                                                    '${room.unreadCount}',
                                                  ),
                                                )
                                              : const Icon(
                                                  Icons.chevron_right_rounded,
                                                ),
                                          onTap: room.isPending
                                              ? null
                                              : () => context.push(
                                                  '/rooms/${room.id}',
                                                ),
                                        ),
                                      );
                                    },
                                  ),
                          );
                        },
                      )
                    : conversations.when(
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
                    final rawFiltered = switch (_filter) {
                      _InboxFilter.all => items,
                      _InboxFilter.users =>
                        items
                            .where((c) => c.conversationType == 'social')
                            .toList(),
                      _InboxFilter.groups => const <ChatConversation>[],
                      _InboxFilter.channels => const <ChatConversation>[],
                      _InboxFilter.unread =>
                        items.where((c) => c.unreadCount > 0).toList(),
                      _InboxFilter.jobs =>
                        items
                            .where((c) => c.conversationType == 'job')
                            .toList(),
                      _InboxFilter.shops =>
                        items
                            .where((c) => c.conversationType == 'mall_shop')
                            .toList(),
                    };
                    final filtered = _sortConversations(rawFiltered);
                    final showSections =
                        _filter == _InboxFilter.all && allRooms.isNotEmpty;
                    return RefreshIndicator(
                      onRefresh: () async {
                        final _ = await ref.refresh(
                          chatConversationsProvider(_query).future,
                        );
                        ref.invalidate(myChatRoomsProvider(_query));
                      },
                      child: filtered.isEmpty && !showSections
                          ? _NoChats(
                              hasFilter:
                                  _query.isNotEmpty ||
                                  _filter != _InboxFilter.all,
                              onClear: () {
                                _debounce?.cancel();
                                _search.clear();
                                setState(() {
                                  _query = '';
                                  _filter = _InboxFilter.all;
                                });
                              },
                            )
                          : ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.md,
                                AppSpacing.xs,
                                AppSpacing.md,
                                AppSpacing.xxl,
                              ),
                              children: [
                                if (showSections) ...[
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Groups (${allRooms.length})',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      TextButton(
                                        onPressed: () => setState(
                                          () => _filter = _InboxFilter.groups,
                                        ),
                                        child: const Text('See all'),
                                      ),
                                    ],
                                  ),
                                  for (final room in allRooms.take(3)) ...[
                                    RaisedPanel(
                                      padding: EdgeInsets.zero,
                                      child: ListTile(
                                        leading: CircleAvatar(
                                          child: Icon(
                                            room.isPublic
                                                ? Icons.groups_rounded
                                                : Icons.lock_rounded,
                                          ),
                                        ),
                                        title: Text(
                                          room.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        subtitle: Text(
                                          room.lastMessagePreview.isNotEmpty
                                              ? room.lastMessagePreview
                                              : '${room.category} • ${room.memberCount} members',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        trailing: room.unreadCount > 0
                                            ? Badge(
                                                label: Text(
                                                  '${room.unreadCount}',
                                                ),
                                              )
                                            : const Icon(
                                                Icons.chevron_right_rounded,
                                              ),
                                        onTap: room.isPending
                                            ? null
                                            : () => context.push(
                                                '/rooms/${room.id}',
                                              ),
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                  ],
                                  if (filtered.isNotEmpty) ...[
                                    const SizedBox(height: AppSpacing.xs),
                                    Text(
                                      'Users & Chats (${filtered.length})',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                  ],
                                ],
                                for (final item in filtered) ...[
                                  Builder(
                                    builder: (_) {
                                      final selectable =
                                          item.conversationType == 'job' ||
                                          item.conversationType == 'social';
                                      final selected =
                                          selectable &&
                                          _selectedJobIds.contains(item.jobId);
                                      return _ConversationTile(
                                        item: item,
                                        selected: selected,
                                        selecting: isSelecting,
                                        onToggleSelect: () => setState(() {
                                          if (!selectable) return;
                                          if (selected) {
                                            _selectedJobIds.remove(item.jobId);
                                          } else {
                                            _selectedJobIds.add(item.jobId);
                                          }
                                        }),
                                      );
                                    },
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                ],
                              ],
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

class _ArchivedChatsScreen extends ConsumerStatefulWidget {
  const _ArchivedChatsScreen();

  @override
  ConsumerState<_ArchivedChatsScreen> createState() =>
      _ArchivedChatsScreenState();
}

class _ArchivedChatsScreenState extends ConsumerState<_ArchivedChatsScreen> {
  List<Map<String, dynamic>> _direct = const [];
  List<ChatRoom> _rooms = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final direct = await ref
          .read(socialRepositoryProvider)
          .archivedSocialConversations();
      final rooms = await ref
          .read(chatRoomsRepositoryProvider)
          .listMyRooms(archived: true);
      if (!mounted) return;
      setState(() {
        _direct = direct;
        _rooms = rooms;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final empty = _direct.isEmpty && _rooms.isEmpty;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text('Archived (${_direct.length + _rooms.length})'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: empty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 120),
                            Center(child: Text('No archived chats or groups.')),
                          ],
                        )
                      : ListView(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          children: [
                            if (_rooms.isNotEmpty) ...[
                              Text(
                                'Archived Groups (${_rooms.length})',
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              for (final room in _rooms) ...[
                                RaisedPanel(
                                  padding: EdgeInsets.zero,
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor: cs.primaryContainer,
                                      child: Icon(
                                        Icons.groups_rounded,
                                        color: cs.onPrimaryContainer,
                                      ),
                                    ),
                                    title: Text(room.name),
                                    subtitle: Text(
                                      room.lastMessagePreview.isNotEmpty
                                          ? room.lastMessagePreview
                                          : '${room.category} • ${room.memberCount} members',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: TextButton(
                                      onPressed: () async {
                                        await ref
                                            .read(chatRoomsRepositoryProvider)
                                            .setArchived(room.id, false);
                                        ref.invalidate(myChatRoomsProvider(''));
                                        _load();
                                      },
                                      child: const Text('Unarchive'),
                                    ),
                                    onTap: () =>
                                        context.push('/rooms/${room.id}'),
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                              ],
                            ],
                            if (_direct.isNotEmpty) ...[
                              Text(
                                'Archived Chats (${_direct.length})',
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              for (final a in _direct) ...[
                                Builder(
                                  builder: (_) {
                                    final cid = (a['conversation_id'] ?? '')
                                        .toString();
                                    final peerId = (a['peer_id'] ?? '')
                                        .toString();
                                    final peerName =
                                        (a['peer_name'] ?? 'ISPilo user')
                                            .toString();
                                    final peerAvatar = (a['peer_avatar'] ?? '')
                                        .toString();
                                    return RaisedPanel(
                                      padding: EdgeInsets.zero,
                                      child: ListTile(
                                        leading: const CircleAvatar(
                                          child: Icon(Icons.archive_outlined),
                                        ),
                                        title: Text(peerName),
                                        subtitle: const Text(
                                          'Tap to open archived conversation',
                                        ),
                                        trailing: TextButton(
                                          onPressed: () async {
                                            if (cid.isEmpty) return;
                                            await ref
                                                .read(socialRepositoryProvider)
                                                .setSocialArchived(cid, false);
                                            ref.invalidate(
                                              chatConversationsProvider,
                                            );
                                            _load();
                                          },
                                          child: const Text('Unarchive'),
                                        ),
                                        onTap: peerId.isEmpty
                                            ? null
                                            : () => context.push(
                                                '/social/chat/${Uri.encodeComponent(peerId)}?name=${Uri.encodeQueryComponent(peerName)}&avatar=${Uri.encodeQueryComponent(peerAvatar)}',
                                              ),
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(height: AppSpacing.sm),
                              ],
                            ],
                          ],
                        ),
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
    final typeLabel = switch (item.conversationType) {
      'social' => 'Direct',
      'mall_shop' => 'Mall Shop',
      _ => 'Job',
    };
    final selectable =
        item.conversationType == 'job' || item.conversationType == 'social';
    final isOnline =
        item.lastSeenAt != null &&
        DateTime.now().difference(item.lastSeenAt!).inMinutes <= 2;
    final displayPeer = item.peerName.isEmpty ? item.title : item.peerName;
    final cleanInitial = displayPeer.replaceFirst('@', '').trim();
    final initialChar = cleanInitial.isEmpty
        ? '?'
        : cleanInitial[0].toUpperCase();
    return RaisedPanel(
      padding: EdgeInsets.zero,
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.4)
          : scheme.surface,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onLongPress: selectable ? onToggleSelect : null,
        onTap: selecting
            ? onToggleSelect
            : () {
                if (item.conversationType == 'social') {
                  context.push(
                    '/social/chat/${Uri.encodeComponent(item.peerId)}?name=${Uri.encodeQueryComponent(displayPeer)}&avatar=${Uri.encodeQueryComponent(item.peerAvatar)}',
                  );
                } else if (item.conversationType == 'mall_shop' &&
                    item.shopSlug.isNotEmpty) {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MallShopChatScreen(
                        shopSlug: item.shopSlug,
                        shopName: displayPeer,
                      ),
                    ),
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
                    backgroundColor: scheme.primaryContainer,
                    foregroundColor: scheme.onPrimaryContainer,
                    child: uri == null
                        ? Text(
                            initialChar,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          )
                        : SecureMediaAvatar(
                            url: uri.toString(),
                            radius: 22,
                            fallback: Text(
                              initialChar,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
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
                    )
                  else if (isOnline && item.conversationType == 'social')
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: Colors.green,
                          shape: BoxShape.circle,
                          border: Border.all(color: scheme.surface, width: 2),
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
                      if (item.isMuted)
                        Padding(
                          padding: EdgeInsets.only(
                            right: (item.isPinned || hasUnread) ? 5 : 0,
                          ),
                          child: Icon(
                            Icons.notifications_off_outlined,
                            size: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      if (item.isPinned)
                        Padding(
                          padding: EdgeInsets.only(right: hasUnread ? 6 : 0),
                          child: Icon(
                            Icons.push_pin_rounded,
                            size: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      if (hasUnread)
                        Badge(
                          backgroundColor: item.isMuted
                              ? scheme.outline
                              : null,
                          label: Text('${item.unreadCount}'),
                        ),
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
              hasFilter ? 'No conversations match your filter.' : 'No conversations yet. Tap New Chat to message anyone.',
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
