import 'dart:async';
import 'dart:collection';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import '../../core/cache/media_local_store.dart';
import '../../core/cache/video_file_controller.dart';
import '../../core/network/media_ticket_manager.dart';
import '../../core/network/media_url_policy.dart';

const _kSavedPositionsKey = 'ispilo_video_positions_v1';
const _kUserMutedKey = 'ispilo_video_user_muted_v1';
const _kMaxPooledControllers = 7;

class _PooledVideo {
  const _PooledVideo(this.controller, this.expiresAt);
  final VideoPlayerController controller;
  final DateTime? expiresAt;
}

/// Three-controller LRU pool keyed by permanent media identity. Temporary
/// ticket URLs are used only when constructing a player and are never stored.
class SocialVideoPool {
  SocialVideoPool._();
  static final SocialVideoPool instance = SocialVideoPool._();

  final LinkedHashMap<String, _PooledVideo> _pool = LinkedHashMap();
  final Map<String, Future<VideoPlayerController>> _inFlight = {};
  final Map<String, Duration> _positions = {};
  final Map<String, VoidCallback> _listeners = {};
  List<String> _orderedFeedUrls = const [];
  bool _legacyPositionsRemoved = false;
  bool _userMuted = false;
  bool _mutedLoaded = false;
  int _sessionEpoch = 0;

  void setFeedOrder(List<String> urls) {
    _orderedFeedUrls = List<String>.unmodifiable(urls);
  }

  void preloadNextFor(String currentUrl, MediaTicketManager tickets) {
    preloadNext(_orderedFeedUrls, currentUrl, tickets);
  }

