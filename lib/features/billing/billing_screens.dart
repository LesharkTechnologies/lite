import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/app_back_button.dart';
import '../../widgets/soft_surface.dart';
import 'billing_repository.dart';
import '../auth/providers.dart';
import '../media/media_repository.dart';
import '../media/widgets/secure_media_image.dart';
import '../../core/security/url_allowlist.dart';
import '../../theme/app_tokens.dart';

class BillingSystemsScreen extends ConsumerStatefulWidget {
  const BillingSystemsScreen({super.key});
  @override
  ConsumerState<BillingSystemsScreen> createState() =>
      _BillingSystemsScreenState();
}

class _BillingSystemsScreenState extends ConsumerState<BillingSystemsScreen> {
  final _search = TextEditingController();
  String _query = '';
  int _offset = 0;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _searchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        setState(() {
          _query = value.trim();
          _offset = 0;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final filter = (query: _query, offset: _offset);
    final result = ref.watch(billingSystemsProvider(filter));
    final role = ref.watch(sessionRoleProvider).asData?.value;
    final isIsp = role == 'isp' || role == 'both' || role == 'admin';
    final providerAccess = ref.watch(providerAccessProvider).asData?.value;
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Billing systems'),
        actions: [
          if (providerAccess?.hasAccess == true)
            IconButton(
              tooltip: 'Open Provider Portal',
              onPressed: () => context.push('/provider-portal'),
              icon: const Icon(Icons.admin_panel_settings_outlined),
            ),
          if (role == 'admin')
            IconButton(
              tooltip: 'Billing administration',
              onPressed: () => context.push('/admin/billing'),
              icon: const Icon(Icons.gavel_outlined),
            ),
          if (role == 'isp' ||
              role == 'technician' ||
              role == 'both' ||
              role == 'admin')
            IconButton(
              tooltip: 'My ownership claims',
              onPressed: () => context.push('/billing-claims'),
              icon: const Icon(Icons.assignment_outlined),
            ),
          if (role == 'isp' ||
              role == 'technician' ||
              role == 'both' ||
              role == 'admin')
            IconButton(
              tooltip: 'Add billing system',
              onPressed: () => context.push('/billing-systems/new'),
              icon: const Icon(Icons.add_business_outlined),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Billing made clearer',
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text('Compare ISP billing platforms and pricing.'),
                    if (isIsp) ...[
                      const SizedBox(height: 20),
                      _MyBillingsStrip(
                        value: ref.watch(myBillingsProvider),
                        onOpen: (id) => context.push('/billing-systems/$id'),
                        onRemove: (id) async {
                          await ref
                              .read(billingRepositoryProvider)
                              .removeFromMyBillings(id);
                          ref.invalidate(myBillingsProvider);
                          ref.invalidate(billingSystemsProvider(filter));
                        },
                        onPrimary: (id) async {
                          await ref
                              .read(billingRepositoryProvider)
                              .makePrimary(id);
                          ref.invalidate(myBillingsProvider);
                        },
                      ),
                    ],
                    if (role == 'isp' ||
                        role == 'technician' ||
                        role == 'both' ||
                        role == 'admin') ...[
                      const SizedBox(height: 12),
                      _ClaimStatusStrip(
                        value: ref.watch(billingClaimsProvider(false)),
                        onOpen: () => context.push('/billing-claims'),
                      ),
                    ],
                    const SizedBox(height: 20),
                    TextField(
                      controller: _search,
                      onChanged: _searchChanged,
                      decoration: const InputDecoration(
                        hintText: 'Search billing systems',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: result.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => _BillingError(
                    onRetry: () =>
                        ref.invalidate(billingSystemsProvider(filter)),
                  ),
                  data: (page) => RefreshIndicator(
                    onRefresh: () =>
                        ref.refresh(billingSystemsProvider(filter).future),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        if (page.items.isEmpty)
                          const SoftSurface(
                            child: Text(
                              'No billing systems found. Try another search or check back later.',
                            ),
                          ),
                        for (final item in page.items) ...[
                          _BillingDirectoryCard(
                            item: item,
                            canSelect: isIsp,
                            onOpen: () => context.push(
                              '/billing-systems/${Uri.encodeComponent(item.id)}',
                            ),
                            onSelect: () async {
                              try {
                                await ref
                                    .read(billingRepositoryProvider)
                                    .addToMyBillings(item.id);
                                ref.invalidate(myBillingsProvider);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Added to My Billings. No OTP or ownership claim was created.',
                                      ),
                                    ),
                                  );
                                }
                              } on BillingUnavailable catch (error) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(error.message)),
                                  );
                                }
                              }
                            },
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (_offset > 0 ||
                            _offset + page.items.length < page.total)
                          Wrap(
                            spacing: 12,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              OutlinedButton(
                                onPressed: _offset == 0
                                    ? null
                                    : () => setState(() => _offset -= 20),
                                child: const Text('Previous'),
                              ),
                              Text('Page ${_offset ~/ 20 + 1}'),
                              OutlinedButton(
                                onPressed:
                                    _offset + page.items.length >= page.total
                                    ? null
                                    : () => setState(() => _offset += 20),
                                child: const Text('Next'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MyBillingsStrip extends StatelessWidget {
  const _MyBillingsStrip({
    required this.value,
    required this.onOpen,
    required this.onRemove,
    required this.onPrimary,
  });
  final AsyncValue<List<MyBillingSelection>> value;
  final ValueChanged<String> onOpen, onRemove, onPrimary;

  @override
  Widget build(BuildContext context) => value.when(
    loading: () => const LinearProgressIndicator(),
    error: (_, _) => const SizedBox.shrink(),
    data: (items) => SoftSurface(
      tint: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.bookmarks_rounded,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Text(
                'My Billings',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            items.isEmpty
                ? 'Select the billing software your ISP uses. Selection is instant and never means ownership.'
                : '${items.length} selected ${items.length == 1 ? 'system' : 'systems'} · usage is private',
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 14),
            for (final selection in items) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _BillingLogo(url: selection.system?.logoUrl ?? ''),
                title: Text(selection.system?.name ?? 'Billing system'),
                subtitle: Text(
                  selection.primary
                      ? 'Primary billing system'
                      : 'Selected for your ISP',
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (action) {
                    if (action == 'primary') {
                      onPrimary(selection.billingSystemId);
                    }
                    if (action == 'remove') {
                      onRemove(selection.billingSystemId);
                    }
                  },
                  itemBuilder: (_) => [
                    if (!selection.primary)
                      const PopupMenuItem(
                        value: 'primary',
                        child: Text('Make primary'),
                      ),
                    const PopupMenuItem(value: 'remove', child: Text('Remove')),
                  ],
                ),
                onTap: () => onOpen(selection.billingSystemId),
              ),
              if (selection != items.last) const Divider(),
            ],
          ],
        ],
      ),
    ),
  );
}

