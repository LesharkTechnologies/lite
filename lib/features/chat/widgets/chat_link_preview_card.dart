import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_providers.dart';
import '../../../app/deep_link_listener.dart';
import '../../../core/utils/external_url_opener.dart';
import '../../media/widgets/secure_media_image.dart';

final RegExp _kUrlRegex = RegExp(
  r'https?://[^\s<>"\)]+',
  caseSensitive: false,
);

/// Extracts the first HTTP(S) URL found in [text], or null if none exists.
String? extractFirstUrl(String text) {
  final m = _kUrlRegex.firstMatch(text);
  return m?.group(0);
}

/// Extracts a group invite token if [rawUrl] is an ISPilo room invite link.
String? extractGroupInviteToken(String rawUrl) {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  if (host != 'ispilo.co.ke' &&
      host != 'www.ispilo.co.ke' &&
      host != 'lite.ispilo.co.ke') {
    return null;
  }
  final segs = uri.pathSegments;
  if (segs.length >= 3 && segs[0] == 'rooms' && segs[1] == 'join') {
    return segs[2].trim();
  }
  return null;
}

final _invitePreviewCacheProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>?, String>((ref, token) async {
      try {
        final res = await ref
            .read(safeDioProvider)
            .get('/rooms/invitations/${Uri.encodeComponent(token)}');
        final raw = res.data;
        if (raw is Map && raw['data'] is Map) {
          return Map<String, dynamic>.from(raw['data'] as Map);
        }
        return null;
      } catch (_) {
        return null;
      }
    });

/// Renders either a rich **ISPilo Group Preview Card** (with profile pic,
/// name, category, member count, and direct Join/Open action) or a clean
/// **External Link Preview Card** (opens in browser on tap).
class ChatLinkPreviewCard extends ConsumerWidget {
  const ChatLinkPreviewCard({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final token = extractGroupInviteToken(url);
    if (token != null && token.isNotEmpty) {
      final previewAsync = ref.watch(_invitePreviewCacheProvider(token));
      return previewAsync.when(
        loading: () => _buildSimpleCard(context, cs, isGroup: true),
        error: (_, _) => _buildSimpleCard(context, cs, isGroup: true),
        data: (data) {
          if (data == null) return _buildSimpleCard(context, cs, isGroup: true);
          final name = (data['name'] ?? 'ISPilo Group').toString();
          final cat = (data['category'] ?? 'Group').toString();
          final members = (data['member_count'] as num?)?.toInt() ?? 0;
          final img = (data['image_url'] ?? '').toString().trim();
          final isMember = data['is_member'] == true;
          final roomId = (data['room_id'] ?? '').toString();

          return InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              if (isMember && roomId.isNotEmpty) {
                context.push('/rooms/$roomId');
              } else {
                context.push('/rooms/join/${Uri.encodeComponent(token)}');
              }
            },
            child: Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: cs.surface.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: img.isNotEmpty
                          ? SecureMediaImage(
                              url: img,
                              width: 44,
                              height: 44,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              color: cs.primaryContainer,
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.groups_rounded,
                                color: cs.onPrimaryContainer,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '$cat • $members members',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                        Text(
                          isMember ? 'Tap to open group' : 'Tap to join group',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: cs.primary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }
    return _buildSimpleCard(context, cs, isGroup: false);
  }

  Widget _buildSimpleCard(
    BuildContext context,
    ColorScheme cs, {
    required bool isGroup,
  }) {
    final uri = Uri.tryParse(url);
    final internalRoute = uri != null ? deepLinkUriToLocalRoute(uri) : null;
    final host = uri?.host.isNotEmpty == true ? uri!.host : url;
    final isProfileLink =
        internalRoute != null && internalRoute.startsWith('/u/');
    final isQuotationLink =
        internalRoute != null &&
        (internalRoute.startsWith('/quotation/') ||
            internalRoute.startsWith('/public/quotations/'));
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        if (isGroup) {
          final token = extractGroupInviteToken(url);
          if (token != null) {
            context.push('/rooms/join/${Uri.encodeComponent(token)}');
            return;
          }
        }
        if (internalRoute != null && internalRoute.isNotEmpty) {
          context.push(internalRoute);
          return;
        }
        openExternalShareUrl(url);
      },
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: cs.surface.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: cs.outlineVariant),
        ),
        child: Row(
          children: [
            Icon(
              isGroup
                  ? Icons.groups_outlined
                  : isProfileLink
                  ? Icons.person_outline_rounded
                  : isQuotationLink
                  ? Icons.request_quote_outlined
                  : Icons.link_rounded,
              size: 18,
              color: cs.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isGroup
                        ? 'ISPilo Group Invite'
                        : isProfileLink
                        ? 'ISPilo Profile'
                        : isQuotationLink
                        ? 'ISPilo Quotation'
                        : host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    url,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: cs.primary),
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
