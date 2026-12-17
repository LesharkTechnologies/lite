import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import 'data/customer_requests_repository.dart';
import 'data/job_pairing_repository.dart';
import 'providers.dart';
import 'widgets/installation_progress_tracker.dart';
import '../../core/security/url_allowlist.dart';
import '../../core/widgets/maps/location_preview.dart';
import '../jobs/data/job_detail_repository.dart';
import '../jobs/providers.dart';
import '../media/widgets/secure_media_image.dart';
import '../profile/providers.dart';

class RequestDetailScreen extends ConsumerWidget {
  const RequestDetailScreen({
    super.key,
    required this.requestId,
    this.initialRequest,
  });

  final String requestId;
  final CustomerJobRequest? initialRequest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requestResult = ref.watch(customerJobDetailProvider(requestId));
    final applicationsResult = ref.watch(
      customerJobApplicationsProvider(requestId),
    );
    final request = requestResult.value ?? initialRequest;
    final jobContact = ref.watch(jobDetailProvider(requestId)).value;
    final wide = MediaQuery.sizeOf(context).width >= 760;

    if (request == null &&
        (requestResult.hasError || requestResult.asData != null)) {
      return Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(fallback: '/?tab=requests'),
          title: const Text('Request details'),
        ),
        body: SystemStateView(
          variant: SystemStateVariant.notFound,
          statusLabel: 'Unavailable',
          title: 'We couldn’t find this request',
          body: 'Return to your requests and choose it again.',
          primaryLabel: 'Back to requests',
          onPrimary: () => context.go('/?tab=requests'),
        ),
      );
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/?tab=requests'),
        title: const Text('Request details'),
        actions: [
          IconButton(
            tooltip: 'Messages for this request',
            onPressed: () => context.push(
              '/jobs/${Uri.encodeComponent(requestId)}/chat?role=customer',
            ),
            icon: const Icon(Icons.forum_outlined),
          ),
          IconButton(
            tooltip: 'View quotations',
            onPressed: () => context.push(
              '/quotations?request_id=${Uri.encodeQueryComponent(requestId)}',
            ),
            icon: const Icon(Icons.request_quote_outlined),
          ),
          if (request != null &&
              (request.status == 'open' ||
                  request.status == 'assigned' ||
                  request.status == 'in_progress'))
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (action) {
                if (action == 'cancel') {
                  _cancelRequest(context, ref, request);
                } else if (action == 'terminate') {
                  _terminateRequest(context, ref, request);
                }
              },
              itemBuilder: (context) => [
                if (request.status == 'open')
                  const PopupMenuItem(
                    value: 'cancel',
                    child: Row(
                      children: [
                        Icon(
                          Icons.cancel_outlined,
                          color: Colors.red,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Cancel request',
                          style: TextStyle(color: Colors.red),
                        ),
                      ],
                    ),
                  )
                else if (request.status == 'assigned' ||
                    request.status == 'in_progress')
                  const PopupMenuItem(
                    value: 'terminate',
                    child: Row(
                      children: [
                        Icon(
                          Icons.stop_circle_outlined,
                          color: Colors.red,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Terminate job',
                          style: TextStyle(color: Colors.red),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  wide ? AppSpacing.screenTablet : AppSpacing.screen,
                  AppSpacing.sm,
                  wide ? AppSpacing.screenTablet : AppSpacing.screen,
                  AppSpacing.xxl,
                ),
                sliver: SliverList.list(
                  children: [
                    if (request == null)
                      const _RequestSummarySkeleton()
                    else
                      _RequestSummary(request: request),
                    if (request != null && request.photoUrls.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.md),
                      _RequestPhotos(urls: request.photoUrls),
                    ],
                    if (request != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      LocationPreview(
                        latitude: request.latitude,
                        longitude: request.longitude,
                        title: 'Request location',
                        description: request.description,
                        county: request.county,
                        town: request.town,
                        markerColor: scheme.primary,
                        markerIcon: Icons.home_repair_service_rounded,
                        showDirections: true,
                        allowCoordinateCopy: true,
                      ),
                    ],
                    if (jobContact != null &&
                        (jobContact.installerPhone.isNotEmpty ||
                            jobContact.installerPhoneMasked.isNotEmpty)) ...[
                      const SizedBox(height: AppSpacing.md),
                      _InstallerContactCard(job: jobContact),
                    ],
                    if (request != null &&
                        request.status != 'cancelled' &&
                        request.status != 'unavailable') ...[
                      const SizedBox(height: AppSpacing.xl),
                      _FreeTrialInstallationSection(request: request),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    const _SectionHeading(
                      eyebrow: 'WHAT HAPPENS NEXT',
                      title: 'Request progress',
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (request == null)
                      const SkeletonBox(height: 92, radius: AppRadius.lg)
                    else
                      InstallationProgressTracker(
                        requestId: request.id,
                        status: request.status,
                        hasQuote: applicationsResult.value?.isNotEmpty ?? false,
                        contactPhone:
                            jobContact?.installerContactReleased == true
                            ? jobContact!.installerPhone
                            : '',
                      ),
                    if (request != null &&
                        request.status != 'cancelled' &&
                        request.status != 'unavailable' &&
                        request.status != 'open') ...[
                      const SizedBox(height: AppSpacing.md),
                      _HandoverPairingSection(request: request),
                      const SizedBox(height: AppSpacing.md),
                      _InstallationProofSection(request: request),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    const _SectionHeading(
                      eyebrow: 'COMPARE BEFORE YOU CHOOSE',
                      title: 'Provider replies',
                    ),
                    const SizedBox(height: AppSpacing.md),
                    applicationsResult.when(
                      loading: () => const _ApplicationSkeletons(),
                      error: (_, _) => _ApplicationsUnavailable(
                        onRetry: () => ref.invalidate(
                          customerJobApplicationsProvider(requestId),
                        ),
                      ),
                      data: (applications) {
                        if (applications.isEmpty) {
                          return const _NoApplications();
                        }
                        return Column(
                          children: [
                            for (final (index, application)
                                in applications.indexed) ...[
                              if (index > 0)
                                const SizedBox(height: AppSpacing.md),
                              _ApplicationCard(
                                application: application,
                                canAssign:
                                    request?.status == 'open' &&
                                    application.status != 'rejected',
                                onRequestQuote: () => _requestQuotationPdf(
                                  context,
                                  ref,
                                  application,
                                ),
                                onChoose: () => _confirmAssignment(
                                  context,
                                  ref,
                                  application,
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                    if (request != null && request.status == 'open') ...[
                      const SizedBox(height: AppSpacing.xxl),
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        decoration: BoxDecoration(
                          color: scheme.errorContainer.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border: Border.all(
                            color: scheme.error.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              color: scheme.error,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'No longer need this service?',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'You can withdraw this request at any time before choosing a provider.',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: scheme.error,
                                side: BorderSide(color: scheme.error),
                              ),
                              onPressed: () =>
                                  _cancelRequest(context, ref, request),
                              icon: const Icon(Icons.cancel_outlined, size: 18),
                              label: const Text('Cancel request'),
                            ),
                          ],
                        ),
                      ),
                    ] else if (request != null &&
                        (request.status == 'assigned' ||
                            request.status == 'scheduled' ||
                            request.status == 'accepted' ||
                            request.status == 'in_progress')) ...[
                      const SizedBox(height: AppSpacing.xxl),
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest.withValues(
                            alpha: 0.4,
                          ),
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.handyman_outlined,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Installation in progress',
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Need an update or have questions? Contact your assigned provider, or cancel if plans changed.',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => context.push(
                                    '/jobs/${Uri.encodeComponent(request.id)}/chat?role=customer',
                                  ),
                                  icon: const Icon(
                                    Icons.forum_outlined,
                                    size: 18,
                                  ),
                                  label: const Text(
                                    'Request update of installation',
                                  ),
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: scheme.error,
                                    side: BorderSide(
                                      color: scheme.error.withValues(
                                        alpha: 0.6,
                                      ),
                                    ),
                                  ),
                                  onPressed: () =>
                                      _terminateRequest(context, ref, request),
                                  icon: const Icon(
                                    Icons.cancel_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Cancel installation'),
                                ),
                              ],
                            ),
                          ],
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
    );
  }

  Future<void> _requestQuotationPdf(
    BuildContext context,
    WidgetRef ref,
    CustomerJobApplication application,
  ) async {
    final providerId = application.applicantId;
    if (providerId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Provider details unavailable.')),
      );
      return;
    }
    try {
      await ref
          .read(customerRequestsRepositoryProvider)
          .requestQuotationPdf(
            requestId: requestId,
            providerId: providerId,
            applicationId: application.id,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Quotation PDF request sent to ${application.applicantName}.',
            ),
          ),
        );
      }
    } on CustomerRequestsUnavailable {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not send quotation request. Please try again.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _confirmAssignment(
    BuildContext context,
    WidgetRef ref,
    CustomerJobApplication application,
  ) async {
    final amount = application.proposedPrice > 0
        ? NumberFormat.currency(
            locale: 'en',
            symbol: 'KES ',
            decimalDigits:
                application.proposedPrice.roundToDouble() ==
                    application.proposedPrice
                ? 0
                : 2,
          ).format(application.proposedPrice)
        : 'an amount to discuss';
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.md,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Choose this provider?',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${application.applicantName} proposed $amount. Choosing them will assign this request and close other replies. Covered under your 1-month free trial (zero deposit required).',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Confirm provider'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep comparing'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await ref
          .read(customerRequestsRepositoryProvider)
          .assignApplication(requestId, application.id);
      if (!context.mounted) return;
      ref.invalidate(customerRequestsProvider);
      ref.invalidate(customerJobDetailProvider(requestId));
      ref.invalidate(customerJobApplicationsProvider(requestId));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${application.applicantName} was selected.')),
        );
      }
    } on RequestAlreadyAssigned {
      if (!context.mounted) return;
      ref.invalidate(customerRequestsProvider);
      ref.invalidate(customerJobDetailProvider(requestId));
      ref.invalidate(customerJobApplicationsProvider(requestId));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'This request was just filled. We refreshed the replies.',
            ),
          ),
        );
      }
    } on CustomerRequestsUnavailable {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'We couldn’t choose that provider right now. Try again.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _cancelRequest(
    BuildContext context,
    WidgetRef ref,
    CustomerJobRequest request,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this request?'),
        content: const Text(
          'Are you sure you want to cancel this request? Any providers preparing a quote will be notified that the request is closed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep request'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cancel request'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await ref.read(customerRequestsRepositoryProvider).cancelJob(request.id);
      ref.invalidate(customerRequestsProvider);
      ref.invalidate(customerJobDetailProvider(request.id));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Request has been cancelled.')),
        );
        context.go('/?tab=requests');
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not cancel request. Try again.')),
        );
      }
    }
  }

  Future<void> _terminateRequest(
    BuildContext context,
    WidgetRef ref,
    CustomerJobRequest request,
  ) async {
    final reasonController = TextEditingController();
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Terminate job?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Terminating this job ends work and closes the request. Please provide a brief reason.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(
                  labelText: 'Reason for termination',
                  hintText: 'e.g. Schedule conflict, provider unreachable',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Terminate job'),
            ),
          ],
        ),
      );

      if (confirmed != true || !context.mounted) return;

      await ref
          .read(customerRequestsRepositoryProvider)
          .terminateJob(
            request.id,
            reasonController.text.trim().isNotEmpty
                ? reasonController.text.trim()
                : 'Terminated by customer',
          );
      ref.invalidate(customerRequestsProvider);
      ref.invalidate(customerJobDetailProvider(request.id));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Job has been terminated.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not terminate job. Try again.')),
        );
      }
    } finally {
      reasonController.dispose();
    }
  }
}

