import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/providers.dart';
import '../../theme/app_tokens.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/security/url_allowlist.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/ispilo_share_sheet.dart';
import '../../widgets/media_viewer_sheet.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import 'providers.dart';
import 'data/profile_repository.dart';
import 'widgets/profile_completion_widgets.dart';
import 'widgets/profile_edit_sheet.dart';
import '../media/media_repository.dart';
import '../media/widgets/secure_media_image.dart';
import '../isp/isp_coverage_sheet.dart';
import '../isp/data/isp_providers.dart';
import '../mall/mall_seller_studio_screen.dart';
import '../mall/providers.dart';
import '../showcase/widgets/showcase_feed_view.dart';
import '../social/providers.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, required this.onSettings});

  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(hasSessionProvider);
    final content = session.when(
      loading: () => const _ProfileLoading(),
      error: (_, _) => _GuestProfile(onSettings: onSettings),
      data: (hasSession) => hasSession
          ? _SignedInProfile(onSettings: onSettings)
          : _GuestProfile(onSettings: onSettings),
    );
    return Scaffold(
      body: SafeArea(
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          child: content,
        ),
      ),
    );
  }
}

class _GuestProfile extends StatelessWidget {
  const _GuestProfile({required this.onSettings});

  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return _ProfileFrame(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.lg,
          AppSpacing.screen,
          AppSpacing.xxl,
        ),
        children: [
          Text(
            'Your profile',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Sign in to save providers and manage your service details.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          RaisedPanel(
            color: scheme.surfaceContainerLow,
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BrandMark(size: 48),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Make it yours',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Saved providers and account details appear here after sign-in.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: () => context.push('/sign-in'),
                  child: const Text('Sign in'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const _ProfileGroupTitle('App preferences'),
          const SizedBox(height: AppSpacing.sm),
          RaisedPanel(
            padding: EdgeInsets.zero,
            child: TactileActionTile(
              icon: Icons.settings_outlined,
              title: 'Settings',
              subtitle: 'Theme, text size, security, and legal information',
              onTap: onSettings,
            ),
          ),
        ],
      ),
    );
  }
}

class _SignedInProfile extends ConsumerWidget {
  const _SignedInProfile({required this.onSettings});

  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final profile = ref.watch(currentProfileProvider);

