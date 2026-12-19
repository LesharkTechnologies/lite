import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/widgets/maps/location_preview.dart';
import '../../../theme/app_tokens.dart';
import '../../../widgets/soft_surface.dart';
import '../data/mall_models.dart';

/// Displays a Mall shop's physical location on an interactive `flutter_map`
/// (with full-screen map expansion via `LocationPreview`) plus an external
/// map launcher (Google Maps / device default maps app) for turn-by-turn
/// directions.
class MallShopLocationCard extends StatelessWidget {
  const MallShopLocationCard({
    super.key,
    required this.shop,
  });

  final MallShopSummary shop;

  Future<void> _openExternalMap(BuildContext context) async {
    final Uri uri;
    if (shop.hasCoordinates) {
      uri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${shop.latitude},${shop.longitude}',
      );
    } else {
      final queryParts = [
        if (shop.addressText.isNotEmpty) shop.addressText,
        if (shop.townName.isNotEmpty) shop.townName,
        if (shop.countyName.isNotEmpty) shop.countyName,
        'Kenya',
      ];
      uri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(queryParts.join(', '))}',
      );
    }
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open external map app.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasAnyLocation =
        shop.hasCoordinates ||
        shop.addressText.isNotEmpty ||
        shop.countyName.isNotEmpty ||
        shop.townName.isNotEmpty;
    if (!hasAnyLocation) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final locationSubtitle = [
      if (shop.addressText.isNotEmpty) shop.addressText,
      if (shop.townName.isNotEmpty) shop.townName,
      if (shop.countyName.isNotEmpty) shop.countyName,
    ].join(' · ');

    return SoftSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.location_on_outlined, size: 20),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Shop Location',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              TextButton.icon(
                onPressed: () => _openExternalMap(context),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('External Map'),
              ),
            ],
          ),
          if (locationSubtitle.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(locationSubtitle, style: theme.textTheme.bodySmall),
          ],
          if (shop.hasCoordinates) ...[
            const SizedBox(height: AppSpacing.sm),
            LocationPreview(
              latitude: shop.latitude,
              longitude: shop.longitude,
              title: shop.name,
              description: locationSubtitle.isNotEmpty ? locationSubtitle : null,
              county: shop.countyName.isNotEmpty ? shop.countyName : null,
              town: shop.townName.isNotEmpty ? shop.townName : null,
              height: 190,
              allowFullScreen: true,
              showDirections: true,
              allowCoordinateCopy: true,
            ),
          ],
        ],
      ),
    );
  }
}
