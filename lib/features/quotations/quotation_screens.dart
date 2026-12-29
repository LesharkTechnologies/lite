import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/file_download_helper.dart';
import '../../features/auth/providers.dart';
import '../../features/profile/providers.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/system_state_view.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/ispilo_share_sheet.dart';
import '../../widgets/soft_surface.dart';
import 'data/quotation_repository.dart';
import 'pdf_preview_screen.dart';
import 'providers.dart';

class QuotationsScreen extends ConsumerWidget {
  const QuotationsScreen({super.key, this.requestId});

  final String? requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(hasSessionProvider);
    return session.when(
      loading: () => Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(fallback: '/?tab=requests'),
          title: const Text('Quotations'),
        ),
        body: const _QuotationSkeletons(),
      ),
      error: (_, _) => const _QuotationSignInGate(),
      data: (signedIn) => !signedIn
          ? const _QuotationSignInGate()
          : ref
                .watch(sessionRoleProvider)
                .when(
                  loading: () => Scaffold(
                    appBar: AppBar(
                      leading: const AppBackButton(fallback: '/?tab=requests'),
                      title: const Text('Quotations'),
                    ),
                    body: const _QuotationSkeletons(),
                  ),
                  error: (_, _) => const _QuotationRoleGate(),
                  data: (role) => role == null
                      ? const _QuotationRoleGate()
                      : _QuotationsContent(requestId: requestId, role: role),
                ),
    );
  }
}

class _QuotationsContent extends ConsumerWidget {
  const _QuotationsContent({this.requestId, required this.role});

  final String? requestId;
  final String role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(quotationsProvider(null));
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/?tab=requests'),
        title: Text(role == 'customer' ? 'Quotations' : 'Your quotations'),
        actions: [
          if (role == 'isp' || role == 'technician' || role == 'customer')
            IconButton(
              tooltip: 'Create quotation',
              onPressed: () => context.push('/quotations/new'),
              icon: const Icon(Icons.note_add_outlined),
            ),
        ],
      ),
      floatingActionButton:
          (role == 'isp' || role == 'technician' || role == 'customer')
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/quotations/new'),
              icon: const Icon(Icons.add),
              label: const Text('New Quotation'),
            )
          : null,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: result.when(
            loading: () => const _QuotationSkeletons(),
            error: (_, _) => SystemStateView(
              variant: SystemStateVariant.offline,
              statusLabel: 'Temporarily unavailable',
              title: 'We can’t load quotations',
              body: 'Check your connection and try again.',
              primaryLabel: 'Try again',
              onPrimary: () => ref.invalidate(quotationsProvider(null)),
            ),
            data: (all) {
              final items = requestId == null
                  ? all
                  : all.where((quote) => quote.requestId == requestId).toList();
              if (items.isEmpty) return _NoQuotations(role: role);
              return RefreshIndicator(
                onRefresh: () => ref.refresh(quotationsProvider(null).future),
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    wide ? AppSpacing.screenTablet : AppSpacing.screen,
                    AppSpacing.lg,
                    wide ? AppSpacing.screenTablet : AppSpacing.screen,
                    AppSpacing.xxl,
                  ),
                  itemCount: items.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) => _QuotationCard(
                    quotation: items[index],
                    role: role,
                    onTap: () => context.push(
                      '/quotations/${Uri.encodeComponent(items[index].id)}',
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _QuotationRoleGate extends StatelessWidget {
  const _QuotationRoleGate();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const AppBackButton(fallback: '/?tab=requests'),
      title: const Text('Quotations'),
    ),
    body: SystemStateView(
      variant: SystemStateVariant.noAccess,
      statusLabel: 'Account unavailable',
      title: 'We couldn’t verify this account',
      body: 'Return home and try opening quotations again.',
      primaryLabel: 'Back to home',
      onPrimary: () => context.go('/'),
    ),
  );
}

class _QuotationSignInGate extends StatelessWidget {
  const _QuotationSignInGate();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const AppBackButton(fallback: '/?tab=requests'),
      title: const Text('Quotations'),
    ),
    body: SystemStateView(
      variant: SystemStateVariant.noAccess,
      statusLabel: 'Sign in required',
      title: 'Your quotations stay private',
      body: 'Sign in to review provider pricing and terms.',
      primaryLabel: 'Sign in',
      onPrimary: () => context.push('/sign-in'),
    ),
  );
}

