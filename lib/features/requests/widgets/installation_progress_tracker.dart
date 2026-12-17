import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../theme/app_status_colors.dart';
import '../../../theme/app_tokens.dart';
import '../../jobs/providers.dart';
import '../installation_progress.dart';
import '../providers.dart';

class InstallationProgressTracker extends ConsumerStatefulWidget {
  const InstallationProgressTracker({
    super.key,
    required this.requestId,
    required this.status,
    this.hasQuote = false,
    this.contactPhone = '',
    this.compact = false,
    this.live = true,
  });

  final String requestId;
  final String status;
  final bool hasQuote;
  final String contactPhone;
  final bool compact;
  final bool live;

  @override
  ConsumerState<InstallationProgressTracker> createState() =>
      _InstallationProgressTrackerState();
}

class _InstallationProgressTrackerState
    extends ConsumerState<InstallationProgressTracker> {
  Timer? _refreshTimer;

  InstallationProgress get _progress => InstallationProgress.fromStatus(
    status: widget.status,
    hasQuote: widget.hasQuote,
  );

  @override
  void initState() {
    super.initState();
    if (!widget.compact && widget.live) {
      _refreshTimer = Timer.periodic(
        const Duration(seconds: 45),
        (_) => _refresh(),
      );
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    ref.invalidate(customerJobDetailProvider(widget.requestId));
    ref.invalidate(customerJobApplicationsProvider(widget.requestId));
    ref.invalidate(jobDetailProvider(widget.requestId));
  }

  Future<void> _call() async {
    final uri = phoneUri(widget.contactPhone);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Calling is not available on this device.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    if (widget.compact) return _CompactTracker(progress: progress);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statusColors = AppStatusColors.of(context);
    final activeColor = progress.isStopped
        ? scheme.error
        : progress.currentIndex == progress.steps.length - 1
        ? statusColors.success
        : scheme.primary;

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
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: activeColor.withValues(alpha: .12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  progress.isStopped
                      ? Icons.cancel_outlined
                      : Icons.timeline_rounded,
                  color: activeColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      progress.headline,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Updated automatically every 45 seconds',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.live)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: statusColors.success.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: statusColors.success,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Live',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: statusColors.success,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              IconButton(
                tooltip: 'Refresh status',
                visualDensity: VisualDensity.compact,
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: progress.isStopped ? 0 : progress.fraction,
              minHeight: 6,
              color: activeColor,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          for (var index = 0; index < progress.steps.length; index++)
            _ProgressStepTile(
              step: progress.steps[index],
              last: index == progress.steps.length - 1,
              activeColor: activeColor,
            ),
          if (!progress.isStopped &&
              (widget.contactPhone.isNotEmpty ||
                  widget.requestId.isNotEmpty)) ...[
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                OutlinedButton.icon(
                  onPressed: () => context.push(
                    '/jobs/${Uri.encodeComponent(widget.requestId)}/chat?role=customer',
                  ),
                  icon: const Icon(Icons.forum_outlined, size: 18),
                  label: const Text('Chat with provider'),
                ),
                if (widget.contactPhone.isNotEmpty)
                  FilledButton.tonalIcon(
                    onPressed: _call,
                    icon: const Icon(Icons.call_outlined, size: 18),
                    label: const Text('Call technician'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ProgressStepTile extends StatelessWidget {
  const _ProgressStepTile({
    required this.step,
    required this.last,
    required this.activeColor,
  });

  final InstallationProgressStep step;
  final bool last;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = AppStatusColors.of(context);
    final color = step.isDone
        ? colors.success
        : step.isCurrent
        ? activeColor
        : scheme.outlineVariant;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 30,
            child: Column(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: step.isDone || step.isCurrent
                        ? color.withValues(alpha: .14)
                        : Colors.transparent,
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: 2),
                  ),
                  child: Icon(
                    step.isDone
                        ? Icons.check_rounded
                        : step.isCurrent
                        ? Icons.circle
                        : Icons.circle_outlined,
                    size: step.isCurrent ? 8 : 14,
                    color: step.isDone || step.isCurrent
                        ? color
                        : scheme.outline,
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: step.isDone
                          ? colors.success.withValues(alpha: .55)
                          : scheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: step.isCurrent || step.isDone
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant,
                      fontWeight: step.isCurrent
                          ? FontWeight.w800
                          : step.isDone
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                  if (step.isCurrent) ...[
                    const SizedBox(height: 1),
                    Text(
                      step.detail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (step.isCurrent)
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.xs),
              child: Text(
                'Now',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: activeColor,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CompactTracker extends StatelessWidget {
  const _CompactTracker({required this.progress});

  final InstallationProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = AppStatusColors.of(context);
    final color = progress.isStopped ? scheme.error : colors.info;
    final stepNumber = progress.currentIndex < 0
        ? 0
        : (progress.currentIndex + 1).clamp(0, progress.steps.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${progress.headline} · step $stepNumber of ${progress.steps.length}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (progress.isStopped)
              Text(
                progress.isCancelled ? 'Cancelled' : 'Closed',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.error,
                ),
              ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: LinearProgressIndicator(
            value: progress.isStopped ? 0 : progress.fraction,
            minHeight: 4,
            color: color,
            backgroundColor: scheme.surfaceContainerHighest,
          ),
        ),
      ],
    );
  }
}

Uri? phoneUri(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final sanitised = trimmed.replaceAll(RegExp(r'[^0-9+]'), '');
  if (sanitised.replaceAll('+', '').length < 7) return null;
  return Uri(scheme: 'tel', path: sanitised);
}