  Future<void> _removeLegacyPersistentHistory() async {
    if (_legacyPositionsRemoved) return;
    _legacyPositionsRemoved = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kSavedPositionsKey);
      if (!_mutedLoaded) {
        _mutedLoaded = true;
        _userMuted = prefs.getBool(_kUserMutedKey) ?? false;
      }
    } on Object {
      // Private playback history remains memory-only even if cleanup fails.
    }
  }

  Duration savedPosition(String url) => _positions[url] ?? Duration.zero;

  /// Persistent sound preference shared by feed and profile videos. Videos
  /// start with sound until the viewer explicitly mutes one.
  bool get userMuted => _userMuted;

  void setUserMuted(bool muted) {
    _userMuted = muted;
    _mutedLoaded = true;
    unawaited(
      SharedPreferences.getInstance().then(
        (prefs) => prefs.setBool(_kUserMutedKey, muted),
        onError: (_) {},
      ),
    );
  }

  Future<VideoPlayerController> acquire(
    Uri originalUri,
    MediaTicketManager tickets,
  ) async {
    await _removeLegacyPersistentHistory();
    final key = originalUri.toString();
    final existing = _pool.remove(key);
    if (existing != null) {
      final usable =
          !existing.controller.value.hasError &&
          existing.controller.value.isInitialized &&
          (existing.expiresAt == null ||
              existing.expiresAt!.isAfter(
                DateTime.now().toUtc().add(const Duration(seconds: 30)),
              ));
      if (usable) {
        _pool[key] = existing;
        return existing.controller;
      }
      _disposeEntry(key, existing.controller);
    }
    final pending = _inFlight[key];
    if (pending != null) return pending;
    final epoch = _sessionEpoch;
    final future = _createAndInit(originalUri, key, tickets, epoch);
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight[key], future)) _inFlight.remove(key);
    }
  }

  Future<VideoPlayerController> recover(
    Uri originalUri,
    MediaTicketManager tickets,
  ) async {
    final key = originalUri.toString();
    final old = _pool.remove(key);
    final position = old?.controller.value.position ?? _positions[key];
    final wasPlaying = old?.controller.value.isPlaying ?? false;
    final volume = old?.controller.value.volume ?? 0;
    final speed = old?.controller.value.playbackSpeed ?? 1;
    if (old != null) _disposeEntry(key, old.controller);
    return _createAndInit(
      originalUri,
      key,
      tickets,
      _sessionEpoch,
      forceRefresh: true,
      restorePosition: position,
      restorePlaying: wasPlaying,
      restoreVolume: volume,
      restoreSpeed: speed,
    );
  }

  Future<VideoPlayerController> _createAndInit(
    Uri originalUri,
    String key,
    MediaTicketManager tickets,
    int epoch, {
    bool forceRefresh = false,
    Duration? restorePosition,
    bool restorePlaying = false,
    double restoreVolume = 0,
    double restoreSpeed = 1,
  }) async {
    final localPath = await MediaLocalStore.instance.getLocalFilePath(
      key,
      tier: MediaStorageTier.ephemeralCache,
    );
    VideoPlayerController? controller;
    DateTime? expiresAt;
    if (localPath != null) {
      controller = createLocalVideoController(localPath);
    }
    if (controller == null) {
      final resolved = await tickets.resolveDetailed(
        originalUri,
        forceRefresh: forceRefresh,
      );
      if (epoch != _sessionEpoch) throw StateError('Media session changed');
      expiresAt = resolved.expiresAt;
      controller = VideoPlayerController.networkUrl(
        resolved.uri,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: false),
      );
      // Silently cache the video in the background so future views don't re-hit R2.
      unawaited(
        MediaLocalStore.instance
            .downloadToFile(
              key,
              resolved.uri,
              tier: MediaStorageTier.ephemeralCache,
            )
            .catchError((_) => null),
      );
    }
    try {
      await controller.initialize();
      if (epoch != _sessionEpoch) throw StateError('Media session changed');
      await controller.setLooping(true);
      await controller.setVolume(restoreVolume);
      await controller.setPlaybackSpeed(restoreSpeed);
      final resumeAt = restorePosition ?? _positions[key] ?? Duration.zero;
      final duration = controller.value.duration;
      if (resumeAt > const Duration(seconds: 1) &&
          duration > const Duration(seconds: 3) &&
          resumeAt < duration - const Duration(seconds: 2)) {
        await controller.seekTo(resumeAt);
      }
      if (restorePlaying) await controller.play();
      void listener() {
        final value = controller!.value;
        if (value.isInitialized &&
            !value.hasError &&
            value.position > Duration.zero) {
          _positions[key] = value.position;
        }
      }

      controller.addListener(listener);
      _listeners[key] = listener;
      _pool[key] = _PooledVideo(controller, expiresAt);
      _evictIfNeeded(protectedKey: key);
      return controller;
    } catch (_) {
      await controller.dispose();
      rethrow;
    }
  }

  void _evictIfNeeded({required String protectedKey}) {
    while (_pool.length > _kMaxPooledControllers) {
      final oldestKey = _pool.keys.firstWhere(
        (key) =>
            key != protectedKey &&
            !(_pool[key]?.controller.value.isPlaying ?? false),
        orElse: () => _pool.keys.first,
      );
      if (oldestKey == protectedKey) break;
      final removed = _pool.remove(oldestKey);
      if (removed != null) _disposeEntry(oldestKey, removed.controller);
    }
  }

  void _disposeEntry(String key, VideoPlayerController controller) {
    final listener = _listeners.remove(key);
    if (listener != null) controller.removeListener(listener);
    if (controller.value.isInitialized &&
        controller.value.position > Duration.zero) {
      _positions[key] = controller.value.position;
    }
    unawaited(controller.dispose());
  }

  void pauseAllExcept(String? stableUrl) {
    for (final entry in _pool.entries) {
      if (entry.key != stableUrl && entry.value.controller.value.isPlaying) {
        unawaited(entry.value.controller.pause());
      }
    }
  }

  void preloadNext(
    List<String> orderedFeedUrls,
    String currentUrl,
    MediaTicketManager tickets,
  ) {
    final index = orderedFeedUrls.indexOf(currentUrl);
    if (index < 0 || index + 1 >= orderedFeedUrls.length) return;
    for (final nextUrl in orderedFeedUrls.skip(index + 1).take(5)) {
      if (_pool.length + _inFlight.length >= _kMaxPooledControllers) break;
      if (_pool.containsKey(nextUrl) || _inFlight.containsKey(nextUrl)) {
        continue;
      }
      final parsed = MediaUrlPolicy.parse(nextUrl);
      if (parsed == null) continue;
      unawaited(
        acquire(parsed.original, tickets).then((_) {}, onError: (_) {}),
      );
    }
  }

  Future<void> clearSession() async {
    _sessionEpoch++;
    for (final entry in _pool.entries.toList()) {
      _disposeEntry(entry.key, entry.value.controller);
    }
    _pool.clear();
    _inFlight.clear();
    _positions.clear();
    _listeners.clear();
    _orderedFeedUrls = const [];
  }
}

typedef VoidCallback = void Function();
