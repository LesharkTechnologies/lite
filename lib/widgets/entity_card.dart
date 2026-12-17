import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/security/url_allowlist.dart';
import '../features/media/widgets/secure_media_image.dart';
import '../theme/app_status_colors.dart';
import '../theme/app_tokens.dart';
import 'soft_surface.dart';

enum EntityKind { isp, technician, customer }

enum AvailabilityTone { success, warning, neutral }

@immutable
class RatingValue {
  const RatingValue({required this.score, this.count});

  final double score;
  final int? count;
}

@immutable
class PriceValue {
  const PriceValue({required this.amount, this.prefix = 'KES', this.suffix});

  final double amount;
  final String prefix;
  final String? suffix;
}

@immutable
class Availability {
  const Availability({
    required this.label,
    this.tone = AvailabilityTone.success,
  });

  final String label;
  final AvailabilityTone tone;
}

@immutable
class EntityAction {
  const EntityAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;
}

/// The shared data contract for ISP, technician, and customer cards.
///
/// Screens may add a trailing widget (for example a favourite button) but must
/// not fork the card body. `meta` is capped at two items and `chips` at three
/// so the card height stays predictable at Big text.
@immutable
class EntityCardData {
  const EntityCardData({
    required this.kind,
    required this.id,
    required this.title,
    this.imageUrl,
    this.verified = false,
    this.rating,
    this.meta = const <String>[],
    this.chips = const <String>[],
    this.price,
    this.availability,
    this.action,
  });

  final EntityKind kind;
  final String id;
  final String title;
  final String? imageUrl;
  final bool verified;
  final RatingValue? rating;
  final List<String> meta;
  final List<String> chips;
  final PriceValue? price;
  final Availability? availability;
  final EntityAction? action;

  factory EntityCardData.isp({
    required String id,
    required String title,
    String? imageUrl,
    bool verified = false,
    RatingValue? rating,
    List<String> meta = const <String>[],
    List<String> chips = const <String>[],
    PriceValue? price,
    Availability? availability,
    EntityAction? action,
  }) {
    return EntityCardData(
      kind: EntityKind.isp,
      id: id,
      title: title,
      imageUrl: imageUrl,
      verified: verified,
      rating: rating,
      meta: meta,
      chips: chips,
      price: price,
      availability: availability,
      action: action,
    );
  }

  factory EntityCardData.technician({
    required String id,
    required String title,
    String? imageUrl,
    bool verified = false,
    RatingValue? rating,
    List<String> meta = const <String>[],
    List<String> chips = const <String>[],
    PriceValue? price,
    Availability? availability,
    EntityAction? action,
  }) {
    return EntityCardData(
      kind: EntityKind.technician,
      id: id,
      title: title,
      imageUrl: imageUrl,
      verified: verified,
      rating: rating,
      meta: meta,
      chips: chips,
      price: price,
      availability: availability,
      action: action,
    );
  }

  factory EntityCardData.customer({
    required String id,
    required String title,
    String? imageUrl,
    bool verified = false,
    RatingValue? rating,
    List<String> meta = const <String>[],
    List<String> chips = const <String>[],
    PriceValue? price,
    Availability? availability,
    EntityAction? action,
  }) {
    return EntityCardData(
      kind: EntityKind.customer,
      id: id,
      title: title,
      imageUrl: imageUrl,
      verified: verified,
      rating: rating,
      meta: meta,
      chips: chips,
      price: price,
      availability: availability,
      action: action,
    );
  }
}

/// One card body for every entity type. The kind only changes the fallback
/// avatar icon and semantic label, never the layout or palette.
class EntityCard extends StatelessWidget {
  const EntityCard({super.key, required this.data, this.onTap, this.trailing});

  final EntityCardData data;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final meta = data.meta.take(2).toList(growable: false);
    final chips = data.chips.take(3).toList(growable: false);

