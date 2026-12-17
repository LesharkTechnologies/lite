import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../../../widgets/brand_mark.dart';
import '../../../widgets/soft_surface.dart';
import '../support_chat_screen.dart';

/// Modern website-style floating live-chat launcher that opens an embedded
/// Support Live Chat box (floating card on wide screens, sheet on mobile).
class SupportFloatingChatButton extends ConsumerStatefulWidget {
  const SupportFloatingChatButton({super.key});

  @override
  ConsumerState<SupportFloatingChatButton> createState() =>
      _SupportFloatingChatButtonState();
}

class _SupportFloatingChatButtonState
    extends ConsumerState<SupportFloatingChatButton> {
  OverlayEntry? _overlay;

  @override
  void dispose() {
    _overlay?.remove();
    _overlay = null;
    super.dispose();
  }

  void _openLiveChat(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (size.width >= 720) {
      if (_overlay != null) {
        _overlay?.remove();
        _overlay = null;
        setState(() {});
        return;
      }
      final overlay = Overlay.of(context);
      _overlay = OverlayEntry(
        builder: (ctx) => Positioned(
          right: 20,
          bottom: 84,
          child: Material(
            color: Colors.transparent,
            child: SizedBox(
              width: 370,
              height: 500,
              child: RaisedPanel(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    _FloatingHeader(
                      onClose: () {
                        _overlay?.remove();
                        _overlay = null;
                        if (mounted) setState(() {});
                      },
                    ),
                    const Expanded(
                      child: SupportLiveChatView(compact: true),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      overlay.insert(_overlay!);
      setState(() {});
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetCtx) => SizedBox(
        height: size.height * 0.82,
        child: Column(
          children: [
            _FloatingHeader(onClose: () => Navigator.of(sheetCtx).pop()),
            const Expanded(
              child: SupportLiveChatView(compact: true),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.extended(
      onPressed: () => _openLiveChat(context),
      icon: Icon(
        _overlay != null ? Icons.close_rounded : Icons.support_agent_rounded,
      ),
      label: Text(_overlay != null ? 'Close chat' : 'Chat with Ispilo'),
    );
  }
}

class _FloatingHeader extends StatelessWidget {
  const _FloatingHeader({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          const BrandMark(size: 28),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ispilo Support · Agent',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  'Direct live chat with Ispilo Team',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Close chat',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}
