import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Returns true inside Flutter widget tests so background periodic timers
/// never cause `pumpAndSettle()` to time out.
bool get isRunningInWidgetTest =>
    WidgetsBinding.instance.runtimeType.toString().contains('Test');

/// Starts a periodic live-refresh timer that is automatically disabled during
/// widget tests.
Timer? startLiveRefreshTimer(Duration interval, VoidCallback onTick) {
  if (isRunningInWidgetTest) return null;
  return Timer.periodic(interval, (_) => onTick());
}
