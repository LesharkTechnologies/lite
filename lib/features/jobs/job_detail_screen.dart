import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/providers.dart';
import '../discovery/marketplace_screen.dart';
import '../profile/providers.dart';
import '../support_issues/data/support_issues_repository.dart';
import '../technician/data/technician_repository.dart';
import '../technician/providers.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/copyable_job_id_badge.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import '../../core/widgets/maps/location_preview.dart';
import 'data/job_detail_repository.dart';
import 'providers.dart';

class JobDetailScreen extends ConsumerWidget {
  const JobDetailScreen({super.key, required this.jobId, this.initialJob});

  final String jobId;
  final JobDetail? initialJob;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cleanId = jobId.trim().replaceAll('#', '');
    final job = ref.watch(jobDetailProvider(cleanId));
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/'),
        title: const Text('Job details'),
        actions: [
          IconButton(
            tooltip: 'Share Job',
            icon: const Icon(Icons.share_rounded),
            onPressed: () => shareJobLink(context, cleanId),
          ),
        ],
      ),
      body: ResponsivePageFrame(
        child: job.when(
          loading: () => initialJob == null
              ? const _JobDetailSkeleton()
              : Stack(
                  children: [
                    _JobDetailBody(job: initialJob!),
                    const Align(
                      alignment: Alignment.topCenter,
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                  ],
                ),
          error: (error, _) => SystemStateView(
            variant: SystemStateVariant.offline,
            statusLabel: 'Job unavailable',
            title: 'We couldn’t load this job',
            body: error is JobDetailFailure
                ? error.message
                : 'Try again shortly.',
            primaryLabel: 'Try again',
            onPrimary: () => ref.invalidate(jobDetailProvider(cleanId)),
          ),
          data: (value) => _JobDetailBody(job: value),
        ),
      ),
    );
  }
}

class _JobDetailBody extends ConsumerWidget {
  const _JobDetailBody({required this.job});

  final JobDetail job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasSession = ref.watch(hasSessionProvider).asData?.value ?? false;
    final role = hasSession
        ? ref.watch(sessionRoleProvider).asData?.value
        : null;
    final currentUserId = hasSession
        ? ref.watch(currentProfileProvider).asData?.value.userId ?? ''
        : '';
    final isSelfRequested =
        currentUserId.isNotEmpty &&
        job.requesterId.isNotEmpty &&
        currentUserId == job.requesterId;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final location = [
      job.village,
      job.town,
      job.county,
    ].where((item) => item.isNotEmpty).join(', ');

    final normalizedStatus = job.status.trim().toLowerCase();
    final isCancelled =
        normalizedStatus == 'cancelled' || normalizedStatus == 'deleted';
    final isDeclined = normalizedStatus == 'rejected';
    final isOpen = normalizedStatus == 'open';
    final isProvider = role == 'technician' || role == 'isp' || role == 'both';
    final canAccept =
        !isSelfRequested &&
        !isCancelled &&
        !isDeclined &&
        isProvider &&
        (normalizedStatus == 'assigned' || (isOpen && job.mode == 'direct'));
    final canStartWork =
        !isSelfRequested &&
        !isCancelled &&
        !isDeclined &&
        isProvider &&
        (normalizedStatus == 'accepted' || normalizedStatus == 'scheduled');
    final canDecline = canAccept;
    final canAdvance = canAccept || canStartWork;
    final next = canAccept ? 'accepted' : 'in_progress';

