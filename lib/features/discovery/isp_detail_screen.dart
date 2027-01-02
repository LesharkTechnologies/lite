import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/seo_meta.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/ispilo_share_sheet.dart';
import '../../widgets/media_viewer_sheet.dart';
import '../../widgets/entity_card.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import '../auth/widgets/guest_browse_overlay.dart';
import '../profile/providers.dart';
import '../media/widgets/secure_media_image.dart';
import '../showcase/widgets/showcase_feed_view.dart';
import '../social/widgets/author_social_posts_section.dart';
import '../social/widgets/reviews_section.dart';
import '../subscriptions/data/subscriptions_repository.dart';
import 'data/isp_card.dart';
import 'data/isp_details.dart';
import 'providers.dart';

class IspDetailScreen extends ConsumerStatefulWidget {
  const IspDetailScreen({super.key, required this.ispId, this.initialCard});

  final String ispId;
  final IspCard? initialCard;

  @override
  ConsumerState<IspDetailScreen> createState() => _IspDetailScreenState();
}

class _IspDetailScreenState extends ConsumerState<IspDetailScreen> {
  String? _selectedPackageId;
  int _packageFilter = 0; // 0: All, 1: Home, 2: Business

  @override
  Widget build(BuildContext context) {
    final profileResult = ref.watch(ispProfileProvider(widget.ispId));
    final packageResult = ref.watch(ispPackagesProvider(widget.ispId));
    final currentProfile = ref.watch(currentProfileProvider).asData?.value;
    final isOwner =
        currentProfile != null && currentProfile.userId == widget.ispId;

    final profile = profileResult.asData?.value;
    final cardData =
        profile?.toEntityCard() ?? widget.initialCard?.toEntityCard();
    final ispDisplayName = profile?.name ?? widget.initialCard?.name ?? '';
    if (ispDisplayName.isNotEmpty) {
      setPageSeoMeta(
        title: '$ispDisplayName — Internet Packages & Coverage | ISPilo',
        description:
            'Compare home & business internet packages, coverage counties, verified reviews, and request installation with $ispDisplayName on ISPilo.',
      );
    }
    final selectedPackages =
        packageResult.asData?.value
            .where((item) => item.id == _selectedPackageId)
            .toList(growable: false) ??
        const <IspPackage>[];
    final selectedPlanName = selectedPackages.isEmpty
        ? 'Internet plan'
        : selectedPackages.first.name;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 760;

    if (cardData == null && profileResult.hasError) {
      return Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('Provider'),
        ),
        body: SystemStateView(
          variant: SystemStateVariant.error,
          statusLabel: 'Unavailable',
          title: 'This provider isn’t available right now',
          body: 'Check your connection and try again.',
          primaryLabel: 'Try again',
          onPrimary: () => ref.invalidate(ispProfileProvider(widget.ispId)),
          secondaryLabel: 'Browse providers',
          onSecondary: () => context.go('/'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(
          profile?.name ?? widget.initialCard?.name ?? 'Provider profile',
        ),
        actions: [
          IconButton(
            tooltip: 'Share provider profile',
            icon: const Icon(Icons.share_outlined),
            onPressed: () {
              final url = (profile != null && profile.profileUrl.isNotEmpty)
                  ? profile.profileUrl
                  : 'https://ispilo.co.ke/isps/${widget.ispId}';
              final displayName =
                  profile?.name ??
                  widget.initialCard?.name ??
                  'ISPilo Provider';
              IspiloShareSheet.show(
                context,
                category: 'ISP Profile',
                title: displayName,
                subtitle: 'Compare fiber & Wi-Fi plans and request installation on ISPilo Kenya.',
                badge: 'Verified ISP',
                url: url,
              );
            },
          ),
          IconButton(
            tooltip: 'Explore providers',
            onPressed: () => context.go('/'),
            icon: const Icon(Icons.explore_outlined),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(ispProfileProvider(widget.ispId));
              ref.invalidate(ispPackagesProvider(widget.ispId));
              await Future.wait([
                ref.read(ispProfileProvider(widget.ispId).future),
                ref.read(ispPackagesProvider(widget.ispId).future),
              ]).then((_) {}, onError: (_, _) {});
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? AppSpacing.screenTablet : AppSpacing.screen,
                    AppSpacing.sm,
                    wide ? AppSpacing.screenTablet : AppSpacing.screen,
                    130,
                  ),
                  sliver: SliverList.list(
                    children: [
                      // ══════════════════════════════════════════════════════════
                      // CARD 1: Avatar & Basic Info Card
                      // ══════════════════════════════════════════════════════════
                      if (profile != null || cardData != null)
                        _ProviderIdentityCard(
                          profile: profile,
                          cardData: cardData,
                        )
                      else
                        const _ProfileHeroSkeleton(),
                      const SizedBox(height: AppSpacing.sm),
                      FollowFavoriteBar(
                        targetUserId: widget.ispId,
                        entityType: 'isp',
                        entityId: widget.ispId,
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      // ══════════════════════════════════════════════════════════
                      // CARD 2: Working Counties & Service Areas Card
                      // ══════════════════════════════════════════════════════════
                      if (profile != null) ...[
                        _ProviderCountiesCard(profile: profile),
                        const SizedBox(height: AppSpacing.lg),
                      ],

                      // ══════════════════════════════════════════════════════════
                      // CARD 3: Internet Plans & Pricing Card
                      // ══════════════════════════════════════════════════════════
                      _ProviderPlansCard(
                        ispId: widget.ispId,
                        ispShareUrl:
                            (profile != null && profile.profileUrl.isNotEmpty)
                            ? profile.profileUrl
                            : 'https://ispilo.co.ke/isps/${widget.ispId}',
                        packageResult: packageResult,
                        selectedPackageId: _selectedPackageId,
                        packageFilter: _packageFilter,
                        onFilterChanged: (f) =>
                            setState(() => _packageFilter = f),
                        onSelectPackage: (id) =>
                            setState(() => _selectedPackageId = id),
                        onRetry: () =>
                            ref.invalidate(ispPackagesProvider(widget.ispId)),
                      ),
                      const SizedBox(height: AppSpacing.xl),

                      // ══════════════════════════════════════════════════════════
                      // CARD 4: Work showcase and installations feed
                      // ══════════════════════════════════════════════════════════
                      ShowcaseFeedView(
                        userId: widget.ispId,
                        title: 'Work Showcase & Installations',
                        subtitle: 'Real photos, customer setups, and network projects',
                        canAddPost: isOwner,
                      ),
                      const SizedBox(height: AppSpacing.xl),

                      // ══════════════════════════════════════════════════════════
                      // CARD 4B: Social Feed Posts by this ISP
                      // ══════════════════════════════════════════════════════════
                      AuthorSocialPostsSection(
                        authorUserId: widget.ispId,
                        authorName:
                            profile?.name ??
                            widget.initialCard?.name ??
                            'Provider',
                      ),
                      const SizedBox(height: AppSpacing.xl),

                      // ══════════════════════════════════════════════════════════
                      // CARD 5: Customer Reviews
                      // ══════════════════════════════════════════════════════════
                      EntityReviewsSection(
                        entityType: 'isp',
                        entityId: widget.ispId,
                      ),
                      const SizedBox(height: AppSpacing.xl),

                      // ══════════════════════════════════════════════════════════
                      // CARD 6: Reassurance & Installation / Quote Request Card
                      // ══════════════════════════════════════════════════════════
                      _ProviderActionCard(
                        ispId: widget.ispId,
                        selectedPlanName: _selectedPackageId != null
                            ? selectedPlanName
                            : null,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.sm,
          AppSpacing.screen,
          AppSpacing.sm,
        ),
        child: Center(
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_selectedPackageId != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                      child: Text(
                        'Selected: $selectedPlanName',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: SizedBox(
                        height: AppSizes.primaryButton,
                        child: FilledButton.icon(
                          onPressed: () => context.push(
                            '/installations/new?isp_id=${Uri.encodeQueryComponent(widget.ispId)}',
                          ),
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _selectedPackageId == null
                                ? 'Request installation'
                                : 'Continue with selected plan',
                          ),
                        ),
                      ),
                    ),
                    if (_selectedPackageId != null) ...[
                      const SizedBox(width: AppSpacing.sm),
                      SizedBox(
                        height: AppSizes.primaryButton,
                        child: FilledButton.tonalIcon(
                          onPressed: () async {
                            try {
                              final repo = ref.read(
                                subscriptionsRepositoryProvider,
                              );
                              final resId = await repo.reservePackage(
                                _selectedPackageId!,
                              );
                              if (resId.isNotEmpty) {
                                await repo.subscribeReservation(resId);
                              }
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Plan subscribed! View in My Subscriptions.',
                                    ),
                                  ),
                                );
                                context.push('/my/subscriptions');
                              }
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Could not subscribe: $e'),
                                  ),
                                );
                              }
                            }
                          },
                          icon: const Icon(
                            Icons.subscriptions_outlined,
                            size: 18,
                          ),
                          label: const Text('Subscribe'),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CARD 1: Provider Identity & Basic Info Card
// ─────────────────────────────────────────────────────────────────────────────
class _ProviderIdentityCard extends ConsumerWidget {
  const _ProviderIdentityCard({required this.profile, required this.cardData});

  final IspProfile? profile;
  final EntityCardData? cardData;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = AppStatusColors.of(context);

    final name = profile?.name ?? cardData?.title ?? 'Internet Provider';
    final description =
        profile?.description ??
        (cardData != null && cardData!.meta.isNotEmpty
            ? cardData!.meta.first
            : '');
    final rating = profile?.rating ?? cardData?.rating?.score ?? 0;
    final reviewCount = profile?.reviewCount ?? cardData?.rating?.count ?? 0;
    final logoUrl = profile?.imageUrl ?? cardData?.imageUrl ?? '';
    final providerId = profile?.id ?? cardData?.id ?? '';
    final responseMinutes = profile?.averageResponseMinutes ?? 0;
    final techCount = profile?.techniciansAvailable ?? 0;
    final isVerified = profile?.verified ?? cardData?.verified ?? false;
    final careNumber = profile?.customerCareNumber ?? '';
    final speedAvg = profile?.speedAvgMbps ?? 0;
    final currentProfile = profile;
    final shareUrl =
        (currentProfile != null && currentProfile.profileUrl.isNotEmpty)
        ? currentProfile.profileUrl
        : 'https://ispilo.co.ke/isps/$providerId';

    return RaisedPanel(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Avatar Logo (protected fullscreen preview; non-owners cannot download/screenshot)
              GestureDetector(
                onTap: logoUrl.isNotEmpty
                    ? () => MediaViewer.showProfilePhoto(
                        context,
                        url: logoUrl,
                        displayName: name,
                        isOwner: false,
                      )
                    : null,
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: logoUrl.isNotEmpty
                      ? SecureMediaImage(
                          url: logoUrl,
                          width: 68,
                          height: 68,
                          fit: BoxFit.cover,
                          error: _avatarFallback(name, scheme),
                        )
                      : _avatarFallback(name, scheme),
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
                            name,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isVerified) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.verified_rounded,
                            size: 20,
                            color: scheme.primary,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.star_rounded,
                              size: 18,
                              color: status.warning,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              rating > 0 ? rating.toStringAsFixed(1) : 'New',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (reviewCount > 0) ...[
                              const SizedBox(width: 4),
                              Text(
                                '($reviewCount)',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (isVerified)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                            ),
                            child: Text(
                              'Verified ISP',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onPrimaryContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              OutlinedButton.icon(
                onPressed: providerId.isEmpty
                    ? () => context.push('/chats')
                    : () => context.push(
                        '/social/chat/${Uri.encodeComponent(providerId)}?name=${Uri.encodeQueryComponent(name)}',
                      ),
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                label: const Text('Message'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: shareUrl));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Copied public link: $shareUrl')),
                    );
                  }
                },
                icon: const Icon(Icons.link_rounded, size: 18),
                label: const Text('Copy public URL'),
              ),
              TextButton.icon(
                onPressed: providerId.isEmpty
                    ? null
                    : () => context.push(
                        '/support/report/fraud?target_user_id=${Uri.encodeQueryComponent(providerId)}',
                      ),
                icon: const Icon(Icons.flag_outlined, size: 18),
                label: const Text('Report'),
              ),
            ],
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              description,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              if ((profile?.jobsDone ?? 0) > 0)
                Chip(
                  avatar: Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                    color: status.success,
                  ),
                  label: Text('${profile!.jobsDone} completed installations'),
                  visualDensity: VisualDensity.compact,
                ),
              if (responseMinutes > 0)
                Chip(
                  avatar: const Icon(Icons.timer_outlined, size: 16),
                  label: Text('~$responseMinutes min response'),
                  visualDensity: VisualDensity.compact,
                ),
              if (techCount > 0)
                Chip(
                  avatar: const Icon(Icons.engineering_outlined, size: 16),
                  label: Text(
                    '$techCount tech${techCount > 1 ? "s" : ""} on standby',
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              if (speedAvg > 0)
                Chip(
                  avatar: const Icon(Icons.speed_rounded, size: 16),
                  label: Text(
                    '${speedAvg.toStringAsFixed(0)} Mbps avg speed'
                    '${(profile?.speedSampleCount ?? 0) > 0 ? ' (${profile!.speedSampleCount} tests)' : ''}',
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              if (careNumber.isNotEmpty)
                Chip(
                  avatar: const Icon(Icons.support_agent_rounded, size: 16),
                  label: Text('Care: ${_maskPhone(careNumber)}'),
                  visualDensity: VisualDensity.compact,
                ),
              ActionChip(
                avatar: Icon(
                  Icons.phone_in_talk_outlined,
                  size: 16,
                  color: scheme.primary,
                ),
                label: const Text('Request number'),
                onPressed: providerId.isEmpty
                    ? null
                    : () async {
                        if (!await requireSignedIn(
                          context,
                          ref,
                          next: '/providers/${Uri.encodeComponent(providerId)}',
                          reason:
                              'Sign in to request this ISP\'s contact number.',
                        )) {
                          return;
                        }
                        if (!context.mounted) return;
                        context.push(
                          '/social/chat/${Uri.encodeComponent(providerId)}?name=${Uri.encodeQueryComponent(name)}&request_contact=1',
                        );
                      },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 14,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '🔒 Phone number is masked for customer & provider security until quotation or request is accepted.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _maskPhone(String raw) {
    final clean = raw.trim();
    if (clean.length <= 4) return '•••• •••';
    return '${clean.substring(0, 3)} •••• ${clean.substring(clean.length - 2)}';
  }

  Widget _avatarFallback(String name, ColorScheme scheme) {
    return Center(
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : 'I',
        style: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.bold,
          color: scheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CARD 2: Working Counties & Service Areas Card
// ─────────────────────────────────────────────────────────────────────────────
class _ProviderCountiesCard extends StatelessWidget {
  const _ProviderCountiesCard({required this.profile});

  final IspProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final mainCounty = profile.county.trim();
    final allCounties = <String>{
      if (mainCounty.isNotEmpty) mainCounty,
      ...profile.coverageAreas,
    }.where((c) => c.trim().isNotEmpty).toList(growable: false)..sort();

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
              Icon(Icons.location_on_outlined, color: scheme.primary, size: 22),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Coverage & Service Counties',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'This provider deploys internet and verified technicians across these areas:',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Main County Badge
          if (mainCounty.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: scheme.primary.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.home_work_outlined,
                    size: 18,
                    color: scheme.onPrimaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Main Hub: $mainCounty County',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],

          // Coverage Counties Chips
          if (allCounties.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in allCounties)
                  if (c != mainCounty)
                    Chip(
                      avatar: const Icon(Icons.place_outlined, size: 14),
                      label: Text(c),
                      visualDensity: VisualDensity.compact,
                    ),
              ],
            ),
          ] else
            Text(
              'County coverage not specified yet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CARD 3: Internet Plans & Pricing Card
// ─────────────────────────────────────────────────────────────────────────────
class _ProviderPlansCard extends StatelessWidget {
  const _ProviderPlansCard({
    required this.ispId,
    required this.ispShareUrl,
    required this.packageResult,
    required this.selectedPackageId,
    required this.packageFilter,
    required this.onFilterChanged,
    required this.onSelectPackage,
    required this.onRetry,
  });

  final String ispId;
  final String ispShareUrl;
  final AsyncValue<List<IspPackage>> packageResult;
  final String? selectedPackageId;
  final int packageFilter;
  final ValueChanged<int> onFilterChanged;
  final ValueChanged<String> onSelectPackage;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return RaisedPanel(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.wifi_tethering_rounded,
                color: scheme.primary,
                size: 22,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Internet Plans & Pricing',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => context.push(
                  '/compare-plans?isp_id=${Uri.encodeQueryComponent(ispId)}'
                  '${selectedPackageId == null ? '' : '&package_id=${Uri.encodeQueryComponent(selectedPackageId!)}'}',
                ),
                icon: const Icon(Icons.compare_arrows_rounded, size: 18),
                label: const Text('Compare'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Select a plan to request immediate connection or survey:',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          packageResult.when(
            loading: () => const _PackageSkeletons(),
            error: (_, _) => _PackageLoadError(onRetry: onRetry),
            data: (allPackages) {
              final packages = allPackages
                  .where((p) => p.isActive)
                  .toList(growable: false);
              if (packages.isEmpty) return const _NoPackages();

              final homePlans = packages
                  .where((p) => p.isHomePackage)
                  .toList(growable: false);
              final businessPlans = packages
                  .where((p) => p.isBusinessPackage)
                  .toList(growable: false);

              String lowestPriceLabel(List<IspPackage> list) {
                final priced = list.where((p) => p.price > 0).toList();
                if (priced.isEmpty) return 'On request';
                priced.sort((a, b) => a.price.compareTo(b.price));
                return 'From KES ${priced.first.price.toStringAsFixed(0)}';
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── 1 Card Separated in 3 Parts: Packages Overview ─────────
                  Container(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                        color: scheme.outlineVariant,
                        width: 1.2,
                      ),
                    ),
                    child: IntrinsicHeight(
                      child: Row(
                        children: [
                          Expanded(
                            child: _PackagesOverviewCell(
                              label: 'All plans',
                              count: '${packages.length}',
                              sublabel: lowestPriceLabel(packages),
                              active: packageFilter == 0,
                              onTap: () => onFilterChanged(0),
                            ),
                          ),
                          VerticalDivider(
                            width: 1,
                            thickness: 1,
                            color: scheme.outlineVariant,
                          ),
                          Expanded(
                            child: _PackagesOverviewCell(
                              label: 'Home',
                              count: '${homePlans.length}',
                              sublabel: homePlans.isEmpty
                                  ? 'None'
                                  : lowestPriceLabel(homePlans),
                              active: packageFilter == 1,
                              onTap: () => onFilterChanged(1),
                            ),
                          ),
                          VerticalDivider(
                            width: 1,
                            thickness: 1,
                            color: scheme.outlineVariant,
                          ),
                          Expanded(
                            child: _PackagesOverviewCell(
                              label: 'Business',
                              count: '${businessPlans.length}',
                              sublabel: businessPlans.isEmpty
                                  ? 'None'
                                  : lowestPriceLabel(businessPlans),
                              active: packageFilter == 2,
                              onTap: () => onFilterChanged(2),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (homePlans.isNotEmpty && businessPlans.isNotEmpty) ...[
                    SegmentedButton<int>(
                      segments: [
                        ButtonSegment(
                          value: 0,
                          label: Text('All (${packages.length})'),
                        ),
                        ButtonSegment(
                          value: 1,
                          icon: const Icon(Icons.home_outlined),
                          label: Text('Home (${homePlans.length})'),
                        ),
                        ButtonSegment(
                          value: 2,
                          icon: const Icon(Icons.business_outlined),
                          label: Text('Business (${businessPlans.length})'),
                        ),
                      ],
                      selected: {packageFilter},
                      onSelectionChanged: (val) => onFilterChanged(val.first),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  if (packageFilter != 2) ...[
                    _PackageGroupHeader(
                      icon: Icons.home_outlined,
                      title: 'Home packages',
                      count: homePlans.length,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (homePlans.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Text(
                          'No home internet plans listed by this provider.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      _ExpandablePackageList(
                        packages: homePlans,
                        ispShareUrl: ispShareUrl,
                        selectedPackageId: selectedPackageId,
                        onSelectPackage: onSelectPackage,
                      ),
                  ],
                  if (packageFilter == 0 &&
                      homePlans.isNotEmpty &&
                      businessPlans.isNotEmpty)
                    const SizedBox(height: AppSpacing.lg),
                  if (packageFilter != 1) ...[
                    _PackageGroupHeader(
                      icon: Icons.business_outlined,
                      title: 'Business packages',
                      count: businessPlans.length,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (businessPlans.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: Text(
                          'No business internet plans listed by this provider.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      _ExpandablePackageList(
                        packages: businessPlans,
                        ispShareUrl: ispShareUrl,
                        selectedPackageId: selectedPackageId,
                        onSelectPackage: onSelectPackage,
                      ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ExpandablePackageList extends StatefulWidget {
  const _ExpandablePackageList({
    required this.packages,
    required this.ispShareUrl,
    required this.selectedPackageId,
    required this.onSelectPackage,
  });

  final List<IspPackage> packages;
  final String ispShareUrl;
  final String? selectedPackageId;
  final ValueChanged<String> onSelectPackage;

  @override
  State<_ExpandablePackageList> createState() => _ExpandablePackageListState();
}

class _ExpandablePackageListState extends State<_ExpandablePackageList> {
  static const int _initialCount = 2;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final total = widget.packages.length;
    final hasMore = total > _initialCount;
    final visible = _expanded || !hasMore
        ? widget.packages
        : widget.packages.take(_initialCount).toList(growable: false);
    final hiddenCount = total - _initialCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, package) in visible.indexed) ...[
          if (index > 0) const SizedBox(height: AppSpacing.sm),
          _PackageCard(
            package: package,
            ispShareUrl: widget.ispShareUrl,
            selected: widget.selectedPackageId == package.id,
            onTap: () => widget.onSelectPackage(package.id),
          ),
        ],
        if (hasMore) ...[
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _expanded = !_expanded),
              icon: Icon(
                _expanded
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
                size: 18,
              ),
              label: Text(
                _expanded
                    ? 'Show less'
                    : 'Read more ($hiddenCount more ${hiddenCount == 1 ? 'package' : 'packages'})',
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CARD 5: Reassurance & Installation / Quote Request Card
// ─────────────────────────────────────────────────────────────────────────────
class _ProviderActionCard extends StatelessWidget {
  const _ProviderActionCard({required this.ispId, this.selectedPlanName});

  final String ispId;
  final String? selectedPlanName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                color: scheme.primary,
                size: 22,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Ispilo Protected Installation',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          _benefitRow(
            Icons.workspace_premium_rounded,
            '1-Month Free Trial: Send requests and secure installations with zero upfront deposit.',
            theme,
            scheme,
          ),
          const SizedBox(height: 6),
          _benefitRow(
            Icons.handyman_outlined,
            'Verified Technicians: Handled by trained local field technicians.',
            theme,
            scheme,
          ),
          const SizedBox(height: 6),
          _benefitRow(
            Icons.support_agent_rounded,
            'Dedicated Support: Quick dispute resolution and ongoing network monitoring.',
            theme,
            scheme,
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => context.push(
                    '/installations/new?isp_id=${Uri.encodeQueryComponent(ispId)}',
                  ),
                  icon: const Icon(Icons.cable_rounded, size: 18),
                  label: Text(
                    selectedPlanName != null
                        ? 'Install $selectedPlanName'
                        : 'Request Installation',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _benefitRow(
    IconData icon,
    String text,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: scheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _PackagesOverviewCell extends StatelessWidget {
  const _PackagesOverviewCell({
    required this.label,
    required this.count,
    required this.sublabel,
    required this.active,
    required this.onTap,
  });

  final String label;
  final String count;
  final String sublabel;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        color: active ? scheme.primaryContainer.withValues(alpha: 0.45) : null,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: active ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              count,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
            Text(
              sublabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PackageGroupHeader extends StatelessWidget {
  const _PackageGroupHeader({
    required this.icon,
    required this.title,
    required this.count,
  });

  final IconData icon;
  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Icon(icon, size: 17, color: scheme.primary),
        const SizedBox(width: 6),
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(width: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Text(
            '$count',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({
    required this.package,
    required this.ispShareUrl,
    required this.selected,
    required this.onTap,
  });

  final IspPackage package;
  final String ispShareUrl;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final price = package.price > 0
        ? NumberFormat.currency(
            locale: 'en',
            symbol: 'KES ',
            decimalDigits: package.price.roundToDouble() == package.price
                ? 0
                : 2,
          ).format(package.price)
        : 'Price on request';
    final cycle = package.billingCycle.isEmpty
        ? 'billing cycle not listed'
        : package.billingCycle.replaceAll('_', ' ');

    return SharpBlock(
      onTap: onTap,
      radius: 10,
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.45)
          : scheme.surface,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: package.isBusinessPackage
                      ? scheme.tertiaryContainer
                      : scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Text(
                  package.isBusinessPackage ? 'Business' : 'Home',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: package.isBusinessPackage
                        ? scheme.onTertiaryContainer
                        : scheme.onPrimaryContainer,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  package.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Share package',
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  IspiloShareSheet.show(
                    context,
                    category: 'Internet Package',
                    title: package.name,
                    subtitle:
                        '$price · $cycle${package.capacityLabel.isNotEmpty ? ' · ${package.capacityLabel}' : ''}',
                    badge: package.isBusinessPackage ? 'Business' : 'Home',
                    url: ispShareUrl,
                  );
                },
                icon: Icon(
                  Icons.share_outlined,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (selected)
                Icon(Icons.check_circle_rounded, color: scheme.primary),
            ],
          ),
          if (package.category.isNotEmpty ||
              package.capacityLabel.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              [
                if (package.category.isNotEmpty) package.category,
                if (package.capacityLabel.isNotEmpty) package.capacityLabel,
              ].join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.speed_rounded, size: 19, color: scheme.primary),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      package.speed,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    price,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    cycle,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (package.description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              package.description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProfileHeroSkeleton extends StatelessWidget {
  const _ProfileHeroSkeleton();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      SkeletonBox(height: 180, radius: AppRadius.xl),
      SizedBox(height: AppSpacing.md),
      EntityCardSkeleton(),
    ],
  );
}

class _PackageSkeletons extends StatelessWidget {
  const _PackageSkeletons();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      SkeletonBox(height: 154, radius: AppRadius.lg),
      SizedBox(height: AppSpacing.md),
      SkeletonBox(height: 154, radius: AppRadius.lg),
    ],
  );
}

class _PackageLoadError extends StatelessWidget {
  const _PackageLoadError({required this.onRetry});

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
          Expanded(
            child: Text(
              'Plans are temporarily unavailable. Check your connection and retry.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          IconButton(
            onPressed: onRetry,
            tooltip: 'Retry loading plans',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
    );
  }
}

class _NoPackages extends StatelessWidget {
  const _NoPackages();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: const Text('No internet plans are listed here yet.'),
    );
  }
}
