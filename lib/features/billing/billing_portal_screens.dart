import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/soft_surface.dart';
import 'billing_repository.dart';
import '../media/media_repository.dart';

class ProviderPortalScreen extends ConsumerStatefulWidget {
  const ProviderPortalScreen({super.key});

  @override
  ConsumerState<ProviderPortalScreen> createState() =>
      _ProviderPortalScreenState();
}

class _ProviderPortalScreenState extends ConsumerState<ProviderPortalScreen> {
  int _section = 0;
  String? _providerID;

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(providerAccessProvider);
    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/billing-systems'),
        title: const Text('Provider Portal'),
        actions: [
          IconButton(
            tooltip: 'Directory',
            onPressed: () => context.push('/billing-systems'),
            icon: const Icon(Icons.travel_explore_outlined),
          ),
        ],
      ),
      body: access.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => _PortalState(
          icon: Icons.cloud_off_outlined,
          title: 'Provider access is unavailable',
          body: 'Check your connection and try again.',
          action: () => ref.invalidate(providerAccessProvider),
          actionLabel: 'Try again',
        ),
        data: (value) {
          if (!value.hasAccess) {
            return _NoProviderAccess(
              onExplore: () => context.push('/billing-systems'),
              onAccepted: () => ref.invalidate(providerAccessProvider),
            );
          }
          final providerID = _providerID ?? value.providers.first.providerId;
          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 920;
              final content = _portalContent(value, providerID);
              return Column(
                children: [
                  _ProviderSelector(
                    access: value,
                    selectedID: providerID,
                    onChanged: (id) => setState(() => _providerID = id),
                  ),
                  Expanded(
                    child: Row(
                      children: [
                        if (wide)
                          NavigationRail(
                            selectedIndex: _section,
                            onDestinationSelected: (value) =>
                                setState(() => _section = value),
                            labelType: NavigationRailLabelType.all,
                            destinations: const [
                              NavigationRailDestination(
                                icon: Icon(Icons.space_dashboard_outlined),
                                label: Text('Overview'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.inventory_2_outlined),
                                label: Text('Products'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.groups_outlined),
                                label: Text('Members'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.gavel_outlined),
                                label: Text('Claims'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.notifications_active_outlined),
                                label: Text('Notices'),
                              ),
                              NavigationRailDestination(
                                icon: Icon(Icons.domain_outlined),
                                label: Text('Provider'),
                              ),
                            ],
                          ),
                        Expanded(child: content),
                      ],
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
      bottomNavigationBar: MediaQuery.sizeOf(context).width >= 920
          ? null
          : NavigationBar(
              selectedIndex: _section,
              onDestinationSelected: (value) =>
                  setState(() => _section = value),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.space_dashboard_outlined),
                  label: 'Overview',
                ),
                NavigationDestination(
                  icon: Icon(Icons.inventory_2_outlined),
                  label: 'Products',
                ),
                NavigationDestination(
                  icon: Icon(Icons.groups_outlined),
                  label: 'Members',
                ),
                NavigationDestination(
                  icon: Icon(Icons.gavel_outlined),
                  label: 'Claims',
                ),
                NavigationDestination(
                  icon: Icon(Icons.notifications_active_outlined),
                  label: 'Notices',
                ),
                NavigationDestination(
                  icon: Icon(Icons.domain_outlined),
                  label: 'Provider',
                ),
              ],
            ),
    );
  }

  Widget _portalContent(ProviderAccess access, String providerID) {
    final selected = access.providers.firstWhere(
      (item) => item.providerId == providerID,
      orElse: () => access.providers.first,
    );
    final canManageProvider =
        selected.role == 'owner' || selected.role == 'admin';
    return switch (_section) {
      0 => _ProviderOverview(access: access, providerID: providerID),
      1 => _ProviderProducts(providerID: providerID),
      2 => _ProviderMembers(
        providerID: providerID,
        canManage: canManageProvider,
      ),
      3 => const BillingClaimsScreen(providerMode: true),
      4 => const _ProviderNotifications(),
      _ => _ProviderProfile(providerID: providerID, canEdit: canManageProvider),
    };
  }
}

