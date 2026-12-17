import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import 'data/notification_repository.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => NotificationRepository(ref.watch(safeDioProvider)),
);

final notificationsProvider = FutureProvider.autoDispose
    .family<List<AppNotification>, bool>(
      (ref, unreadOnly) => ref
          .watch(notificationRepositoryProvider)
          .list(unreadOnly: unreadOnly),
    );

final unreadNotificationCountProvider = FutureProvider.autoDispose<int>(
  (ref) => ref.watch(notificationRepositoryProvider).unreadCount(),
);
