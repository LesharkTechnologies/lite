import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../media/widgets/secure_media_image.dart';
import '../profile/providers.dart';
import '../showcase/widgets/showcase_feed_view.dart';
import 'data/technician_card.dart';

class TechnicianQuickView extends ConsumerWidget {
  const TechnicianQuickView({super.key, required this.technician});

  final TechnicianDirectoryCard technician;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = AppStatusColors.of(context);
    final currentProfile = ref.watch(currentProfileProvider).asData?.value;
    final isOwner =
        currentProfile != null && currentProfile.userId == technician.id;

    final initials = technician.publicName.replaceFirst('@', '').trim().isEmpty
        ? 'T'
        : technician.publicName
              .replaceFirst('@', '')
              .trim()
              .split(RegExp(r'\s+'))
              .take(2)
              .map((w) => w.isNotEmpty ? w[0].toUpperCase() : '')
              .join();

    final location = [
      technician.town,
      technician.county,
    ].where((s) => s.isNotEmpty).join(', ');

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.xl,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header Profile Info
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: scheme.primaryContainer,
                  child:
                      technician.imageUrl != null &&
                          technician.imageUrl!.isNotEmpty
                      ? SecureMediaAvatar(
                          url: technician.imageUrl!,
                          radius: 32,
                          fallback: Text(
                            initials,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        )
                      : Text(
                          initials,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.bold,
                          ),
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
                              technician.publicName,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (technician.verified) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.verified_rounded,
                              size: 18,
                              color: scheme.primary,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      if (location.isNotEmpty)
                        Row(
                          children: [
                            Icon(
                              Icons.location_on_outlined,
                              size: 14,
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
                      Row(
                        children: [
                          Icon(
                            Icons.star_rounded,
                            size: 16,
                            color: Colors.amber.shade700,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            technician.rating > 0
                                ? '${technician.rating.toStringAsFixed(1)} (${technician.jobsDone} jobs)'
                                : 'New technician',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),

            // Key Info Pills: Rate & Availability
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Rate / Day Job',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          technician.pricePerHour > 0
                              ? 'KES ${technician.pricePerHour.toStringAsFixed(0)} / day job'
                              : 'Contact for quote',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: technician.available
                          ? status.successContainer
                          : scheme.surfaceContainerHighest.withValues(
                              alpha: 0.5,
                            ),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                        color: technician.available
                            ? status.success
                            : scheme.outlineVariant,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Status',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: technician.available
                                ? status.onSuccessContainer
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          technician.available ? 'Available Now' : 'Busy',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: technician.available
                                ? status.onSuccessContainer
                                : null,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            if (technician.skills.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Specializations & Skills',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final skill in technician.skills)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: Text(
                        skill,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                ],
              ),
            ],

            const SizedBox(height: AppSpacing.xl),

            // Work Showcase Feed
            ShowcaseFeedView(
              userId: technician.id,
              title: 'Work Showcase & Projects',
              subtitle: 'Field repairs, fiber splices, and installations',
              canAddPost: isOwner,
            ),

            const SizedBox(height: AppSpacing.md),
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
                    'Contact shared after request acceptance',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                context.push(
                  '/requests/new?tech_id=${Uri.encodeQueryComponent(technician.id)}',
                );
              },
              icon: const Icon(Icons.handyman_rounded),
              label: const Text('Book / Request Technician'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSizes.primaryButton),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                context.push(
                  '/technicians/${Uri.encodeComponent(technician.id)}',
                  extra: technician,
                );
              },
              icon: const Icon(Icons.person_pin_outlined),
              label: const Text('Open full profile & public link'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSizes.primaryButton),
              ),
            ),
            TextButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                context.push(
                  '/support/report/fraud?target_user_id=${Uri.encodeQueryComponent(technician.id)}',
                );
              },
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Report this technician'),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: () {
                final targetUserId = technician.userId.isNotEmpty
                    ? technician.userId
                    : technician.id;
                Navigator.of(context).pop();
                context.push(
                  '/social/chat/${Uri.encodeComponent(targetUserId)}?name=${Uri.encodeQueryComponent(technician.name)}',
                );
              },
              icon: const Icon(Icons.chat_bubble_outline_rounded),
              label: const Text('Message technician'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSizes.primaryButton),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