Future<void> _shareQuotation(
  BuildContext context,
  QuotationSummary quotation,
) async {
  final url = quotation.shareUrl;
  if (url.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Share link not available for this quotation'),
      ),
    );
    return;
  }
  await IspiloShareSheet.show(
    context,
    category: 'Branded Quotation',
    title: quotation.publicCode.isNotEmpty
        ? 'Quotation #${quotation.publicCode}'
        : 'ISPilo Installation Quotation',
    subtitle:
        'View official installation quotation and download branded PDF on ISPilo.',
    badge: quotation.status.isNotEmpty ? quotation.status.toUpperCase() : 'PDF',
    url: url,
  );
}

Future<void> _downloadPdf(
  BuildContext context,
  WidgetRef ref,
  QuotationSummary quotation,
) async {
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      duration: Duration(seconds: 2),
      content: Row(
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: AppSpacing.md),
          Text('Preparing quotation PDF...'),
        ],
      ),
    ),
  );
  try {
    final bytes = await ref
        .read(quotationRepositoryProvider)
        .downloadPdf(quotation);
    final fileName =
        'quotation-${quotation.number.isNotEmpty ? quotation.number : quotation.id}.pdf';
    final result = await saveQuotationFile(fileName: fileName, bytes: bytes);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result != null && result.isNotEmpty
              ? 'Quotation PDF saved ($fileName)'
              : 'Quotation PDF downloaded ($fileName)',
        ),
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Unable to download quotation PDF. Check your connection.',
        ),
      ),
    );
  }
}

class QuotationDetailScreen extends ConsumerWidget {
  const QuotationDetailScreen({super.key, required this.quotationId});