class _ProviderSelector extends StatelessWidget {
  const _ProviderSelector({
    required this.access,
    required this.selectedID,
    required this.onChanged,
  });
  final ProviderAccess access;
  final String selectedID;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = access.providers.firstWhere(
      (item) => item.providerId == selectedID,
      orElse: () => access.providers.first,
    );
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 8, AppSpacing.lg, 8),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              child: const Icon(Icons.domain_outlined, size: 19),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    selected.providerName,
                    style: Theme.of(context).textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${selected.productCount} managed products � ${selected.role}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (access.providers.length > 1)
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: selected.providerId,
                  items: [
                    for (final item in access.providers)
                      DropdownMenuItem(
                        value: item.providerId,
                        child: Text(item.providerName),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) onChanged(value);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ProviderOverview extends ConsumerWidget {
  const _ProviderOverview({required this.access, required this.providerID});
  final ProviderAccess access;
  final String providerID;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final systems = ref.watch(providerSystemsProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(providerSystemsProvider.future),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.xl),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Theme.of(context).colorScheme.primaryContainer,
                  Theme.of(context).colorScheme.tertiaryContainer,
                ],
              ),
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.verified_user_rounded, size: 42),
                const SizedBox(height: 14),
                Text(
                  'Official listing workspace',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  '${access.providers.length} provider ${access.providers.length == 1 ? 'organization' : 'organizations'} connected to this account.',
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          systems.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => const SoftSurface(
              child: Text('Product analytics are temporarily unavailable.'),
            ),
            data: (items) {
              final scoped = items
                  .where((item) => item.providerId == providerID)
                  .toList();
              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  _Metric(
                    label: 'Products',
                    value: '${scoped.length}',
                    icon: Icons.inventory_2_outlined,
                  ),
                  _Metric(
                    label: 'ISP selections',
                    value:
                        '${scoped.fold<int>(0, (sum, item) => sum + item.adoptionCount)}',
                    icon: Icons.business_outlined,
                  ),
                  _Metric(
                    label: 'Likes',
                    value:
                        '${scoped.fold<int>(0, (sum, item) => sum + item.likes)}',
                    icon: Icons.thumb_up_alt_outlined,
                  ),
                  _Metric(
                    label: 'Reviews',
                    value:
                        '${scoped.fold<int>(0, (sum, item) => sum + item.reviews)}',
                    icon: Icons.rate_review_outlined,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          const SoftSurface(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.security_rounded),
              title: Text('Ownership and protection are separate'),
              subtitle: Text(
                'Verified Owner is awarded only by ISPiloLite administration. Optional protection restricts routine claims but never blocks credible fraud review.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProviderProducts extends ConsumerWidget {
  const _ProviderProducts({required this.providerID});
  final String providerID;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(providerSystemsProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => _PortalState(
          icon: Icons.cloud_off_outlined,
          title: 'Products unavailable',
          body: 'Try again shortly.',
          action: () => ref.invalidate(providerSystemsProvider),
          actionLabel: 'Retry',
        ),
        data: (items) {
          final scoped = items
              .where((item) => item.providerId == providerID)
              .toList();
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Text(
                'My Billing Systems',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Every edit is checked against your active membership on the server.',
              ),
              const SizedBox(height: AppSpacing.lg),
              if (scoped.isEmpty)
                const SoftSurface(
                  child: Text('No products are assigned to this provider yet.'),
                ),
              for (final item in scoped) ...[
                SoftSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          child: Text(
                            item.name.isEmpty
                                ? '?'
                                : item.name.substring(0, 1).toUpperCase(),
                          ),
                        ),
                        title: Text(item.name),
                        subtitle: Text(
                          '${item.adoptionCount} ISP selections · ${item.likes} likes',
                        ),
                        trailing: IconButton(
                          onPressed: () =>
                              context.push('/billing-systems/${item.id}/edit'),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        onTap: () =>
                            context.push('/billing-systems/${item.id}'),
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          Chip(
                            label: Text(
                              item.verified
                                  ? 'Verified Owner'
                                  : 'Ownership ${item.verificationStatus}',
                            ),
                          ),
                          Chip(
                            label: Text(
                              item.protected
                                  ? 'Protection active'
                                  : 'No active protection',
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => _protection(context, ref, item),
                            icon: const Icon(Icons.shield_outlined),
                            label: const Text('Protection'),
                          ),
                          TextButton.icon(
                            onPressed: () => _announcement(context, ref, item),
                            icon: const Icon(Icons.campaign_outlined),
                            label: const Text('Update'),
                          ),
                          TextButton.icon(
                            onPressed: () =>
                                _inviteProductMember(context, ref, item),
                            icon: const Icon(Icons.person_add_alt_1_outlined),
                            label: const Text('Product access'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          );
        },
      );

  Future<void> _protection(
    BuildContext context,
    WidgetRef ref,
    BillingSystem item,
  ) async {
    var term = '30d';
    String? error;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Anti-impersonation protection'),
          content: SizedBox(
            width: 450,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  item.verified
                      ? 'Create a paid protection order. Payment alone cannot activate protection; an administrator must approve it.'
                      : 'Verified ownership is required before protection can be requested.',
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: term,
                  decoration: const InputDecoration(labelText: 'Duration'),
                  items: const [
                    DropdownMenuItem(value: '30d', child: Text('30 days')),
                    DropdownMenuItem(value: '3mo', child: Text('3 months')),
                    DropdownMenuItem(value: '6mo', child: Text('6 months')),
                    DropdownMenuItem(value: '1yr', child: Text('1 year')),
                  ],
                  onChanged: (value) => term = value ?? term,
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: item.verified
                  ? () async {
                      try {
                        await ref
                            .read(billingRepositoryProvider)
                            .createProtectionOrder(item.id, term);
                        if (dialogContext.mounted) Navigator.pop(dialogContext);
                      } on BillingUnavailable catch (failure) {
                        setState(() => error = failure.message);
                      }
                    }
                  : null,
              child: const Text('Create payment order'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _announcement(
    BuildContext context,
    WidgetRef ref,
    BillingSystem item,
  ) async {
    final title = TextEditingController();
    final body = TextEditingController();
    String? error;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('Post update for ${item.name}'),
          content: SizedBox(
            width: 460,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'Update title'),
                ),
                TextField(
                  controller: body,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'What changed?'),
                ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await ref
                      .read(billingRepositoryProvider)
                      .createAnnouncement(
                        item.id,
                        title: title.text,
                        body: body.text,
                      );
                  ref.invalidate(billingAnnouncementsProvider(item.id));
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                } on BillingUnavailable catch (failure) {
                  setState(() => error = failure.message);
                }
              },
              child: const Text('Publish'),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    body.dispose();
  }

  Future<void> _inviteProductMember(
    BuildContext context,
    WidgetRef ref,
    BillingSystem item,
  ) async {
    final email = TextEditingController();
    var role = 'viewer';
    String? token;
    String? error;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('Grant access to ${item.name}'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'This grants access to this product only, not every provider product.',
                ),
                TextField(
                  controller: email,
                  keyboardType: TextInputType.text,
                  decoration: const InputDecoration(
                    labelText: 'Phone number or email',
                    hintText: 'e.g. 0712345678 or you@company.com',
                  ),
                ),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  items: const [
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                    DropdownMenuItem(value: 'editor', child: Text('Editor')),
                    DropdownMenuItem(value: 'viewer', child: Text('Viewer')),
                  ],
                  onChanged: (value) => role = value ?? role,
                ),
                if (token != null) SelectableText(token!),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
            if (token == null)
              FilledButton(
                onPressed: () async {
                  try {
                    final value = await ref
                        .read(billingRepositoryProvider)
                        .inviteProductMember(item.id, email.text, role);
                    setState(() => token = value);
                  } on BillingUnavailable catch (failure) {
                    setState(() => error = failure.message);
                  }
                },
                child: const Text('Create invitation'),
              ),
          ],
        ),
      ),
    );
    email.dispose();
  }
}

class _ProviderProfile extends ConsumerWidget {
  const _ProviderProfile({required this.providerID, required this.canEdit});
  final String providerID;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(providerProfileProvider(providerID))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) =>
              const Center(child: Text('Provider profile is unavailable.')),
          data: (profile) => ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Text(
                'Provider profile',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Official domain and support-contact changes send verified ownership back for review and suspend active protection.',
              ),
              const SizedBox(height: AppSpacing.lg),
              SoftSurface(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.domain_outlined),
                  title: Text(profile.displayName),
                  subtitle: Text(
                    profile.officialDomain.isEmpty
                        ? 'No official domain recorded'
                        : profile.officialDomain,
                  ),
                  trailing: FilledButton(
                    onPressed: canEdit
                        ? () => _edit(context, ref, profile)
                        : null,
                    child: const Text('Edit profile'),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Recent activity',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              ref
                  .watch(providerAuditActivityProvider(providerID))
                  .when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, _) => const SoftSurface(
                      child: Text('Audit activity is unavailable.'),
                    ),
                    data: (items) => items.isEmpty
                        ? const SoftSurface(
                            child: Text(
                              'No provider activity has been recorded yet.',
                            ),
                          )
                        : SoftSurface(
                            child: Column(
                              children: [
                                for (final item in items.take(8))
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(Icons.history_outlined),
                                    title: Text(
                                      item.action.replaceAll('.', ' · '),
                                    ),
                                    subtitle: Text(
                                      item.reason.isEmpty
                                          ? item.targetType
                                          : item.reason,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                  ),
            ],
          ),
        );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    BillingProviderProfile profile,
  ) async {
    final legal = TextEditingController(text: profile.legalName);
    final display = TextEditingController(text: profile.displayName);
    final domain = TextEditingController(text: profile.officialDomain);
    final phone = TextEditingController(text: profile.supportPhone);
    final email = TextEditingController(text: profile.supportEmail);
    final website = TextEditingController(text: profile.websiteUrl);
    final description = TextEditingController(text: profile.description);
    String visibility = profile.visibility;
    String? error;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Edit provider profile'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: legal,
                    decoration: const InputDecoration(labelText: 'Legal name'),
                  ),
                  TextField(
                    controller: display,
                    decoration: const InputDecoration(
                      labelText: 'Display name',
                    ),
                  ),
                  TextField(
                    controller: domain,
                    decoration: const InputDecoration(
                      labelText: 'Official domain',
                    ),
                  ),
                  TextField(
                    controller: phone,
                    decoration: const InputDecoration(
                      labelText: 'Support phone',
                    ),
                  ),
                  TextField(
                    controller: email,
                    decoration: const InputDecoration(
                      labelText: 'Support email',
                    ),
                  ),
                  TextField(
                    controller: website,
                    decoration: const InputDecoration(labelText: 'Website URL'),
                  ),
                  TextField(
                    controller: description,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: visibility,
                    decoration: const InputDecoration(
                      labelText: 'Directory visibility',
                    ),
                    items: const [
                      DropdownMenuItem(value: 'public', child: Text('Public')),
                      DropdownMenuItem(
                        value: 'unlisted',
                        child: Text('Unlisted'),
                      ),
                      DropdownMenuItem(
                        value: 'restricted',
                        child: Text('Restricted'),
                      ),
                    ],
                    onChanged: (value) => visibility = value ?? visibility,
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await ref
                      .read(billingRepositoryProvider)
                      .updateProviderProfile(
                        BillingProviderProfile.fromJson({
                          'id': profile.id,
                          'legal_name': legal.text,
                          'display_name': display.text,
                          'official_domain': domain.text,
                          'support_phone': phone.text,
                          'support_email': email.text,
                          'website_url': website.text,
                          'description': description.text,
                          'logo_url': profile.logoUrl,
                          'visibility': visibility,
                        }),
                      );
                  ref.invalidate(providerProfileProvider(profile.id));
                  ref.invalidate(providerSystemsProvider);
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                } on BillingUnavailable catch (failure) {
                  setState(() => error = failure.message);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    legal.dispose();
    display.dispose();
    domain.dispose();
    phone.dispose();
    email.dispose();
    website.dispose();
    description.dispose();
  }
}