class _RequestPhotos extends StatelessWidget {
  const _RequestPhotos({required this.urls});
  final List<String> urls;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 150,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: urls.length,
      separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
      itemBuilder: (context, index) {
        final uri = UrlAllowlist.parse(urls[index]);
        return Container(
          width: 190,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: uri == null
              ? const Icon(Icons.image_not_supported_outlined)
              : SecureMediaImage(
                  url: uri.toString(),
                  width: 190,
                  height: 150,
                  fit: BoxFit.cover,
                  error: const Icon(Icons.broken_image_outlined),
                ),
        );
      },
    ),
  );
}

class _InstallerContactCard extends StatelessWidget {
  const _InstallerContactCard({required this.job});

  final JobDetail job;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final display =
        job.installerContactReleased && job.installerPhone.isNotEmpty
        ? job.installerPhone
        : job.installerPhoneMasked;
    if (display.isEmpty) return const SizedBox.shrink();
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
              Icon(
                job.installerContactReleased
                    ? Icons.phone_in_talk_outlined
                    : Icons.lock_outline_rounded,
                color: job.installerContactReleased
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  job.installerRole == 'isp' ? 'Your ISP' : 'Your installer',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          if (job.installerName.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(job.installerName),
          ],
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  display,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (job.installerContactReleased)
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
          Text(
            job.installerContactReleased
                ? 'Contact is available because work has started.'
                : 'The full number is shared when work starts.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _RequestSummary extends StatelessWidget {
  const _RequestSummary({required this.request});

  final CustomerJobRequest request;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final where = <String>{
      if (request.town.isNotEmpty) request.town,
      if (request.county.isNotEmpty) request.county,
      if (request.village.isNotEmpty) request.village,
    }.join(' · ');
    final budget = request.budget > 0
        ? NumberFormat.currency(
            locale: 'en',
            symbol: 'KES ',
            decimalDigits: request.budget.roundToDouble() == request.budget
                ? 0
                : 2,
          ).format(request.budget)
        : null;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary,
            Color.lerp(scheme.primary, scheme.shadow, 0.08)!,
          ],
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.15),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  request.serviceType,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: scheme.onPrimary,
                  ),
                ),
              ),
              _StatusPill(status: request.status),
            ],
          ),
          if (where.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Icon(
                  Icons.place_outlined,
                  color: scheme.onPrimary.withValues(alpha: 0.86),
                  size: 18,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    where,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onPrimary.withValues(alpha: 0.90),
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              _SummaryPill(
                label: request.mode == 'direct'
                    ? 'Direct request'
                    : 'Nearby providers',
                foreground: scheme.onPrimary,
                background: scheme.onPrimary.withValues(alpha: 0.12),
              ),
              if (request.speedMbps != null)
                _SummaryPill(
                  label: '${request.speedMbps} Mbps',
                  foreground: scheme.onPrimary,
                  background: scheme.onPrimary.withValues(alpha: 0.12),
                ),
              if (budget != null)
                _SummaryPill(
                  label: 'Budget guide · $budget',
                  foreground: scheme.onPrimary,
                  background: scheme.onPrimary.withValues(alpha: 0.12),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = switch (status) {
      'open' => 'Open',
      'assigned' => 'Provider selected',
      'scheduled' => 'Scheduled',
      'accepted' => 'Accepted',
      'in_progress' => 'In progress',
      'completed' => 'Complete',
      'cancelled' => 'Cancelled',
      'unavailable' => 'Unavailable',
      'lost' => 'Closed',
      _ => 'Request update',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.onPrimary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: scheme.onPrimary.withValues(alpha: 0.30)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: scheme.onPrimary),
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.label,
    required this.foreground,
    required this.background,
  });

  final String label;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(AppRadius.pill),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: foreground),
    ),
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.eyebrow, required this.title});

  final String eyebrow;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.primary,
            letterSpacing: 1,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(title, style: theme.textTheme.headlineSmall),
      ],
    );
  }
}