    final formattedBudget = job.budget > 0
        ? NumberFormat.currency(
            locale: 'en',
            symbol: '${job.currency} ',
            decimalDigits: job.budget.roundToDouble() == job.budget ? 0 : 2,
          ).format(job.budget)
        : 'Budget not specified';

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.md,
        AppSpacing.screen,
        AppSpacing.xxl,
      ),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(job.serviceType, style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 6),
                  CopyableJobIdBadge(jobId: job.id, fontSize: 12),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Share Job',
              icon: const Icon(Icons.share_rounded),
              onPressed: () =>
                  shareJobLink(context, job.id, serviceType: job.serviceType),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        // ── 1 Card Separated in 3 Parts: Job Overview ───────────────────────
        RaisedPanel(
          padding: EdgeInsets.zero,
          color: scheme.surfaceContainerLow,
          child: IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _JobOverviewCell(
                    label: 'Status',
                    value: normalizedStatus.isEmpty
                        ? 'Open'
                        : '${normalizedStatus[0].toUpperCase()}${normalizedStatus.substring(1).replaceAll('_', ' ')}',
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: scheme.outlineVariant,
                ),
                Expanded(
                  child: _JobOverviewCell(
                    label: 'Budget',
                    value: job.budget > 0 ? formattedBudget : 'Quote',
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: scheme.outlineVariant,
                ),
                Expanded(
                  child: _JobOverviewCell(
                    label: job.mode == 'direct' ? 'Type' : 'Offers',
                    value: job.mode == 'direct'
                        ? 'Direct'
                        : '${job.applicationsCount} sent',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _JobStatusPill(status: normalizedStatus, mode: job.mode),
            if (job.mode.isNotEmpty)
              Chip(
                label: Text(
                  job.mode == 'direct' ? 'Direct request' : 'Public broadcast',
                ),
              ),
            if (isOpen)
              Builder(
                builder: (context) {
                  final statusColors = AppStatusColors.of(context);
                  final hasOffers = job.applicationsCount > 0;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: hasOffers
                          ? statusColors.warningContainer
                          : statusColors.successContainer,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: hasOffers
                            ? statusColors.warning.withValues(alpha: 0.35)
                            : statusColors.success.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.local_offer_outlined,
                          size: 14,
                          color: hasOffers
                              ? statusColors.onWarningContainer
                              : statusColors.onSuccessContainer,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          job.applicationsCount == 0
                              ? '0 requests sent (Be first to apply!)'
                              : '${job.applicationsCount} ${job.applicationsCount == 1 ? 'request' : 'requests'} sent',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: hasOffers
                                ? statusColors.onWarningContainer
                                : statusColors.onSuccessContainer,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
        if (isCancelled || isDeclined) ...[
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                color: theme.colorScheme.error.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.cancel_outlined, color: theme.colorScheme.error),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    isCancelled
                        ? 'This job was cancelled by the client.'
                        : 'This job request was declined.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        SoftSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Job Details', style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpacing.sm),
              if (location.isNotEmpty)
                _DetailLine(icon: Icons.place_outlined, label: location),
              _DetailLine(
                icon: job.requesterContactReleased
                    ? Icons.phone_outlined
                    : Icons.lock_outline_rounded,
                label: job.requesterContactReleased
                    ? 'Client contact: ${job.displayContact}'
                    : 'Client contact: ${job.displayContact} (Waiting for reply)',
                trailing: job.requesterContactReleased
                    ? IconButton(
                        tooltip: 'Copy client phone',
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: job.displayContact),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Client phone number copied.'),
                              ),
                            );
                          }
                        },
                      )
                    : null,
              ),
              _DetailLine(
                icon: Icons.calendar_today_outlined,
                label: 'Posted on ${job.postedDay}',
              ),
              _DetailLine(
                icon: Icons.local_offer_outlined,
                label: 'Requests / Offers: ${job.applicationsCount} received',
              ),
              if (job.requesterName.isNotEmpty)
                _DetailLine(
                  icon: Icons.person_outline_rounded,
                  label: 'Customer: ${job.requesterName}',
                ),
              if (job.requesterPhone.isNotEmpty ||
                  job.requesterPhoneMasked.isNotEmpty) ...[
                const Divider(height: AppSpacing.lg),
                _ContactLine(
                  label: 'Requester contact status',
                  phone: job.requesterPhone,
                  maskedPhone: job.requesterPhoneMasked,
                  released: job.requesterContactReleased,
                  lockedNote: 'The full phone number is displayed only after the client accepts the quotation or offer.',
                  releasedNote: 'Customer contact is unlocked because the client accepted the quotation.',
                ),
              ],
            ],
          ),
        ),
        if (hasSession && job.latitude != null && job.longitude != null) ...[
          const SizedBox(height: AppSpacing.md),
          LocationPreview(
            latitude: job.latitude,
            longitude: job.longitude,
            title: 'Installation request location',
            description: job.description,
            county: job.county,
            town: job.town,
            markerColor: scheme.primary,
            markerIcon: Icons.home_repair_service_rounded,
            showDirections: isProvider,
            allowCoordinateCopy: isProvider || role == 'customer',
          ),
        ],
        if (job.installerPhone.isNotEmpty ||
            job.installerPhoneMasked.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          SoftSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.installerRole == 'isp' ? 'Your ISP' : 'Your installer',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                if (job.installerName.isNotEmpty)
                  _DetailLine(
                    icon: Icons.engineering_outlined,
                    label: job.installerName,
                  ),
                _ContactLine(
                  label: 'Installer contact',
                  phone: job.installerPhone,
                  maskedPhone: job.installerPhoneMasked,
                  released: job.installerContactReleased,
                  lockedNote: 'The full number is shared when work starts.',
                  releasedNote:
                      'Contact is available because work has started.',
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        SoftSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Description & Needs', style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpacing.sm),
              if (job.description.isNotEmpty)
                Text(job.description, style: theme.textTheme.bodyMedium)
              else
                Text(
                  'No additional needs were provided.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              if (job.speedMbps != null) ...[
                const SizedBox(height: AppSpacing.sm),
                _DetailLine(
                  icon: Icons.speed_rounded,
                  label: '${job.speedMbps} Mbps preferred',
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SoftSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Customer Budget',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                formattedBudget,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (isSelfRequested && isProvider) ...[
          SoftSurface(
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, color: scheme.secondary),
                const SizedBox(width: AppSpacing.sm),
                const Expanded(
                  child: Text(
                    'You cannot accept offers or jobs you requested yourself.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ] else if (!hasSession && isOpen && job.mode != 'direct') ...[
          FilledButton.icon(
            onPressed: () => context.push('/sign-in'),
            icon: const Icon(Icons.lock_open_rounded),
            label: const Text('Provider sign in to send offer'),
          ),
          const SizedBox(height: AppSpacing.sm),
        ] else if (hasSession &&
            isProvider &&
            isOpen &&
            job.mode != 'direct') ...[
          FilledButton.icon(
            onPressed: () async {
              final sent = await showModalBottomSheet<bool>(
                context: context,
                useSafeArea: true,
                isScrollControlled: true,
                showDragHandle: true,
                constraints: const BoxConstraints(maxWidth: 560),
                builder: (_) => JobOfferSheet(job: job.toPublicJobCard()),
              );
              if (sent == true && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Offer sent! The client has been notified to review your proposal.',
                    ),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                ref.invalidate(jobDetailProvider(job.id));
              }
            },
            icon: const Icon(Icons.send_rounded, size: 18),
            label: const Text('Send offer to secure job'),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (canAdvance) ...[
          SizedBox(
            height: AppSizes.primaryButton,
            child: FilledButton(
              onPressed: () async {
                try {
                  await ref
                      .read(technicianRepositoryProvider)
                      .updateJobStatus(jobId: job.id, status: next);
                  ref.invalidate(jobDetailProvider(job.id));
                  ref.invalidate(technicianMyJobsProvider);
                  ref.invalidate(technicianAvailableJobsProvider);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          next == 'accepted'
                              ? 'Job accepted! You can now start work.'
                              : 'Work started — job is now in progress.',
                        ),
                      ),
                    );
                  }
                } on TechnicianFailure catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(error.safeMessage)));
                  }
                }
              },
              child: Text(next == 'accepted' ? 'Accept job' : 'Start work'),
            ),
          ),
          if (canDecline) ...[
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: AppSizes.primaryButton,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                  side: BorderSide(color: theme.colorScheme.error),
                ),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      title: const Text('Decline this job?'),
                      content: const Text(
                        'The client will be notified and this request will be removed from your active queue.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dCtx, false),
                          child: const Text('Keep'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(dCtx, true),
                          child: const Text('Decline'),
                        ),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  try {
                    await ref
                        .read(technicianRepositoryProvider)
                        .updateJobStatus(jobId: job.id, status: 'rejected');
                    ref.invalidate(jobDetailProvider(job.id));
                    ref.invalidate(technicianMyJobsProvider);
                    ref.invalidate(technicianAvailableJobsProvider);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Job declined.')),
                      );
                      if (context.canPop()) context.pop();
                    }
                  } on TechnicianFailure catch (error) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(error.safeMessage)),
                      );
                    }
                  }
                },
                child: const Text('Decline job'),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
        ],
        OutlinedButton.icon(
          onPressed: () =>
              shareJobLink(context, job.id, serviceType: job.serviceType),
          icon: const Icon(Icons.share_rounded, size: 18),
          label: const Text('Share job link via WhatsApp / SMS'),
        ),
        if (job.id.isNotEmpty && hasSession) ...[
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: () => context.push(
              '/jobs/${Uri.encodeComponent(job.id)}/chat?role=${role ?? ''}',
            ),
            icon: const Icon(Icons.forum_outlined),
            label: const Text('Open conversation'),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              if (role == 'customer')
                ActionChip(
                  avatar: const Icon(Icons.verified_user_outlined, size: 18),
                  label: const Text('Warranty Claim'),
                  onPressed: () async {
                    final ctrl = TextEditingController();
                    final desc = await showDialog<String>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        title: const Text('Submit Warranty Claim'),
                        content: TextField(
                          controller: ctrl,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Describe the issue',
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () =>
                                Navigator.pop(dCtx, ctrl.text.trim()),
                            child: const Text('Submit'),
                          ),
                        ],
                      ),
                    );
                    ctrl.dispose();
                    if (desc != null && desc.isNotEmpty) {
                      await ref
                          .read(supportIssuesRepositoryProvider)
                          .createWarrantyClaim(
                            jobId: job.id,
                            description: desc,
                          );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Warranty claim submitted.'),
                          ),
                        );
                      }
                    }
                  },
                ),
              ActionChip(
                avatar: const Icon(Icons.gavel_outlined, size: 18),
                label: const Text('Open Dispute'),
                onPressed: () async {
                  final reasonCtrl = TextEditingController();
                  final descCtrl = TextEditingController();
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      title: const Text('Open Job Dispute'),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextField(
                            controller: reasonCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Reason',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextField(
                            controller: descCtrl,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Details',
                            ),
                          ),
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dCtx, false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(dCtx, true),
                          child: const Text('Submit'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true && reasonCtrl.text.trim().isNotEmpty) {
                    await ref
                        .read(supportIssuesRepositoryProvider)
                        .createDispute(
                          jobId: job.id,
                          reason: reasonCtrl.text.trim(),
                          description: descCtrl.text.trim(),
                        );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Dispute opened.')),
                      );
                    }
                  }
                  reasonCtrl.dispose();
                  descCtrl.dispose();
                },
              ),
              if (role == 'technician')
                ActionChip(
                  avatar: const Icon(Icons.my_location_rounded, size: 18),
                  label: const Text('Share Live Location'),
                  onPressed: () async {
                    final latCtrl = TextEditingController();
                    final lngCtrl = TextEditingController();
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        title: const Text('Update Live Coordinates'),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextField(
                              controller: latCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Latitude',
                                hintText: '-1.286389',
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            TextField(
                              controller: lngCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Longitude',
                                hintText: '36.817223',
                              ),
                            ),
                          ],
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(dCtx, true),
                            child: const Text('Send'),
                          ),
                        ],
                      ),
                    );
                    final lat = double.tryParse(latCtrl.text.trim());
                    final lng = double.tryParse(lngCtrl.text.trim());
                    latCtrl.dispose();
                    lngCtrl.dispose();
                    if (ok == true && lat != null && lng != null) {
                      await ref
                          .read(supportIssuesRepositoryProvider)
                          .updateJobLocation(jobId: job.id, lat: lat, lng: lng);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Live location updated.'),
                          ),
                        );
                      }
                    }
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ContactLine extends StatelessWidget {
  const _ContactLine({
    required this.label,
    required this.phone,
    required this.maskedPhone,
    required this.released,
    required this.lockedNote,
    required this.releasedNote,
  });

  final String label;
  final String phone;
  final String maskedPhone;
  final bool released;
  final String lockedNote;
  final String releasedNote;

  @override
  Widget build(BuildContext context) {
    final display = released && phone.isNotEmpty ? phone : maskedPhone;
    if (display.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            released
                ? Icons.phone_in_talk_outlined
                : Icons.lock_outline_rounded,
            size: 20,
            color: released ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                SelectableText(
                  display,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  released ? releasedNote : lockedNote,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (released)
            IconButton(
              tooltip: 'Copy phone number',
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: display));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Phone number copied.')),
                  );
                }
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
            ),
        ],
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.icon, required this.label, this.trailing});

  final IconData icon;
  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(label)),
        ?trailing,
      ],
    ),
  );
}

