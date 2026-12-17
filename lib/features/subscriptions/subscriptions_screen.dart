import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/soft_surface.dart';
import '../../widgets/system_state_view.dart';
import '../auth/providers.dart';
import 'data/subscriptions_repository.dart';

class SubscriptionsScreen extends ConsumerWidget {
  const SubscriptionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(sessionRoleProvider).asData?.value?.toLowerCase();
    final subsAsync = ref.watch(mySubscriptionsProvider);

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('My Subscriptions'),
      ),
      body: ResponsivePageFrame(
        child: subsAsync.when(
        loading: () => ListView.separated(
          padding: const EdgeInsets.all(AppSpacing.md),
          itemCount: 4,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
          itemBuilder: (_, _) => const SkeletonBox(height: 112, radius: 16),
        ),
        error: (_, _) => SystemStateView(
          variant: SystemStateVariant.offline,
          statusLabel: 'Subscriptions unavailable',
          title: 'Could not load subscriptions',
          body: 'Check your connection and try again.',
          primaryLabel: 'Try again',
          onPrimary: () => ref.invalidate(mySubscriptionsProvider),
        ),
        data: (items) {
          return RefreshIndicator(
            onRefresh: () => ref.refresh(mySubscriptionsProvider.future),
            child: items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 80),
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Column(
                          children: [
                            Icon(
                              Icons.subscriptions_outlined,
                              size: 48,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            const Text(
                              'No active internet subscriptions yet. Reserve or subscribe to a plan from any ISP profile.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            FilledButton(
                              onPressed: () => context.go('/'),
                              child: const Text('Browse ISPs'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (ctx, i) {
                      final sub = items[i];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      sub.packageName,
                                      style: Theme.of(ctx)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                  ),
                                  Chip(label: Text(sub.status)),
                                ],
                              ),
                              Text(
                                '${sub.ispName} · ${sub.currency} ${sub.monthlyPrice}/mo · '
                                'Usage: ${sub.usageGb.toStringAsFixed(1)} GB',
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              if (role == 'customer')
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Auto-renew'),
                                  value: sub.autoRenew,
                                  onChanged: (val) async {
                                    try {
                                      await ref
                                          .read(subscriptionsRepositoryProvider)
                                          .setAutoRenew(sub.id, val);
                                      ref.invalidate(mySubscriptionsProvider);
                                    } catch (_) {
                                      if (ctx.mounted) {
                                        ScaffoldMessenger.of(ctx).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Could not update auto-renew.',
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  },
                                ),
                              Wrap(
                                spacing: AppSpacing.sm,
                                children: [
                                  if (role == 'isp')
                                    OutlinedButton.icon(
                                      onPressed: () async {
                                        final ctrl = TextEditingController();
                                        final gb = await showDialog<double>(
                                          context: ctx,
                                          builder: (dCtx) => AlertDialog(
                                            title: const Text(
                                              'Record Data Usage (GB)',
                                            ),
                                            content: TextField(
                                              controller: ctrl,
                                              keyboardType:
                                                  TextInputType.number,
                                              decoration: const InputDecoration(
                                                labelText: 'Usage in GB',
                                              ),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(dCtx),
                                                child: const Text('Cancel'),
                                              ),
                                              FilledButton(
                                                onPressed: () => Navigator.pop(
                                                  dCtx,
                                                  double.tryParse(
                                                    ctrl.text.trim(),
                                                  ),
                                                ),
                                                child: const Text('Save'),
                                              ),
                                            ],
                                          ),
                                        );
                                        ctrl.dispose();
                                        if (gb != null && gb > 0) {
                                          try {
                                            await ref
                                                .read(
                                                  subscriptionsRepositoryProvider,
                                                )
                                                .recordUsage(sub.id, gb);
                                            ref.invalidate(
                                              mySubscriptionsProvider,
                                            );
                                          } catch (_) {
                                            if (ctx.mounted) {
                                              ScaffoldMessenger.of(
                                                ctx,
                                              ).showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'Could not record usage.',
                                                  ),
                                                ),
                                              );
                                            }
                                          }
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.data_usage_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Record Usage'),
                                    ),
                                  if (sub.status != 'cancelled')
                                    TextButton(
                                      onPressed: () async {
                                        final confirmed =
                                            await showDialog<bool>(
                                          context: ctx,
                                          builder: (dCtx) => AlertDialog(
                                            title: const Text(
                                              'Cancel subscription?',
                                            ),
                                            content: Text(
                                              'Cancel ${sub.packageName} with ${sub.ispName}?',
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(dCtx, false),
                                                child: const Text('Keep'),
                                              ),
                                              FilledButton(
                                                onPressed: () =>
                                                    Navigator.pop(dCtx, true),
                                                child: const Text('Cancel'),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (confirmed != true) return;
                                        try {
                                          await ref
                                              .read(
                                                subscriptionsRepositoryProvider,
                                              )
                                              .updateSubscription(
                                                sub.id,
                                                status: 'cancelled',
                                              );
                                          ref.invalidate(
                                            mySubscriptionsProvider,
                                          );
                                        } catch (_) {
                                          if (ctx.mounted) {
                                            ScaffoldMessenger.of(
                                              ctx,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Could not cancel subscription.',
                                                ),
                                              ),
                                            );
                                          }
                                        }
                                      },
                                      child: const Text('Cancel Subscription'),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          );
        },
      ),
      ),
    );
  }
}
