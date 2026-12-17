import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_providers.dart';
import '../../features/auth/providers.dart';
import '../../features/chat/providers.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/brand_mark.dart';
import 'data/notification_repository.dart';
import 'notification_realtime.dart';
import 'providers.dart';

/// Keeps unread notification and message badges updated in real time, and
/// displays a compact, dismissible floating message modal only when the user
/// has enabled in-app notifications in Settings (and for selected categories).
class NotificationHeadsUp extends ConsumerStatefulWidget {
  const NotificationHeadsUp({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<NotificationHeadsUp> createState() =>
      _NotificationHeadsUpState();
}

class _NotificationHeadsUpState extends ConsumerState<NotificationHeadsUp> {
  Timer? _poller;
  Timer? _autoHideTimer;
  String? _latestId;
  bool _initialised = false;
  NotificationRealtime? _realtime;
  StreamSubscription<AppNotification>? _liveSubscription;
  AppNotification? _activeModal;

  @override
  void initState() {
    super.initState();
    _poller = Timer.periodic(const Duration(seconds: 20), (_) => _check());
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    WidgetsBinding.instance.addPostFrameCallback((_) => _startRealtime());
  }

  Future<void> _startRealtime() async {
    if (!mounted ||
        ref.read(hasSessionProvider).asData?.value != true ||
        _realtime != null) {
      return;
    }
    final realtime = NotificationRealtime(ref.read(safeDioProvider));
    _realtime = realtime;
    _liveSubscription = realtime.items.listen((item) {
      if (!mounted || item.id == _latestId) return;
      _latestId = item.id;
      _initialised = true;
      _refreshBadges(item);
      _maybeShowModal(item);
    });
    await realtime.connect();
  }

  void _stopRealtime() {
    _liveSubscription?.cancel();
    _liveSubscription = null;
    _realtime?.close();
    _realtime = null;
  }

  void _refreshBadges(AppNotification item) {
    ref.invalidate(notificationsProvider(false));
    ref.invalidate(unreadNotificationCountProvider);
    if (item.category == 'messages') {
      ref.invalidate(chatConversationsProvider(''));
    }
  }

  @override
  void dispose() {
    _poller?.cancel();
    _autoHideTimer?.cancel();
    _liveSubscription?.cancel();
    _realtime?.close();
    super.dispose();
  }

  Future<void> _check() async {
    final session = ref.read(hasSessionProvider);
    if (!mounted || session.asData?.value != true) {
      return;
    }
    try {
      final items = await ref
          .read(notificationRepositoryProvider)
          .list(unreadOnly: true);
      if (!mounted) return;
      ref.invalidate(unreadNotificationCountProvider);
      if (items.isEmpty) return;
      final item = items.first;
      if (!_initialised) {
        _latestId = item.id;
        _initialised = true;
        return;
      }
      if (item.id == _latestId) return;
      _latestId = item.id;
      _refreshBadges(item);
      _maybeShowModal(item);
    } on NotificationsUnavailable {
      // Badge & inbox remain available when polling fails.
    }
  }

  void _maybeShowModal(AppNotification item) {
    final enabled = ref.read(inAppNotificationsProvider);
    if (!enabled) return;
    final allowedCategories = ref.read(notificationCategoriesProvider);
    if (!allowedCategories.contains(item.category)) return;

    _autoHideTimer?.cancel();
    if (mounted) {
      setState(() => _activeModal = item);
    }
    _autoHideTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && _activeModal?.id == item.id) {
        setState(() => _activeModal = null);
      }
    });
  }

  void _dismissModal() {
    _autoHideTimer?.cancel();
    if (mounted && _activeModal != null) {
      setState(() => _activeModal = null);
    }
  }

  Future<void> _openModal(AppNotification item) async {
    final destination = item.destination;
    _dismissModal();
    unawaited(
      ref
          .read(notificationRepositoryProvider)
          .markRead(item.id)
          .then((_) {
            if (mounted) _refreshBadges(item);
          })
          .catchError((_) {}),
    );
    if (destination != null && mounted) {
      context.push(destination);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(hasSessionProvider, (_, next) {
      final hasSession = next.asData?.value == true;
      if (hasSession) {
        _check();
        _startRealtime();
      } else {
        _stopRealtime();
        _dismissModal();
      }
    });

    final modal = _activeModal;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 640;

    return Stack(
      children: [
        widget.child,
        if (modal != null)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 10,
            left: isWide ? null : 12,
            right: 12,
            child: Align(
              alignment: isWide ? Alignment.topRight : Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: isWide ? 360 : width - 24,
                ),
                child: Material(
                  color: scheme.surfaceContainerHigh,
                  elevation: 8,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _openModal(modal),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        border: Border.all(
                          color: scheme.outlineVariant.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const BrandMark(size: 30),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  modal.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (modal.message.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    modal.message,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            visualDensity: VisualDensity.compact,
                            onPressed: _dismissModal,
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
