import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/utils/external_url_opener.dart';
import '../theme/app_tokens.dart';
import 'brand_mark.dart';
import 'soft_surface.dart';

/// Rich deep-link share sheet with preview card and one-tap actions for
/// WhatsApp, Telegram, X, Instagram, and Copy Link.
class IspiloShareSheet extends StatefulWidget {
  const IspiloShareSheet({
    super.key,
    required this.category,
    required this.title,
    required this.url,
    this.subtitle,
    this.badge,
    this.shareText,
  });

  final String category;
  final String title;
  final String url;
  final String? subtitle;
  final String? badge;
  final String? shareText;

  static Future<void> show(
    BuildContext context, {
    required String category,
    required String title,
    required String url,
    String? subtitle,
    String? badge,
    String? shareText,
  }) {
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Share link is not available yet.')),
      );
      return Future<void>.value();
    }
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => IspiloShareSheet(
        category: category,
        title: title,
        url: cleanUrl,
        subtitle: subtitle,
        badge: badge,
        shareText: shareText,
      ),
    );
  }

  @override
  State<IspiloShareSheet> createState() => _IspiloShareSheetState();
}

class _IspiloShareSheetState extends State<IspiloShareSheet> {
  bool _copied = false;

  String get _composedMessage {
    final custom = widget.shareText?.trim();
    if (custom != null && custom.isNotEmpty) {
      return '$custom\n${widget.url}';
    }
    final sub = widget.subtitle?.trim();
    if (sub != null && sub.isNotEmpty) {
      return '${widget.title} — $sub\n${widget.url}';
    }
    return '${widget.title} on ISPilo Kenya\n${widget.url}';
  }

  Future<void> _copyLink({bool fullCaption = false, String? notice}) async {
    await Clipboard.setData(
      ClipboardData(text: fullCaption ? _composedMessage : widget.url),
    );
    if (!mounted) return;
    setState(() => _copied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(notice ?? 'Link copied to clipboard!'),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _launchChannel({
    required String targetUrl,
    required String channelName,
    bool copyCaptionFirst = false,
  }) async {
    if (copyCaptionFirst) {
      await Clipboard.setData(ClipboardData(text: _composedMessage));
    }
    final opened = await openExternalShareUrl(targetUrl);
    if (!mounted) return;
    if (!opened) {
      await _copyLink(
        fullCaption: true,
        notice: 'Copied for $channelName — paste to share!',
      );
      return;
    }
    if (copyCaptionFirst) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Caption & link copied — paste in $channelName!'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final encodedMsg = Uri.encodeComponent(_composedMessage);
    final encodedUrl = Uri.encodeComponent(widget.url);
    final encodedTextOnly = Uri.encodeComponent(
      widget.shareText?.trim().isNotEmpty == true
          ? widget.shareText!.trim()
          : (widget.subtitle?.trim().isNotEmpty == true
                ? '${widget.title} — ${widget.subtitle!.trim()}'
                : '${widget.title} on ISPilo Kenya'),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        0,
        AppSpacing.screen,
        AppSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.share_rounded, color: scheme.primary, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Share ${widget.category}',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Rich Preview Card
          RaisedPanel(
            color: scheme.surfaceContainerLow,
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const BrandMark(size: 34),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.category.toUpperCase(),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                            ),
                          ),
                          Text(
                            widget.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.badge != null &&
                        widget.badge!.trim().isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          widget.badge!.trim(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (widget.subtitle != null &&
                    widget.subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    widget.subtitle!.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.link_rounded,
                        size: 16,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          widget.url,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.lg),

          // Primary One-Tap Social Targets
          Wrap(
            alignment: WrapAlignment.spaceEvenly,
            spacing: 12,
            runSpacing: 12,
            children: [
              _ShareTargetButton(
                label: 'WhatsApp',
                icon: Icons.chat_rounded,
                background: const Color(0xFF25D366),
                foreground: Colors.white,
                onTap: () => _launchChannel(
                  targetUrl: 'https://wa.me/?text=$encodedMsg',
                  channelName: 'WhatsApp',
                ),
              ),
              _ShareTargetButton(
                label: 'Telegram',
                icon: Icons.send_rounded,
                background: const Color(0xFF229ED9),
                foreground: Colors.white,
                onTap: () => _launchChannel(
                  targetUrl:
                      'https://t.me/share/url?url=$encodedUrl&text=$encodedTextOnly',
                  channelName: 'Telegram',
                ),
              ),
              _ShareTargetButton(
                label: 'X',
                icon: Icons.alternate_email_rounded,
                background: isDark ? Colors.white : const Color(0xFF14171A),
                foreground: isDark ? Colors.black : Colors.white,
                onTap: () => _launchChannel(
                  targetUrl:
                      'https://twitter.com/intent/tweet?text=$encodedTextOnly&url=$encodedUrl',
                  channelName: 'X',
                ),
              ),
              _ShareTargetButton(
                label: 'Instagram',
                icon: Icons.camera_alt_rounded,
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFFF58529),
                    Color(0xFFDD2A7B),
                    Color(0xFF8134AF),
                  ],
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                ),
                foreground: Colors.white,
                onTap: () => _launchChannel(
                  targetUrl: 'https://www.instagram.com/',
                  channelName: 'Instagram',
                  copyCaptionFirst: true,
                ),
              ),
              _ShareTargetButton(
                label: _copied ? 'Copied' : 'Copy Link',
                icon: _copied ? Icons.check_rounded : Icons.copy_rounded,
                background: scheme.primaryContainer,
                foreground: scheme.onPrimaryContainer,
                onTap: () => _copyLink(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ShareTargetButton extends StatelessWidget {
  const _ShareTargetButton({
    required this.label,
    required this.icon,
    required this.foreground,
    required this.onTap,
    this.background,
    this.gradient,
  });

  final String label;
  final IconData icon;
  final Color? background;
  final Gradient? gradient;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: SizedBox(
        width: 68,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: gradient == null ? background : null,
                gradient: gradient,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, color: foreground, size: 23),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