class _ProviderMembers extends ConsumerWidget {
  const _ProviderMembers({required this.providerID, required this.canManage});
  final String providerID;
  final bool canManage;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(providerMembersProvider(providerID))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) =>
              const Center(child: Text('Members are unavailable.')),
          data: (members) => ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Members',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const Text(
                          'Manage authorised people and listing access.',
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: canManage
                        ? () => _invite(context, ref, providerID)
                        : null,
                    icon: const Icon(Icons.person_add_alt_1_outlined),
                    label: const Text('Invite'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              if (members.isEmpty)
                const SoftSurface(
                  child: Text(
                    'No members have been granted management access yet.',
                  ),
                ),
              for (final member in members)
                Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.person_outline),
                    ),
                    title: Text(
                      member.name.isEmpty ? member.email : member.name,
                    ),
                    subtitle: Text('${member.role} · ${member.status}'),
                    trailing: member.role == 'owner' || !canManage
                        ? const Icon(Icons.workspace_premium_rounded)
                        : IconButton(
                            tooltip: 'Remove member',
                            onPressed: () =>
                                _remove(context, ref, providerID, member),
                            icon: const Icon(Icons.person_remove_outlined),
                          ),
                  ),
                ),
            ],
          ),
        );
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    String providerId,
    ProviderMember member,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove provider member?'),
        content: Text(
          '${member.name.isEmpty ? member.email : member.name} will immediately lose management access. Their account and history are not deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove access'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(billingRepositoryProvider)
          .removeMember(providerId, member.userId);
      ref.invalidate(providerMembersProvider(providerId));
      ref.invalidate(providerAccessProvider);
    } on BillingUnavailable catch (failure) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.message)));
      }
    }
  }

  Future<void> _invite(
    BuildContext context,
    WidgetRef ref,
    String providerId,
  ) async {
    final email = TextEditingController();
    var role = 'viewer';
    String? token;
    String? error;
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Invite provider member'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: email,
                  keyboardType: TextInputType.text,
                  decoration: const InputDecoration(
                    labelText: 'Phone number or email',
                    hintText: 'e.g. 0712345678 or you@company.com',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: const [
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                    DropdownMenuItem(value: 'editor', child: Text('Editor')),
                    DropdownMenuItem(value: 'viewer', child: Text('Viewer')),
                  ],
                  onChanged: (value) => role = value ?? role,
                ),
                if (token != null) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Share this one-time invitation token through a trusted channel. It is shown only once:',
                  ),
                  SelectableText(token!),
                ],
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
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
            if (token == null)
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (email.text.trim().isEmpty) {
                          setState(
                            () => error = 'Enter the account email to invite.',
                          );
                          return;
                        }
                        setState(() {
                          busy = true;
                          error = null;
                        });
                        try {
                          final value = await ref
                              .read(billingRepositoryProvider)
                              .inviteMember(providerId, email.text, role);
                          ref.invalidate(providerMembersProvider(providerId));
                          setState(() => token = value);
                        } on BillingUnavailable catch (failure) {
                          setState(() => error = failure.message);
                        } finally {
                          if (dialogContext.mounted) {
                            setState(() => busy = false);
                          }
                        }
                      },
                child: Text(busy ? 'Creating…' : 'Create invitation'),
              ),
          ],
        ),
      ),
    );
    email.dispose();
  }
}

