import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/county_picker_sheet.dart';
import 'data/market_summary.dart';
import 'data/market_summary_repository.dart';
import 'widgets/platform_stats_strip.dart';

class MarketSummaryScreen extends ConsumerStatefulWidget {
  const MarketSummaryScreen({super.key});

  @override
  ConsumerState<MarketSummaryScreen> createState() =>
      _MarketSummaryScreenState();
}

class _MarketSummaryScreenState extends ConsumerState<MarketSummaryScreen> {
  static const _services = <String, String>{
    '': 'All services',
    'internet_installation': 'Internet installation',
    'wifi_setup': 'Wi-Fi setup',
    'network_extension': 'Network extension',
    'internet_repair': 'Internet repair',
    'cctv_installation': 'CCTV installation',
    'fiber_splicing': 'Fiber splicing',
    'site_survey': 'Site survey',
    'router_configuration': 'Router configuration',
    'other_connectivity_help': 'Other connectivity help',
  };

  String? _county;
  String _service = '';
  String _period = '30d';

  @override
  void initState() {
    super.initState();
    _county = ref.read(selectedCountyProvider);
  }

  MarketSummaryQuery get _query =>
      (county: _county, service: _service, period: _period);

  Future<void> _chooseCounty() async {
    final selected = await CountyPickerSheet.show(
      context,
      selectedCounty: _county,
      allowNationwide: true,
    );
    if (selected == null) return;
    setState(() => _county = selected.isEmpty ? null : selected);
  }