class _RequestSummarySkeleton extends StatelessWidget {
  const _RequestSummarySkeleton();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      SkeletonBox(height: 160, radius: AppRadius.xl),
      SizedBox(height: AppSpacing.lg),
      SkeletonBox(height: 90, radius: AppRadius.lg),
    ],
  );
}

class _ApplicationSkeletons extends StatelessWidget {
  const _ApplicationSkeletons();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      SkeletonBox(height: 180, radius: AppRadius.lg),
      SizedBox(height: AppSpacing.md),
      SkeletonBox(height: 180, radius: AppRadius.lg),
    ],
  );
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({
    required this.application,
    required this.canAssign,
    required this.onRequestQuote,
    required this.onChoose,
  });

  final CustomerJobApplication application;
  final bool canAssign;
  final VoidCallback onRequestQuote;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final amount = application.proposedPrice > 0
        ? NumberFormat.currency(
            locale: 'en',
            symbol: 'KES ',
            decimalDigits:
                application.proposedPrice.roundToDouble() ==
                    application.proposedPrice
                ? 0
                : 2,
          ).format(application.proposedPrice)
        : 'Price to discuss';
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: SoftSurface.cardDecoration(context, radius: AppRadius.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                child: Text(_initials(application.applicantName)),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            application.applicantName,
                            style: theme.textTheme.titleSmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (application.rating > 0) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.star_rounded,
                            size: 16,
                            color: scheme.secondary,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            application.rating.toStringAsFixed(1),
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      application.applicantRole == 'isp'
                          ? 'Internet provider'
                          : 'Technician',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                ),
                onPressed: () {
                  final targetId = application.applicantId.isNotEmpty
                      ? application.applicantId
                      : application.id;
                  if (application.applicantRole == 'technician') {
                    context.push(
                      '/technicians/${Uri.encodeComponent(targetId)}',
                    );
                  } else {
                    context.push('/providers/${Uri.encodeComponent(targetId)}');
                  }
                },
                icon: const Icon(Icons.person_outline_rounded, size: 16),
                label: const Text('View profile'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  'Proposed amount',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Text(amount, style: theme.textTheme.titleLarge),
            ],
          ),
          if (application.message.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              application.message,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (canAssign) ...[
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onRequestQuote,
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('Request quotation PDF'),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onChoose,
                child: const Text('Choose this provider'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _initials(String name) {
    final words = name.trim().split(RegExp(r'\s+'));
    if (words.isEmpty || words.first.isEmpty) return 'P';
    return words.take(2).map((word) => word[0].toUpperCase()).join();
  }
}

class _ApplicationsUnavailable extends StatelessWidget {
  const _ApplicationsUnavailable({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Text('Replies are temporarily unavailable. Try again.'),
          ),
          IconButton(
            onPressed: onRetry,
            tooltip: 'Reload replies',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
    );
  }
}

class _NoApplications extends StatelessWidget {
  const _NoApplications();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        children: [
          Icon(
            Icons.mark_email_unread_outlined,
            color: scheme.onSurfaceVariant,
            size: 28,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'No provider replies yet',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'We’ll show replies here when providers respond.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _FreeTrialInstallationSection extends ConsumerStatefulWidget {
  const _FreeTrialInstallationSection({required this.request});

  final CustomerJobRequest request;

  @override
  ConsumerState<_FreeTrialInstallationSection> createState() =>
      _FreeTrialInstallationSectionState();
}

class _FreeTrialInstallationSectionState
    extends ConsumerState<_FreeTrialInstallationSection> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final profile = ref.watch(currentProfileProvider).asData?.value;

    final accountCreated =
        profile?.createdAt ??
        profile?.joined ??
        widget.request.createdAt ??
        DateTime.now();

    final trialEnd = accountCreated.add(const Duration(days: 30));
    final now = DateTime.now();
    final difference = trialEnd.difference(now);

    final bool isExpired = difference.isNegative || difference.inSeconds <= 0;
    final int days = difference.inDays;
    final int hours = difference.inHours % 24;
    final int minutes = difference.inMinutes % 60;

    final String counterText = isExpired
        ? 'Promotional Access (v1.0)'
        : days > 0
        ? '$days ${days == 1 ? 'day' : 'days'}, $hours ${hours == 1 ? 'hr' : 'hrs'} remaining'
        : hours > 0
        ? '$hours ${hours == 1 ? 'hour' : 'hours'}, $minutes ${minutes == 1 ? 'min' : 'mins'} remaining'
        : '$minutes mins remaining';

    final isAssignedOrProgress =
        widget.request.status == 'assigned' ||
        widget.request.status == 'in_progress' ||
        widget.request.status == 'scheduled' ||
        widget.request.status == 'accepted';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: SoftSurface.cardDecoration(
        context,
        radius: AppRadius.lg,
        borderColor: Colors.green.shade400,
        borderWidth: 1.5,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.verified_user_rounded,
                  color: scheme.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '1-Month Free Trial Active',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            'Covered',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.timer_outlined,
                            size: 14,
                            color: scheme.onPrimaryContainer,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            counterText,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Zero deposit required. Payment gateways are launching in version 2.0. Your installation request is fully covered under your 1-month free trial since opening your account.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              _TrialFeaturePill(
                icon: Icons.check_circle_outline_rounded,
                label: 'Zero Upfront Deposit',
                scheme: scheme,
              ),
              _TrialFeaturePill(
                icon: Icons.check_circle_outline_rounded,
                label: 'Free Request Sending',
                scheme: scheme,
              ),
              _TrialFeaturePill(
                icon: Icons.check_circle_outline_rounded,
                label: 'Handover Protection',
                scheme: scheme,
              ),
            ],
          ),
          if (isAssignedOrProgress) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Provider assigned. When your installer arrives on site, verify arrival below to complete handover.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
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

class _TrialFeaturePill extends StatelessWidget {
  const _TrialFeaturePill({
    required this.icon,
    required this.label,
    required this.scheme,
  });

  final IconData icon;
  final String label;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: Colors.green.shade200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.green.shade700),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.green.shade900,
            ),
          ),
        ],
      ),
    );
  }
}

