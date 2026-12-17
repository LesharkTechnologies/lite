import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../app/app_providers.dart';
import '../../features/auth/providers.dart';
import '../social/providers.dart';
import '../../theme/app_status_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_back_button.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/skeletons.dart';
import '../../widgets/system_state_view.dart';
import 'data/notification_repository.dart';
import 'providers.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(hasSessionProvider);
    return session.when(
      loading: () => Scaffold(
        appBar: AppBar(
          leading: const AppBackButton(),
          title: const Text('Notifications'),
        ),
        body: const _NotificationSkeletons(),
      ),
      error: (_, _) => const _NotificationSignInGate(),
      data: (signedIn) => signedIn
          ? const _NotificationsContent()
          : const _NotificationSignInGate(),
    );
  }
}

class _NotificationsContent extends ConsumerWidget {
  const _NotificationsContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider(false));
    final unread = ref.watch(unreadNotificationCountProvider);
    final wide = MediaQuery.sizeOf(context).width >= 760;

    return Scaffold(
      appBar: AppBar(
        leading: const AppBackButton(),
        title: const Text('Notifications'),
        actions: [
          if (unread.asData?.value case final count? when count > 0)
            IconButton(
              tooltip: 'Mark all as read',
              onPressed: () async {
                try {
                  await ref.read(notificationRepositoryProvider).markAllRead();
                  ref.invalidate(notificationsProvider(false));
                  ref.invalidate(unreadNotificationCountProvider);
                } on NotificationsUnavailable {
                  if (context.mounted) {
                    _showMessage(
                      context,
                      'Could not update notifications. Try again.',
                    );
                  }
                }
              },
              icon: const Icon(Icons.done_all_rounded),
            ),
          PopupMenuButton<String>(
            tooltip: 'More notification actions',
            onSelected: (value) async {
              if (value == 'enable_push') {
                final prefs = ref.read(appPreferencesProvider).sharedPreferences;
                var token = prefs.getString('device_push_token') ?? '';
                if (token.isEmpty) {
                  token = const Uuid().v4();
                  await prefs.setString('device_push_token', token);
                }
                final platform = kIsWeb
                    ? 'web'
                    : defaultTargetPlatform == TargetPlatform.iOS
                        ? 'ios'
                        : 'android';
                try {
                  await ref
                      .read(socialRepositoryProvider)
                      .registerDevice(platform: platform, token: token);
                  if (context.mounted) {
                    _showMessage(context, 'Push notifications enabled for this device.');
                  }
                } catch (_) {
                  if (context.mounted) {
                    _showMessage(context, 'Could not register device for push.');
                  }
                }
                return;
              }
              if (value == 'disable_push') {
                final prefs = ref.read(appPreferencesProvider).sharedPreferences;
                final token = prefs.getString('device_push_token') ?? '';
                if (token.isNotEmpty) {
                  try {
                    await ref.read(socialRepositoryProvider).removeDevice(token);
                  } catch (_) {}
                  await prefs.remove('device_push_token');
                }
                if (context.mounted) {
                  _showMessage(context, 'Push notifications disabled for this device.');
                }
                return;
              }
              if (value != 'clear') return;
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Clear notifications?'),
                  content: const Text(
                    'This removes notifications from your inbox.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('Keep them'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Clear'),
                    ),
                  ],
                ),
              );
              if (confirmed != true) return;
              try {
                await ref.read(notificationRepositoryProvider).clearAll();
                ref.invalidate(notificationsProvider(false));
                ref.invalidate(unreadNotificationCountProvider);
              } on NotificationsUnavailable {
                if (context.mounted) {
                  _showMessage(
                    context,
                    'Could not clear notifications. Try again.',
                  );
                }
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'enable_push',
                child: Text('Enable push on this device'),
              ),
              PopupMenuItem(
                value: 'disable_push',
                child: Text('Disable push on this device'),
              ),
              PopupMenuItem(value: 'clear', child: Text('Clear all')),
            ],
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: notifications.when(
            loading: () => const _NotificationSkeletons(),
            error: (_, _) => SystemStateView(
              variant: SystemStateVariant.offline,
              statusLabel: 'Temporarily unavailable',
              title: 'We can’t load your notifications',
              body: 'Check your connection and try again.',
              primaryLabel: 'Try again',
              onPrimary: () {
                ref.invalidate(notificationsProvider(false));
                ref.invalidate(unreadNotificationCountProvider);
              },
            ),
            data: (items) => RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(notificationsProvider(false));
                await ref.read(notificationsProvider(false).future);
                ref.invalidate(unreadNotificationCountProvider);
              },
              child: items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 64),
                        _EmptyNotifications(),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        wide ? AppSpacing.screenTablet : AppSpacing.screen,
                        AppSpacing.md,
                        wide ? AppSpacing.screenTablet : AppSpacing.screen,
                        AppSpacing.xxl,
                      ),
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return Dismissible(
                          key: ValueKey(item.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: AppSpacing.lg),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.errorContainer,
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                            ),
                            child: Icon(
                              Icons.delete_outline_rounded,
                              color: Theme.of(context).colorScheme.onErrorContainer,
                            ),
                          ),
                          onDismissed: (_) async {
                            try {
                              await ref
                                  .read(notificationRepositoryProvider)
                                  .delete(item.id);
                              ref.invalidate(notificationsProvider(false));
                              ref.invalidate(unreadNotificationCountProvider);
                            } on NotificationsUnavailable {
                              ref.invalidate(notificationsProvider(false));
                              if (context.mounted) {
                                _showMessage(
                                  context,
                                  'Could not remove notification. Try again.',
                                );
                              }
                            }
                          },
                          child: _NotificationCard(
                            notification: item,
                            onMarkRead: () async {
                              try {
                                await ref
                                    .read(notificationRepositoryProvider)
                                    .markRead(item.id);
                                ref.invalidate(notificationsProvider(false));
                                ref.invalidate(unreadNotificationCountProvider);
                              } on NotificationsUnavailable {
                                if (context.mounted) {
                                  _showMessage(
                                    context,
                                    'Could not mark notification as read.',
                                  );
                                }
                              }
                            },
                            onOpen: () async {
                              try {
                                if (!item.read) {
                                  await ref
                                      .read(notificationRepositoryProvider)
                                      .markRead(item.id);
                                }
                                ref.invalidate(notificationsProvider(false));
                                ref.invalidate(unreadNotificationCountProvider);
                                final destination = item.destination;
                                if (destination != null && context.mounted) {
                                  context.push(destination);
                                } else if (context.mounted) {
                                  showModalBottomSheet<void>(
                                    context: context,
                                    showDragHandle: true,
                                    builder: (sheetCtx) => SafeArea(
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          AppSpacing.xl,
                                          AppSpacing.sm,
                                          AppSpacing.xl,
                                          AppSpacing.xl,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.title,
                                              style: Theme.of(
                                                sheetCtx,
                                              ).textTheme.titleMedium,
                                            ),
                                            const SizedBox(
                                              height: AppSpacing.sm,
                                            ),
                                            Text(item.message),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              } on NotificationsUnavailable {
                                if (context.mounted) {
                                  _showMessage(
                                    context,
                                    'Could not update notification. Try again.',
                                  );
                                }
                              }
                            },
                            onDelete: () async {
                              try {
                                await ref
                                    .read(notificationRepositoryProvider)
                                    .delete(item.id);
                                ref.invalidate(notificationsProvider(false));
                                ref.invalidate(unreadNotificationCountProvider);
                              } on NotificationsUnavailable {
                                if (context.mounted) {
                                  _showMessage(
                                    context,
                                    'Could not remove notification. Try again.',
                                  );
                                }
                              }
                            },
                          ),
                        );
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _NotificationSignInGate extends StatelessWidget {
  const _NotificationSignInGate();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const AppBackButton(),
      title: const Text('Notifications'),
    ),
    body: SystemStateView(
      variant: SystemStateVariant.noAccess,
      statusLabel: 'Sign in required',
      title: 'Your updates live here',
      body: 'Sign in to see request, provider, and account updates.',
      primaryLabel: 'Sign in',
      onPrimary: () => context.push('/sign-in'),
    ),
  );
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.onMarkRead,
    required this.onOpen,
    required this.onDelete,
  });

  final AppNotification notification;
  final VoidCallback onMarkRead;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final icon = _notificationIcon(notification.type);
    final date = notification.createdAt == null
        ? ''
        : DateFormat('d MMM · h:mm a')
              .format(notification.createdAt!.toLocal());
    return Material(
      color: notification.read ? scheme.surface : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(icon, color: scheme.onPrimaryContainer),
                  ),
                  const Positioned(
                    right: -5,
                    bottom: -5,
                    child: BrandMark(size: 22),
                  ),
                ],
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            notification.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: notification.read
                                  ? null
                                  : FontWeight.w700,
                            ),
                          ),
                        ),
                        if (!notification.read)
                          Icon(
                            Icons.circle,
                            size: 8,
                            color: AppStatusColors.of(context).info,
                          ),
                      ],
                    ),
                    if (notification.message.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        notification.message,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (notification.data['phone'] case final String phone
                        when phone.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      ActionChip(
                        avatar: const Icon(Icons.copy_rounded, size: 14),
                        label: Text('Copy phone ($phone)'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: phone));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Copied $phone to clipboard.'),
                              ),
                            );
                          }
                        },
                      ),
                    ],
                    if (date.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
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
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!notification.read)
                    IconButton(
                      tooltip: 'Mark as read',
                      onPressed: onMarkRead,
                      icon: const Icon(Icons.done_rounded, size: 19),
                    ),
                  IconButton(
                    tooltip: 'Delete notification',
                    onPressed: onDelete,
                    icon: const Icon(Icons.close_rounded, size: 19),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

IconData _notificationIcon(String type) {
  final value = type.toLowerCase();
  if (value.contains('message') || value.contains('chat')) {
    return Icons.forum_outlined;
  }
  if (value.contains('payment') || value.contains('escrow')) {
    return Icons.payments_outlined;
  }
  if (value.contains('job') || value.contains('request')) {
    return Icons.assignment_outlined;
  }
  if (value.contains('quote')) return Icons.request_quote_outlined;
  return Icons.notifications_none_rounded;
}

class _NotificationSkeletons extends StatelessWidget {
  const _NotificationSkeletons();

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(AppSpacing.screen),
    children: const [
      SkeletonBox(height: 84, radius: AppRadius.lg),
      SizedBox(height: AppSpacing.sm),
      SkeletonBox(height: 84, radius: AppRadius.lg),
      SizedBox(height: AppSpacing.sm),
      SkeletonBox(height: 84, radius: AppRadius.lg),
    ],
  );
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.notifications_none_rounded,
            color: scheme.onSurfaceVariant,
            size: 42,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'You’re all caught up',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Updates about your work will appear here.',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