class BillingClaimsScreen extends ConsumerWidget {
  const BillingClaimsScreen({super.key, this.providerMode = false});
  final bool providerMode;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final claims = ref.watch(billingClaimsProvider(providerMode));
    final body = claims.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) =>
          const Center(child: Text('Claims are temporarily unavailable.')),
      data: (items) => ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text(
            providerMode ? 'Claims received' : 'My ownership claims',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            providerMode
                ? 'Approve voluntary transfer, dispute with evidence, or report abuse. No response automatically transfers ownership.'
                : 'Track administrator review, evidence requests, decisions and appeals.',
          ),
          const SizedBox(height: AppSpacing.lg),
          if (items.isEmpty)
            const SoftSurface(child: Text('No ownership cases here yet.')),
          for (final claim in items)
            Card(
              child: ListTile(
                leading: Icon(_claimIcon(claim.status)),
                title: Text(
                  claim.systemName.isEmpty
                      ? 'Billing ownership claim'
                      : claim.systemName,
                ),
                subtitle: Text(
                  '${claim.status.replaceAll('_', ' ')}\n${claim.reason}',
                ),
                isThreeLine: true,
                onTap: providerMode
                    ? () => _respond(context, ref, claim)
                    : null,
              ),
            ),
        ],
      ),
    );
    return providerMode
        ? body
        : Scaffold(
            appBar: AppBar(
              leading: const AppBackButton(),
              title: const Text('Ownership claims'),
            ),
            body: body,
          );
  }

  Future<void> _respond(
    BuildContext context,
    WidgetRef ref,
    BillingClaim claim,
  ) async {
    final reason = TextEditingController();
    final evidence = <String>[];
    String? error;
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(claim.systemName),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Claimant: ${claim.claimantName} (${claim.maskedPhone})',
                  ),
                  const SizedBox(height: 8),
                  Text(claim.reason),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reason,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Response and evidence summary',
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (var index = 0; index < evidence.length; index++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: MediaUploadPlaceholder(
                        url: evidence[index],
                        kind: MediaKind.document,
                        label: 'Replace attachment ${index + 1}',
                        onUploaded: (url) =>
                            setState(() => evidence[index] = url),
                      ),
                    ),
                  if (evidence.length < 4)
                    MediaUploadPlaceholder(
                      url: null,
                      kind: MediaKind.document,
                      label: 'Attach supporting evidence',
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
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (reason.text.trim().length < 20) {
                        setState(
                          () => error =
                              'Explain the dispute in at least 20 characters.',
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
                            .respondToClaim(
                              claim.id,
                              'dispute',
                              reason.text,
                              mediaUrls: evidence,
                            );
                        ref.invalidate(billingClaimsProvider(true));
                        if (dialogContext.mounted) Navigator.pop(dialogContext);
                      } on BillingUnavailable catch (failure) {
                        setState(() {
                          error = failure.message;
                          busy = false;
                        });
                      }
                    },
              child: const Text('Dispute'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await ref
                            .read(billingRepositoryProvider)
                            .respondToClaim(
                              claim.id,
                              'approve-transfer',
                              reason.text,
                              mediaUrls: evidence,
                            );
                        ref.invalidate(billingClaimsProvider(true));
                        if (dialogContext.mounted) Navigator.pop(dialogContext);
                      } on BillingUnavailable catch (failure) {
                        setState(() {
                          error = failure.message;
                          busy = false;
                        });
                      }
                    },
              child: const Text('Approve transfer'),
            ),
          ],
        ),
      ),
    );
    reason.dispose();
  }
}

