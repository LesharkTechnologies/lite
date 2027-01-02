import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../chat/widgets/unified_chat_widgets.dart';
import '../../widgets/app_back_button.dart';
import '../social/providers.dart';

/// Unified Info & Settings screen for 1:1 Social Chats (matching
/// `ChatRoomInfoScreen` in light/dark mode and responsive layout).
class SocialChatInfoScreen extends ConsumerStatefulWidget {
  const SocialChatInfoScreen({
    super.key,
    required this.conversationId,
    required this.peerId,
    required this.peerName,
    this.isMuted = false,
  });

  final String conversationId;
  final String peerId;
  final String peerName;
  final bool isMuted;

  @override
  ConsumerState<SocialChatInfoScreen> createState() =>
      _SocialChatInfoScreenState();
}

class _SocialChatInfoScreenState extends ConsumerState<SocialChatInfoScreen> {
  late bool _muted;
  bool _savingMute = false;

  @override
  void initState() {
    super.initState();
    _muted = widget.isMuted;
  }

  String get _deepLink =>
      'https://ispilo.co.ke/social/chat/${Uri.encodeComponent(widget.peerId)}?name=${Uri.encodeQueryComponent(widget.peerName)}';

  Future<void> _toggleMute(bool value) async {
    setState(() {
      _muted = value;
      _savingMute = true;
    });
    try {
      await ref
          .read(socialRepositoryProvider)
          .setSocialMuted(widget.conversationId, value);
    } catch (_) {
      if (mounted) setState(() => _muted = !value);
    } finally {
      if (mounted) setState(() => _savingMute = false);
    }
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: _deepLink));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Direct chat link copied.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Chat Info'),
      ),
      body: UnifiedChatContainer(
        child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: CircleAvatar(
                  radius: 36,
                  backgroundColor: cs.primaryContainer,
                  child: Icon(
                    Icons.person_rounded,
                    size: 36,
                    color: cs.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                widget.peerName,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              Card(
                child: SwitchListTile(
                  secondary: const Icon(Icons.notifications_off_outlined),
                  title: const Text('Mute notifications'),
                  value: _muted,
                  onChanged: _savingMute ? null : _toggleMute,
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.link_rounded),
                  title: const Text('Share chat link'),
                  subtitle: Text(
                    _deepLink,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: _copyLink,
                  ),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.perm_media_outlined),
                  title: const Text('Media & Links'),
                  subtitle: const Text(
                    'Use in-chat search to filter photos and links',
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }
}