  final String quotationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quote = ref.watch(quotationProvider(quotationId));
    final role = ref.watch(sessionRoleProvider).asData?.value;
    final currentUserId = ref.watch(currentProfileProvider).asData?.value.userId;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final currentQuotation = quote.asData?.value;
    final canEdit =
        currentQuotation != null && currentQuotation.canEdit(currentUserId);

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/quotations'),
        title: const Text('Quotation details'),
        actions: [
          if (currentQuotation != null) ...[
            if (canEdit)
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'Edit quotation',
                onPressed: () => context.push(
                  '/quotations/${Uri.encodeComponent(currentQuotation.id)}/edit',
                  extra: currentQuotation,
                ),
              ),
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: 'Share quotation link',
              onPressed: () => _shareQuotation(context, currentQuotation),
            ),
            IconButton(
              icon: const Icon(Icons.preview_outlined),
              tooltip: 'Preview quotation PDF',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      QuotationPdfPreviewScreen(quotation: currentQuotation),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.picture_as_pdf_outlined),
              tooltip: 'Download quotation PDF',
              onPressed: () => _downloadPdf(context, ref, currentQuotation),
            ),
          ],
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: quote.when(
            loading: () => const _QuotationSkeletons(),
            error: (_, _) => SystemStateView(
              variant: SystemStateVariant.error,
              statusLabel: 'Unavailable',
              title: 'We can’t open this quotation',
              body: 'Check your connection and try again.',
              primaryLabel: 'Try again',
              onPrimary: () => ref.invalidate(quotationProvider(quotationId)),
              secondaryLabel: 'Back to quotations',
              onSecondary: () => context.go('/quotations'),
            ),
            data: (data) => _QuotationDetailBody(
              quotation: data,
              wide: wide,
              canRespond:
                  role == 'customer' &&
                  (currentUserId == null ||
                      currentUserId.isEmpty ||
                      data.issuerId != currentUserId),
              canEdit: data.canEdit(currentUserId),
              onResponded: () {
                ref.invalidate(quotationsProvider(null));
                ref.invalidate(quotationProvider(quotationId));
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _QuotationDetailBody extends ConsumerWidget {
  const _QuotationDetailBody({
    required this.quotation,
    required this.wide,
    required this.canRespond,
    required this.canEdit,
    required this.onResponded,
  });

  final QuotationSummary quotation;
  final bool wide;
  final bool canRespond;
  final bool canEdit;
  final VoidCallback onResponded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final currency = quotation.currency.isEmpty ? 'KES' : quotation.currency;
    final respondable = canRespond && quotation.isRespondable;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        wide ? AppSpacing.screenTablet : AppSpacing.screen,
        AppSpacing.lg,
        wide ? AppSpacing.screenTablet : AppSpacing.screen,
        AppSpacing.xxl,
      ),
      children: [
        Container(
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
                color: scheme.shadow.withValues(alpha: 0.14),
                blurRadius: 22,
                offset: const Offset(0, 10),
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
                      quotation.companyName,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: scheme.onPrimary,
                      ),
                    ),
                  ),
                  _StatusBadge(status: quotation.status),
                ],
              ),
              if (quotation.issuerUsername.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '@${quotation.issuerUsername}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onPrimary.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (quotation.number.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  quotation.number,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onPrimary.withValues(alpha: 0.86),
                  ),
                ),
              ],
              if (!canRespond && quotation.customerName.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Prepared for ${quotation.customerName}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onPrimary.withValues(alpha: 0.86),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              Text(
                _money(quotation.total, currency),
                style: theme.textTheme.displaySmall?.copyWith(
                  color: scheme.onPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Total quoted amount',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onPrimary.withValues(alpha: 0.86),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        // Action buttons row: Share Link, Preview PDF & Download PDF
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _shareQuotation(context, quotation),
                icon: const Icon(Icons.share_outlined, size: 18),
                label: const Text('Share'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        QuotationPdfPreviewScreen(quotation: quotation),
                  ),
                ),
                icon: const Icon(Icons.preview_outlined, size: 18),
                label: const Text('Preview PDF'),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => _downloadPdf(context, ref, quotation),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('Download'),
              ),
            ),
          ],
        ),
        if (canEdit) ...[
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => context.push(
                '/quotations/${Uri.encodeComponent(quotation.id)}/edit',
                extra: quotation,
              ),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit quotation'),
            ),
          ),
        ],
        if (quotation.publicCode.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          AppSection(
            child: Row(
              children: [
                Icon(Icons.public_rounded, color: scheme.primary, size: 20),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Public Reference · ${quotation.publicCode}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        quotation.shareUrl,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Copy public preview link',
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: quotation.shareUrl),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Public preview link copied.'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        Text('Parties & Contact details', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        // Sender (Provider) card
        AppSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      'Sender · Provider',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (quotation.issuerUsername.isNotEmpty) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      '@${quotation.issuerUsername}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      quotation.companyName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (quotation.issuerId.isNotEmpty)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () {
                        final path =
                            quotation.issuerRole.toLowerCase() == 'technician'
                            ? '/technicians/${quotation.issuerId}'
                            : '/isps/${quotation.issuerId}';
                        context.push(path);
                      },
                      icon: const Icon(Icons.person_search_outlined, size: 16),
                      label: const Text(
                        'View profile',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ),
              if (quotation.companyPhone.isNotEmpty ||
                  quotation.displayCompanyPhone.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Icon(
                      quotation.isAccepted
                          ? Icons.phone_in_talk_outlined
                          : Icons.lock_outline_rounded,
                      size: 16,
                      color: quotation.isAccepted
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      quotation.displayCompanyPhone,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: quotation.isAccepted
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    if (quotation.isAccepted) ...[
                      const SizedBox(width: AppSpacing.xs),
                      IconButton(
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        tooltip: 'Copy provider phone',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: quotation.companyPhone),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Provider phone number copied.'),
                              ),
                            );
                          }
                        },
                      ),
                    ] else ...[
                      const SizedBox(width: AppSpacing.xs),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Text(
                          'Masked until accepted',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              if (quotation.companyEmail.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Icon(
                      Icons.email_outlined,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      quotation.companyEmail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
              if (quotation.companyAddress.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      quotation.companyAddress,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        // Receiver (Customer) card
        AppSection(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  'Receiver · Customer',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSecondaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                quotation.customerName,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (quotation.customerPhone.isNotEmpty ||
                  quotation.displayCustomerPhone.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Icon(
                      quotation.isAccepted
                          ? Icons.phone_in_talk_outlined
                          : Icons.lock_outline_rounded,
                      size: 16,
                      color: quotation.isAccepted
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      quotation.displayCustomerPhone,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: quotation.isAccepted
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    if (quotation.isAccepted) ...[
                      const SizedBox(width: AppSpacing.xs),
                      IconButton(
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        tooltip: 'Copy customer phone',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: quotation.customerPhone),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Customer phone number copied.'),
                              ),
                            );
                          }
                        },
                      ),
                    ] else ...[
                      const SizedBox(width: AppSpacing.xs),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Text(
                          'Masked until accepted',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (!quotation.isAccepted) ...[
                  const SizedBox(height: 2),
                  Text(
                    '🔒 Phone number is masked for customer & provider security. Released once client accepts quotation.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
              if (quotation.customerEmail.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Icon(
                      Icons.email_outlined,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      quotation.customerEmail,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
              if (quotation.customerLocation.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Icon(
                      Icons.location_pin,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      quotation.customerLocation,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text('Itemized estimate', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        AppSection(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (index, item) in quotation.items.indexed) ...[
                if (index > 0) Divider(height: 1, color: scheme.outlineVariant),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.name, style: theme.textTheme.titleSmall),
                            if (item.description.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                item.description,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              '${_quantity(item.quantity)} ${item.unitName} · ${_money(item.unitPrice, currency)} each',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Text(
                        _money(item.amount, currency),
                        style: theme.textTheme.titleSmall,
                      ),
                    ],
                  ),
                ),
              ],
              Divider(height: 1, color: scheme.outlineVariant),
              _AmountRow(
                label: 'Subtotal',
                amount: quotation.subtotal,
                currency: currency,
              ),
              if (quotation.transport > 0)
                _AmountRow(
                  label: 'Transport',
                  amount: quotation.transport,
                  currency: currency,
                ),
              if (quotation.tax > 0)
                _AmountRow(
                  label: 'Tax',
                  amount: quotation.tax,
                  currency: currency,
                ),
              _AmountRow(
                label: 'Total',
                amount: quotation.total,
                currency: currency,
                emphasized: true,
              ),
            ],
          ),
        ),
        if (quotation.terms.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          Text('Terms', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          AppSection(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final term in quotation.terms)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.check_rounded,
                          size: 18,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(child: Text(term)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (quotation.notes.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Text('Provider note', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.xs),
          Text(quotation.notes, style: theme.textTheme.bodyMedium),
        ],
        const SizedBox(height: AppSpacing.xl),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppStatusColors.of(context).infoContainer,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Text(
            canRespond
                ? 'Accepting a quotation records your decision; it does not assign the job or take payment. Review the next step before confirming any money.'
                : 'This finalized quotation is shared with the customer for review. Their response will appear in the status above.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppStatusColors.of(context).onInfoContainer,
            ),
          ),
        ),
        if (respondable) ...[
          const SizedBox(height: AppSpacing.lg),
          _QuotationRespondButtons(
            quotation: quotation,
            onResponded: onResponded,
          ),
        ],
      ],
    );
  }
}

class _QuotationRespondButtons extends ConsumerWidget {
  const _QuotationRespondButtons({
    required this.quotation,
    required this.onResponded,
  });

  final QuotationSummary quotation;
  final VoidCallback onResponded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: () => _respond(context, ref, 'rejected'),
            child: const Text('Decline'),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: FilledButton(
            onPressed: () => _respond(context, ref, 'accepted'),
            child: const Text('Accept quotation'),
          ),
        ),
      ],
    );
  }

  Future<void> _respond(
    BuildContext context,
    WidgetRef ref,
    String response,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          response == 'accepted'
              ? 'Accept this quotation?'
              : 'Decline this quotation?',
        ),
        content: Text(
          response == 'accepted'
              ? 'You’re accepting ${quotation.companyName}’s quoted total of ${_money(quotation.total, quotation.currency)}. This does not assign the job or charge you.'
              : 'This will record that you declined ${quotation.companyName}’s quotation.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              response == 'accepted' ? 'Accept quote' : 'Decline quote',
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(quotationRepositoryProvider)
          .respond(quotation.id, response);
      ref.invalidate(quotationsProvider(null));
      ref.invalidate(quotationProvider(quotation.id));
      onResponded();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              response == 'accepted'
                  ? 'Quotation accepted. The job is not assigned yet.'
                  : 'Quotation declined.',
            ),
          ),
        );
      }
    } on QuotationsUnavailable {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('We couldn’t update this quotation. Try again.'),
          ),
        );
      }
    }
  }
}