class AdminBillingScreen extends ConsumerWidget {
  const AdminBillingScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => DefaultTabController(
    length: 3,
    child: Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(fallback: '/billing-systems'),
        title: const Text('Billing administration'),
        bottom: const TabBar(
          isScrollable: true,
          tabs: [
            Tab(text: 'Ownership Claims', icon: Icon(Icons.gavel_outlined)),
            Tab(text: 'Protections', icon: Icon(Icons.shield_outlined)),
            Tab(
              text: 'Delivery Operations',
              icon: Icon(Icons.mark_email_read_outlined),
            ),
          ],
        ),
      ),
      body: TabBarView(
        children: [
          ref
              .watch(adminBillingClaimsProvider)
              .when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => const Center(
                  child: Text('Admin claim queue is unavailable.'),
                ),
                data: (items) => ListView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  children: [
                    Text(
                      'Ownership Claim Queue',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Ownership decisions are evidence-based and free. Protection defaults to No protection and is decided separately.',
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    for (final claim in items)
                      Card(
                        child: ListTile(
                          leading: Icon(_claimIcon(claim.status)),
                          title: Text(claim.systemName),
                          subtitle: Text(
                            '${claim.claimantName} · ${claim.status.replaceAll('_', ' ')}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _decide(context, ref, claim),
                        ),
                      ),
                    const SizedBox(height: AppSpacing.xl),
                    const _ProtectionQueue(),
                  ],
                ),
              ),
          const _AdminProtectionsTab(),
          const _DeliveryOperationsTab(),
        ],
      ),
    ),
  );

  Future<void> _decide(
    BuildContext context,
    WidgetRef ref,
    BillingClaim claim,
  ) async {
    BillingClaim review = claim;
    try {
      review = await ref
          .read(billingRepositoryProvider)
          .claim(claim.id, admin: true);
    } on BillingUnavailable {
      // The queue summary remains usable if detailed case data is unavailable.
    }
    final reason = TextEditingController();
    final evidence = TextEditingController();
    var decision = 'more_evidence_required';
    var protection = 'none';
    var term = '30d';
    String? error;
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('Review ${review.systemName}'),
          content: SizedBox(
            width: 600,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Claimant: ${review.claimantName} ${review.maskedPhone}',
                  ),
                  const SizedBox(height: 8),
                  Text(review.reason),
                  if (review.evidence.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Submitted evidence',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    for (final item in review.evidence)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.attach_file_outlined),
                        title: Text(item.type),
                        subtitle: Text(item.summary),
                      ),
                  ],
                  if (review.responses.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Case timeline',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    for (final item in review.responses)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.history_outlined),
                        title: Text(item.type.replaceAll('_', ' ')),
                        subtitle: Text(item.reason),
                      ),
                  ],
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: decision,
                    decoration: const InputDecoration(
                      labelText: 'Ownership decision',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'approved',
                        child: Text('Approve verified ownership'),
                      ),
                      DropdownMenuItem(
                        value: 'rejected',
                        child: Text('Reject claim'),
                      ),
                      DropdownMenuItem(
                        value: 'more_evidence_required',
                        child: Text('Request more evidence'),
                      ),
                      DropdownMenuItem(
                        value: 'escalated',
                        child: Text('Escalate investigation'),
                      ),
                    ],
                    onChanged: (value) => decision = value ?? decision,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: evidence,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Evidence summary: domain, support and authorization checks',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: reason,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Final decision notes',
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: protection,
                    decoration: const InputDecoration(
                      labelText: 'Protection (defaults to none)',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'none',
                        child: Text('No protection — ownership decision only'),
                      ),
                      DropdownMenuItem(
                        value: 'admin',
                        child: Text('Admin granted — no payment required'),
                      ),
                    ],
                    onChanged: (value) =>
                        setState(() => protection = value ?? 'none'),
                  ),
                  if (protection != 'none') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: term,
                      decoration: const InputDecoration(labelText: 'Duration'),
                      items: const [
                        DropdownMenuItem(value: '30d', child: Text('30 days')),
                        DropdownMenuItem(value: '3mo', child: Text('3 months')),
                        DropdownMenuItem(value: '6mo', child: Text('6 months')),
                        DropdownMenuItem(value: '1yr', child: Text('1 year')),
                      ],
                      onChanged: (value) => term = value ?? term,
                    ),
                  ],
                  const SizedBox(height: 10),
                  const Text(
                    'Paid anti-impersonation protection is activated separately from a confirmed payment order in the protection queue below.',
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            OutlinedButton(
              onPressed: () async {
                try {
                  await ref
                      .read(billingRepositoryProvider)
                      .requestClaimEvidence(review.id, reason.text);
                  ref.invalidate(adminBillingClaimsProvider);
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                } on BillingUnavailable catch (failure) {
                  setState(() => error = failure.message);
                }
              },
              child: const Text('Request evidence'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await ref
                      .read(billingRepositoryProvider)
                      .decideClaim(
                        review,
                        decision: decision,
                        reason: reason.text,
                        evidenceSummary: evidence.text,
                        protectionSelection: protection,
                        termCode: protection == 'none' ? '' : term,
                      );
                  ref.invalidate(adminBillingClaimsProvider);
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                } on BillingUnavailable catch (failure) {
                  setState(() => error = failure.message);
                }
              },
              child: const Text('Record audited decision'),
            ),
          ],
        ),
      ),
    );
    reason.dispose();
    evidence.dispose();
  }
}