class _HandoverPairingSection extends ConsumerWidget {
  const _HandoverPairingSection({required this.request});

  final CustomerJobRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (request.status != 'assigned' && request.status != 'in_progress') {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: SoftSurface.cardDecoration(context, radius: AppRadius.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.qr_code_scanner_rounded,
                color: scheme.primary,
                size: 22,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Technician Arrival & Handover',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'When your technician arrives on site, verify them using the 6-digit code or QR code on their screen. This confirms arrival and unlocks milestone release.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.tonalIcon(
            onPressed: () => _showPairingDialog(context, ref, request),
            icon: const Icon(Icons.verified_user_outlined),
            label: const Text('Verify Handover & Arrival'),
          ),
        ],
      ),
    );
  }

  void _showPairingDialog(
    BuildContext context,
    WidgetRef ref,
    CustomerJobRequest request,
  ) {
    final codeController = TextEditingController();
    final notesController = TextEditingController();
    int rating = 5;
    bool submitting = false;
    String? submitError;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setState) => Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.md,
            AppSpacing.xl,
            MediaQuery.of(sheetContext).viewInsets.bottom + AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Confirm Handover',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Enter the 6-digit verification code or scan payload shown on the technician’s device.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: codeController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: '6-digit Verification Code / QR Payload',
                  hintText: 'e.g. 482910',
                  prefixIcon: Icon(Icons.pin_outlined),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Rate technician arrival',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (int i = 1; i <= 5; i++)
                    IconButton(
                      icon: Icon(
                        i <= rating
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: Colors.amber.shade700,
                        size: 30,
                      ),
                      onPressed: submitting
                          ? null
                          : () => setState(() => rating = i),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: notesController,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Notes (Optional)',
                  hintText: 'e.g. Arrived on time, professional setup',
                ),
              ),
              if (submitError != null) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Text(
                    submitError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: submitting
                    ? null
                    : () async {
                        final code = codeController.text.trim();
                        if (code.isEmpty) {
                          setState(
                            () =>
                                submitError = 'Please enter the 6-digit code.',
                          );
                          return;
                        }
                        setState(() {
                          submitting = true;
                          submitError = null;
                        });
                        try {
                          final res = await ref
                              .read(jobPairingRepositoryProvider)
                              .confirmPairing(
                                jobId: request.id,
                                verificationCode: code,
                                rating: rating,
                                notes: notesController.text.trim(),
                              );
                          ref.invalidate(customerJobDetailProvider(request.id));
                          ref.invalidate(escrowDetailProvider(request.id));
                          if (sheetContext.mounted) {
                            Navigator.of(sheetContext).pop();
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  res.escrowReleased
                                      ? 'Handover verified! Installation marked complete.'
                                      : 'Handover verified successfully.',
                                ),
                              ),
                            );
                          }
                        } catch (e) {
                          if (sheetContext.mounted) {
                            setState(() {
                              submitting = false;
                              submitError = e is JobPairingUnavailable
                                  ? e.message
                                  : 'Verification failed. Please check the code and try again.';
                            });
                          }
                        }
                      },
                child: submitting
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Verify & Confirm Handover'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InstallationProofSection extends ConsumerWidget {
  const _InstallationProofSection({required this.request});

  final CustomerJobRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (request.status != 'in_progress' && request.status != 'completed') {
      return const SizedBox.shrink();
    }

    final proofResult = ref.watch(installationProofProvider(request.id));
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return proofResult.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (proof) {
        if (proof == null) return const SizedBox.shrink();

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
                  Icon(
                    Icons.assignment_turned_in_outlined,
                    color: scheme.primary,
                    size: 22,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    'Installation Proof & Signoff',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'The technician submitted installation evidence for your approval:',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (proof.deviceSerial.isNotEmpty)
                Text(
                  'Device Serial: ${proof.deviceSerial}',
                  style: theme.textTheme.bodyMedium,
                ),
              if (proof.speedMbps != null)
                Text(
                  'Verified Speed: ${proof.speedMbps!.toStringAsFixed(1)} Mbps',
                  style: theme.textTheme.bodyMedium,
                ),
              if (proof.checklist.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                for (final item in proof.checklist)
                  Row(
                    children: [
                      Icon(Icons.check, size: 16, color: scheme.primary),
                      const SizedBox(width: 6),
                      Text(item, style: theme.textTheme.bodySmall),
                    ],
                  ),
              ],
              if (request.status != 'completed') ...[
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: () async {
                    try {
                      await ref
                          .read(installationProofRepositoryProvider)
                          .confirmInstallation(request.id);
                      ref.invalidate(customerJobDetailProvider(request.id));
                      ref.invalidate(installationProofProvider(request.id));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Installation confirmed and signed off!',
                            ),
                          ),
                        );
                      }
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Failed to confirm installation. Try again.',
                            ),
                          ),
                        );
                      }
                    }
                  },
                  child: const Text('Approve & Sign Off Installation'),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
