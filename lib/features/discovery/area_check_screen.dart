import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/skeletons.dart';
import '../auth/widgets/guest_browse_overlay.dart';
import '../briefings/data/briefing_repository.dart';
import 'data/area_coverage_repository.dart';
import 'data/geo_serviceability_repository.dart';
import 'data/outage_notices.dart';

class AreaCheckScreen extends ConsumerStatefulWidget {
  const AreaCheckScreen({super.key});

  @override
  ConsumerState<AreaCheckScreen> createState() => _AreaCheckScreenState();
}

class _AreaCheckScreenState extends ConsumerState<AreaCheckScreen> {
  late final TextEditingController _county;
  final _town = TextEditingController();
  final _estate = TextEditingController();
  AreaCoveragePage? _page;
  bool _loading = false;
  bool _joiningWaitlist = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _county = TextEditingController(
      text: ref.read(selectedCountyProvider) ?? '',
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_county.text.trim().isNotEmpty) _check();
    });
  }

  @override
  void dispose() {
    _county.dispose();
    _town.dispose();
    _estate.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final county = _county.text.trim();
    final validation = areaPlaceValidationError(
      county: county,
      town: _town.text,
      estate: _estate.text,
    );
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(areaCoverageRepositoryProvider)
          .loadCoverage(county: county, town: _town.text, estate: _estate.text);
      if (!mounted) return;
      setState(() {
        _page = page;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Coverage could not be checked. Try again in a moment.';
      });
    }
  }

  Future<void> _joinWaitlist() async {
    final county = _county.text.trim();
    final validation = areaPlaceValidationError(
      county: county,
      town: _town.text,
      estate: _estate.text,
    );
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    final allowed = await requireSignedIn(
      context,
      ref,
      next: '/area-check',
      reason: 'Sign in to join the coverage waitlist for this area and return to area check.',
    );
    if (!allowed || !mounted) return;
    setState(() => _joiningWaitlist = true);
    try {
      await ref
          .read(geoServiceabilityRepositoryProvider)
          .joinWaitlist(
            county: county,
            town: _town.text,
            estate: _estate.text,
            notes: 'Requested from Check My Estate',
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'You are on the coverage waitlist. We will notify you when a provider expands here.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not join the coverage waitlist. Sign in and try again.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _joiningWaitlist = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final briefingsAsync = ref.watch(publicBriefingsProvider(''));
    final page = _page;
    final areaTokens = [
      if (page != null) page.county,
      if (page != null) page.town,
      if (page != null) page.estate,
      _county.text,
      _town.text,
      _estate.text,
    ];

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/'),
        title: const Text('Check my estate'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.sm,
              AppSpacing.screen,
              AppSpacing.xxl,
            ),
            children: [
              Text(
                'Verified coverage before you request',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Check which ISPs list coverage in your town or estate, and read published outage and maintenance notices for the area.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  children: [
                    TextField(
                      controller: _county,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'County',
                        prefixIcon: Icon(Icons.map_outlined),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _town,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Town / sub-county',
                        prefixIcon: Icon(Icons.location_city_outlined),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _estate,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Estate / building',
                        prefixIcon: Icon(Icons.holiday_village_outlined),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _loading ? null : _check,
                        icon: _loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.search_rounded),
                        label: Text(
                          _loading ? 'Checking coverage…' : 'Check my area',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.md),
                _InlineError(message: _error!, onRetry: _check),
              ],
              if (_loading && page == null) ...[
                const SizedBox(height: AppSpacing.lg),
                const SkeletonBox(height: 150, radius: AppRadius.lg),
              ],
              if (page != null) ...[
                const SizedBox(height: AppSpacing.lg),
                _CoverageSummary(page: page),
                const SizedBox(height: AppSpacing.md),
                if (page.isps.isEmpty)
                  _WaitlistCard(
                    loading: _joiningWaitlist,
                    onJoin: _joinWaitlist,
                  )
                else
                  for (final isp in page.isps) ...[
                    _CoverageProviderCard(
                      isp: isp,
                      county: page.county,
                      onOpen: () => context.push(
                        '/providers/${Uri.encodeComponent(isp.id)}',
                      ),
                      onCompare: () => context.push(
                        '/compare-plans?county=${Uri.encodeQueryComponent(page.county)}&isp_id=${Uri.encodeQueryComponent(isp.id)}',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                const SizedBox(height: AppSpacing.sm),
                OutlinedButton.icon(
                  onPressed: () => context.push(
                    '/compare-plans?county=${Uri.encodeQueryComponent(page.county)}',
                  ),
                  icon: const Icon(Icons.compare_arrows_rounded),
                  label: const Text('Compare plans in this area'),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              Row(
                children: [
                  Icon(
                    Icons.campaign_outlined,
                    size: 20,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Outage & maintenance notices',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'Published ISPilo briefings from providers and the community. These are notices, not a live network-monitoring feed.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              briefingsAsync.when(
                loading: () =>
                    const SkeletonBox(height: 96, radius: AppRadius.lg),
                error: (_, _) => const _NoticeGhost(
                  message: 'Outage notices are temporarily unavailable.',
                ),
                data: (briefings) {
                  final feed = OutageNoticeFeed.fromBriefings(
                    briefings,
                    areaTokens: areaTokens,
                  );
                  if (feed.isEmpty) {
                    return const _NoticeGhost(
                      message: 'No published outage or maintenance notice matches this area right now.',
                    );
                  }
                  return Column(
                    children: [
                      for (final notice in feed.local) ...[
                        _NoticeCard(notice: notice, highlighted: true),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                      for (final notice in feed.other) ...[
                        _NoticeCard(notice: notice, highlighted: false),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoverageSummary extends StatelessWidget {
  const _CoverageSummary({required this.page});

  final AreaCoveragePage page;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = AppStatusColors.of(context);
    final area = [
      page.estate,
      page.town,
      page.county,
    ].where((value) => value.trim().isNotEmpty).join(', ');
    final listed = page.isps.length;
    final verified = page.isps.where((isp) => isp.covered).length;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: .32),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            listed > 0
                ? Icons.check_circle_rounded
                : Icons.info_outline_rounded,
            color: listed > 0 ? colors.success : scheme.primary,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  listed > 0
                      ? '$listed provider${listed == 1 ? '' : 's'} listed here'
                      : 'No provider has listed coverage yet',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (listed > 0 && verified != listed) ...[
                  const SizedBox(height: 2),
                  Text(
                    '$verified confirmed serviceable by provider records.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (area.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    area,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  '${page.ispCount} providers · ${page.packageCount} packages'
                  '${page.fromPrice > 0 ? ' · from KES ${page.fromPrice.toStringAsFixed(0)}' : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverageProviderCard extends StatelessWidget {
  const _CoverageProviderCard({
    required this.isp,
    required this.county,
    required this.onOpen,
    required this.onCompare,
  });

  final AreaCoverageIsp isp;
  final String county;
  final VoidCallback onOpen;
  final VoidCallback onCompare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = AppStatusColors.of(context);
    final serviceability = isp.serviceability.trim().toLowerCase();
    final statusColor = isp.covered
        ? colors.success
        : serviceability == 'survey_required'
        ? colors.warning
        : serviceability == 'not_serviceable'
        ? scheme.error
        : scheme.onSurfaceVariant;
    final statusLabel = isp.coverageLabel;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isp.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  statusLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: 4,
            children: [
              if (isp.rating > 0)
                Text(
                  '★ ${isp.rating.toStringAsFixed(1)}'
                  '${isp.reviewCount > 0 ? ' (${isp.reviewCount})' : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              if (isp.estimatedDays > 0)
                Text(
                  'Typically ~${isp.estimatedDays} day${isp.estimatedDays == 1 ? '' : 's'}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              Text(
                isp.fromPrice > 0
                    ? 'From KES ${isp.fromPrice.toStringAsFixed(0)}'
                    : '${isp.packages.length} plans',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (isp.packages.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              isp.packages
                  .take(3)
                  .map((package) {
                    final price = package.price > 0
                        ? 'KES ${package.price.toStringAsFixed(0)}'
                        : 'On request';
                    final speed = package.speed.trim().isNotEmpty
                        ? package.speed.trim()
                        : package.speedMbps > 0
                        ? '${package.speedMbps.toStringAsFixed(0)} Mbps'
                        : 'Speed not listed';
                    return '${package.name} · $speed · $price';
                  })
                  .join('\n'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurface,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              OutlinedButton.icon(
                onPressed: onOpen,
                icon: const Icon(Icons.storefront_outlined, size: 18),
                label: const Text('View provider'),
              ),
              TextButton.icon(
                onPressed: onCompare,
                icon: const Icon(Icons.compare_arrows_rounded, size: 18),
                label: const Text('Compare'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.notice, required this.highlighted});

  final OutageNotice notice;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = AppStatusColors.of(context);
    final date = notice.briefing.displayDate;
    return Material(
      color: highlighted
          ? colors.warningContainer.withValues(alpha: .55)
          : scheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        onTap: () => context.push(
          '/briefings/${Uri.encodeComponent(notice.briefing.id)}',
        ),
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: highlighted
                  ? colors.warning.withValues(alpha: .45)
                  : scheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    highlighted
                        ? Icons.warning_amber_rounded
                        : Icons.campaign_outlined,
                    size: 18,
                    color: highlighted ? colors.warning : scheme.primary,
                  ),
                  const SizedBox(width: 6),
                  if (highlighted)
                    Text(
                      'Matches your area',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.warning,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  const Spacer(),
                  if (date != null)
                    Text(
                      DateFormat('d MMM').format(date.toLocal()),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                notice.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (notice.summary.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  notice.summary,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _WaitlistCard extends StatelessWidget {
  const _WaitlistCard({required this.loading, required this.onJoin});

  final bool loading;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .4),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No verified coverage here yet',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Join the waitlist and we will notify you when a provider publishes coverage in this estate.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.tonalIcon(
            onPressed: loading ? null : onJoin,
            icon: loading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.notifications_active_outlined),
            label: const Text('Join coverage waitlist'),
          ),
        ],
      ),
    );
  }
}

class _NoticeGhost extends StatelessWidget {
  const _NoticeGhost({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 20,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: .45),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: scheme.onErrorContainer),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