class _ProtectionQueue extends ConsumerWidget {
  const _ProtectionQueue();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(pendingProtectionOrdersProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Protection payments awaiting activation',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        const Text(
          'Only confirmed payments appear here. Activation still requires active verified ownership and a documented administrative reason.',
        ),
        const SizedBox(height: AppSpacing.md),
        orders.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => const SoftSurface(
            child: Text('Protection payments are temporarily unavailable.'),
          ),
          data: (items) {
            if (items.isEmpty) {
              return const SoftSurface(
                child: Text('No confirmed payment is waiting for activation.'),
              );
            }
            return Column(
              children: [
                for (final order in items)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.shield_outlined),
                      title: Text('${_termLabel(order.termCode)} protection'),
                      subtitle: Text(
                        '${order.currency} ${(order.amountMinor / 100).toStringAsFixed(2)} · ${order.paymentProvider.isEmpty ? 'payment' : order.paymentProvider} confirmed',
                      ),
                      trailing: FilledButton(
                        onPressed: () => _activate(context, ref, order),
                        child: const Text('Activate'),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _activate(
    BuildContext context,
    WidgetRef ref,
    BillingProtectionOrder order,
  ) async {
    final reason = TextEditingController();
    String? error;
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('Activate ${_termLabel(order.termCode)} protection'),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Order ${order.id}'),
                const SizedBox(height: 10),
                TextField(
                  controller: reason,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Activation reason (evidence and policy)',
                  ),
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
                          () => error = 'Record a substantive activation reason of at least 20 characters.',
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
                            .activatePaidProtection(order, reason: reason.text);
                        ref.invalidate(pendingProtectionOrdersProvider);
                        ref.invalidate(providerSystemsProvider);
                        if (dialogContext.mounted) Navigator.pop(dialogContext);
                      } on BillingUnavailable catch (failure) {
                        setState(() {
                          error = failure.message;
                          busy = false;
                        });
                      }
                    },
              child: Text(busy ? 'Activating…' : 'Activate protection'),
            ),
          ],
        ),
      ),
    );
    reason.dispose();
  }
}

String _termLabel(String term) => switch (term) {
  '30d' => '30-day',
  '3mo' => '3-month',
  '6mo' => '6-month',
  '1yr' => '1-year',
  _ => term,
};

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 190,
    child: SoftSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon),
          const SizedBox(height: 12),
          Text(value, style: Theme.of(context).textTheme.headlineMedium),
          Text(label),
        ],
      ),
    ),
  );
}

class _PortalState extends StatelessWidget {
  const _PortalState({
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    required this.actionLabel,
  });
  final IconData icon;
  final String title, body, actionLabel;
  final VoidCallback action;
  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: SoftSurface(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 52),
              const SizedBox(height: 16),
              Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center),
              const SizedBox(height: 18),
              FilledButton(onPressed: action, child: Text(actionLabel)),
            ],
          ),
        ),
      ),
    ),
  );
}

