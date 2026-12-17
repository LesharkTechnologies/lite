import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import '../auth/providers.dart';
import 'data/support_issues_repository.dart';
import 'widgets/support_floating_chat.dart';

class SupportIssuesScreen extends ConsumerWidget {
  const SupportIssuesScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final statusColors = AppStatusColors.of(context);
    final role = ref.watch(sessionRoleProvider).asData?.value?.toLowerCase();
    final isProvider = role == 'isp' || role == 'technician' || role == 'both';
    final claimsAsync = ref.watch(warrantyClaimsProvider);
    final flagsAsync = ref.watch(myFlagsProvider);
    final matchesAsync = isProvider ? ref.watch(myMatchesProvider) : null;
    final tabCount = isProvider ? 3 : 2;
    final safeInitialIndex = initialTab.clamp(0, tabCount - 1);

    return DefaultTabController(
      key: ValueKey('$isProvider-$safeInitialIndex'),
      length: tabCount,
      initialIndex: safeInitialIndex,
      child: Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('Warranty, Flags & Matches'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              const Tab(text: 'Warranty'),
              const Tab(text: 'My Flags'),
              if (isProvider) const Tab(text: 'Matches'),
            ],
          ),
        ),
        floatingActionButton: const SupportFloatingChatButton(),
        body: ResponsivePageFrame(
          child: TabBarView(
          children: [
            claimsAsync.when(
              loading: () => const _IssuesSkeleton(),
              error: (_, _) => SystemStateView(
                variant: SystemStateVariant.offline,
                statusLabel: 'Claims unavailable',
                title: 'Could not load warranty claims',
                body: 'Check your connection and try again.',
                primaryLabel: 'Try again',
                onPrimary: () => ref.invalidate(warrantyClaimsProvider),
              ),
              data: (claims) {
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(warrantyClaimsProvider.future),
                  child: claims.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          children: [
                            const SizedBox(height: 32),
                            SoftSurface(
                              padding: const EdgeInsets.all(AppSpacing.xl),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.verified_user_outlined,
                                    size: 40,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    'No warranty claims yet',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    'When you submit a warranty claim on an installation, it will appear here.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          itemCount: claims.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.sm),
                          itemBuilder: (ctx, i) {
                            final c = claims[i];
                            final isOpen = c.status.toLowerCase() == 'open';
                            return SharpBlock(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.verified_user_outlined,
                                        color: scheme.primary,
                                        size: 20,
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: Text(
                                          'Job #${c.jobId}',
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                color: scheme.onSurface,
                                              ),
                                        ),
                                      ),
                                      _StatusBadge(
                                        label: c.status.toUpperCase(),
                                        background: isOpen
                                            ? statusColors.warningContainer
                                            : statusColors.successContainer,
                                        foreground: isOpen
                                            ? statusColors.onWarningContainer
                                            : statusColors.onSuccessContainer,
                                      ),
                                    ],
                                  ),
                                  if (c.description.isNotEmpty) ...[
                                    const SizedBox(height: AppSpacing.xs),
                                    Text(
                                      c.description,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(color: scheme.onSurface),
                                    ),
                                  ],
                                  if (c.note.isNotEmpty) ...[
                                    const SizedBox(height: AppSpacing.xs),
                                    Text(
                                      'Note: ${c.note}',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                  if (isProvider && isOpen) ...[
                                    const SizedBox(height: AppSpacing.sm),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: FilledButton.tonal(
                                        onPressed: () async {
                                          try {
                                            await ref
                                                .read(
                                                  supportIssuesRepositoryProvider,
                                                )
                                                .resolveWarrantyClaim(
                                                  claimId: c.id,
                                                  status: 'resolved',
                                                  note: 'Resolved by provider',
                                                );
                                            ref.invalidate(
                                              warrantyClaimsProvider,
                                            );
                                          } catch (_) {
                                            if (ctx.mounted) {
                                              _showSnack(
                                                ctx,
                                                'Could not resolve claim.',
                                              );
                                            }
                                          }
                                        },
                                        child: const Text('Resolve'),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                );
              },
            ),
            flagsAsync.when(
              loading: () => const _IssuesSkeleton(),
              error: (_, _) => SystemStateView(
                variant: SystemStateVariant.offline,
                statusLabel: 'Flags unavailable',
                title: 'Could not load flags',
                body: 'Check your connection and try again.',
                primaryLabel: 'Try again',
                onPrimary: () => ref.invalidate(myFlagsProvider),
              ),
              data: (flags) {
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(myFlagsProvider.future),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    children: [
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          FilledButton.icon(
                            onPressed: () => _openReportFlagDialog(context, ref),
                            icon: const Icon(Icons.flag_outlined),
                            label: const Text('Report Flag'),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () =>
                                _openManageDisputeDialog(context, ref),
                            icon: const Icon(Icons.gavel_outlined),
                            label: const Text('Manage Dispute'),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (flags.isEmpty)
                        SoftSurface(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Column(
                            children: [
                              Icon(
                                Icons.flag_outlined,
                                size: 40,
                                color: scheme.primary,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                'No flags submitted',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                'Flags you submit for review or safety moderation will appear here.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final f in flags) ...[
                          SharpBlock(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.flag_outlined,
                                      color: scheme.primary,
                                      size: 20,
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: Text(
                                        f.category.toUpperCase(),
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              color: scheme.onSurface,
                                            ),
                                      ),
                                    ),
                                    _StatusBadge(
                                      label: f.status.toUpperCase(),
                                      background:
                                          f.status.toLowerCase() == 'open'
                                          ? statusColors.warningContainer
                                          : scheme.surfaceContainerHighest,
                                      foreground:
                                          f.status.toLowerCase() == 'open'
                                          ? statusColors.onWarningContainer
                                          : scheme.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                                if (f.description.isNotEmpty) ...[
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    f.description,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                                if (f.status.toLowerCase() == 'open') ...[
                                  const SizedBox(height: AppSpacing.xs),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton(
                                      onPressed: () async {
                                        try {
                                          await ref
                                              .read(
                                                supportIssuesRepositoryProvider,
                                              )
                                              .cancelFlag(f.id);
                                          ref.invalidate(myFlagsProvider);
                                        } catch (_) {
                                          if (context.mounted) {
                                            _showSnack(
                                              context,
                                              'Could not cancel flag.',
                                            );
                                          }
                                        }
                                      },
                                      child: const Text('Cancel Flag'),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                        ],
                    ],
                  ),
                );
              },
            ),
            if (isProvider && matchesAsync != null)
              matchesAsync.when(
                loading: () => const _IssuesSkeleton(),
                error: (_, _) => SystemStateView(
                  variant: SystemStateVariant.offline,
                  statusLabel: 'Matches unavailable',
                  title: 'Could not load smart matches',
                  body: 'Check your connection and try again.',
                  primaryLabel: 'Try again',
                  onPrimary: () => ref.invalidate(myMatchesProvider),
                ),
                data: (matches) {
                  return RefreshIndicator(
                    onRefresh: () => ref.refresh(myMatchesProvider.future),
                    child: matches.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            children: [
                              const SizedBox(height: 32),
                              SoftSurface(
                                padding: const EdgeInsets.all(AppSpacing.xl),
                                child: Column(
                                  children: [
                                    Icon(
                                      Icons.auto_awesome_outlined,
                                      size: 40,
                                      color: scheme.primary,
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    Text(
                                      'No job matches right now',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: AppSpacing.xs),
                                    Text(
                                      'New customer requests that match your coverage area and skills will appear here.',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(AppSpacing.md),
                            itemCount: matches.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: AppSpacing.sm),
                            itemBuilder: (ctx, i) {
                              final m = matches[i];
                              final normalized = m.status.toLowerCase();
                              final isDone =
                                  normalized == 'accepted' ||
                                  normalized == 'declined' ||
                                  normalized == 'expired';
                              return SharpBlock(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                onTap: m.jobId.isNotEmpty
                                    ? () => context.push(
                                        '/jobs/${Uri.encodeComponent(m.jobId)}',
                                      )
                                    : null,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.auto_awesome_outlined,
                                          color: scheme.primary,
                                          size: 20,
                                        ),
                                        const SizedBox(width: AppSpacing.sm),
                                        Expanded(
                                          child: Text(
                                            m.providerName,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  color: scheme.onSurface,
                                                ),
                                          ),
                                        ),
                                        _StatusBadge(
                                          label: m.status.toUpperCase(),
                                          background: normalized == 'accepted'
                                              ? statusColors.successContainer
                                              : scheme.surfaceContainerHighest,
                                          foreground: normalized == 'accepted'
                                              ? statusColors.onSuccessContainer
                                              : scheme.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                    if (m.summary.isNotEmpty) ...[
                                      const SizedBox(height: AppSpacing.xs),
                                      Text(
                                        m.summary,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                    if (!isDone) ...[
                                      const SizedBox(height: AppSpacing.sm),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          OutlinedButton.icon(
                                            icon: const Icon(
                                              Icons.close_rounded,
                                              size: 18,
                                            ),
                                            label: const Text('Decline'),
                                            onPressed: () async {
                                              try {
                                                await ref
                                                    .read(
                                                      supportIssuesRepositoryProvider,
                                                    )
                                                    .declineMatch(m.id);
                                                ref.invalidate(
                                                  myMatchesProvider,
                                                );
                                              } catch (_) {
                                                if (ctx.mounted) {
                                                  _showSnack(
                                                    ctx,
                                                    'Could not decline match.',
                                                  );
                                                }
                                              }
                                            },
                                          ),
                                          const SizedBox(width: AppSpacing.sm),
                                          FilledButton.tonal(
                                            onPressed: () async {
                                              try {
                                                await ref
                                                    .read(
                                                      supportIssuesRepositoryProvider,
                                                    )
                                                    .respondMatch(m.id);
                                                ref.invalidate(
                                                  myMatchesProvider,
                                                );
                                              } catch (_) {
                                                if (ctx.mounted) {
                                                  _showSnack(
                                                    ctx,
                                                    'Could not accept match.',
                                                  );
                                                }
                                              }
                                            },
                                            child: const Text('Accept'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                  );
                },
              ),
          ],
        ),
        ),
      ),
    );
  }

  Future<void> _openReportFlagDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final userCtrl = TextEditingController();
    final catCtrl = TextEditingController(text: 'fraud');
    final descCtrl = TextEditingController();
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dCtx) => AlertDialog(
          title: const Text('Flag User / Issue'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: userCtrl,
                decoration: const InputDecoration(labelText: 'User ID'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: catCtrl,
                decoration: const InputDecoration(labelText: 'Category'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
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
      if (ok == true && userCtrl.text.trim().isNotEmpty) {
        try {
          await ref
              .read(supportIssuesRepositoryProvider)
              .createFlag(
                reportedUserId: userCtrl.text.trim(),
                category: catCtrl.text.trim(),
                description: descCtrl.text.trim(),
              );
          ref.invalidate(myFlagsProvider);
          if (context.mounted) _showSnack(context, 'Flag submitted.');
        } catch (_) {
          if (context.mounted) _showSnack(context, 'Could not submit flag.');
        }
      }
    } finally {
      userCtrl.dispose();
      catCtrl.dispose();
      descCtrl.dispose();
    }
  }

  Future<void> _openManageDisputeDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final dispIdCtrl = TextEditingController();
    final commentCtrl = TextEditingController();
    try {
      final action = await showDialog<String>(
        context: context,
        builder: (dCtx) => AlertDialog(
          title: const Text('Manage Job Dispute'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: dispIdCtrl,
                decoration: const InputDecoration(labelText: 'Dispute ID'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: commentCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Comment (for reply)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dCtx, 'withdraw'),
              child: const Text('Withdraw'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, 'comment'),
              child: const Text('Add Comment'),
            ),
          ],
        ),
      );
      final id = dispIdCtrl.text.trim();
      final body = commentCtrl.text.trim();
      if (id.isEmpty || action == null) return;
      final repo = ref.read(supportIssuesRepositoryProvider);
      try {
        if (action == 'comment' && body.isNotEmpty) {
          await repo.commentDispute(id, body);
        } else if (action == 'withdraw') {
          await repo.withdrawDispute(id);
        }
        if (context.mounted) _showSnack(context, 'Dispute updated.');
      } catch (_) {
        if (context.mounted) _showSnack(context, 'Could not update dispute.');
      }
    } finally {
      dispIdCtrl.dispose();
      commentCtrl.dispose();
    }
  }

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _IssuesSkeleton extends StatelessWidget {
  const _IssuesSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: 4,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (_, _) => const SkeletonBox(height: 88, radius: 4),
    );
  }
}