class _QuotationCard extends StatelessWidget {
  const _QuotationCard({
    required this.quotation,
    required this.role,
    required this.onTap,
  });

  final QuotationSummary quotation;
  final String role;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final date = quotation.createdAt == null
        ? ''
        : DateFormat('d MMM yyyy').format(quotation.createdAt!.toLocal());
    final title = role == 'customer'
        ? quotation.companyName
        : quotation.customerName.isEmpty
        ? 'Customer quotation'
        : quotation.customerName;
    final String subtitle;
    if (role == 'customer') {
      final parts = <String>[];
      if (quotation.issuerUsername.isNotEmpty) {
        parts.add('@${quotation.issuerUsername}');
      }
      if (quotation.displayCompanyPhone.isNotEmpty) {
        parts.add(quotation.displayCompanyPhone);
      }
      subtitle = parts.join(' · ');
    } else {
      final parts = <String>[];
      if (quotation.displayCustomerPhone.isNotEmpty) {
        parts.add(quotation.displayCustomerPhone);
      }
      if (quotation.customerLocation.isNotEmpty) {
        parts.add(quotation.customerLocation);
      }
      subtitle = parts.join(' · ');
    }
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: SoftSurface.cardDecoration(
            context,
            radius: AppRadius.lg,
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(
                  Icons.request_quote_outlined,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        subtitle,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (quotation.number.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        quotation.number,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (date.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        date,
                        style: theme.textTheme.labelSmall?.copyWith(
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
                    _money(quotation.total, quotation.currency),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  _StatusBadge(status: quotation.status),
                ],
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (status.toLowerCase()) {
      'accepted' => AppStatusColors.of(context).success,
      'rejected' || 'expired' => scheme.onSurfaceVariant,
      _ => AppStatusColors.of(context).warning,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        _statusText(status),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({
    required this.label,
    required this.amount,
    required this.currency,
    this.emphasized = false,
  });

  final String label;
  final double amount;
  final String currency;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = emphasized
        ? theme.textTheme.titleMedium
        : theme.textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(_money(amount, currency), style: style),
        ],
      ),
    );
  }
}

class _QuotationSkeletons extends StatelessWidget {
  const _QuotationSkeletons();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(AppSpacing.screen),
    children: const [
      SkeletonBox(height: 100, radius: AppRadius.lg),
      SizedBox(height: AppSpacing.md),
      SkeletonBox(height: 100, radius: AppRadius.lg),
    ],
  );
}

