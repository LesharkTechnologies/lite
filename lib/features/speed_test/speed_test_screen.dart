import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/county_picker_sheet.dart';
import '../../widgets/soft_surface.dart';
import '../subscriptions/data/subscriptions_repository.dart';
import 'data/speed_insights.dart';
import 'data/speed_test_repository.dart';
import 'data/speed_test_runner.dart';

class SpeedTestScreen extends ConsumerStatefulWidget {
  const SpeedTestScreen({super.key});

  @override
  ConsumerState<SpeedTestScreen> createState() => _SpeedTestScreenState();
}

class _SpeedTestScreenState extends ConsumerState<SpeedTestScreen> {
  final _runner = SpeedTestRunner();
  String _selectedIspId = '';
  List<SpeedTestIspOption> _ispOptions = const [];
  bool _loadingOptions = true;
  int _optionsVersion = 0;
  bool _running = false;
  bool _saving = false;
  SpeedTestStage _stage = SpeedTestStage.idle;
  double _progress = 0;
  String _stageMessage = '';
  SpeedTestMeasurement? _measurement;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    final county = ref.read(selectedCountyProvider);
    try {
      final options = await ref
          .read(speedTestRepositoryProvider)
          .ispOptions(county: county);
      if (!mounted) return;
      setState(() {
        _ispOptions = options;
        _loadingOptions = false;
        _optionsVersion++;
        final stillExists = options.any((item) => item.id == _selectedIspId);
        if (_selectedIspId.isNotEmpty && !stillExists) {
          _selectedIspId = '';
        }
      });
    } catch (_) {
      if (mounted) setState(() => _loadingOptions = false);
    }
  }

  Future<void> _chooseCounty() async {
    final current = ref.read(selectedCountyProvider);
    final selected = await CountyPickerSheet.show(
      context,
      selectedCounty: current,
      allowNationwide: false,
    );
    if (selected == null || selected.isEmpty) return;
    await ref.read(selectedCountyProvider.notifier).setCounty(selected);
    if (!mounted) return;
    setState(() {
      _loadingOptions = true;
      _selectedIspId = '';
      _measurement = null;
      _error = null;
      _stage = SpeedTestStage.idle;
      _progress = 0;
      _stageMessage = '';
    });
    ref.invalidate(countyBenchmarksProvider(selected));
    await _loadOptions();
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _runTest() async {
    final county = ref.read(selectedCountyProvider);
    if (county == null || county.isEmpty) {
      _notice('Choose your county before running a test.');
      return;
    }
    setState(() {
      _running = true;
      _error = null;
      _measurement = null;
      _stage = SpeedTestStage.download;
      _progress = 0.05;
      _stageMessage = 'Testing download…';
    });
    final baseUrl = ref.read(safeDioProvider).options.baseUrl;
    try {
      final measurement = await _runner.run(
        baseUrl: baseUrl,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() {
            _stage = progress.stage;
            _progress = progress.fraction;
            _stageMessage = progress.message;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _measurement = measurement;
        _stage = SpeedTestStage.done;
        _progress = 1;
        _stageMessage = 'Test complete';
      });
      await _save(measurement);
    } on SpeedTestFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _stage = SpeedTestStage.failed;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'The test could not run. Check your connection and retry.';
        _stage = SpeedTestStage.failed;
      });
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _save(SpeedTestMeasurement measurement) async {
    final county = ref.read(selectedCountyProvider);
    final download = measurement.downloadMbps.clamp(0.0, 99999.0).toDouble();
    final upload = measurement.uploadMbps.clamp(0.0, 99999.0).toDouble();
    final latency = measurement.latencyMs.clamp(0.0, 59999.0).toDouble();
    setState(() => _saving = true);
    try {
      await ref
          .read(speedTestRepositoryProvider)
          .submitSpeedTest(
            ispId: _selectedIspId,
            downloadMbps: download,
            uploadMbps: upload,
            latencyMs: latency,
            county: county,
          );
      ref.invalidate(mySpeedTestsProvider);
      if (county != null && county.isNotEmpty) {
        ref.invalidate(countyBenchmarksProvider(county));
      }
      _notice('Saved to your speed test history.');
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Result measured but not saved. Try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openManualEntry() async {
    final county = ref.read(selectedCountyProvider);
    if (county == null || county.isEmpty) {
      _notice('Choose your county before adding a result.');
      return;
    }
    final saved = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => _ManualEntrySheet(
        county: county,
        ispOptions: _ispOptions,
        selectedIspId: _selectedIspId,
      ),
    );
    if (saved == true) {
      ref.invalidate(mySpeedTestsProvider);
      ref.invalidate(countyBenchmarksProvider(county));
      _notice('Result added to your history.');
    }
  }

  Future<void> _deleteResult(SpeedTestRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete result?'),
        content: Text(
          'This removes the test from ${_formatDate(record.createdAt)} from your history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(speedTestRepositoryProvider).deleteMySpeedTest(record.id);
      ref.invalidate(mySpeedTestsProvider);
      final county = ref.read(selectedCountyProvider);
      if (county != null && county.isNotEmpty) {
        ref.invalidate(countyBenchmarksProvider(county));
      }
      _notice('Result deleted.');
    } catch (_) {
      _notice('Could not delete this result. Try again.');
    }
  }

  Future<void> _refresh() async {
    ref.invalidate(mySpeedTestsProvider);
    ref.invalidate(mySubscriptionsProvider);
    final county = ref.read(selectedCountyProvider);
    if (county != null && county.isNotEmpty) {
      ref.invalidate(countyBenchmarksProvider(county));
    }
    await _loadOptions();
  }

  @override
  Widget build(BuildContext context) {
    final county = ref.watch(selectedCountyProvider);
    final testsAsync = ref.watch(mySpeedTestsProvider);
    final benchmarksAsync = ref.watch(countyBenchmarksProvider(county));
    final subscriptions =
        ref.watch(mySubscriptionsProvider).asData?.value ??
        const <SubscriptionItem>[];
    final insights = SpeedInsights.fromTests(
      testsAsync.asData?.value ?? const <SpeedTestRecord>[],
      subscriptions: subscriptions,
    );
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Speed test'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                40,
              ),
              children: [
                _AreaRow(county: county, onChange: _chooseCounty),
                const SizedBox(height: AppSpacing.sm),
                _TestPanel(
                  running: _running,
                  saving: _saving,
                  stage: _stage,
                  progress: _progress,
                  stageMessage: _stageMessage,
                  measurement: _measurement,
                  error: _error,
                  loadingOptions: _loadingOptions,
                  optionsVersion: _optionsVersion,
                  ispOptions: _ispOptions,
                  selectedIspId: _selectedIspId,
                  onIspChanged: (value) =>
                      setState(() => _selectedIspId = value ?? ''),
                  onRun: _running ? null : _runTest,
                  onManualEntry: _running ? null : _openManualEntry,
                ),
                if (insights.planComparison != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  _ConnectionHealthCard(
                    comparison: insights.planComparison!,
                    onCompare: () => context.push(
                      '/compare-plans${county == null || county.isEmpty ? '' : '?county=${Uri.encodeQueryComponent(county)}'}',
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xxl),
                _SectionHeader(
                  title: 'Your results',
                  subtitle: county == null || county.isEmpty
                      ? 'Your saved speed tests, grouped by provider'
                      : 'Saved tests in $county, grouped by provider',
                ),
                const SizedBox(height: AppSpacing.sm),
                testsAsync.when(
                  loading: () => const _PanelSkeleton(),
                  error: (_, _) => const _EmptyPanel(
                    icon: Icons.cloud_off_rounded,
                    title: 'History unavailable',
                    message: 'Sign in or check your connection to load your results.',
                  ),
                  data: (items) => _HistoryPanel(
                    items: items,
                    insights: insights,
                    onDelete: _deleteResult,
                    onCompare: () => context.push(
                      '/compare-plans${county == null || county.isEmpty ? '' : '?county=${Uri.encodeQueryComponent(county)}'}',
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xxl),
                _SectionHeader(
                  title: 'Area benchmarks',
                  subtitle: county == null || county.isEmpty
                      ? 'Community averages'
                      : 'Community averages in $county',
                ),
                const SizedBox(height: AppSpacing.sm),
                benchmarksAsync.when(
                  loading: () => const _PanelSkeleton(),
                  error: (_, _) => const _EmptyPanel(
                    icon: Icons.insights_outlined,
                    title: 'Benchmarks unavailable',
                    message: 'Try again in a moment.',
                  ),
                  data: (items) => _BenchmarksPanel(items: items),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Tests are measured against the Ispilo server and saved privately '
                  'to your account. Only aggregated averages are published.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Test panel
// -----------------------------------------------------------------------------

class _AreaRow extends StatelessWidget {
  const _AreaRow({required this.county, required this.onChange});

  final String? county;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasCounty = county != null && county!.isNotEmpty;
    return Row(
      children: [
        Icon(
          Icons.location_on_outlined,
          size: 18,
          color: scheme.onSurfaceVariant,
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            hasCounty ? county! : 'No county selected',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: hasCounty ? scheme.onSurface : scheme.error,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        TextButton(
          onPressed: onChange,
          child: Text(hasCounty ? 'Change' : 'Choose area'),
        ),
      ],
    );
  }
}

class _TestPanel extends StatelessWidget {
  const _TestPanel({
    required this.running,
    required this.saving,
    required this.stage,
    required this.progress,
    required this.stageMessage,
    required this.measurement,
    required this.error,
    required this.loadingOptions,
    required this.optionsVersion,
    required this.ispOptions,
    required this.selectedIspId,
    required this.onIspChanged,
    required this.onRun,
    required this.onManualEntry,
  });

  final bool running;
  final bool saving;
  final SpeedTestStage stage;
  final double progress;
  final String stageMessage;
  final SpeedTestMeasurement? measurement;
  final String? error;
  final bool loadingOptions;
  final int optionsVersion;
  final List<SpeedTestIspOption> ispOptions;
  final String selectedIspId;
  final ValueChanged<String?> onIspChanged;
  final VoidCallback? onRun;
  final VoidCallback? onManualEntry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final done = stage == SpeedTestStage.done;
    return _Panel(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Connection test',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      running
                          ? stageMessage
                          : done
                          ? 'Latest result'
                          : 'Measure download and upload speed.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (running || saving)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: scheme.primary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: _Metric(
                  icon: Icons.south_rounded,
                  label: 'Download',
                  value: measurement == null
                      ? '—'
                      : _formatMbps(measurement!.downloadMbps),
                  unit: 'Mbps',
                  active: running && stage == SpeedTestStage.download,
                ),
              ),
              _MetricDivider(),
              Expanded(
                child: _Metric(
                  icon: Icons.north_rounded,
                  label: 'Upload',
                  value: measurement == null
                      ? '—'
                      : _formatMbps(measurement!.uploadMbps),
                  unit: 'Mbps',
                  active: running && stage == SpeedTestStage.upload,
                ),
              ),
            ],
          ),
          if (running) ...[
            const SizedBox(height: AppSpacing.lg),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: LinearProgressIndicator(
                value: progress <= 0 ? null : progress,
                minHeight: 6,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: scheme.errorContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 18,
                    color: scheme.onErrorContainer,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          if (loadingOptions)
            const LinearProgressIndicator(minHeight: 2)
          else if (ispOptions.isNotEmpty)
            DropdownButtonFormField<String>(
              key: ValueKey('isp-provider-$optionsVersion'),
              initialValue: selectedIspId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Provider',
                helperText: 'Optional, helps area benchmarks',
              ),
              items: [
                const DropdownMenuItem<String>(
                  value: '',
                  child: Text('Not sure / other provider'),
                ),
                for (final option in ispOptions)
                  DropdownMenuItem<String>(
                    value: option.id,
                    child: Text(
                      option.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: running ? null : onIspChanged,
            ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onRun,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(running ? 'Testing…' : 'Start test'),
            ),
          ),
          Align(
            alignment: Alignment.center,
            child: TextButton(
              onPressed: onManualEntry,
              child: const Text('Enter a result manually'),
            ),
          ),
          Text(
            'Uses about 8 MB of data. Stay connected to your provider’s network '
            'for the most accurate result.',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    required this.active,
  });

  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              icon,
              size: 14,
              color: active ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: active ? scheme.primary : scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 3),
            Text(
              unit,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MetricDivider extends StatelessWidget {
  const _MetricDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 42,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      color: Theme.of(context).colorScheme.outlineVariant,
    );
  }
}

// -----------------------------------------------------------------------------
// History and benchmarks
// -----------------------------------------------------------------------------

class _HistoryPanel extends StatelessWidget {
  const _HistoryPanel({
    required this.items,
    required this.insights,
    required this.onDelete,
    required this.onCompare,
  });

  final List<SpeedTestRecord> items;
  final SpeedInsights insights;
  final ValueChanged<SpeedTestRecord> onDelete;
  final VoidCallback onCompare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (items.isEmpty) {
      return const _EmptyPanel(
        icon: Icons.speed_rounded,
        title: 'No results yet',
        message: 'Run your first test to start building your history.',
      );
    }
    final total = items.length;
    final avgDown =
        items.fold<double>(0, (sum, item) => sum + item.downloadMbps) / total;
    final avgUp =
        items.fold<double>(0, (sum, item) => sum + item.uploadMbps) / total;
    return _Panel(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: Row(
              children: [
                Expanded(
                  child: _Stat(label: 'Tests', value: '$total'),
                ),
                Expanded(
                  child: _Stat(
                    label: 'Avg download',
                    value: '${_formatMbps(avgDown)} Mbps',
                  ),
                ),
                Expanded(
                  child: _Stat(
                    label: 'Avg upload',
                    value: '${_formatMbps(avgUp)} Mbps',
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          for (final group in insights.groups) ...[
            _ProviderHistoryHeader(group: group),
            for (final record in group.tests) ...[
              Divider(height: 1, color: scheme.outlineVariant),
              _HistoryRow(record: record, onDelete: () => onDelete(record)),
            ],
          ],
          if (insights.belowAdvertisedPlan) ...[
            Divider(height: 1, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: OutlinedButton.icon(
                onPressed: onCompare,
                icon: const Icon(Icons.compare_arrows_rounded, size: 18),
                label: const Text('Compare faster ISPs in your area'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProviderHistoryHeader extends StatelessWidget {
  const _ProviderHistoryHeader({required this.group});

  final SpeedIspSummary group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = AppStatusColors.of(context);
    final trend = group.improving
        ? '+${_formatMbps(group.trendMbps)} Mbps'
        : group.declining
        ? '-${_formatMbps(group.trendMbps.abs())} Mbps'
        : 'Stable';
    final trendColor = group.improving
        ? colors.success
        : group.declining
        ? colors.warning
        : scheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Icon(Icons.router_outlined, size: 18, color: scheme.primary),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  group.ispName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${group.tests.length} test${group.tests.length == 1 ? '' : 's'} · '
                  'avg ↓ ${_formatMbps(group.averageDownloadMbps)} · '
                  'avg ↑ ${_formatMbps(group.averageUploadMbps)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: trendColor.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              trend,
              style: theme.textTheme.labelSmall?.copyWith(
                color: trendColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.record, required this.onDelete});

  final SpeedTestRecord record;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final location = [
      record.town,
      record.county,
    ].where((value) => value.trim().isNotEmpty).toSet().join(' · ');
    final subtitle = [
      if (record.createdAt.isNotEmpty) _formatDate(record.createdAt),
      if (location.isNotEmpty) location,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  subtitle.isEmpty ? 'Saved test' : subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (record.latencyMs > 0) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Latency ${_formatMbps(record.latencyMs)} ms',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '↓ ${_formatMbps(record.downloadMbps)}',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '↑ ${_formatMbps(record.uploadMbps)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          PopupMenuButton<String>(
            tooltip: 'Result options',
            icon: Icon(
              Icons.more_vert_rounded,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
            onSelected: (value) {
              if (value == 'delete') onDelete();
            },
            itemBuilder: (_) => const [
              PopupMenuItem<String>(
                value: 'delete',
                child: Text('Delete result'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConnectionHealthCard extends StatelessWidget {
  const _ConnectionHealthCard({
    required this.comparison,
    required this.onCompare,
  });

  final SpeedPlanComparison comparison;
  final VoidCallback onCompare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = AppStatusColors.of(context);
    final percent = (comparison.ratio * 100).clamp(0, 999).round();
    final tone = comparison.belowPlan ? colors.warning : colors.success;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: tone.withValues(alpha: .45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                comparison.belowPlan
                    ? Icons.trending_down_rounded
                    : Icons.verified_rounded,
                color: tone,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  comparison.belowPlan
                      ? 'Below your advertised plan'
                      : 'Advertised speed looks healthy',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: tone,
                  ),
                ),
              ),
              Text(
                '$percent%',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: tone,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(comparison.message, style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(
            comparison.planName,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (comparison.belowPlan) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              comparison.comparePrompt,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton.tonalIcon(
              onPressed: onCompare,
              icon: const Icon(Icons.compare_arrows_rounded, size: 18),
              label: const Text('Compare faster ISPs'),
            ),
          ],
        ],
      ),
    );
  }
}

class _BenchmarksPanel extends StatelessWidget {
  const _BenchmarksPanel({required this.items});

  final List<SpeedBenchmark> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (items.isEmpty) {
      return const _EmptyPanel(
        icon: Icons.insights_outlined,
        title: 'No benchmarks yet',
        message: 'Be the first to record a speed test in this area.',
      );
    }
    return _Panel(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          items[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '↓ ${_formatMbps(items[i].avgDownloadMbps)} · '
                          '↑ ${_formatMbps(items[i].avgUploadMbps)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    '${items[i].sampleCount} tests',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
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

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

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
          style: theme.textTheme.titleSmall?.copyWith(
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

// -----------------------------------------------------------------------------
// Manual entry
// -----------------------------------------------------------------------------

class _ManualEntrySheet extends ConsumerStatefulWidget {
  const _ManualEntrySheet({
    required this.county,
    required this.ispOptions,
    required this.selectedIspId,
  });

  final String county;
  final List<SpeedTestIspOption> ispOptions;
  final String selectedIspId;

  @override
  ConsumerState<_ManualEntrySheet> createState() => _ManualEntrySheetState();
}

class _ManualEntrySheetState extends ConsumerState<_ManualEntrySheet> {
  late final TextEditingController _download = TextEditingController(text: '');
  late final TextEditingController _upload = TextEditingController(text: '');
  late String _ispId = widget.selectedIspId;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _download.dispose();
    _upload.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final download = double.tryParse(_download.text.trim()) ?? 0;
    final upload = double.tryParse(_upload.text.trim()) ?? 0;
    if (download <= 0 || upload <= 0) {
      setState(() => _error = 'Enter valid download and upload speeds.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(speedTestRepositoryProvider)
          .submitSpeedTest(
            ispId: _ispId,
            downloadMbps: min(download, 99999),
            uploadMbps: min(upload, 99999),
            latencyMs: 0,
            county: widget.county,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save this result. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Enter a result manually',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Use this if you measured with another app in ${widget.county}.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (widget.ispOptions.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: _ispId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Provider'),
              items: [
                const DropdownMenuItem<String>(
                  value: '',
                  child: Text('Not sure / other provider'),
                ),
                for (final option in widget.ispOptions)
                  DropdownMenuItem<String>(
                    value: option.id,
                    child: Text(
                      option.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _ispId = value ?? ''),
            ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _download,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Download',
                    suffixText: 'Mbps',
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TextField(
                  controller: _upload,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Upload',
                    suffixText: 'Mbps',
                  ),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _saving ? null : _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(_saving ? 'Saving…' : 'Save result'),
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Shared pieces
// -----------------------------------------------------------------------------

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: SoftSurface.cardDecoration(context, radius: AppRadius.md),
      clipBehavior: Clip.antiAlias,
      padding: padding,
      child: child,
    );
  }
}

class _PanelSkeleton extends StatelessWidget {
  const _PanelSkeleton();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 96,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
    );
  }
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return _Panel(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Icon(icon, size: 22, color: scheme.onSurfaceVariant),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (subtitle != null && subtitle!.isNotEmpty)
          Text(
            subtitle!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

String _formatMbps(double value) {
  if (value >= 100) return value.toStringAsFixed(0);
  return value.toStringAsFixed(1);
}

String _formatDate(String raw) {
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  return DateFormat('d MMM, HH:mm').format(parsed.toLocal());
}