  Future<void> _refresh() async {
    ref.invalidate(marketSummaryProvider(_query));
    await ref.read(marketSummaryProvider(_query).future);
  }

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(marketSummaryProvider(_query));
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Market summary'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.sm,
                AppSpacing.screen,
                48,
              ),
              children: [
                const _PageIntroduction(),
                const SizedBox(height: AppSpacing.lg),
                _Filters(
                  county: _county,
                  service: _service,
                  period: _period,
                  services: _services,
                  onCounty: _chooseCounty,
                  onService: (value) => setState(() => _service = value ?? ''),
                  onPeriod: (value) => setState(() => _period = value),
                ),
                const SizedBox(height: AppSpacing.xl),
                result.when(
                  loading: () => const _LoadingSummary(),
                  error: (_, _) => _SummaryError(
                    onRetry: () =>
                        ref.invalidate(marketSummaryProvider(_query)),
                  ),
                  data: (summary) => _SummaryBody(summary: summary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PageIntroduction extends StatelessWidget {
  const _PageIntroduction();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Internet and installation activity in Kenya',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Live demand, typical prices, completed work, provider activity, '
          'and connection performance counted from Ispilo.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),
      ],
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.county,
    required this.service,
    required this.period,
    required this.services,
    required this.onCounty,
    required this.onService,
    required this.onPeriod,
  });

  final String? county;
  final String service;
  final String period;
  final Map<String, String> services;
  final VoidCallback onCounty;
  final ValueChanged<String?> onService;
  final ValueChanged<String> onPeriod;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _PlainPanel(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: onCounty,
                icon: const Icon(Icons.location_on_outlined, size: 18),
                label: Text(
                  county == null || county!.isEmpty ? 'All Kenya' : county!,
                ),
              ),
              SizedBox(
                width: 230,
                child: DropdownButtonFormField<String>(
                  initialValue: service,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Service',
                    isDense: true,
                  ),
                  items: [
                    for (final item in services.entries)
                      DropdownMenuItem<String>(
                        value: item.key,
                        child: Text(
                          item.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: onService,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs,
            children: [
              for (final item in const {
                '7d': '7 days',
                '30d': '30 days',
                '90d': '3 months',
                '365d': '1 year',
              }.entries)
                ChoiceChip(
                  label: Text(item.value),
                  selected: period == item.key,
                  onSelected: (_) => onPeriod(item.key),
                  side: BorderSide(color: scheme.outlineVariant),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryBody extends StatelessWidget {
  const _SummaryBody({required this.summary});

  final MarketSummary summary;

  @override
  Widget build(BuildContext context) {
    final range = _dateRange(summary.from, summary.to);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${_number(summary.overview.totalRequests)} requests from $range',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.sm),
        PlatformStatsStrip(
          county: summary.county.isEmpty ? null : summary.county,
        ),
        const SizedBox(height: AppSpacing.md),
        _OverviewGrid(overview: summary.overview),
        const SizedBox(height: AppSpacing.xxl),
        _Section(
          title: 'What customers are requesting',
          description: 'Services ranked by new requests. Change compares this period with the previous equal period.',
          child: _DemandTable(items: summary.services),
        ),
        const SizedBox(height: AppSpacing.xxl),
        _Section(
          title: 'What the work usually costs',
          description: 'The middle customer budget and accepted quotation. Half are above and half below.',
          child: _PriceTable(items: summary.services),
        ),
        const SizedBox(height: AppSpacing.xxl),
        _Section(
          title: 'Which services are hard to fill?',
          description: 'Open requests receiving no applications. A high share indicates an opportunity for qualified providers.',
          child: _HardToFillTable(items: summary.hardToFill),
        ),
        const SizedBox(height: AppSpacing.xxl),
        _Section(
          title: 'Where demand is highest',
          description: 'Requests by town and county, with the most requested service in each place.',
          child: _AreaTable(items: summary.areas),
        ),
        const SizedBox(height: AppSpacing.xxl),
        _Section(
          title: 'Customer budgets and accepted prices',
          description: 'The share of customer budgets compared with accepted quotation totals.',
          child: _BudgetTable(items: summary.budgetBands),
        ),
        const SizedBox(height: AppSpacing.xxl),
        _Section(
          title: 'Leading in completed work',
          description: 'Ranked by verified completed requests, then customer rating. These are not paid positions.',
          child: _Leaderboards(
            isps: summary.ispLeaders,
            technicians: summary.technicianLeaders,
            minimumJobs: summary.methodology.leaderboardMinimum,
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        _Section(
          title: 'How requests move through the market',
          description:
              'From a new request to a response, assignment, and completion.',
          child: _FunnelView(funnel: summary.funnel),
        ),
        const SizedBox(height: AppSpacing.xxl),
        _Section(
          title: 'Connection performance',
          description: 'Median results from accepted speed tests shared for public statistics.',
          child: _SpeedView(
            speed: summary.speed,
            minimumSamples: summary.methodology.speedMinimumSamples,
          ),
        ),
        const SizedBox(height: AppSpacing.xxl),
        _Methodology(summary: summary),
      ],
    );
  }
}

class _OverviewGrid extends StatelessWidget {
  const _OverviewGrid({required this.overview});

  final MarketOverview overview;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('Requests', _number(overview.totalRequests)),
      ('Open now', _number(overview.openRequests)),
      ('Completed', _number(overview.completedRequests)),
      ('Active technicians', _number(overview.activeTechnicians)),
      ('Active ISPs', _number(overview.activeIsps)),
      ('Typical accepted quote', _money(overview.medianAcceptedQuote)),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 760
            ? 3
            : constraints.maxWidth >= 480
            ? 2
            : 1;
        final width =
            (constraints.maxWidth - ((columns - 1) * AppSpacing.sm)) / columns;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final item in items)
              SizedBox(
                width: width,
                child: _OverviewCell(label: item.$1, value: item.$2),
              ),
          ],
        );
      },
    );
  }
}

class _OverviewCell extends StatelessWidget {
  const _OverviewCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return _PlainPanel(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _DemandTable extends StatelessWidget {
  const _DemandTable({required this.items});

  final List<MarketServiceDemand> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const _NoData();
    final maxValue = items.map((item) => item.requests).reduce(max);
    return _PlainPanel(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _DataRow(
              title: _serviceLabel(items[i].serviceType),
              subtitle:
                  '${items[i].completed} completed · ${items[i].open} open',
              value: '${items[i].requests}',
              note: _change(items[i].changePercent),
              fraction: maxValue == 0 ? 0 : items[i].requests / maxValue,
            ),
          ],
        ],
      ),
    );
  }
}

class _PriceTable extends StatelessWidget {
  const _PriceTable({required this.items});

  final List<MarketServiceDemand> items;

  @override
  Widget build(BuildContext context) {
    final priced = items
        .where((item) => item.medianBudget > 0 || item.medianQuote > 0)
        .toList();
    if (priced.isEmpty) {
      return const _NoData(message: 'No accepted prices yet.');
    }
    return _PlainPanel(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < priced.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      _serviceLabel(priced[i].serviceType),
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Expanded(
                    child: _LabeledValue(
                      label: 'Customer budget',
                      value: _money(priced[i].medianBudget),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _LabeledValue(
                      label: 'Accepted quote',
                      value: _money(priced[i].medianQuote),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HardToFillTable extends StatelessWidget {
  const _HardToFillTable({required this.items});

  final List<MarketHardToFill> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const _NoData(message: 'No open requests in this period.');
    }
    return _PlainPanel(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _DataRow(
              title: _serviceLabel(items[i].serviceType),
              subtitle:
                  '${items[i].noApplicationJobs} of ${items[i].openRequests} open requests have no application',
              value: '${items[i].noApplicationRate.toStringAsFixed(0)}%',
              note:
                  '${items[i].averageApplications.toStringAsFixed(1)} applications per request',
              fraction: items[i].noApplicationRate / 100,
            ),
          ],
        ],
      ),
    );
  }
}

class _AreaTable extends StatelessWidget {
  const _AreaTable({required this.items});