    return Semantics(
      button: onTap != null,
      label: _semanticLabel(),
      child: SharpBlock(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 96),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _EntityAvatar(data: data, size: AppSizes.avatarMd),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              data.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          if (data.verified) ...[
                            const SizedBox(width: AppSpacing.xs),
                            const _VerifiedBadge(),
                          ],
                          if (trailing != null) ...[
                            const SizedBox(width: AppSpacing.xs),
                            trailing!,
                          ],
                        ],
                      ),
                      if (data.rating != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        _RatingRow(rating: data.rating!),
                      ],
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          meta.join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (chips.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            for (final chip in chips) _EntityChip(label: chip),
                          ],
                        ),
                      ],
                      if (data.price != null || data.availability != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: AppSpacing.md,
                          runSpacing: AppSpacing.xs,
                          children: [
                            if (data.price != null)
                              _PriceText(price: data.price!),
                            if (data.availability != null)
                              _AvailabilityRow(
                                availability: data.availability!,
                              ),
                          ],
                        ),
                      ],
                      if (data.action != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: data.action!.onPressed,
                            child: Text(data.action!.label),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _semanticLabel() {
    final parts = <String>[
      switch (data.kind) {
        EntityKind.isp => 'Internet provider',
        EntityKind.technician => 'Technician',
        EntityKind.customer => 'Customer',
      },
      data.title,
      if (data.verified) 'Verified',
      if (data.rating != null)
        data.rating!.count == null
            ? '${data.rating!.score.toStringAsFixed(1)} out of 5'
            : '${data.rating!.score.toStringAsFixed(1)} out of 5, '
                  '${data.rating!.count} reviews',
      if (data.availability != null) data.availability!.label,
    ];
    return parts.join('. ');
  }
}

class _EntityAvatar extends StatelessWidget {
  const _EntityAvatar({required this.data, required this.size});

  final EntityCardData data;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rawImageUrl = data.imageUrl?.trim();
    final imageUrl = rawImageUrl == null || rawImageUrl.isEmpty
        ? null
        : UrlAllowlist.parse(rawImageUrl)?.toString();
    final fallback = Container(
      width: size,
      height: size,
      color: scheme.primaryContainer,
      alignment: Alignment.center,
      child: Text(
        _initials(data.title),
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: scheme.onPrimaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: imageUrl == null
            ? fallback
            : SecureMediaImage(
                url: imageUrl,
                width: size,
                height: size,
                fit: BoxFit.cover,
                error: fallback,
              ),
      ),
    );
  }

  String _initials(String title) {
    final words = title
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .toList(growable: false);
    if (words.isEmpty) return '?';
    return words.map((word) => word[0].toUpperCase()).join();
  }
}

class _VerifiedBadge extends StatelessWidget {
  const _VerifiedBadge();

  @override
  Widget build(BuildContext context) {
    final status = AppStatusColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: status.successContainer,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.verified_rounded,
            size: 14,
            color: status.onSuccessContainer,
          ),
          const SizedBox(width: 2),
          Text(
            'Verified',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: status.onSuccessContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _RatingRow extends StatelessWidget {
  const _RatingRow({required this.rating});

  final RatingValue rating;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded, size: 16, color: scheme.secondary),
        const SizedBox(width: 2),
        Text(
          rating.score.toStringAsFixed(1),
          style: Theme.of(context).textTheme.labelMedium,
        ),
        if (rating.count != null && rating.count! > 0) ...[
          const SizedBox(width: 4),
          Text(
            '(${rating.count})',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

class _EntityChip extends StatelessWidget {
  const _EntityChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}

class _PriceText extends StatelessWidget {
  const _PriceText({required this.price});

  final PriceValue price;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final digits = price.amount == price.amount.roundToDouble() ? 0 : 2;
    final amount = NumberFormat.currency(
      locale: 'en',
      symbol: '',
      decimalDigits: digits,
    ).format(price.amount).trim();

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${price.prefix} ',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          TextSpan(text: amount, style: theme.textTheme.titleMedium),
          if (price.suffix != null)
            TextSpan(
              text: ' ${price.suffix}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _AvailabilityRow extends StatelessWidget {
  const _AvailabilityRow({required this.availability});

  final Availability availability;

  @override
  Widget build(BuildContext context) {
    final status = AppStatusColors.of(context);
    final tone = switch (availability.tone) {
      AvailabilityTone.success => status.success,
      AvailabilityTone.warning => status.warning,
      AvailabilityTone.neutral => Theme.of(
        context,
      ).colorScheme.onSurfaceVariant,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(availability.label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