class _NoProviderAccess extends ConsumerWidget {
  const _NoProviderAccess({required this.onExplore, required this.onAccepted});
  final VoidCallback onExplore, onAccepted;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: SoftSurface(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.domain_verification_outlined, size: 54),
              const SizedBox(height: 16),
              Text(
                'Management access required',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'A directory contribution or phone verification does not unlock editing. Accept an authorized invitation or submit an ownership claim for administrator review.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton(
                    onPressed: onExplore,
                    child: const Text('Explore billing systems'),
                  ),
                  OutlinedButton(
                    onPressed: () => _accept(context, ref),
                    child: const Text('Accept invitation'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Future<void> _accept(BuildContext context, WidgetRef ref) async {
    final token = TextEditingController();
    String? error;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Accept provider invitation'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: token,
                  decoration: const InputDecoration(
                    labelText: 'Invitation token',
                  ),
                ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await ref
                      .read(billingRepositoryProvider)
                      .acceptInvitation(token.text);
                  onAccepted();
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                } on BillingUnavailable catch (failure) {
                  setState(() => error = failure.message);
                }
              },
              child: const Text('Accept'),
            ),
          ],
        ),
      ),
    );
    token.dispose();
  }
}

IconData _claimIcon(String status) => switch (status) {
  'transferred' || 'approved' => Icons.verified_rounded,
  'rejected' => Icons.cancel_outlined,
  'disputed' || 'appealed' => Icons.gavel_outlined,
  'more_evidence_required' => Icons.upload_file_outlined,
  _ => Icons.schedule_outlined,
};

class _ProviderNotifications extends ConsumerWidget {
  const _ProviderNotifications();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefsAsync = ref.watch(billingNotificationPreferencesProvider);
    return Scaffold(
      body: prefsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Failed to load notification preferences.'),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () =>
                    ref.invalidate(billingNotificationPreferencesProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (prefs) {
          final categories = [
            (
              'ownership_transfer',
              'Ownership & transfer notices',
              'Transfers, administrative handovers, and account reassignments',
              true,
            ),
            (
              'claim_decision',
              'Claim decisions & evidence',
              'Evidence requests, approvals, disputes, and final claim resolutions',
              true,
            ),
            (
              'fraud_investigation',
              'Security & fraud investigations',
              'Escalated fraud reports, identity flags, and high-priority investigations',
              true,
            ),
            (
              'dispute_notice',
              'Dispute & impersonation alerts',
              'Formal dispute filings and anti-impersonation challenges',
              true,
            ),
            (
              'protection_expiry',
              'Protection expiry & renewals',
              'Advance notices before listing protection terms expire',
              false,
            ),
            (
              'directory_updates',
              'Directory updates & reviews',
              'Product updates, rating changes, and customer reviews',
              false,
            ),
          ];

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Text(
                'Notification Preferences',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Configure which channels receive billing system directory alerts. Critical ownership and dispute notices remain mandatory for platform security.',
              ),
              const SizedBox(height: AppSpacing.lg),
              for (final cat in categories)
                _CategoryNoticeCard(
                  key: ValueKey(cat.$1),
                  categoryCode: cat.$1,
                  title: cat.$2,
                  description: cat.$3,
                  isMandatory: cat.$4,
                  prefs: prefs.where((p) => p.eventCategory == cat.$1).toList(),
                  onToggle: (pref, enabled) async {
                    if (pref.isMandatory && !enabled) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Mandatory security notifications cannot be disabled.',
                          ),
                        ),
                      );
                      return;
                    }
                    try {
                      final updated = pref.copyWith(enabled: enabled);
                      await ref
                          .read(billingRepositoryProvider)
                          .updateNotificationPreference(updated);
                      ref.invalidate(billingNotificationPreferencesProvider);
                    } on BillingUnavailable catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(e.message)));
                      }
                    }
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}

class _CategoryNoticeCard extends StatelessWidget {
  const _CategoryNoticeCard({
    super.key,
    required this.categoryCode,
    required this.title,
    required this.description,
    required this.isMandatory,
    required this.prefs,
    required this.onToggle,
  });

