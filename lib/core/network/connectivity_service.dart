import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import 'offline_outbox.dart';

@immutable
class ConnectivityState {
  const ConnectivityState({
    this.isOffline = false,
    this.justReconnected = false,
    this.pendingOutboxCount = 0,
    this.recoveryTick = 0,
  });

  final bool isOffline;
  final bool justReconnected;
  final int pendingOutboxCount;

  /// Incremented every time the device transitions from offline -> online so
  /// screens watching this tick can automatically re-fetch fresh data.
  final int recoveryTick;

  ConnectivityState copyWith({
    bool? isOffline,
    bool? justReconnected,
    int? pendingOutboxCount,
    int? recoveryTick,
  }) {
    return ConnectivityState(
      isOffline: isOffline ?? this.isOffline,
      justReconnected: justReconnected ?? this.justReconnected,
      pendingOutboxCount: pendingOutboxCount ?? this.pendingOutboxCount,
      recoveryTick: recoveryTick ?? this.recoveryTick,
    );
  }
}

/// Bridge so SafeDio (which lives outside widget trees) can report real network
/// failures/recoveries immediately.
abstract final class ConnectivityBridge {
  static void Function()? _onNetworkError;
  static void Function()? _onNetworkSuccess;

  static void attach({
    required void Function() onNetworkError,
    required void Function() onNetworkSuccess,
  }) {
    _onNetworkError = onNetworkError;
    _onNetworkSuccess = onNetworkSuccess;
  }

  static void reportNetworkError() => _onNetworkError?.call();
  static void reportNetworkSuccess() => _onNetworkSuccess?.call();
}

class ConnectivityController extends Notifier<ConnectivityState> {
  StreamSubscription<List<ConnectivityResult>>? _sub;
  Timer? _reconnectedBannerTimer;
  bool _disposed = false;

  @override
  ConnectivityState build() {
    _disposed = false;
    ConnectivityBridge.attach(
      onNetworkError: _markOfflineFromHttp,
      onNetworkSuccess: _markOnlineFromHttp,
    );
    OfflineOutboxService.attachListener((count) {
      if (!_disposed && state.pendingOutboxCount != count) {
        state = state.copyWith(pendingOutboxCount: count);
      }
    });

    ref.onDispose(() {
      _disposed = true;
      _sub?.cancel();
      _reconnectedBannerTimer?.cancel();
    });

    unawaited(_init());
    return const ConnectivityState();
  }

  Future<void> _init() async {
    final pending = await OfflineOutboxService.pendingCount();
    if (!_disposed) {
      state = state.copyWith(pendingOutboxCount: pending);
    }

    try {
      final initial = await Connectivity().checkConnectivity();
      _applyConnectivityResults(initial);
    } catch (_) {}

    try {
      _sub = Connectivity().onConnectivityChanged.listen(
        _applyConnectivityResults,
        onError: (_) {},
      );
    } catch (_) {}
  }

  void _applyConnectivityResults(List<ConnectivityResult> results) {
    if (_disposed) return;
    final offlineNow =
        results.isEmpty ||
        results.every((r) => r == ConnectivityResult.none);
    if (offlineNow) {
      _reconnectedBannerTimer?.cancel();
      if (!state.isOffline || state.justReconnected) {
        state = state.copyWith(isOffline: true, justReconnected: false);
      }
    } else {
      _handleOnlineTransition();
    }
  }

  void _markOfflineFromHttp() {
    if (_disposed) return;
    _reconnectedBannerTimer?.cancel();
    if (!state.isOffline || state.justReconnected) {
      state = state.copyWith(isOffline: true, justReconnected: false);
    }
  }

  void _markOnlineFromHttp() {
    if (_disposed) return;
    if (state.isOffline) {
      _handleOnlineTransition();
    } else if (state.pendingOutboxCount > 0) {
      unawaited(flushOutbox());
    }
  }

  void _handleOnlineTransition() {
    if (_disposed) return;
    final wasOffline = state.isOffline;
    if (wasOffline) {
      state = state.copyWith(
        isOffline: false,
        justReconnected: true,
        recoveryTick: state.recoveryTick + 1,
      );
      _reconnectedBannerTimer?.cancel();
      _reconnectedBannerTimer = Timer(const Duration(seconds: 4), () {
        if (!_disposed) {
          state = state.copyWith(justReconnected: false);
        }
      });
    }
    unawaited(flushOutbox());
  }

  Future<int> flushOutbox() async {
    try {
      final dio = ref.read(safeDioProvider);
      final sent = await OfflineOutboxService.flush(dio);
      final remaining = await OfflineOutboxService.pendingCount();
      if (!_disposed) {
        state = state.copyWith(
          pendingOutboxCount: remaining,
          recoveryTick: sent > 0 ? state.recoveryTick + 1 : state.recoveryTick,
        );
      }
      return sent;
    } catch (_) {
      return 0;
    }
  }
}

final connectivityStateProvider =
    NotifierProvider<ConnectivityController, ConnectivityState>(
      ConnectivityController.new,
    );