class _JobStatusPill extends StatelessWidget {
  const _JobStatusPill({required this.status, required this.mode});

  final String status;
  final String mode;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (String label, Color bg, Color fg) = switch (status) {
      'open' => (
        mode == 'direct' ? 'Direct request · Open' : 'Open for offers',
        Colors.green.shade50,
        Colors.green.shade900,
      ),
      'assigned' => ('Assigned', Colors.blue.shade50, Colors.blue.shade900),
      'accepted' => ('Accepted', Colors.blue.shade50, Colors.blue.shade900),
      'scheduled' => (
        'Scheduled',
        Colors.indigo.shade50,
        Colors.indigo.shade900,
      ),
      'in_progress' => (
        'In progress',
        Colors.amber.shade50,
        Colors.amber.shade900,
      ),
      'completed' => ('Completed', Colors.teal.shade50, Colors.teal.shade900),
      'cancelled' || 'deleted' => (
        'Cancelled',
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
      'rejected' => (
        'Declined',
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
      _ => (
        status.isEmpty ? 'Job' : status,
        scheme.surfaceContainerHighest,
        scheme.onSurface,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class _JobDetailSkeleton extends StatelessWidget {
  const _JobDetailSkeleton();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(AppSpacing.screen),
    children: const [
      SkeletonBox(height: 36, radius: AppRadius.sm),
      SizedBox(height: AppSpacing.lg),
      SkeletonBox(height: 130, radius: AppRadius.lg),
      SizedBox(height: AppSpacing.md),
      SkeletonBox(height: 180, radius: AppRadius.lg),
    ],
  );
}

class _JobOverviewCell extends StatelessWidget {
  const _JobOverviewCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