  final String categoryCode;
  final String title;
  final String description;
  final bool isMandatory;
  final List<BillingNotificationPreference> prefs;
  final void Function(BillingNotificationPreference pref, bool enabled)
  onToggle;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                if (isMandatory)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Mandatory notice',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              description,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const Divider(height: 24),
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                for (final ch in ['sms', 'email', 'in_app'])
                  _channelSwitch(context, ch),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _channelSwitch(BuildContext context, String channel) {
    final pref = prefs.firstWhere(
      (p) => p.channel == channel,
      orElse: () => BillingNotificationPreference.fromJson({
        'channel': channel,
        'event_category': categoryCode,
        'enabled': true,
        'is_mandatory': isMandatory,
      }),
    );

    final channelLabel = switch (channel) {
      'sms' => 'SMS',
      'email' => 'Email',
      _ => 'In-app alert',
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Switch.adaptive(
          value: isMandatory ? true : pref.enabled,
          onChanged: isMandatory ? null : (val) => onToggle(pref, val),
        ),
        const SizedBox(width: 4),
        Text(channelLabel, style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }
}

class _AdminProtectionsTab extends ConsumerWidget {
  const _AdminProtectionsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final protectionsAsync = ref.watch(
      adminBillingProtectionsProvider((systemId: '', status: '')),
    );

    return protectionsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) =>
          const Center(child: Text('Protection records are unavailable.')),
      data: (items) {
        if (items.isEmpty) {
          return const Center(
            child: Text('No protection records recorded yet.'),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(AppSpacing.lg),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final p = items[index];
            final isActive = p.status == 'active';
            return Card(
              margin: const EdgeInsets.only(bottom: AppSpacing.md),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          isActive ? Icons.shield : Icons.shield_outlined,
                          color: isActive
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.outline,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${_termLabel(p.termCode)} (${p.activationType})',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isActive
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            p.status.toUpperCase(),
                            style: TextStyle(
                              color: isActive
                                  ? Theme.of(context)
                                        .colorScheme
                                        .onPrimaryContainer
                                  : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (p.startsAt != null)
                      Text(
                        'Started: ${p.startsAt!.toLocal().toString().split('.')[0]}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if (p.expiresAt != null)
                      Text(
                        'Expires: ${p.expiresAt!.toLocal().toString().split('.')[0]}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    if (p.adminReason.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Reason: ${p.adminReason}',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(fontStyle: FontStyle.italic),
                      ),
                    ],
                    if (isActive) ...[
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          OutlinedButton(
                            onPressed: () =>
                                _changeStatus(context, ref, p, 'suspended'),
                            child: const Text('Suspend'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            onPressed: () =>
                                _changeStatus(context, ref, p, 'revoked'),
                            child: const Text('Revoke'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _changeStatus(
    BuildContext context,
    WidgetRef ref,
    BillingProtection p,
    String targetStatus,
  ) async {
    final reasonController = TextEditingController();
    String? error;
    var busy = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(
            '${targetStatus == 'suspended' ? 'Suspend' : 'Revoke'} protection',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Document the administrative reason for ${targetStatus}ing protection:',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Enter substantive reason (at least 20 characters)',
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      final reason = reasonController.text.trim();
                      if (reason.length < 20) {
                        setState(
                          () => error = 'Substantive reason must be at least 20 characters.',
                        );
                        return;
                      }
                      setState(() => busy = true);
                      try {
                        await ref
                            .read(billingRepositoryProvider)
                            .changeProtectionStatus(
                              p.id,
                              status: targetStatus,
                              reason: reason,
                            );
                        ref.invalidate(adminBillingProtectionsProvider);
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext);
                        }
                      } on BillingUnavailable catch (e) {
                        setState(() {
                          busy = false;
                          error = e.message;
                        });
                      }
                    },
              child: Text(busy ? 'Processing…' : 'Confirm'),
            ),
          ],
        ),
      ),
    );
    reasonController.dispose();
  }
}

class _DeliveryOperationsTab extends ConsumerWidget {
  const _DeliveryOperationsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metricsAsync = ref.watch(adminDeliveryMetricsProvider);
    final outboxAsync = ref.watch(
      adminDeliveryOutboxProvider((channel: '', status: '')),
    );

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(
          'Delivery Operations',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'Monitor real-time SMS, email, and in-app notification outbox delivery health and retry eligible failures.',
        ),
        const SizedBox(height: AppSpacing.lg),
        metricsAsync.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => const SizedBox.shrink(),
          data: (metrics) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  _Metric(
                    label: 'Pending queue',
                    value: '${metrics.pendingCount}',
                    icon: Icons.hourglass_top_outlined,
                  ),
                  _Metric(
                    label: 'Delivered',
                    value: '${metrics.deliveredCount}',
                    icon: Icons.check_circle_outlined,
                  ),
                  _Metric(
                    label: 'Failed attempts',
                    value: '${metrics.failedCount}',
                    icon: Icons.error_outline,
                  ),
                  _Metric(
                    label: 'Retried deliveries',
                    value: '${metrics.retryCount}',
                    icon: Icons.replay_outlined,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  for (final entry in metrics.byChannel.entries)
                    Chip(
                      avatar: Icon(
                        entry.key == 'sms'
                            ? Icons.sms_outlined
                            : entry.key == 'email'
                            ? Icons.email_outlined
                            : Icons.notifications_none,
                        size: 16,
                      ),
                      label: Text('${entry.key.toUpperCase()}: ${entry.value}'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Outbox Deliveries',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () {
                ref.invalidate(adminDeliveryMetricsProvider);
                ref.invalidate(adminDeliveryOutboxProvider);
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        outboxAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Text('Outbox log is temporarily unavailable.'),
          data: (items) {
            if (items.isEmpty) {
              return const Text('Outbox is empty.');
            }
            return Column(
              children: [
                for (final item in items)
                  Card(
                    margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: ListTile(
                      leading: Icon(
                        item.status == 'delivered'
                            ? Icons.check_circle_rounded
                            : item.status == 'failed'
                            ? Icons.cancel_outlined
                            : Icons.schedule_outlined,
                        color: item.status == 'delivered'
                            ? Theme.of(context).colorScheme.primary
                            : item.status == 'failed'
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.tertiary,
                      ),
                      title: Text(
                        item.title.isEmpty ? item.eventType : item.title,
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${item.channel.toUpperCase()} · ${item.status} · Attempts: ${item.attempts}',
                          ),
                          if (item.lastError.isNotEmpty)
                            Text(
                              item.lastError,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                      trailing:
                          (item.status == 'failed' ||
                              item.status == 'processing')
                          ? OutlinedButton.icon(
                              icon: const Icon(Icons.replay, size: 16),
                              label: const Text('Retry'),
                              onPressed: () async {
                                try {
                                  await ref
                                      .read(billingRepositoryProvider)
                                      .retryDelivery(item.id);
                                  ref.invalidate(adminDeliveryMetricsProvider);
                                  ref.invalidate(adminDeliveryOutboxProvider);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Delivery retry queued.'),
                                      ),
                                    );
                                  }
                                } on BillingUnavailable catch (e) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(e.message)),
                                    );
                                  }
                                }
                              },
                            )
                          : null,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