  final List<MarketAreaDemand> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const _NoData();
    final maxValue = items.map((item) => item.requests).reduce(max);
    return _PlainPanel(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _DataRow(
              title: items[i].town.isEmpty
                  ? items[i].county
                  : '${items[i].town}, ${items[i].county}',
              subtitle: items[i].topService.isEmpty
                  ? '${items[i].completed} completed'
                  : 'Most requested: ${_serviceLabel(items[i].topService)}',
              value: '${items[i].requests}',
              note: items[i].medianBudget > 0
                  ? 'Typical budget ${_money(items[i].medianBudget)}'
                  : '${items[i].completed} completed',
              fraction: maxValue == 0 ? 0 : items[i].requests / maxValue,
            ),
          ],
        ],
      ),
    );
  }
}

class _BudgetTable extends StatelessWidget {
  const _BudgetTable({required this.items});

  final List<MarketBudgetBand> items;

  @override
  Widget build(BuildContext context) {
    final requestTotal = items.fold<int>(
      0,
      (sum, item) => sum + item.requestCount,
    );
    final quoteTotal = items.fold<int>(
      0,
      (sum, item) => sum + item.quotationCount,
    );
    if (requestTotal == 0 && quoteTotal == 0) return const _NoData();
    return _PlainPanel(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                items[i].label,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            _ComparisonBar(
              label: 'Customer budgets',
              count: items[i].requestCount,
              total: requestTotal,
              primary: true,
            ),
            const SizedBox(height: 4),
            _ComparisonBar(
              label: 'Accepted quotes',
              count: items[i].quotationCount,
              total: quoteTotal,
              primary: false,
            ),
          ],
        ],
      ),
    );
  }
}

class _Leaderboards extends StatelessWidget {
  const _Leaderboards({
    required this.isps,
    required this.technicians,
    required this.minimumJobs,
  });

  final List<MarketLeader> isps;
  final List<MarketLeader> technicians;
  final int minimumJobs;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 680;
        final children = [
          _Leaderboard(
            title: 'Internet providers',
            items: isps,
            routePrefix: '/providers',
            minimumJobs: minimumJobs,
          ),
          _Leaderboard(
            title: 'Technicians',
            items: technicians,
            routePrefix: '/technicians',
            minimumJobs: minimumJobs,
          ),
        ];
        if (!wide) {
          return Column(
            children: [
              children.first,
              const SizedBox(height: AppSpacing.sm),
              children.last,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: children.first),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: children.last),
          ],
        );
      },
    );
  }
}

class _Leaderboard extends StatelessWidget {
  const _Leaderboard({
    required this.title,
    required this.items,
    required this.routePrefix,
    required this.minimumJobs,
  });

  final String title;
  final List<MarketLeader> items;
  final String routePrefix;
  final int minimumJobs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return _PlainPanel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const Divider(height: 1),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(
                'No provider has reached $minimumJobs completed jobs in this period.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              InkWell(
                onTap: items[i].id.isEmpty
                    ? null
                    : () => context.push('$routePrefix/${items[i].id}'),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text(
                          '${i + 1}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              items[i].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${items[i].completedJobs} completed · '
                              '${items[i].rating.toStringAsFixed(1)} rating',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 18),
                    ],
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }
}

class _FunnelView extends StatelessWidget {
  const _FunnelView({required this.funnel});

  final MarketFunnel funnel;

  @override
  Widget build(BuildContext context) {
    if (funnel.requests == 0) return const _NoData();
    final items = [
      ('Requests', funnel.requests),
      ('Received a response', funnel.receivedResponse),
      ('Assigned', funnel.assigned),
      ('Completed', funnel.completed),
    ];
    return _PlainPanel(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.sm),
            _ComparisonBar(
              label: items[i].$1,
              count: items[i].$2,
              total: funnel.requests,
              primary: i == 0,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _LabeledValue(
                  label: 'No response',
                  value: _number(funnel.noResponse),
                ),
              ),
              Expanded(
                child: _LabeledValue(
                  label: 'Typical first response',
                  value: funnel.medianResponseHours <= 0
                      ? 'Not enough data'
                      : _duration(funnel.medianResponseHours),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpeedView extends StatelessWidget {
  const _SpeedView({required this.speed, required this.minimumSamples});

  final MarketSpeedSummary speed;
  final int minimumSamples;

  @override
  Widget build(BuildContext context) {
    if (!speed.published) {
      return _NoData(
        message:
            '${speed.sampleCount} accepted public tests. At least $minimumSamples are required before results are shown.',
      );
    }
    return _PlainPanel(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: _LabeledValue(
              label: 'Typical download',
              value: '${speed.medianDownload.toStringAsFixed(1)} Mbps',
            ),
          ),
          Expanded(
            child: _LabeledValue(
              label: 'Typical upload',
              value: '${speed.medianUpload.toStringAsFixed(1)} Mbps',
            ),
          ),
          Expanded(
            child: _LabeledValue(
              label: 'Typical latency',
              value: '${speed.medianLatency.toStringAsFixed(0)} ms',
            ),
          ),
        ],
      ),
    );
  }
}

class _Methodology extends StatelessWidget {
  const _Methodology({required this.summary});

