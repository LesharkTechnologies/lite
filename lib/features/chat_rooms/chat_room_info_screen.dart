import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../chat/widgets/unified_chat_widgets.dart';
import '../../widgets/app_back_button.dart';
import 'data/chat_rooms_repository.dart';

class ChatRoomInfoScreen extends ConsumerStatefulWidget {
  const ChatRoomInfoScreen({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<ChatRoomInfoScreen> createState() => _ChatRoomInfoScreenState();
}

class _ChatRoomInfoScreenState extends ConsumerState<ChatRoomInfoScreen> {
  ChatRoom? _room;
  List<ChatRoomMember> _members = const [];
  List<ChatRoomInvitation> _invites = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(chatRoomsRepositoryProvider);
      final room = await repo.getRoom(widget.roomId);
      final members = await repo.listMembers(widget.roomId);
      List<ChatRoomInvitation> invites = const [];
      if (room.isAdmin) {
        invites = await repo.listInvitations(widget.roomId);
      }
      if (!mounted) return;
      setState(() {
        _room = room;
        _members = members;
        _invites = invites;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load room details: $e';
        _loading = false;
      });
    }
  }

  Future<void> _openGroupSettingsSheet() async {
    final room = _room;
    if (room == null || !room.isAdmin) return;
    final nameCtrl = TextEditingController(text: room.name);
    final descCtrl = TextEditingController(text: room.description);
    var category = room.category;
    var visibility = room.visibility;
    var joinPolicy = room.joinPolicy;
    var saving = false;

    await showUnifiedChatSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Group Settings',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    labelText: 'Group name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Group description',
                    hintText: 'Add group description...',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: kChatRoomCategories.contains(category)
                      ? category
                      : kChatRoomCategories.last,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(),
                  ),
                  items: kChatRoomCategories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(growable: false),
                  onChanged: (v) {
                    if (v != null) setSheet(() => category = v);
                  },
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'public', label: Text('Public')),
                    ButtonSegment(value: 'private', label: Text('Private')),
                  ],
                  selected: {visibility},
                  onSelectionChanged: (s) {
                    setSheet(() {
                      visibility = s.first;
                      if (visibility == 'private') joinPolicy = 'invite_only';
                    });
                  },
                ),
                if (visibility == 'public') ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue:
                        joinPolicy == 'approval' ? 'approval' : 'open',
                    decoration: const InputDecoration(
                      labelText: 'Join policy',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'open', child: Text('Open join')),
                      DropdownMenuItem(
                        value: 'approval',
                        child: Text('Admin approval required'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setSheet(() => joinPolicy = v);
                    },
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: saving
                        ? null
                        : () async {
                            final nextName = nameCtrl.text.trim();
                            if (nextName.length < 3) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Group name must be at least 3 characters.',
                                  ),
                                ),
                              );
                              return;
                            }
                            setSheet(() => saving = true);
                            try {
                              await ref
                                  .read(chatRoomsRepositoryProvider)
                                  .updateRoom(
                                    widget.roomId,
                                    name: nextName,
                                    description: descCtrl.text.trim(),
                                    category: category,
                                    visibility: visibility,
                                    joinPolicy: visibility == 'private'
                                        ? 'invite_only'
                                        : joinPolicy,
                                  );
                              if (ctx.mounted) Navigator.pop(ctx);
                              await _load();
                            } catch (e) {
                              setSheet(() => saving = false);
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(content: Text('Update failed: $e')),
                                );
                              }
                            }
                          },
                    icon: const Icon(Icons.save_rounded),
                    label: Text(saving ? 'Saving...' : 'Save Settings'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showMemberActions(ChatRoomMember member) async {
    final room = _room;
    if (room == null || !room.isAdmin || member.role == 'owner') return;
    final cs = Theme.of(context).colorScheme;

    await showUnifiedChatSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person_rounded)),
              title: Text(member.name),
              subtitle: Text(
                '${member.role.toUpperCase()}${member.status == 'pending' ? ' • PENDING' : ''}',
              ),
            ),
            const Divider(height: 1),
            if (member.status == 'pending')
              ListTile(
                leading: const Icon(Icons.check_circle_outline_rounded),
                title: const Text('Approve join request'),
                onTap: () {
                  Navigator.pop(ctx);
                  _moderate(member.userId, 'approve');
                },
              ),
            if (room.isOwner &&
                member.status == 'active' &&
                member.role == 'member')
              ListTile(
                leading: Icon(
                  Icons.admin_panel_settings_outlined,
                  color: cs.primary,
                ),
                title: const Text('Make Admin'),
                subtitle: const Text(
                  'Can edit group info, manage invites & moderate messages',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _moderate(member.userId, 'promote');
                },
              ),
            if (room.isOwner &&
                member.status == 'active' &&
                member.role == 'admin')
              ListTile(
                leading: const Icon(Icons.person_remove_alt_1_outlined),
                title: const Text('Dismiss as Admin'),
                onTap: () {
                  Navigator.pop(ctx);
                  _moderate(member.userId, 'demote');
                },
              ),
            if (room.isOwner && member.status == 'active')
              ListTile(
                leading: const Icon(Icons.swap_horiz_rounded),
                title: const Text('Transfer Ownership'),
                onTap: () async {
                  Navigator.pop(ctx);
                  try {
                    await ref
                        .read(chatRoomsRepositoryProvider)
                        .transferOwnership(widget.roomId, member.userId);
                    await _load();
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Transfer failed: $e')),
                    );
                  }
                },
              ),
            ListTile(
              leading: Icon(Icons.person_off_outlined, color: cs.error),
              title: Text(
                'Remove Member',
                style: TextStyle(color: cs.error),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _moderate(member.userId, 'remove');
              },
            ),
            ListTile(
              leading: Icon(Icons.block_rounded, color: cs.error),
              title: Text('Ban Member', style: TextStyle(color: cs.error)),
              onTap: () {
                Navigator.pop(ctx);
                _moderate(member.userId, 'ban');
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createInvite() async {
    try {
      final inv = await ref
          .read(chatRoomsRepositoryProvider)
          .createInvitation(widget.roomId);
      if (!mounted) return;
      if (inv.inviteUrl != null) {
        await Clipboard.setData(ClipboardData(text: inv.inviteUrl!));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Invite link copied: ${inv.inviteUrl}')),
        );
      }
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not create invite: $e')));
    }
  }

  Future<void> _revokeInvite(String inviteId) async {
    try {
      await ref
          .read(chatRoomsRepositoryProvider)
          .revokeInvitation(widget.roomId, inviteId);
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to revoke: $e')));
    }
  }

  Future<void> _moderate(String userId, String action) async {
    try {
      await ref
          .read(chatRoomsRepositoryProvider)
          .moderateMember(widget.roomId, userId, action);
      _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Action failed: $e')));
    }
  }

  Future<void> _toggleMute(bool value) async {
    try {
      await ref
          .read(chatRoomsRepositoryProvider)
          .setMuted(widget.roomId, value);
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update mute: $e')));
    }
  }

  Future<void> _leave() async {
    try {
      await ref.read(chatRoomsRepositoryProvider).leaveRoom(widget.roomId);
      if (!mounted) return;
      context.go('/rooms');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _archive() async {
    try {
      await ref.read(chatRoomsRepositoryProvider).archiveRoom(widget.roomId);
      if (!mounted) return;
      context.go('/rooms');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Group Info'),
        actions: [
          if (_room?.isAdmin ?? false)
            IconButton(
              tooltip: 'Edit group settings',
              onPressed: _openGroupSettingsSheet,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: UnifiedChatContainer(
        child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(child: Text(_error!))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Center(
                  child: CircleAvatar(
                    radius: 36,
                    backgroundColor: cs.primaryContainer,
                    child: Icon(
                      _room!.isPublic
                          ? Icons.groups_rounded
                          : Icons.lock_rounded,
                      size: 36,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _room!.name,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  '${_room!.visibility.toUpperCase()} • ${_room!.category} • ${_room!.memberCount} members',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    title: const Text('Group Description'),
                    subtitle: Text(
                      _room!.description.isNotEmpty
                          ? _room!.description
                          : 'No description yet.',
                    ),
                    trailing: _room!.isAdmin
                        ? IconButton(
                            tooltip: 'Edit description',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: _openGroupSettingsSheet,
                          )
                        : null,
                  ),
                ),
                Card(
                  child: SwitchListTile(
                    secondary: const Icon(Icons.notifications_off_outlined),
                    title: const Text('Mute notifications'),
                    value: _room!.isMuted,
                    onChanged: _toggleMute,
                  ),
                ),
                if (_room!.isAdmin) ...[
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Invitation Links',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _createInvite,
                        icon: const Icon(Icons.link_rounded),
                        label: const Text('Create & Copy'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_invites.isEmpty)
                    const Text('No invitation links generated yet.')
                  else
                    ..._invites.map(
                      (inv) => ListTile(
                        dense: true,
                        leading: Icon(
                          inv.isRevoked
                              ? Icons.link_off_rounded
                              : Icons.link_rounded,
                        ),
                        title: Text(
                          inv.isRevoked ? 'Revoked link' : 'Active invite link',
                        ),
                        subtitle: Text(
                          'Uses: ${inv.usesCount}${inv.maxUses != null ? '/${inv.maxUses}' : ''}',
                        ),
                        trailing: inv.isRevoked
                            ? null
                            : TextButton(
                                onPressed: () => _revokeInvite(inv.id),
                                child: const Text('Revoke'),
                              ),
                      ),
                    ),
                ],
                const SizedBox(height: 16),
                Text(
                  'Members (${_members.length})'
                  '${_room!.isAdmin ? ' • tap or long-press to manage' : ''}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                ..._members.map((m) {
                  final canMod = _room!.isAdmin && m.role != 'owner';
                  final roleColor = m.role == 'owner'
                      ? cs.primary
                      : m.role == 'admin'
                      ? cs.tertiary
                      : cs.onSurfaceVariant;
                  return ListTile(
                    onTap: canMod ? () => _showMemberActions(m) : null,
                    onLongPress: canMod ? () => _showMemberActions(m) : null,
                    leading: CachedUserAvatar(
                      userId: m.userId,
                      displayName: m.name,
                      avatarUrl: m.avatarUrl,
                      radius: 20,
                    ),
                    title: Text(m.name),
                    subtitle: Text(
                      '${m.role.toUpperCase()}${m.status == 'pending' ? ' • PENDING' : ''}',
                      style: TextStyle(
                        color: roleColor,
                        fontWeight: m.role == 'member'
                            ? FontWeight.normal
                            : FontWeight.w700,
                      ),
                    ),
                    trailing: canMod
                        ? IconButton(
                            icon: const Icon(Icons.more_vert_rounded),
                            onPressed: () => _showMemberActions(m),
                          )
                        : null,
                  );
                }),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: _leave,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Leave Group'),
                ),
                if (_room!.isOwner) ...[
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: cs.error,
                      foregroundColor: cs.onError,
                    ),
                    onPressed: _archive,
                    icon: const Icon(Icons.archive_rounded),
                    label: const Text('Archive Group'),
                  ),
                ],
              ],
            ),
      ),
    );
  }
}
