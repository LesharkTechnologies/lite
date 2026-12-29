import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/external_url_opener.dart';
import '../../../theme/app_tokens.dart';
import '../../auth/providers.dart';
import '../data/mall_models.dart';
import '../mall_product_detail_screen.dart';
import '../mall_shell_screen.dart';
import '../mall_shop_storefront_screen.dart';
import '../providers.dart';

/// Compact native-style sponsored ad card injected inline while scrolling
/// Social posts and ISPilo Stack questions.
class MallInlineAdCard extends ConsumerStatefulWidget {
  const MallInlineAdCard({super.key, required this.ad});

  final MallSponsoredItem ad;

  @override
  ConsumerState<MallInlineAdCard> createState() => _MallInlineAdCardState();
}

class _MallInlineAdCardState extends ConsumerState<MallInlineAdCard> {
  bool _impressionRecorded = false;

  @override
  Widget build(BuildContext context) {
    final ad = widget.ad;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final signedIn = ref.watch(hasSessionProvider).asData?.value ?? false;
    if (!_impressionRecorded && signedIn && ad.id.isNotEmpty) {
      _impressionRecorded = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          ref.read(mallRepositoryProvider).recordSponsorshipImpression(ad.id),
        );
      });
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () async {
          if (signedIn && ad.id.isNotEmpty) {
            unawaited(
              ref.read(mallRepositoryProvider).recordSponsorshipClick(ad.id),
            );
          }
          final targetUrl = ad.targetUrl.trim();
          final target = ad.targetId.trim();
          final urlCandidate = targetUrl.isNotEmpty ? targetUrl : target;
          final targetUri = Uri.tryParse(urlCandidate);
          if (targetUrl.isNotEmpty && targetUri?.scheme == 'https') {
            await openExternalShareUrl(targetUrl);
            return;
          }
          if (targetUrl.startsWith('/')) {
            if (context.mounted) context.push(targetUrl);
            return;
          }
          if ((ad.targetType.toLowerCase() == 'external' ||
                  ad.targetType.toLowerCase() == 'url') &&
              targetUri?.scheme == 'https') {
            await openExternalShareUrl(urlCandidate);
            return;
          }
          if (target.startsWith('/')) {
            if (context.mounted) context.push(target);
            return;
          }
          if (!context.mounted) return;
          if (ad.targetType.toLowerCase() == 'shop' && target.isNotEmpty) {
            MallShopSummary? shop;
            Future<MallDiscoverySnapshot?> loadSnapshot() async {
              try {
                return await ref.read(mallDiscoveryProvider.future);
              } catch (_) {
                return null;
              }
            }

            MallShopSummary? findShop(MallDiscoverySnapshot? snapshot) {
              if (snapshot == null) return null;
              for (final candidate in snapshot.shops) {
                if (candidate.id == target || candidate.slug == target) {
                  return candidate;
                }
              }
              return null;
            }

            shop = findShop(await loadSnapshot());
            if (shop == null) {
              try {
                final fresh = await ref
                    .read(mallRepositoryProvider)
                    .fetchDiscovery();
                shop = findShop(fresh);
              } catch (_) {}
            }
            if (!context.mounted) return;
            final looksLikeUuid = RegExp(r'^[0-9a-fA-F-]{36}$')
                .hasMatch(target);
            if (shop != null || !looksLikeUuid) {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MallShopStorefrontScreen(
                    shopSlug: shop?.slug ?? target,
                    shopName: shop?.name ?? ad.headline,
                  ),
                ),
              );
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('This promoted shop is unavailable.'),
                ),
              );
            }
            return;
          }
          if (ad.targetType.toLowerCase() == 'listing' && target.isNotEmpty) {
            try {
              final detail = await ref
                  .read(mallRepositoryProvider)
                  .fetchListingDetail(target);
              if (!context.mounted) return;
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      MallProductDetailScreen(initialListing: detail.listing),
                ),
              );
              return;
            } catch (_) {}
          }
          if (!context.mounted) return;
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