    return profile.when(
      loading: () => const _ProfileLoading(),
      error: (_, _) => Center(
        child: SystemStateView(
          variant: SystemStateVariant.offline,
          statusLabel: 'Profile unavailable',
          title: 'We can’t load your profile right now',
          body: 'Check your connection and try again.',
          primaryLabel: 'Try again',
          onPrimary: () => ref.invalidate(currentProfileProvider),
          secondaryLabel: 'Sign in again',
          onSecondary: () => context.push('/sign-in'),
        ),
      ),
      data: (user) => _ProfileFrame(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.lg,
            AppSpacing.screen,
            AppSpacing.xxl,
          ),
          children: [
            Builder(
              builder: (context) {
                final narrow = MediaQuery.sizeOf(context).width < 380;
                final gap = narrow ? 6.0 : 8.0;
                final btnStyle = narrow
                    ? IconButton.styleFrom(
                        minimumSize: const Size(36, 36),
                        padding: EdgeInsets.zero,
                      )
                    : null;
                return Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your profile',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                (narrow
                                        ? theme.textTheme.titleLarge
                                        : theme.textTheme.headlineMedium)
                                    ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.4,
                                    ),
                          ),
                          if (user.username.trim().isNotEmpty)
                            Text(
                              '@${user.username.trim()}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      style: btnStyle,
                      tooltip: 'Smart Search',
                      onPressed: () => context.push('/search'),
                      icon: Icon(Icons.search_rounded, size: narrow ? 18 : 20),
                    ),
                    SizedBox(width: gap),
                    IconButton.filledTonal(
                      style: btnStyle,
                      tooltip: 'Share profile',
                      onPressed: () {
                        final role = user.role.toLowerCase();
                        final publicUrl = role == 'isp'
                            ? 'https://ispilo.co.ke/isps/${Uri.encodeComponent(user.userId)}'
                            : role == 'technician'
                            ? 'https://ispilo.co.ke/technicians/${Uri.encodeComponent(user.userId)}'
                            : 'https://ispilo.co.ke';
                        IspiloShareSheet.show(
                          context,
                          category: '${_roleLabel(user.role)} Profile',
                          title: user.name.trim().isEmpty
                              ? 'Ispilo member'
                              : user.name.trim(),
                          subtitle: [
                            if (user.county.trim().isNotEmpty)
                              user.county.trim(),
                            if (user.town.trim().isNotEmpty) user.town.trim(),
                            'Verified on ISPilo Kenya',
                          ].join(' · '),
                          badge: _roleLabel(user.role),
                          url: publicUrl,
                        );
                      },
                      icon: Icon(Icons.share_outlined, size: narrow ? 18 : 20),
                    ),
                    SizedBox(width: gap),
                    IconButton.filledTonal(
                      style: btnStyle,
                      tooltip: 'Settings',
                      onPressed: onSettings,
                      icon: Icon(
                        Icons.settings_outlined,
                        size: narrow ? 18 : 20,
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpacing.md),
            RaisedPanel(
              color: scheme.surfaceContainerLow,
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MediaUploadAvatar(
                            url: user.avatarUrl,
                            kind: user.role.toLowerCase() == 'isp'
                                ? MediaKind.ispLogo
                                : MediaKind.profile,
                            fallbackIcon: user.role.toLowerCase() == 'isp'
                                ? Icons.business_outlined
                                : Icons.person_outline_rounded,
                            semanticLabel: user.role.toLowerCase() == 'isp'
                                ? 'Upload ISP logo'
                                : 'Upload profile picture',
                            onUploaded: (url) async {
                              try {
                                await ref
                                    .read(profileRepositoryProvider)
                                    .updateAvatar(url, role: user.role);
                                ref.invalidate(currentProfileProvider);
                                ref.invalidate(profileCompletionProvider);
                              } on Object {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'The image uploaded, but the profile could not be updated.',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                          if (user.avatarUrl.trim().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                              ),
                              onPressed: () => MediaViewer.showProfilePhoto(
                                context,
                                url: user.avatarUrl,
                                displayName: user.name,
                                isOwner: true,
                              ),
                              icon: const Icon(
                                Icons.visibility_outlined,
                                size: 15,
                              ),
                              label: const Text(
                                'View',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (user.name.isEmpty ||
                                      user.name.toLowerCase() == 'null')
                                  ? 'Ispilo member'
                                  : user.name,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurface,
                                letterSpacing: -0.2,
                              ),
                            ),
                            if (user.county.trim().isNotEmpty ||
                                user.town.trim().isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  Icon(
                                    Icons.location_on_outlined,
                                    size: 14,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      [
                                        if (user.town.trim().isNotEmpty)
                                          user.town.trim(),
                                        if (user.county.trim().isNotEmpty)
                                          user.county.trim(),
                                      ].join(', '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.primaryContainer.withValues(
                                      alpha: 0.65,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.pill,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        switch (user.role.toLowerCase()) {
                                          'isp' => Icons.router_outlined,
                                          'technician' =>
                                            Icons.handyman_outlined,
                                          'admin' => Icons.shield_outlined,
                                          _ => Icons.person_outline_rounded,
                                        },
                                        size: 14,
                                        color: scheme.onPrimaryContainer,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        _roleLabel(user.role),
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: scheme.onPrimaryContainer,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (user.identityStatus.toLowerCase() ==
                                    'approved')
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: scheme.secondaryContainer,
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.pill,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.verified_rounded,
                                          size: 14,
                                          color: scheme.primary,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Verified',
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    scheme.onSecondaryContainer,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Divider(
                    height: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => ProfileEditSheet.show(context, user),
                          icon: const Icon(Icons.edit_outlined, size: 17),
                          label: Text(ref.strings.editProfile),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () => context.push('/referrals'),
                          icon: const Icon(
                            Icons.card_giftcard_rounded,
                            size: 17,
                          ),
                          label: Text(ref.strings.isSw ? 'Zawadi' : 'Rewards'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (user.role.toLowerCase() == 'technician' ||
                user.role.toLowerCase() == 'isp') ...[
              const SizedBox(height: AppSpacing.md),
              DynamicProfileCompletionCard(role: user.role),
            ],
            if (user.role.toLowerCase() == 'isp') ...[
              const SizedBox(height: AppSpacing.md),
              _IspWorkspaceProfileCard(user: user),
            ],
            if (user.role.toLowerCase() == 'technician') ...[
              const SizedBox(height: AppSpacing.md),
              RaisedPanel(
                color: scheme.surfaceContainerLow,
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: Icon(
                        Icons.handyman_rounded,
                        color: scheme.onPrimaryContainer,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Technician Workspace',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Available jobs, work orders, earnings & skills',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton.tonal(
                      onPressed: () => context.push('/technician'),
                      child: const Text('Open'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            const _ProfileGroupTitle('Account details'),
            const SizedBox(height: AppSpacing.sm),
            RaisedPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Contact & bio',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => ProfileEditSheet.show(context, user),
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: const Text('Edit'),
                      ),
                    ],
                  ),
                  if (user.username.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _DetailLine(
                      icon: Icons.alternate_email_rounded,
                      value: user.username,
                    ),
                  ],
                  if (user.phone.isNotEmpty || user.maskedPhone.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _DetailLine(
                      icon: Icons.phone_outlined,
                      value: user.phone.isNotEmpty
                          ? user.phone
                          : user.maskedPhone,
                    ),
                  ],
                  if (user.customerCareNumber.isNotEmpty &&
                      user.customerCareNumber != user.phone) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _DetailLine(
                      icon: Icons.support_agent_rounded,
                      value: 'Customer care: ${user.customerCareNumber}',
                    ),
                  ],
                  if (user.email.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _DetailLine(
                      icon: Icons.mail_outline_rounded,
                      value: _maskEmail(user.email),
                    ),
                  ],
                  if (user.county.isNotEmpty || user.town.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _DetailLine(
                      icon: Icons.location_on_outlined,
                      value: user.county.isNotEmpty && user.town.isNotEmpty
                          ? '${user.county}, ${user.town}'
                          : (user.county.isNotEmpty ? user.county : user.town),
                    ),
                  ],
                  if (user.description.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _DetailLine(
                      icon: Icons.notes_rounded,
                      value: user.description,
                    ),
                  ],
                  if (user.rating > 0) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _DetailLine(
                      icon: Icons.star_rounded,
                      value:
                          '${user.rating.toStringAsFixed(1)} rating (${user.reviewCount} reviews)',
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            const _ProfileGroupTitle('Role & verification'),
            const SizedBox(height: AppSpacing.sm),
            RaisedPanel(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  TactileActionTile(
                    icon: Icons.swap_horiz_rounded,
                    title: 'Switch account type',
                    subtitle: 'Current: ${_roleLabel(user.role)}',
                    onTap: () => _showAccountTypeDialog(
                      context,
                      ref,
                      user.role,
                      user.name,
                    ),
                  ),
                  Divider(height: 1, color: scheme.outlineVariant),
                  TactileActionTile(
                    icon: Icons.badge_outlined,
                    title: 'Identity document',
                    subtitle: 'Upload or replace verification images',
                    onTap: () => context.push('/profile/identity'),
                  ),
                  if (!(ref.watch(mallMyAccountProvider).asData?.value.isSeller ??
                      false)) ...[
                    Divider(height: 1, color: scheme.outlineVariant),
                    TactileActionTile(
                      icon: Icons.add_business_outlined,
                      title: 'Register Shop',
                      subtitle:
                          'Become an ISPilo Mall seller (14-week free trial)',
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                const MallSellerStudioScreen(initialTab: 1),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            if (user.role.toLowerCase() == 'technician' ||
                user.role.toLowerCase() == 'isp') ...[
              const SizedBox(height: AppSpacing.xl),
              ShowcaseFeedView(
                userId: user.userId,
                title: 'My Work Showcase',
                subtitle: 'Add photos of your installations and projects to attract more clients',
                canAddPost: true,
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            const _ProfileGroupTitle('Activity & network'),
            const SizedBox(height: AppSpacing.sm),
            RaisedPanel(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  TactileActionTile(
                    icon: Icons.forum_outlined,
                    title: 'Messages',
                    subtitle: 'Open your conversations',
                    onTap: () => context.push('/chats'),
                  ),
                  Divider(height: 1, color: scheme.outlineVariant),
                  TactileActionTile(
                    icon: Icons.bookmark_outline_rounded,
                    title: 'Saved, Network & Referrals',
                    subtitle: 'Favorites, followers, and referral rewards',
                    onTap: () => context.push('/saved'),
                  ),
                  Divider(height: 1, color: scheme.outlineVariant),
                  TactileActionTile(
                    icon: Icons.share_outlined,
                    title: 'Copy Public Profile Link',
                    subtitle: 'Share your public Ispilo profile',
                    trailing: Icon(
                      Icons.copy_rounded,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                    onTap: () async {
                      try {
                        final url = await ref
                            .read(socialRepositoryProvider)
                            .myPublicProfileUrl();
                        if (url.isNotEmpty) {
                          await Clipboard.setData(ClipboardData(text: url));
                        }
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                url.isNotEmpty
                                    ? 'Copied public profile link: $url'
                                    : 'Public profile link unavailable.',
                              ),
                            ),
                          );
                        }
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Could not fetch public profile link. Please try again.',
                              ),
                            ),
                          );
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            const _ProfileGroupTitle('Support'),
            const SizedBox(height: AppSpacing.sm),
            RaisedPanel(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  TactileActionTile(
                    icon: Icons.support_agent_rounded,
                    title: 'Customer Support (Live Chat)',
                    subtitle: 'Chat directly with an Ispilo Agent',
                    onTap: () => context.push('/support/chat'),
                  ),
                  Divider(height: 1, color: scheme.outlineVariant),
                  TactileActionTile(
                    icon: Icons.verified_user_outlined,
                    title: 'Warranty, Flags & Matches',
                    subtitle: 'Track claims, flags, and smart matches',
                    onTap: () => context.push('/support/issues'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            const _ProfileGroupTitle('Services & app'),
            const SizedBox(height: AppSpacing.sm),
            RaisedPanel(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  TactileActionTile(
                    icon: Icons.subscriptions_outlined,
                    title: 'My Subscriptions',
                    subtitle: 'Active internet plans and auto-renew',
                    onTap: () => context.push('/my/subscriptions'),
                  ),
                  Divider(height: 1, color: scheme.outlineVariant),
                  TactileActionTile(
                    icon: Icons.speed_rounded,
                    title: 'Speed Tests & Benchmarks',
                    subtitle: 'Log speed tests and compare ISPs',
                    onTap: () => context.push('/speed-test'),
                  ),
                  Divider(height: 1, color: scheme.outlineVariant),
                  TactileActionTile(
                    icon: Icons.settings_outlined,
                    title: 'Settings',
                    subtitle: 'Appearance, security, legal, and storage',
                    onTap: onSettings,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAccountTypeDialog(
    BuildContext context,
    WidgetRef ref,
    String currentRole,
    String currentName,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final selectedRole = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Switch account type',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Choose how you want to use Ispilo. You can switch back at any time.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                _AccountTypeOption(
                  role: 'customer',
                  title: 'Customer',
                  subtitle: 'Order internet installation & browse providers',
                  icon: Icons.home_rounded,
                  selected: currentRole.toLowerCase() == 'customer',
                  onTap: () => Navigator.of(context).pop('customer'),
                ),
                const SizedBox(height: 8),
                _AccountTypeOption(
                  role: 'technician',
                  title: 'Field Technician',
                  subtitle: 'Accept jobs, complete installs & receive payouts',
                  icon: Icons.handyman_rounded,
                  selected: currentRole.toLowerCase() == 'technician',
                  onTap: () => Navigator.of(context).pop('technician'),
                ),
                const SizedBox(height: 8),
                _AccountTypeOption(
                  role: 'isp',
                  title: 'Internet Service Provider',
                  subtitle: 'List packages, manage fleet & service areas',
                  icon: Icons.business_rounded,
                  selected: currentRole.toLowerCase() == 'isp',
                  onTap: () => Navigator.of(context).pop('isp'),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selectedRole == null || selectedRole == currentRole.toLowerCase()) {
      return;
    }

    // Role upgrades to Technician or ISP require credentials and full profile completion
    if (selectedRole == 'technician' || selectedRole == 'isp') {
      if (!context.mounted) return;
      final completed = await UpgradeRoleSheet.show(
        context,
        targetRole: selectedRole,
        initialName: currentName,
      );
      if (completed == true && context.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Account successfully upgraded to ${_roleLabel(selectedRole)}.',
            ),
          ),
        );
        if (selectedRole == 'technician') {
          context.push('/technician');
        }
      }
      return;
    }

    try {
      await ref.read(authRepositoryProvider).switchAccountType(selectedRole);
      ref.invalidate(currentProfileProvider);
      ref.invalidate(profileCompletionProvider);
      ref.invalidate(hasSessionProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Account switched to ${_roleLabel(selectedRole)}.'),
        ),
      );
      if (selectedRole == 'technician' && context.mounted) {
        context.push('/technician');
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Failed to switch account type. Please try again.'),
        ),
      );
    }
  }

  String _roleLabel(String role) => switch (role.toLowerCase()) {
    'isp' => 'Internet provider',
    'technician' => 'Technician',
    'admin' => 'Ispilo team',
    _ => 'Customer',
  };

  String _maskEmail(String email) {
    final separator = email.indexOf('@');
    if (separator < 1) return 'Email on file';
    final name = email.substring(0, separator);
    final domain = email.substring(separator + 1);
    final visible = name.length == 1 ? name : name.substring(0, 1);
    return '$visible•••@$domain';
  }
}

class _ProfileGroupTitle extends StatelessWidget {
  const _ProfileGroupTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Text(
        label,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Icon(icon, size: 16, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(value, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    );
  }
}

class _ProfileLoading extends StatelessWidget {
  const _ProfileLoading();

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 600),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              SkeletonBox(width: 80, height: 80, radius: AppRadius.pill),
              SizedBox(height: AppSpacing.lg),
              SkeletonBox(width: 220, height: 24),
              SizedBox(height: AppSpacing.sm),
              SkeletonBox(width: 290, height: 16),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ProfileFrame extends StatelessWidget {
  const _ProfileFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: Material(color: Colors.transparent, child: child),
    ),
  );
}

class _AccountTypeOption extends StatelessWidget {
  const _AccountTypeOption({
    required this.role,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String role;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primaryContainer.withValues(alpha: 0.5)
              : scheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: selected
                    ? scheme.primary
                    : scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
                size: 22,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}

class _IspWorkspaceProfileCard extends ConsumerWidget {
  const _IspWorkspaceProfileCard({required this.user});

  final CurrentProfile user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final workingCounties = user.coverageAreas.isNotEmpty
        ? user.coverageAreas
        : (user.county.isNotEmpty ? [user.county] : <String>[]);

    return RaisedPanel(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.primaryContainer,
                  border: Border.all(
                    color: scheme.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: UrlAllowlist.parse(user.avatarUrl) == null
                    ? Icon(
                        Icons.business_rounded,
                        color: scheme.primary,
                        size: 24,
                      )
                    : SecureMediaImage(
                        url: UrlAllowlist.parse(user.avatarUrl)!.toString(),
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        error: Icon(
                          Icons.business_rounded,
                          color: scheme.primary,
                          size: 24,
                        ),
                      ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ISP Workspace & Coverage',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Main base & serviceable territory',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () {
                  IspCoverageSheet.show(
                    context,
                    initialMainCounty: user.county,
                    initialSubCounty: user.town,
                    initialWorkingCounties: workingCounties,
                    onSaved: () {
                      ref.invalidate(currentProfileProvider);
                      ref.invalidate(myIspProfileProvider);
                    },
                  );
                },
                icon: const Icon(Icons.edit_location_alt_rounded, size: 16),
                label: const Text('Edit'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.md),

          // Main County & Sub-county
          Row(
            children: [
              Expanded(
                child: _WorkspaceDetailPill(
                  label: 'MAIN WORKING COUNTY',
                  value:
                      user.county.isNotEmpty &&
                          user.county.toLowerCase() != 'null'
                      ? user.county
                      : 'Not specified',
                  icon: Icons.location_on_rounded,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _WorkspaceDetailPill(
                  label: 'PRIMARY BASE / TOWN',
                  value:
                      user.town.isNotEmpty && user.town.toLowerCase() != 'null'
                      ? user.town
                      : 'Not specified',
                  icon: Icons.apartment_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Coverage Counties list
          Text(
            'Coverage Areas (${workingCounties.length} counties served)',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (workingCounties.isEmpty)
            Text(
              'No working counties added yet. Tap "Edit" to specify your network coverage.',
              style: TextStyle(
                color: scheme.error,
                fontSize: 13,
                fontStyle: FontStyle.italic,
              ),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in workingCounties)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    avatar: c == user.county
                        ? Icon(
                            Icons.star_rounded,
                            size: 14,
                            color: scheme.primary,
                          )
                        : null,
                    label: Text(
                      c == user.county ? '$c (Main)' : c,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: c == user.county
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                    backgroundColor: c == user.county
                        ? scheme.primaryContainer.withValues(alpha: 0.6)
                        : scheme.surfaceContainerHighest,
                  ),
              ],
            ),
          const SizedBox(height: AppSpacing.md),

          // Action Row: "View Customer View" & "Open Workspace"
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              OutlinedButton.icon(
                onPressed: () {
                  final targetId = user.userId.isNotEmpty ? user.userId : '';
                  if (targetId.isNotEmpty) {
                    context.push('/providers/${Uri.encodeComponent(targetId)}');
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('ISP profile identifier unavailable'),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: const Text('View Customer Portal View'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => context.go('/isp'),
                icon: const Icon(Icons.dashboard_customize_rounded, size: 18),
                label: const Text('Open ISP Workspace'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WorkspaceDetailPill extends StatelessWidget {
  const _WorkspaceDetailPill({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Icon(icon, size: 14, color: scheme.onSurfaceVariant),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