class _ClaimStatusStrip extends StatelessWidget {
  const _ClaimStatusStrip({required this.value, required this.onOpen});
  final AsyncValue<List<BillingClaim>> value;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => value.when(
    loading: () => const SizedBox.shrink(),
    error: (_, _) => const SizedBox.shrink(),
    data: (claims) {
      final active = claims
          .where(
            (claim) => !{
              'rejected',
              'transferred',
              'withdrawn',
            }.contains(claim.status),
          )
          .length;
      return SoftSurface(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.verified_user_outlined),
          title: const Text('Ownership claims'),
          subtitle: Text(
            active == 0
                ? 'Track a claim or request verified ownership for a listing.'
                : '$active claim${active == 1 ? '' : 's'} need your attention.',
          ),
          trailing: TextButton(
            onPressed: onOpen,
            child: const Text('View claims'),
          ),
          onTap: onOpen,
        ),
      );
    },
  );
}

class _BillingDirectoryCard extends StatelessWidget {
  const _BillingDirectoryCard({
    required this.item,
    required this.canSelect,
    required this.onOpen,
    required this.onSelect,
  });
  final BillingSystem item;
  final bool canSelect;
  final VoidCallback onOpen, onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SoftSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _BillingLogo(url: item.logoUrl),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name, style: theme.textTheme.titleLarge),
                    if (item.providerName.isNotEmpty)
                      Text(
                        item.providerName,
                        style: theme.textTheme.bodyMedium,
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (item.verified)
                          const Chip(
                            avatar: Icon(Icons.verified_rounded, size: 17),
                            label: Text('Verified Owner'),
                          ),
                        if (item.protected)
                          const Chip(
                            avatar: Icon(Icons.shield_rounded, size: 17),
                            label: Text('Protected'),
                          ),
                        Chip(
                          label: Text('${item.adoptionCount} ISP selections'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (item.description.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              item.description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (item.features.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: item.features
                  .take(5)
                  .map((value) => Chip(label: Text(value)))
                  .toList(),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(
                Icons.thumb_up_alt_outlined,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 5),
              Text('${item.likes}'),
              const SizedBox(width: 14),
              const Icon(Icons.thumb_down_alt_outlined, size: 18),
              const SizedBox(width: 5),
              Text('${item.dislikes}'),
              const Spacer(),
              TextButton(onPressed: onOpen, child: const Text('View details')),
              if (canSelect) ...[
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: onSelect,
                  child: const Text('Add to My Billings'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class BillingSystemScreen extends ConsumerWidget {
  const BillingSystemScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final system = ref.watch(billingSystemProvider(id));
    final permission = ref.watch(billingPermissionProvider(id)).asData?.value;
    final role = ref.watch(sessionRoleProvider).asData?.value;
    final canSelect = role == 'isp' || role == 'both' || role == 'admin';
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/billing-systems'),
        title: const Text('Billing system details'),
        actions: [
          if (permission?.canEdit == true)
            IconButton(
              tooltip: 'Edit billing system',
              onPressed: () => context.push('/billing-systems/$id/edit'),
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: system.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => _BillingError(
              onRetry: () => ref.invalidate(billingSystemProvider(id)),
            ),
            data: (item) => ListView(
              padding: const EdgeInsets.all(24),
              children: [
                SoftSurface(
                  tint: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (permission?.canEdit == true)
                        MediaUploadAvatar(
                          url: item.logoUrl,
                          kind: MediaKind.billingLogo,
                          fallbackIcon: Icons.receipt_long_rounded,
                          semanticLabel: 'Update billing-system logo',
                          onUploaded: (url) async {
                            await ref
                                .read(billingRepositoryProvider)
                                .update(
                                  item.id,
                                  name: item.name,
                                  logoUrl: url,
                                  description: item.description,
                                  company: item.company,
                                  ownerPhone: item.ownerPhone,
                                  supportPhone: item.phone,
                                  whatsapp: item.whatsapp,
                                  email: item.email,
                                  hours: item.hours,
                                  website: item.website,
                                  loginUrl: item.loginUrl,
                                  referralUrl: item.referralUrl,
                                  providerId: item.providerId,
                                  providerName: item.providerName,
                                  documentationUrl: item.documentationUrl,
                                  pricingUrl: item.pricingUrl,
                                  features: item.features,
                                  platforms: item.platforms,
                                );
                            ref.invalidate(billingSystemProvider(id));
                          },
                        )
                      else
                        _BillingLogo(url: item.logoUrl),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: [
                          ActionChip(
                            avatar: const Icon(Icons.flag_outlined, size: 16),
                            label: const Text('Flag'),
                            onPressed: () async {
                              final ctrl = TextEditingController();
                              final reason = await showDialog<String>(
                                context: context,
                                builder: (dCtx) => AlertDialog(
                                  title: const Text('Flag Billing System'),
                                  content: TextField(
                                    controller: ctrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Reason',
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
                              if (reason != null && reason.isNotEmpty) {
                                await ref
                                    .read(billingRepositoryProvider)
                                    .flagSystem(item.id, reason);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Flag submitted.'),
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                          if (permission?.canEdit == true)
                            ActionChip(
                              avatar: const Icon(
                                Icons.archive_outlined,
                                size: 16,
                              ),
                              label: const Text('Archive'),
                              onPressed: () async {
                                await ref
                                    .read(billingRepositoryProvider)
                                    .archiveSystem(item.id);
                                ref.invalidate(billingSystemProvider(id));
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Billing system archived.'),
                                    ),
                                  );
                                }
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        item.name,
                        style: Theme.of(context).textTheme.headlineLarge,
                      ),
                      if (item.company.isNotEmpty) Text(item.company),
                      if (item.screenshotUrls.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 150,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: item.screenshotUrls.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 10),
                            itemBuilder: (_, index) => ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: SecureMediaImage(
                                url: item.screenshotUrls[index],
                                width: 220,
                                fit: BoxFit.cover,
                                error: Container(
                                  width: 220,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                                  alignment: Alignment.center,
                                  child: const Icon(
                                    Icons.broken_image_outlined,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (item.verified)
                            const Chip(
                              avatar: Icon(Icons.verified_rounded, size: 17),
                              label: Text('Verified Owner'),
                            ),
                          if (item.protected)
                            const Chip(
                              avatar: Icon(Icons.shield_rounded, size: 17),
                              label: Text('Anti-Impersonation Protected'),
                            ),
                          Chip(
                            label: Text('${item.adoptionCount} ISP selections'),
                          ),
                        ],
                      ),
                      if (item.description.isNotEmpty) Text(item.description),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _BillingActions(
                  item: item,
                  canSelect: canSelect,
                  canEdit: permission?.canEdit == true,
                  onChanged: () {
                    ref.invalidate(billingSystemProvider(id));
                    ref.invalidate(myBillingsProvider);
                    ref.invalidate(billingVoteProvider(id));
                  },
                ),
                if (item.providerName.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text(
                    'More from ${item.providerName}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  ref
                      .watch(relatedBillingSystemsProvider(id))
                      .when(
                        loading: () => const LinearProgressIndicator(),
                        error: (_, _) => const SizedBox.shrink(),
                        data: (related) => related.isEmpty
                            ? const SizedBox.shrink()
                            : Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final relatedItem in related)
                                    ActionChip(
                                      label: Text(relatedItem.name),
                                      onPressed: () => context.push(
                                        '/billing-systems/${relatedItem.id}',
                                      ),
                                    ),
                                ],
                              ),
                      ),
                ],
                const SizedBox(height: 24),
                Text(
                  'Product updates',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                ref
                    .watch(billingAnnouncementsProvider(id))
                    .when(
                      loading: () => const LinearProgressIndicator(),
                      error: (_, _) => const SizedBox.shrink(),
                      data: (updates) => updates.isEmpty
                          ? const Text(
                              'No product updates have been posted yet.',
                            )
                          : Column(
                              children: [
                                for (final update in updates)
                                  Card(
                                    child: ListTile(
                                      title: Text(update.title),
                                      subtitle: Text(update.body),
                                    ),
                                  ),
                              ],
                            ),
                    ),
                const SizedBox(height: 28),
                Text('Pricing', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                ref
                    .watch(billingPricingProvider(id))
                    .when(
                      loading: () => const LinearProgressIndicator(),
                      error: (_, _) => _BillingError(
                        onRetry: () =>
                            ref.invalidate(billingPricingProvider(id)),
                      ),
                      data: (prices) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (prices.isEmpty)
                            const SoftSurface(
                              child: Text(
                                'Pricing has not been published. Contact the provider for a quote.',
                              ),
                            ),
                          for (final price in prices) ...[
                            SoftSurface(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    price.service.replaceAll('_', ' '),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    price.amount == null
                                        ? 'Contact for pricing'
                                        : '${_money(price.amount!, price.currency)}${price.period.isEmpty ? '' : ' / ${price.period}'}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge,
                                  ),
                                  if (price.setupFee > 0)
                                    Text(
                                      'Setup fee: ${_money(price.setupFee, price.currency)}',
                                    ),
                                  if (price.subscriberLimit != null)
                                    Text(
                                      'Subscriber limit: ${price.subscriberLimit}',
                                    ),
                                  if (price.extraSubscriberCost != null)
                                    Text(
                                      'Extra subscriber: ${_money(price.extraSubscriberCost!, price.currency)}',
                                    ),
                                  if (price.transactionFeePercent != null)
                                    Text(
                                      'Transaction fee: ${price.transactionFeePercent}%',
                                    ),
                                  if (!price.available)
                                    const Text('Currently unavailable'),
                                  if (price.notes.isNotEmpty) Text(price.notes),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                        ],
                      ),
                    ),
                if (permission?.canEdit == true) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => _showPricingDialog(context, ref, item),
                    icon: const Icon(Icons.price_change_outlined),
                    label: const Text('Add or update pricing'),
                  ),
                ],
                const SizedBox(height: 24),
                Text(
                  'Support & links',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                SoftSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (item.hours.isNotEmpty)
                        Text('Support hours: ${item.hours}'),
                      if (item.phone.isNotEmpty)
                        _CopyContact(label: 'Support phone', value: item.phone),
                      if (item.email.isNotEmpty)
                        _CopyContact(label: 'Support email', value: item.email),
                      if (item.website.isNotEmpty)
                        _CopyContact(label: 'Website', value: item.website),
                      if (item.loginUrl.isNotEmpty)
                        _CopyContact(
                          label: 'Billing portal',
                          value: item.loginUrl,
                        ),
                      if ([
                        item.phone,
                        item.email,
                        item.hours,
                        item.website,
                        item.loginUrl,
                      ].every((value) => value.isEmpty))
                        const Text('Support details have not been published.'),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  'Customer reviews',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => _showReviewDialog(context, ref, item),
                  icon: const Icon(Icons.rate_review_outlined),
                  label: const Text('Write a review'),
                ),
                const SizedBox(height: 12),
                ref
                    .watch(billingReviewsProvider(id))
                    .when(
                      loading: () => const LinearProgressIndicator(),
                      error: (_, _) => _BillingError(
                        onRetry: () =>
                            ref.invalidate(billingReviewsProvider(id)),
                      ),
                      data: (reviews) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (reviews.isEmpty)
                            const SoftSurface(child: Text('No reviews yet.')),
                          for (final review in reviews) ...[
                            SoftSurface(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    review.name.isEmpty
                                        ? 'Ispilo member'
                                        : review.name,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  Text(
                                    '${review.rating.toStringAsFixed(1)} / 5',
                                  ),
                                  if (review.comment.isNotEmpty)
                                    Text(review.comment),
                                  if (review.photoUrls.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    SizedBox(
                                      height: 90,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        itemCount: review.photoUrls.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(width: 8),
                                        itemBuilder: (context, index) =>
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              child: SecureMediaImage(
                                                url: review.photoUrls[index],
                                                width: 110,
                                                fit: BoxFit.cover,
                                              ),
                                            ),
                                      ),
                                    ),
                                  ],
                                  if (review.reply.isNotEmpty) ...[
                                    const Divider(),
                                    Text('Provider reply: ${review.reply}'),
                                  ] else if (permission?.canEdit == true) ...[
                                    const SizedBox(height: 6),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton.icon(
                                        onPressed: () async {
                                          final ctrl = TextEditingController();
                                          final reply =
                                              await showDialog<String>(
                                                context: context,
                                                builder: (dCtx) => AlertDialog(
                                                  title: const Text(
                                                    'Reply to review',
                                                  ),
                                                  content: TextField(
                                                    controller: ctrl,
                                                    maxLines: 3,
                                                    decoration:
                                                        const InputDecoration(
                                                          labelText:
                                                              'Your reply',
                                                        ),
                                                  ),
                                                  actions: [
                                                    TextButton(
                                                      onPressed: () =>
                                                          Navigator.pop(dCtx),
                                                      child: const Text(
                                                        'Cancel',
                                                      ),
                                                    ),
                                                    FilledButton(
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                            dCtx,
                                                            ctrl.text.trim(),
                                                          ),
                                                      child: const Text(
                                                        'Reply',
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              );
                                          ctrl.dispose();
                                          if (reply != null &&
                                              reply.isNotEmpty) {
                                            await ref
                                                .read(billingRepositoryProvider)
                                                .replyReview(
                                                  id,
                                                  review.id,
                                                  reply,
                                                );
                                            ref.invalidate(
                                              billingReviewsProvider(id),
                                            );
                                          }
                                        },
                                        icon: const Icon(
                                          Icons.reply_rounded,
                                          size: 16,
                                        ),
                                        label: const Text('Reply'),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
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

  Future<void> _showPricingDialog(
    BuildContext context,
    WidgetRef ref,
    BillingSystem item,
  ) async {
    final amount = TextEditingController();
    final setupFee = TextEditingController(text: '0');
    final notes = TextEditingController();
    var service = 'hotspot';
    var period = 'monthly';
    var available = true;
    String? error;
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Billing pricing'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: service,
                    decoration: const InputDecoration(
                      labelText: 'Service type',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'hotspot',
                        child: Text('Hotspot'),
                      ),
                      DropdownMenuItem(value: 'pppoe', child: Text('PPPoE')),
                      DropdownMenuItem(
                        value: 'static_ip',
                        child: Text('Static IP'),
                      ),
                      DropdownMenuItem(
                        value: 'combined',
                        child: Text('Combined'),
                      ),
                    ],
                    onChanged: busy
                        ? null
                        : (value) => service = value ?? service,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amount,
                    enabled: !busy,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Price (leave blank for contact pricing)',
                      prefixText: 'KES  ',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: setupFee,
                    enabled: !busy,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Setup fee',
                      prefixText: 'KES  ',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: period,
                    decoration: const InputDecoration(
                      labelText: 'Billing period',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'monthly',
                        child: Text('Monthly'),
                      ),
                      DropdownMenuItem(value: 'yearly', child: Text('Yearly')),
                      DropdownMenuItem(value: 'once', child: Text('One-off')),
                    ],
                    onChanged: busy
                        ? null
                        : (value) => period = value ?? period,
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Available'),
                    value: available,
                    onChanged: busy
                        ? null
                        : (value) => setDialogState(() => available = value),
                  ),
                  TextField(
                    controller: notes,
                    enabled: !busy,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Pricing notes',
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      final parsedAmount = amount.text.trim().isEmpty
                          ? null
                          : double.tryParse(
                              amount.text.trim().replaceAll(',', ''),
                            );
                      final parsedSetup = double.tryParse(
                        setupFee.text.trim().replaceAll(',', ''),
                      );
                      if ((amount.text.trim().isNotEmpty &&
                              parsedAmount == null) ||
                          parsedSetup == null) {
                        setDialogState(
                          () => error = 'Check the price and setup fee.',
                        );
                        return;
                      }
                      setDialogState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await ref.read(billingRepositoryProvider).savePricing(
                          item.id,
                          [
                            BillingPriceDraft(
                              service: service,
                              currency: 'KES',
                              period: period,
                              amount: parsedAmount,
                              setupFee: parsedSetup,
                              available: available,
                              notes: notes.text,
                            ),
                          ],
                        );
                        ref.invalidate(billingPricingProvider(item.id));
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop();
                        }
                      } on BillingUnavailable {
                        if (dialogContext.mounted) {
                          setDialogState(() {
                            busy = false;
                            error = 'Pricing could not be saved.';
                          });
                        }
                      }
                    },
              child: Text(busy ? 'Saving…' : 'Save pricing'),
            ),
          ],
        ),
      ),
    );
    amount.dispose();
    setupFee.dispose();
    notes.dispose();
  }

  Future<void> _showReviewDialog(
    BuildContext context,
    WidgetRef ref,
    BillingSystem item,
  ) async {
    final comment = TextEditingController();
    final photos = <String>[];
    var rating = 5;
    String? error;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Review this billing system'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SegmentedButton<int>(
                  segments: [
                    for (var value = 1; value <= 5; value++)
                      ButtonSegment(value: value, label: Text('$value')),
                  ],
                  selected: {rating},
                  onSelectionChanged: (values) =>
                      setDialogState(() => rating = values.first),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: comment,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText: 'Your experience',
                  ),
                ),
                const SizedBox(height: 12),
                for (var index = 0; index < photos.length; index++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: MediaUploadPlaceholder(
                      url: photos[index],
                      kind: MediaKind.review,
                      label: 'Replace review photo ${index + 1}',
                      onUploaded: (url) =>
                          setDialogState(() => photos[index] = url),
                    ),
                  ),
                if (photos.length < 5)
                  MediaUploadPlaceholder(
                    url: null,
                    kind: MediaKind.review,
                    label: 'Add review photo',
                    onUploaded: (url) => setDialogState(() => photos.add(url)),
                  ),
                if (error != null) Text(error!),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await ref
                      .read(billingRepositoryProvider)
                      .createReview(
                        item.id,
                        reliability: rating,
                        easeOfUse: rating,
                        support: rating,
                        features: rating,
                        valueForMoney: rating,
                        comment: comment.text,
                        photoUrls: photos,
                      );
                  ref.invalidate(billingReviewsProvider(item.id));
                  ref.invalidate(billingSystemProvider(item.id));
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                } on BillingUnavailable {
                  if (dialogContext.mounted) {
                    setDialogState(
                      () => error = 'The review could not be saved.',
                    );
                  }
                }
              },
              child: const Text('Submit review'),
            ),
          ],
        ),
      ),
    );
    comment.dispose();
  }
}

class _BillingActions extends ConsumerWidget {
  const _BillingActions({
    required this.item,
    required this.canSelect,
    required this.canEdit,
    required this.onChanged,
  });
  final BillingSystem item;
  final bool canSelect, canEdit;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vote = ref.watch(billingVoteProvider(item.id)).asData?.value;
    return SoftSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Actions', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (canSelect)
                FilledButton.icon(
                  onPressed: () async {
                    try {
                      await ref
                          .read(billingRepositoryProvider)
                          .addToMyBillings(item.id);
                      onChanged();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Added instantly to My Billings. No OTP was required.',
                            ),
                          ),
                        );
                      }
                    } on BillingUnavailable catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(error.message)));
                      }
                    }
                  },
                  icon: const Icon(Icons.add_circle_outline),
                  label: const Text('Add to My Billings'),
                ),
              OutlinedButton.icon(
                onPressed: () async {
                  await ref.read(billingRepositoryProvider).vote(item.id, 1);
                  ref.invalidate(billingVoteProvider(item.id));
                  ref.invalidate(billingSystemProvider(item.id));
                },
                icon: Icon(
                  vote?.userVote == 1
                      ? Icons.thumb_up
                      : Icons.thumb_up_alt_outlined,
                ),
                label: Text('${vote?.likes ?? item.likes}'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await ref.read(billingRepositoryProvider).vote(item.id, -1);
                  ref.invalidate(billingVoteProvider(item.id));
                  ref.invalidate(billingSystemProvider(item.id));
                },
                icon: Icon(
                  vote?.userVote == -1
                      ? Icons.thumb_down
                      : Icons.thumb_down_alt_outlined,
                ),
                label: Text('${vote?.dislikes ?? item.dislikes}'),
              ),
              if (canEdit)
                OutlinedButton.icon(
                  onPressed: () => context.push('/provider-portal'),
                  icon: const Icon(Icons.dashboard_customize_outlined),
                  label: const Text('Open Provider Portal'),
                )
              else if (!item.protected)
                OutlinedButton.icon(
                  onPressed: () => _claim(context, ref),
                  icon: const Icon(Icons.verified_user_outlined),
                  label: const Text('Claim ownership'),
                )
              else
                OutlinedButton.icon(
                  onPressed: () => _reportProtected(context),
                  icon: const Icon(Icons.report_gmailerrorred_outlined),
                  label: const Text('Report ownership fraud'),
                ),
            ],
          ),
          if (item.protected) ...[
            const SizedBox(height: 12),
            const Text(
              'Routine self-service claims are restricted while protection is active. Credible fraud reports still receive administrator review.',
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _claim(BuildContext context, WidgetRef ref) async {
    final role = TextEditingController();
    final company = TextEditingController();
    final domain = TextEditingController();
    final phone = TextEditingController();
    final reason = TextEditingController();
    final evidence = <String>[];
    String? error;
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Request verified ownership'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  const Text(
                    'Phone verification confirms possession only. Editing remains locked until an administrator approves your evidence.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: role,
                    decoration: const InputDecoration(
                      labelText: 'Your role or authority',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: company,
                    decoration: const InputDecoration(
                      labelText: 'Company or provider name',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: domain,
                    decoration: const InputDecoration(
                      labelText: 'Official domain',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: phone,
                    decoration: const InputDecoration(
                      labelText: 'Official support phone (E.164)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reason,
                    maxLines: 4,
                    maxLength: 1500,
                    decoration: const InputDecoration(
                      labelText: 'Evidence and relationship',
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (var index = 0; index < evidence.length; index++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: MediaUploadPlaceholder(
                        url: evidence[index],
                        kind: MediaKind.document,
                        label: 'Replace evidence ${index + 1}',
                        onUploaded: (url) =>
                            setState(() => evidence[index] = url),
                      ),
                    ),
                  if (evidence.length < 6)
                    MediaUploadPlaceholder(
                      url: null,
                      kind: MediaKind.document,
                      label: 'Upload authorization evidence',
                      onUploaded: (url) => setState(() => evidence.add(url)),
                    ),
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (reason.text.trim().length < 20) {
                        setState(
                          () => error = 'Explain your evidence in at least 20 characters.',
                        );
                        return;
                      }
                      setState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await ref
                            .read(billingRepositoryProvider)
                            .claimOwnership(
                              item.id,
                              claimantRole: role.text,
                              company: company.text,
                              domain: domain.text,
                              supportPhone: phone.text,
                              reason: reason.text,
                              evidenceUrls: evidence,
                            );
                        ref.invalidate(billingClaimsProvider(false));
                        if (dialogContext.mounted) Navigator.pop(dialogContext);
                      } on BillingUnavailable catch (failure) {
                        setState(() {
                          busy = false;
                          error = failure.message;
                        });
                      }
                    },
              child: Text(busy ? 'Submitting…' : 'Submit for admin review'),
            ),
          ],
        ),
      ),
    );
    role.dispose();
    company.dispose();
    domain.dispose();
    phone.dispose();
    reason.dispose();
  }

  void _reportProtected(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Exceptional ownership review'),
        content: const Text(
          'Protection does not create immunity from fraud investigation. Submit a factual report through Report inaccurate listing and administrators can suspend protection while investigating.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class ManageBillingSystemScreen extends ConsumerStatefulWidget {
  const ManageBillingSystemScreen({super.key, this.id});
  final String? id;

  @override
  ConsumerState<ManageBillingSystemScreen> createState() =>
      _ManageBillingSystemScreenState();
}

class _ManageBillingSystemScreenState
    extends ConsumerState<ManageBillingSystemScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _company = TextEditingController();
  final _providerName = TextEditingController();
  final _ownerPhone = TextEditingController();
  final _supportPhone = TextEditingController();
  final _whatsapp = TextEditingController();
  final _email = TextEditingController();
  final _hours = TextEditingController();
  final _website = TextEditingController();
  final _loginUrl = TextEditingController();
  final _referralUrl = TextEditingController();
  final _documentationUrl = TextEditingController();
  final _pricingUrl = TextEditingController();
  final _features = TextEditingController();
  final _platforms = TextEditingController();
  final _claimEvidence = TextEditingController();
  String _relationship = 'contributor';
  final List<String> _screenshots = [];
  List<BillingDirectoryMatch> _matches = const [];
  String _logoUrl = '';
  bool _initialized = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in [
      _name,
      _description,
      _company,
      _providerName,
      _ownerPhone,
      _supportPhone,
      _whatsapp,
      _email,
      _hours,
      _website,
      _loginUrl,
      _referralUrl,
      _documentationUrl,
      _pricingUrl,
      _features,
      _platforms,
      _claimEvidence,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _initialize(BillingSystem? item) {
    if (_initialized) return;
    _initialized = true;
    if (item == null) return;
    _name.text = item.name;
    _description.text = item.description;
    _company.text = item.company;
    _providerName.text = item.providerName;
    _ownerPhone.text = item.ownerPhone;
    _supportPhone.text = item.phone;
    _whatsapp.text = item.whatsapp;
    _email.text = item.email;
    _hours.text = item.hours;
    _website.text = item.website;
    _loginUrl.text = item.loginUrl;
    _referralUrl.text = item.referralUrl;
    _documentationUrl.text = item.documentationUrl;
    _pricingUrl.text = item.pricingUrl;
    _features.text = item.features.join(', ');
    _platforms.text = item.platforms.join(', ');
    _logoUrl = item.logoUrl;
    _screenshots
      ..clear()
      ..addAll(item.screenshotUrls);
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(sessionRoleProvider).asData?.value;
    if (role != 'isp' &&
        role != 'technician' &&
        role != 'both' &&
        role != 'admin') {
      return const Scaffold(
        body: Center(
          child: Text('A signed-in ISP or Technician account is required.'),
        ),
      );
    }
    if (widget.id != null) {
      final permission = ref.watch(billingPermissionProvider(widget.id!));
      if (permission.isLoading) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (permission.asData?.value.canEdit != true) {
        return Scaffold(
          appBar: AppBar(
            leading: const AppBackButton(fallback: '/billing-systems'),
          ),
          body: const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Editing requires an active provider invitation or an administrator-approved ownership claim. Using this billing system does not grant edit access.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        );
      }
    }
    final AsyncValue<BillingSystem?> existing = widget.id == null
        ? const AsyncData<BillingSystem?>(null)
        : ref
              .watch(billingSystemProvider(widget.id!))
              .whenData<BillingSystem?>((value) => value);
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/billing-systems'),
        title: Text(
          widget.id == null ? 'Add billing system' : 'Edit billing system',
        ),
      ),
      body: existing.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => _BillingError(
          onRetry: () => ref.invalidate(billingSystemProvider(widget.id!)),
        ),
        data: (item) {
          _initialize(item);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Form(
                key: _form,
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(24),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: MediaUploadAvatar(
                        url: _logoUrl,
                        kind: MediaKind.billingLogo,
                        size: 92,
                        fallbackIcon: Icons.receipt_long_rounded,
                        semanticLabel: 'Upload billing-system logo',
                        onUploaded: (url) => setState(() => _logoUrl = url),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Tap the image placeholder to upload or replace the logo.',
                    ),
                    const SizedBox(height: 20),
                    _field(_name, 'System name', required: true),
                    _field(
                      _providerName,
                      'Provider organization',
                      required: true,
                    ),
                    if (widget.id == null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : _findMatches,
                          icon: const Icon(Icons.manage_search_outlined),
                          label: const Text('Check existing directory'),
                        ),
                      ),
                    if (_matches.isNotEmpty)
                      SoftSurface(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Possible existing matches',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            for (final match in _matches)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  match.system != null
                                      ? Icons.receipt_long_outlined
                                      : Icons.domain_outlined,
                                ),
                                title: Text(
                                  match.system?.name ??
                                      match.provider?.displayName ??
                                      'Directory match',
                                ),
                                subtitle: Text(match.reason),
                                trailing: match.system == null
                                    ? null
                                    : TextButton(
                                        onPressed: () => context.go(
                                          '/billing-systems/${match.system!.id}',
                                        ),
                                        child: const Text('Use existing'),
                                      ),
                              ),
                          ],
                        ),
                      ),
                    _field(_description, 'Description', lines: 3),
                    _field(_company, 'Owner company'),
                    _field(_ownerPhone, 'Owner phone'),
                    _field(_supportPhone, 'Support phone'),
                    _field(_whatsapp, 'Support WhatsApp'),
                    _field(_email, 'Support email'),
                    _field(_hours, 'Support hours'),
                    _field(_website, 'Website URL'),
                    _field(_loginUrl, 'Billing portal URL'),
                    _field(_referralUrl, 'Referral URL'),
                    _field(_documentationUrl, 'Documentation URL'),
                    _field(_pricingUrl, 'Public pricing URL'),
                    _field(_features, 'Features (comma separated)'),
                    _field(_platforms, 'Platforms (comma separated)'),
                    const SizedBox(height: 4),
                    Text(
                      'Product screenshots',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    for (var index = 0; index < _screenshots.length; index++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: MediaUploadPlaceholder(
                          url: _screenshots[index],
                          kind: MediaKind.portfolio,
                          label: 'Replace screenshot ${index + 1}',
                          onUploaded: (url) =>
                              setState(() => _screenshots[index] = url),
                        ),
                      ),
                    if (_screenshots.length < 8)
                      MediaUploadPlaceholder(
                        url: null,
                        kind: MediaKind.portfolio,
                        label: 'Upload product screenshot',
                        onUploaded: (url) =>
                            setState(() => _screenshots.add(url)),
                      ),
                    if (widget.id == null) ...[
                      const SizedBox(height: 4),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: 'contributor',
                            label: Text('I use / contribute'),
                          ),
                          ButtonSegment(
                            value: 'owner',
                            label: Text('I represent it'),
                          ),
                        ],
                        selected: {_relationship},
                        onSelectionChanged: _busy
                            ? null
                            : (value) =>
                                  setState(() => _relationship = value.first),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _relationship == 'owner'
                            ? 'The listing is created without ownership. You will submit evidence for administrator approval next.'
                            : 'You are contributing directory information only. This grants no management rights.',
                      ),
                      if (widget.id == null && _relationship == 'owner')
                        _field(
                          _claimEvidence,
                          'Authority and ownership evidence',
                          required: true,
                          lines: 3,
                        ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _busy ? null : _save,
                      icon: _busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined),
                      label: Text(_busy ? 'Saving…' : 'Save billing system'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = false,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      enabled: !_busy,
      minLines: lines,
      maxLines: lines,
      validator: required
          ? (value) => value == null || value.trim().isEmpty
                ? '$label is required'
                : null
          : null,
      decoration: InputDecoration(labelText: label),
    ),
  );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = ref.read(billingRepositoryProvider);
      if (widget.id == null) {
        final created = await repository.create(
          name: _name.text,
          logoUrl: _logoUrl,
          description: _description.text,
          company: _company.text,
          ownerPhone: _ownerPhone.text,
          supportPhone: _supportPhone.text,
          whatsapp: _whatsapp.text,
          email: _email.text,
          hours: _hours.text,
          website: _website.text,
          loginUrl: _loginUrl.text,
          referralUrl: _referralUrl.text,
          providerName: _providerName.text,
          documentationUrl: _documentationUrl.text,
          pricingUrl: _pricingUrl.text,
          features: _splitTags(_features.text),
          platforms: _splitTags(_platforms.text),
          relationship: _relationship,
          screenshotUrls: _screenshots,
        );
        if (!mounted) return;
        if (_relationship == 'owner') {
          try {
            await repository.claimOwnership(
              created.id,
              claimantRole: 'Authorized provider representative',
              company: _company.text,
              domain: _website.text,
              supportPhone: _supportPhone.text,
              reason: _claimEvidence.text,
              evidenceUrls: const [],
            );
            ref.invalidate(billingClaimsProvider(false));
            if (!mounted) return;
            context.go('/billing-claims');
          } on BillingUnavailable catch (failure) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Listing created, but the ownership claim needs attention: ${failure.message}',
                ),
              ),
            );
            context.go('/billing-systems/${Uri.encodeComponent(created.id)}');
          }
        } else {
          context.go('/billing-systems/${Uri.encodeComponent(created.id)}');
        }
      } else {
        await repository.update(
          widget.id!,
          name: _name.text,
          logoUrl: _logoUrl,
          description: _description.text,
          company: _company.text,
          ownerPhone: _ownerPhone.text,
          supportPhone: _supportPhone.text,
          whatsapp: _whatsapp.text,
          email: _email.text,
          hours: _hours.text,
          website: _website.text,
          loginUrl: _loginUrl.text,
          referralUrl: _referralUrl.text,
          providerId:
              ref
                  .read(billingSystemProvider(widget.id!))
                  .asData
                  ?.value
                  .providerId ??
              '',
          providerName: _providerName.text,
          documentationUrl: _documentationUrl.text,
          pricingUrl: _pricingUrl.text,
          features: _splitTags(_features.text),
          platforms: _splitTags(_platforms.text),
          screenshotUrls: _screenshots,
        );
        ref.invalidate(billingSystemProvider(widget.id!));
        if (mounted) context.pop();
      }
    } on BillingUnavailable {
      if (mounted) {
        setState(() => _error = 'The billing system could not be saved.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _findMatches() async {
    if (_name.text.trim().isEmpty &&
        _providerName.text.trim().isEmpty &&
        _website.text.trim().isEmpty) {
      setState(
        () => _error = 'Enter a billing name, provider, or website to check the directory.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final matches = await ref
          .read(billingRepositoryProvider)
          .directoryMatches(
            name: _name.text,
            provider: _providerName.text,
            website: _website.text,
          );
      if (mounted) setState(() => _matches = matches);
    } on BillingUnavailable catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _BillingLogo extends StatelessWidget {
  const _BillingLogo({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    final uri = UrlAllowlist.parse(url);
    return Container(
      width: 72,
      height: 72,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: uri == null
          ? const Icon(Icons.receipt_long_rounded)
          : SecureMediaImage(
              url: uri.toString(),
              fit: BoxFit.cover,
              error: const Icon(Icons.receipt_long_rounded),
            ),
    );
  }
}

class _CopyContact extends StatelessWidget {
  const _CopyContact({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: SelectableText(value),
    trailing: IconButton(
      tooltip: 'Copy $label',
      icon: const Icon(Icons.copy_outlined),
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: value));
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$label copied.')));
        }
      },
    ),
  );
}

class _BillingError extends StatelessWidget {
  const _BillingError({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Billing information is temporarily unavailable.'),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Try again'),
        ),
      ],
    ),
  );
}

String _money(double amount, String currency) => NumberFormat.currency(
  symbol: '${currency.isEmpty ? 'KES' : currency} ',
  decimalDigits: 2,
).format(amount);

List<String> _splitTags(String value) => value
    .split(',')
    .map((item) => item.trim())
    .where((item) => item.isNotEmpty)
    .toSet()
    .toList(growable: false);
