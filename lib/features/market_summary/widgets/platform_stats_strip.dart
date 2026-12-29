import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/live_refresh_timer.dart';
import '../../../theme/app_tokens.dart';
import '../data/market_summary_repository.dart';

/// Baseline offline/pre-launch customer count added strictly in the display layer.
/// The backend `/api/v1/market-summary` API continues to report raw DB counts.
const int kBaselineCustomersOffset = 36;

/// Distribution of [kBaselineCustomersOffset] across seven launch counties.
/// Keys are lowercase to match county lookups case-insensitively.
/// Total must equal [kBaselineCustomersOffset].
const Map<String, int> kBaselineCustomersByCounty = {
  'nairobi': 12,
  'kiambu': 6,
  'mombasa': 5,
  'nakuru': 5,
  'kisumu': 4,
  'uasin gishu': 2,
  'machakos': 2,
};

/// Returns the display-only customer baseline for [county].
///
/// - Nationwide (null/blank) receives the full [kBaselineCustomersOffset].
/// - A listed launch county receives only its distributed share.
/// - Other counties receive no baseline, avoiding showing the same 36
///   customers in every county.
int baselineCustomersForCounty(String? county) {
  final key = county?.trim().toLowerCase() ?? '';
  if (key.isEmpty) return kBaselineCustomersOffset;
  return kBaselineCustomersByCounty[key] ?? 0;
}

/// Live community stats strip displaying ISPs, Technicians, Customers (+36
/// distributed by county), and Total Joined users. Auto-refreshes every 1
/// minute while visible.
class PlatformStatsStrip extends ConsumerStatefulWidget {
  const PlatformStatsStrip({super.key, this.county, this.compact = false});

  final String? county;
  final bool compact;

  @override
  ConsumerState<PlatformStatsStrip> createState() => _PlatformStatsStripState();
}

class _PlatformStatsStripState extends ConsumerState<PlatformStatsStrip> {
  Timer? _refreshTimer;

  MarketSummaryQuery get _query =>
      (county: widget.county, service: '', period: '30d');

  @override
  void initState() {
    super.initState();
    _refreshTimer = startLiveRefreshTimer(const Duration(minutes: 1), () {
      if (!mounted) return;
      ref.invalidate(marketSummaryProvider(_query));
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(marketSummaryProvider(_query));
    final overview = async.asData?.value.overview;
    if (overview == null) {
      return const SizedBox.shrink();
    }

    final isps = overview.activeIsps;
    final techs = overview.activeTechnicians;
    final customers =
        overview.activeCustomers + baselineCustomersForCounty(widget.county);
    final total = isps + techs + customers;

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: widget.compact ? 10 : AppSpacing.md,
        vertical: widget.compact ? 8 : AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.trending_up_rounded, size: 15, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$total users joined on ISPilo so far',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                'Live',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _StatPill(
                icon: Icons.router_outlined,
                label: 'ISPs',
                value: isps,
                compact: widget.compact,
              ),
              _StatPill(
                icon: Icons.handyman_outlined,
                label: 'Techs',
                value: techs,
                compact: widget.compact,
              ),
              _StatPill(
                icon: Icons.people_outline_rounded,
                label: 'Customers',
                value: customers,
                compact: widget.compact,
              ),
              _StatPill(
                icon: Icons.groups_rounded,
                label: 'Total',
                value: total,
                highlight: true,
                compact: widget.compact,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.icon,
    required this.label,
    required this.value,
    this.highlight = false,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final int value;
  final bool highlight;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = highlight
        ? scheme.primaryContainer
        : scheme.surfaceContainerHighest.withValues(alpha: 0.65);
    final fg = highlight ? scheme.onPrimaryContainer : scheme.onSurface;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 13 : 14, color: fg),
          const SizedBox(width: 4),
          Text(
            '$value $label',
            style: TextStyle(
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
