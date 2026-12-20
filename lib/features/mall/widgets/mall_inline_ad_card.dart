import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/external_url_opener.dart';
import '../../../theme/app_tokens.dart';
import '../data/mall_models.dart';
import '../mall_shell_screen.dart';
import '../mall_shop_storefront_screen.dart';
import '../providers.dart';

/// Compact native-style sponsored ad card injected inline while scrolling
/// Social posts and ISPilo Stack questions.
class MallInlineAdCard extends ConsumerWidget {
  const MallInlineAdCard({super.key, required this.ad});

  final MallSponsoredItem ad;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () async {
          if (ad.id.isNotEmpty) {
            unawaited(
              ref.read(mallRepositoryProvider).recordSponsorshipClick(ad.id),
            );
          }
          final targetUrl = ad.targetUrl.trim();
          final target = ad.targetId.trim();
          final urlCandidate = targetUrl.isNotEmpty ? targetUrl : target;
          final targetUri = Uri.tryParse(urlCandidate);
          final isExternal =
              targetUrl.isNotEmpty ||
              ad.targetType.toLowerCase() == 'external' ||
              ad.targetType.toLowerCase() == 'url' ||
              targetUri?.scheme == 'https';
          if (isExternal && targetUri?.scheme == 'https') {
            await openExternalShareUrl(urlCandidate);
            return;
          }
          if (target.startsWith('/')) {
            if (context.mounted) context.push(target);
            return;
          }
          if (!context.mounted) return;
          if (ad.targetType.toLowerCase() == 'shop' && target.isNotEmpty) {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MallShopStorefrontScreen(
                  shopSlug: target,
                  shopName: ad.headline.isNotEmpty ? ad.headline : 'Shop',
                ),
              ),
            );
            return;
          }
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const MallShellScreen()),
          );
        },
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: scheme.primary.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(
                  Icons.storefront_outlined,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'SPONSORED · MALL',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ad.headline.isNotEmpty
                          ? ad.headline
                          : 'Featured deal on ISPilo Mall',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(Icons.arrow_forward_ios, size: 14, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}