class _NoQuotations extends StatelessWidget {
  const _NoQuotations({required this.role});

  final String role;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.request_quote_outlined,
            color: scheme.onSurfaceVariant,
            size: 40,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            role == 'customer' ? 'No quotations yet' : 'No quotations created',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            role == 'customer'
                ? 'Provider quotations and your personal drafts appear here.'
                : 'Create a personal quotation draft for yourself or prepare one for a customer request.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (role == 'isp' || role == 'technician' || role == 'customer') ...[
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: () => context.push('/quotations/new'),
              icon: const Icon(Icons.note_add_outlined),
              label: const Text('Create quotation'),
            ),
          ],
        ],
      ),
    );
  }
}

String _money(double amount, String currency) => NumberFormat.currency(
  locale: 'en',
  symbol: '$currency ',
  decimalDigits: amount.roundToDouble() == amount ? 0 : 2,
).format(amount);

String _quantity(double quantity) => quantity == quantity.roundToDouble()
    ? quantity.toStringAsFixed(0)
    : quantity.toStringAsFixed(2);

String _statusText(String status) => switch (status.toLowerCase()) {
  'finalized' => 'Awaiting reply',
  'sent' => 'Sent',
  'viewed' => 'Viewed',
  'accepted' => 'Accepted',
  'rejected' => 'Declined',
  'expired' => 'Expired',
  _ => 'Quotation update',
};