  final MarketSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Where these numbers come from',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '${_number(summary.methodology.requestCount)} service requests, '
          '${_number(summary.methodology.acceptedQuotationCount)} accepted quotations, '
          'and ${_number(summary.methodology.speedTestCount)} accepted public speed tests '
          'from ${_dateRange(summary.from, summary.to)}.',
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          summary.methodology.note,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.45,
          ),
        ),
        if (summary.generatedAt != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Updated ${DateFormat('d MMM yyyy, HH:mm').format(summary.generatedAt!.toLocal())}.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.description,
    required this.child,
  });

  final String title;
  final String description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          description,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        child,
      ],
    );
  }
}

class _DataRow extends StatelessWidget {
  const _DataRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.note,
    required this.fraction,
  });

  final String title;
  final String subtitle;
  final String value;
  final String note;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    value,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    note,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          _ScaleBar(fraction: fraction),
        ],
      ),
    );
  }
}

class _ComparisonBar extends StatelessWidget {
  const _ComparisonBar({
    required this.label,
    required this.count,
    required this.total,
    required this.primary,
  });

  final String label;
  final int count;
  final int total;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final percent = total <= 0 ? 0.0 : count / total;
    return Row(
      children: [
        SizedBox(
          width: 112,
          child: Text(label, style: theme.textTheme.labelSmall),
        ),
        Expanded(
          child: _ScaleBar(
            fraction: percent,
            color: primary ? scheme.primary : scheme.secondary,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        SizedBox(
          width: 42,
          child: Text(
            '${(percent * 100).round()}%',
            textAlign: TextAlign.end,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _ScaleBar extends StatelessWidget {
  const _ScaleBar({required this.fraction, this.color});

  final double fraction;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: SizedBox(
        height: 7,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: scheme.surfaceContainerHighest),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: fraction.clamp(0.0, 1.0),
              child: ColoredBox(color: color ?? scheme.primary),
            ),
          ],
        ),
      ),
    );
  }
}

class _LabeledValue extends StatelessWidget {
  const _LabeledValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _PlainPanel extends StatelessWidget {
  const _PlainPanel({required this.child, required this.padding});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: child,
    );
  }
}

class _NoData extends StatelessWidget {
  const _NoData({this.message = 'Not enough data for this selection yet.'});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _PlainPanel(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Text(
        message,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _LoadingSummary extends StatelessWidget {
  const _LoadingSummary();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        for (final height in const [90.0, 260.0, 220.0]) ...[
          Container(
            height: height,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }
}

class _SummaryError extends StatelessWidget {
  const _SummaryError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _PlainPanel(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          const Text('The market summary could not load.'),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}

String _serviceLabel(String value) {
  if (value.isEmpty) return 'Other service';
  return value
      .split('_')
      .where((part) => part.isNotEmpty)
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ')
      .replaceAll('Wifi', 'Wi-Fi')
      .replaceAll('Cctv', 'CCTV');
}

String _change(double value) {
  if (value == 0) return 'No change';
  return value > 0
      ? '↑ ${value.abs().toStringAsFixed(0)}%'
      : '↓ ${value.abs().toStringAsFixed(0)}%';
}

String _money(double value) {
  if (value <= 0) return 'Not enough data';
  return 'KES ${NumberFormat.compact().format(value)}';
}

String _number(int value) => NumberFormat.decimalPattern().format(value);

String _dateRange(DateTime? from, DateTime? to) {
  if (from == null || to == null) return 'the selected period';
  final format = DateFormat('d MMM yyyy');
  return '${format.format(from.toLocal())} to ${format.format(to.toLocal())}';
}

String _duration(double hours) {
  if (hours < 1) return '${max(1, (hours * 60).round())} minutes';
  if (hours < 24) return '${hours.toStringAsFixed(1)} hours';
  return '${(hours / 24).toStringAsFixed(1)} days';
}
