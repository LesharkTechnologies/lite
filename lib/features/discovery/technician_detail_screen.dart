import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/seo_meta.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/ispilo_share_sheet.dart';
import '../../widgets/media_viewer_sheet.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import '../auth/widgets/guest_browse_overlay.dart';
import '../profile/providers.dart';
import '../media/widgets/secure_media_image.dart';
import '../showcase/widgets/showcase_feed_view.dart';
import '../social/widgets/author_social_posts_section.dart';
import '../social/widgets/reviews_section.dart';
import 'data/technician_card.dart';
import 'providers.dart';

class TechnicianDetailScreen extends ConsumerStatefulWidget {
  const TechnicianDetailScreen({
    super.key,
    required this.technicianId,
    this.initialCard,
  });

  final String technicianId;
  final TechnicianDirectoryCard? initialCard;

  @override
  ConsumerState<TechnicianDetailScreen> createState() =>
      _TechnicianDetailScreenState();
}

class _TechnicianDetailScreenState
    extends ConsumerState<TechnicianDetailScreen> {
  @override
  Widget build(BuildContext context) {
    final techAsync = ref.watch(technicianByIdProvider(widget.technicianId));
    final currentProfile = ref.watch(currentProfileProvider).asData?.value;
    final isOwner =
        currentProfile != null && currentProfile.userId == widget.technicianId;

    final tech = techAsync.asData?.value ?? widget.initialCard;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 760;

    if (tech == null && techAsync.hasError) {
      return Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('Technician'),
        ),
        body: SystemStateView(
          variant: SystemStateVariant.error,
          statusLabel: 'Unavailable',
          title: 'This technician profile isn’t available right now',
          body: 'Check your connection and try again.',
          primaryLabel: 'Try again',
          onPrimary: () =>
              ref.invalidate(technicianByIdProvider(widget.technicianId)),
          secondaryLabel: 'Browse technicians',
          onSecondary: () => context.go('/'),
        ),
      );
    }

    if (tech == null) {
      return Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('Technician'),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: ListView(
              padding: EdgeInsets.all(
                wide ? AppSpacing.screenTablet : AppSpacing.screen,
              ),
              children: const [
                EntityCardSkeleton(),
                SizedBox(height: AppSpacing.md),
                SkeletonBox(height: 120),
                SizedBox(height: AppSpacing.md),
                SkeletonBox(height: 160),
              ],
            ),
          ),
        ),
      );
    }

    final effectiveTech = tech;
    setPageSeoMeta(
      title: '${effectiveTech.name} — Verified Field Technician | ISPilo',
      description:
          'View verified skills, service areas, customer reviews, and request fiber or Wi-Fi installation from ${effectiveTech.name} on ISPilo.',
    );

    final shareUrl = effectiveTech.profileUrl.isNotEmpty
        ? effectiveTech.profileUrl
        : 'https://ispilo.co.ke/technicians/${widget.technicianId}';

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: Text(effectiveTech.name),
        actions: [
          IconButton(
            tooltip: 'Share technician profile',
            icon: const Icon(Icons.share_outlined),
            onPressed: () => IspiloShareSheet.show(
              context,
              category: 'Technician Profile',
              title: effectiveTech.name,
              subtitle: 'Verified field technician on ISPilo Kenya · Book fiber & Wi-Fi installations.',
              badge: 'Technician',
              url: shareUrl,
            ),
          ),
          IconButton(
            tooltip: 'Explore directory',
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
              ref.invalidate(technicianByIdProvider(widget.technicianId));
              await ref
                  .read(technicianByIdProvider(widget.technicianId).future)
                  .then((_) {}, onError: (_, _) {});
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
                      // CARD 1: Identity & Overview
                      // ══════════════════════════════════════════════════════════
                      _TechnicianIdentityCard(
                        tech: effectiveTech,
                        shareUrl: shareUrl,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      FollowFavoriteBar(
                        targetUserId: widget.technicianId,
                        entityType: 'technician',
                        entityId: widget.technicianId,
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      // ══════════════════════════════════════════════════════════
                      // CARD 2: Service Areas & Location
                      // ══════════════════════════════════════════════════════════
                      _TechnicianAreasCard(tech: effectiveTech),
                      const SizedBox(height: AppSpacing.lg),

                      // ══════════════════════════════════════════════════════════
                      // CARD 3: Skills, Speeds & Workplace
                      // ══════════════════════════════════════════════════════════
                      _TechnicianSkillsCard(tech: effectiveTech),
                      const SizedBox(height: AppSpacing.xl),

                      // ══════════════════════════════════════════════════════════
                      // CARD 4: Work Showcase & Installations Feed
                      // ══════════════════════════════════════════════════════════
                      ShowcaseFeedView(
                        userId: widget.technicianId,
                        title: 'Work Showcase & Installations',
                        subtitle:
                            'Real repairs, cable runs, and field installations',
                        canAddPost: isOwner,
                      ),
                      const SizedBox(height: AppSpacing.xl),

                      // ══════════════════════════════════════════════════════════
                      // CARD 4B: Social Feed Posts by this Technician
                      // ══════════════════════════════════════════════════════════
                      AuthorSocialPostsSection(
                        authorUserId: effectiveTech.userId.isNotEmpty
                            ? effectiveTech.userId
                            : widget.technicianId,
                        authorProfileId: widget.technicianId,
                        authorName: effectiveTech.name,
                      ),
                      const SizedBox(height: AppSpacing.xl),

                      // ══════════════════════════════════════════════════════════
                      // CARD 5: Customer Reviews
                      // ══════════════════════════════════════════════════════════
                      EntityReviewsSection(
                        entityType: 'technician',
                        entityId: widget.technicianId,
                      ),
                      const SizedBox(height: AppSpacing.xl),

                      // ══════════════════════════════════════════════════════════
                      // CARD 6: Direct Action / Booking
                      // ══════════════════════════════════════════════════════════
                      _TechnicianActionCard(
                        techId: widget.technicianId,
                        techName: effectiveTech.name,
                        shareUrl: shareUrl,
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
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: SizedBox(
                    height: AppSizes.primaryButton,
                    child: FilledButton.icon(
                      onPressed: () => context.push(
                        '/requests/new?tech_id=${Uri.encodeQueryComponent(widget.technicianId)}',
                      ),
                      icon: const Icon(Icons.handyman_rounded, size: 18),
                      label: const Text('Book / Request Technician'),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                SizedBox(
                  height: AppSizes.primaryButton,
                  child: OutlinedButton.icon(
                    onPressed: () => _copyShareUrl(context, shareUrl),
                    icon: const Icon(Icons.share_outlined, size: 18),
                    label: const Text('Share'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Future<void> _copyShareUrl(
    BuildContext context,
    String shareUrl,
  ) async {
    await Clipboard.setData(ClipboardData(text: shareUrl));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Technician profile link copied to clipboard.'),
        ),
      );
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CARD 1: Identity & Basic Info Card
// ─────────────────────────────────────────────────────────────────────────────
class _TechnicianIdentityCard extends ConsumerWidget {
  const _TechnicianIdentityCard({required this.tech, required this.shareUrl});

  final TechnicianDirectoryCard tech;
  final String shareUrl;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = AppStatusColors.of(context);

    final initials = tech.name.trim().isEmpty
        ? 'T'
        : tech.name
              .trim()
              .split(RegExp(r'\s+'))
              .take(2)
              .map((w) => w.isNotEmpty ? w[0].toUpperCase() : '')
              .join();

    final location = [
      tech.town,
      tech.county,
    ].where((s) => s.isNotEmpty).join(', ');

    return RaisedPanel(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: tech.imageUrl != null && tech.imageUrl!.isNotEmpty
                    ? () => MediaViewer.showProfilePhoto(
                        context,
                        url: tech.imageUrl!,
                        displayName: tech.name,
                        isOwner: false,
                      )
                    : null,
                child: CircleAvatar(
                  radius: 36,
                  backgroundColor: scheme.primaryContainer,
                  child: tech.imageUrl != null && tech.imageUrl!.isNotEmpty
                      ? SecureMediaAvatar(
                          url: tech.imageUrl!,
                          radius: 36,
                          fallback: Text(
                            initials,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        )
                      : Text(
                          initials,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            tech.name,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (tech.verified) ...[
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
                    if (tech.ispName.isNotEmpty) ...[
                      Text(
                        'Affiliated with ${tech.ispName}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                    ],
                    if (location.isNotEmpty) ...[
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 15,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            location,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                    ],
                    Row(
                      children: [
                        Icon(
                          Icons.star_rounded,
                          size: 18,
                          color: status.warning,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          tech.rating > 0
                              ? '${tech.rating.toStringAsFixed(1)}${tech.reviewCount > 0 ? ' (${tech.reviewCount})' : ''}'
                              : 'New technician',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: tech.available
                                ? status.successContainer
                                : scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            tech.available ? 'Available Now' : 'Busy',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: tech.available
                                  ? status.onSuccessContainer
                                  : scheme.onSurfaceVariant,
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
          if (tech.bio.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              tech.bio,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          // ── 1 Card Separated in 3 Parts: Technician Overview ────────────
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: scheme.outlineVariant, width: 1.2),
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _TechOverviewCell(
                      label: 'Jobs done',
                      value: '${tech.jobsDone}',
                    ),
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: scheme.outlineVariant,
                  ),
                  Expanded(
                    child: _TechOverviewCell(
                      label: 'Experience',
                      value: tech.experienceYears > 0
                          ? '${tech.experienceYears} yr${tech.experienceYears > 1 ? 's' : ''}'
                          : 'Listed',
                    ),
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: scheme.outlineVariant,
                  ),
                  Expanded(
                    child: _TechOverviewCell(
                      label: 'Rate',
                      value: tech.pricePerHour > 0
                          ? 'KES ${tech.pricePerHour.toStringAsFixed(0)} / day job'
                          : 'Quote',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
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
              Chip(
                avatar: Icon(
                  Icons.business_center_outlined,
                  size: 16,
                  color: scheme.primary,
                ),
                label: Text(
                  tech.ispName.isNotEmpty
                      ? tech.ispName
                      : 'Independent Contractor',
                ),
                visualDensity: VisualDensity.compact,
              ),
              for (final company in tech.worksWith)
                if (company != tech.ispName)
                  Chip(
                    avatar: const Icon(Icons.apartment_outlined, size: 16),
                    label: Text('Worked with: $company'),
                    visualDensity: VisualDensity.compact,
                  ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              FilledButton.tonalIcon(
                onPressed: () {
                  final targetUserId = tech.userId.isNotEmpty
                      ? tech.userId
                      : tech.id;
                  context.push(
                    '/social/chat/${Uri.encodeComponent(targetUserId)}?name=${Uri.encodeQueryComponent(tech.name)}',
                  );
                },
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                label: const Text('Message'),
              ),
              OutlinedButton.icon(
                onPressed: () => context.push(
                  '/requests/new?tech_id=${Uri.encodeQueryComponent(tech.id)}',
                ),
                icon: const Icon(Icons.handyman_outlined, size: 18),
                label: const Text('Request service'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final targetUserId = tech.userId.isNotEmpty
                      ? tech.userId
                      : tech.id;
                  if (!await requireSignedIn(
                    context,
                    ref,
                    next: '/technicians/${Uri.encodeComponent(tech.id)}',
                    reason: 'Sign in to request this technician\'s phone number.',
                  )) {
                    return;
                  }
                  if (!context.mounted) return;
                  context.push(
                    '/social/chat/${Uri.encodeComponent(targetUserId)}?name=${Uri.encodeQueryComponent(tech.name)}&request_contact=1',
                  );
                },
                icon: const Icon(Icons.phone_in_talk_outlined, size: 18),
                label: const Text('Request number'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Phone: ••• •••• •• · Personal phone and email stay masked until requested or a booking is accepted.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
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

// ─────────────────────────────────────────────────────────────────────────────
// CARD 2: Service Areas
// ─────────────────────────────────────────────────────────────────────────────
class _TechnicianAreasCard extends StatelessWidget {
  const _TechnicianAreasCard({required this.tech});

  final TechnicianDirectoryCard tech;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final hasCounty = tech.county.isNotEmpty;
    final hasTown = tech.town.isNotEmpty;

    return RaisedPanel(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.place_outlined, size: 20, color: scheme.primary),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Service Areas & Working Counties',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Available for direct site visits, customer installations, and urgent callouts across:',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (!hasTown && !hasCounty)
            Text(
              'Service area not specified yet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                if (hasTown)
                  Chip(
                    avatar: const Icon(Icons.location_city_rounded, size: 16),
                    label: Text(tech.town),
                  ),
                if (hasCounty)
                  Chip(
                    avatar: const Icon(Icons.map_outlined, size: 16),
                    label: Text('${tech.county} County'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CARD 3: Skills & Specializations
// ─────────────────────────────────────────────────────────────────────────────
class _TechnicianSkillsCard extends StatelessWidget {
  const _TechnicianSkillsCard({required this.tech});

  final TechnicianDirectoryCard tech;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final displaySkills = tech.skills
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList(growable: false);

    return RaisedPanel(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.construction_rounded, size: 20, color: scheme.primary),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Skills & Workplace',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Verified technical capabilities and services provided:',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (displaySkills.isEmpty)
            Text(
              'No skills listed by this technician yet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                for (final skill in displaySkills)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          skill,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.business_center_outlined,
                      size: 16,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        tech.ispName.isNotEmpty
                            ? 'Affiliated Workplace: ${tech.ispName}'
                            : 'Workplace: Independent Contractor',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                if (tech.experienceYears > 0) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        Icons.work_history_outlined,
                        size: 16,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          'Experience: ${tech.experienceYears} year${tech.experienceYears > 1 ? 's' : ''} in field installations & support',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CARD 5: Action Card
// ─────────────────────────────────────────────────────────────────────────────
class _TechnicianActionCard extends StatelessWidget {
  const _TechnicianActionCard({
    required this.techId,
    required this.techName,
    required this.shareUrl,
  });

  final String techId;
  final String techName;
  final String shareUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return RaisedPanel(
      color: scheme.surfaceContainerLow,
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 20,
                color: scheme.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Book with Confidence',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Send a direct installation, splicing, or repair request to $techName. Phone contact is released automatically upon request acceptance.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => context.push(
                    '/requests/new?tech_id=${Uri.encodeQueryComponent(techId)}',
                  ),
                  icon: const Icon(Icons.handyman_rounded),
                  label: const Text('Send direct request'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: shareUrl));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Technician profile link copied to clipboard.',
                        ),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.share_outlined, size: 16),
                label: const Text('Share profile'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TechOverviewCell extends StatelessWidget {
  const _TechOverviewCell({required this.label, required this.value});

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
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
