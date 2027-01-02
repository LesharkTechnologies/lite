import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/app_back_button.dart';
import '../auth/providers.dart';
import 'data/chat_rooms_repository.dart';

class ChatRoomInvitePreviewScreen extends ConsumerStatefulWidget {
  const ChatRoomInvitePreviewScreen({super.key, required this.token});

  final String token;

  @override
  ConsumerState<ChatRoomInvitePreviewScreen> createState() =>
      _ChatRoomInvitePreviewScreenState();
}

class _ChatRoomInvitePreviewScreenState
    extends ConsumerState<ChatRoomInvitePreviewScreen> {
  ChatRoomInvitePreview? _preview;
  String? _error;
  bool _loading = true;
  bool _joining = false;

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
      final p = await ref
          .read(chatRoomsRepositoryProvider)
          .previewInvitation(widget.token);
      if (!mounted) return;
      if (p.isMember) {
        context.pushReplacement('/rooms/${p.roomId}');
        return;
      }
      setState(() {
        _preview = p;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'This invitation link is invalid, expired, or revoked.';
        _loading = false;
      });
    }
  }

  Future<void> _join() async {
    final hasSession = await ref.read(hasSessionProvider.future);
    if (!hasSession) {
      if (!mounted) return;
      final next = Uri.encodeQueryComponent('/rooms/join/${widget.token}');
      context.push('/sign-in?next=$next');
      return;
    }
    setState(() => _joining = true);
    try {
      final roomId = await ref
          .read(chatRoomsRepositoryProvider)
          .joinByInvitation(widget.token);
      if (!mounted) return;
      context.pushReplacement('/rooms/$roomId');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not join room: $e')));
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasSession = ref.watch(hasSessionProvider).asData?.value ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Room Invitation'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _loading
                ? const CircularProgressIndicator()
                : _error != null
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.link_off_rounded, size: 52, color: cs.error),
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 36,
                        backgroundColor: cs.primaryContainer,
                        child: Icon(
                          _preview!.visibility == 'private'
                              ? Icons.lock_rounded
                              : Icons.groups_rounded,
                          size: 36,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _preview!.name,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${_preview!.category} • ${_preview!.memberCount} members',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      if (_preview!.description.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          _preview!.description,
                          textAlign: TextAlign.center,
                        ),
                      ],
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _joining ? null : _join,
                          icon: _joining
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.login_rounded),
                          label: Text(
                            hasSession ? 'Join Room' : 'Sign in to Join Room',
                          ),
                        ),
                      ),
                      if (!hasSession) ...[
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () {
                            final next = Uri.encodeQueryComponent(
                              '/rooms/join/${widget.token}',
                            );
                            context.push('/register?next=$next');
                          },
                          child: const Text('Create an account'),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
