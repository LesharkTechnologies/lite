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
const _kMaxPooledControllers = 6;
const _kPreloadAheadCount = 2;

/// Time offset used to decode a first frame so paused videos show a real
/// picture ("cover") instead of a black rectangle.
const _kCoverFrameOffset = Duration(milliseconds: 120);

class _PooledVideo {
  const _PooledVideo(this.controller, this.expiresAt);
  final VideoPlayerController controller;
  final DateTime? expiresAt;
}

/// LRU pool of video controllers.
///
/// Controllers are keyed by **surface + permanent media identity**
/// (`feed|https://…`). Each screen family (home, feed, reels, detail…) owns
/// its own controller for the same video, so two screens never fight over one
/// native player (which caused black pictures with audio still playing) and
/// playback position on one surface never leaks into another.
///
/// A controller that a visible tile has "leased" ([retain]) is never evicted
/// or disposed by the pool. Temporary ticket URLs are used only when
/// constructing a player and are never stored.
class SocialVideoPool {
  SocialVideoPool._();
  static final SocialVideoPool instance = SocialVideoPool._();

  final LinkedHashMap<String, _PooledVideo> _pool = LinkedHashMap();
  final Map<String, Future<VideoPlayerController>> _inFlight = {};
  final Map<String, Duration> _positions = {};
  final Map<String, VoidCallback> _listeners = {};
  final Map<String, int> _leases = {};
  final Map<String, double> _visibleCenterDistances = {};
  final Set<VoidCallback> _winnerListeners = {};
  final Map<String, List<String>> _orderedBySurface = {};
  String? _winnerId;
  bool _legacyPositionsRemoved = false;
  bool _userMuted = false;
  bool _mutedLoaded = false;
  int _sessionEpoch = 0;

  /// Builds the pool key for [url] on [surface].
  static String keyFor(String surface, String url) => '$surface|$url';

  // ---------------------------------------------------------------------------
  // Leases: a visible tile retains its controller so it can never be evicted.
  // ---------------------------------------------------------------------------
  void retain(String key) => _leases[key] = (_leases[key] ?? 0) + 1;

  void release(String key) {
    final next = (_leases[key] ?? 0) - 1;
    if (next <= 0) {
      _leases.remove(key);
    } else {
      _leases[key] = next;
    }
  }

  bool _isLeased(String key) => (_leases[key] ?? 0) > 0;

  // ---------------------------------------------------------------------------
  // Single inline winner election (the tile closest to viewport centre plays).
  // ---------------------------------------------------------------------------

  /// Id of the single inline feed tile currently closest to viewport centre.
  String? get activeFeedWinnerId => _winnerId;

  /// Backwards-compatible alias for inline feed tiles keyed by media URL.
  String? get activeFeedWinnerUrl => _winnerId;

  void addWinnerListener(VoidCallback listener) =>
      _winnerListeners.add(listener);

  void removeWinnerListener(VoidCallback listener) =>
      _winnerListeners.remove(listener);

  /// Reports a candidate inline tile's distance to viewport centre (or `null`
  /// when scrolled outside the playable band) and elects one winner so two
  /// visible videos never fight over audio/decoder focus.
  void reportViewportDistance(String tileId, double? distanceToCenter) {
    if (distanceToCenter == null) {
      if (!_visibleCenterDistances.containsKey(tileId)) return;
      _visibleCenterDistances.remove(tileId);
    } else {
      _visibleCenterDistances[tileId] = distanceToCenter;
    }
    String? bestId;
    var bestDistance = double.infinity;
    for (final entry in _visibleCenterDistances.entries) {
      if (entry.value < bestDistance) {
        bestDistance = entry.value;
        bestId = entry.key;
      }
    }
    if (bestId == _winnerId) return;
    _winnerId = bestId;
    for (final listener in List<VoidCallback>.from(_winnerListeners)) {
      listener();
    }
  }

  void clearViewportWinners() {
    if (_visibleCenterDistances.isEmpty && _winnerId == null) return;
    _visibleCenterDistances.clear();
    _winnerId = null;
    for (final listener in List<VoidCallback>.from(_winnerListeners)) {
      listener();
    }
  }

  // ---------------------------------------------------------------------------
  // Preload order per surface.
  // ---------------------------------------------------------------------------
  void setFeedOrder(List<String> urls, {String surface = 'feed'}) {
    _orderedBySurface[surface] = List<String>.unmodifiable(urls);
  }

  void preloadNextFor(
    String currentUrl,
    MediaTicketManager tickets, {
    String surface = 'feed',
  }) {
    preloadNext(
      _orderedBySurface[surface] ?? const [],
      currentUrl,
      tickets,
      surface: surface,
    );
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

  Duration savedPosition(String key) => _positions[key] ?? Duration.zero;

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
    MediaTicketManager tickets, {
    String surface = 'feed',
  }) async {
    await _removeLegacyPersistentHistory();
    final key = keyFor(surface, originalUri.toString());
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
    MediaTicketManager tickets, {
    String surface = 'feed',
  }) async {
    final key = keyFor(surface, originalUri.toString());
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
    // The on-disk media cache is shared across surfaces (keyed by raw URL).
    final cacheKey = originalUri.toString();
    final localPath = await MediaLocalStore.instance.getLocalFilePath(
      cacheKey,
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
              cacheKey,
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
      } else if (!restorePlaying && duration > _kCoverFrameOffset * 4) {
        // Decode a real first frame so the paused video shows a picture.
        try {
          await controller.seekTo(_kCoverFrameOffset);
        } on Object {
          // Cover frame is best-effort.
        }
      }
      if (restorePlaying) await controller.play();
      void listener() {
        final value = controller!.value;
        if (value.isInitialized &&
            !value.hasError &&
            value.position > _kCoverFrameOffset) {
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
      String? victim;
      for (final key in _pool.keys) {
        if (key == protectedKey) continue;
        if (_isLeased(key)) continue;
        if (_pool[key]?.controller.value.isPlaying ?? false) continue;
        victim = key;
        break;
      }
      if (victim == null) break;
      final removed = _pool.remove(victim);
      if (removed != null) _disposeEntry(victim, removed.controller);
    }
  }

  void _disposeEntry(String key, VideoPlayerController controller) {
    final listener = _listeners.remove(key);
    if (listener != null) controller.removeListener(listener);
    if (controller.value.isInitialized &&
        controller.value.position > _kCoverFrameOffset) {
      _positions[key] = controller.value.position;
    }
    unawaited(controller.dispose());
  }

  /// Pauses every pooled controller except [poolKey].
  void pauseAllExcept(String? poolKey) {
    for (final entry in _pool.entries) {
      if (entry.key != poolKey && entry.value.controller.value.isPlaying) {
        unawaited(entry.value.controller.pause());
      }
    }
  }

  void preloadNext(
    List<String> orderedFeedUrls,
    String currentUrl,
    MediaTicketManager tickets, {
    String surface = 'feed',
  }) {
    final index = orderedFeedUrls.indexOf(currentUrl);
    if (index < 0 || index + 1 >= orderedFeedUrls.length) return;
    for (final nextUrl in orderedFeedUrls
        .skip(index + 1)
        .take(_kPreloadAheadCount)) {
      final parsed = MediaUrlPolicy.parse(nextUrl);
      if (parsed == null) continue;
      final key = keyFor(surface, parsed.original.toString());
      if (_pool.containsKey(key) || _inFlight.containsKey(key)) continue;
      if (_pool.length + _inFlight.length >= _kMaxPooledControllers) break;
      unawaited(
        acquire(
          parsed.original,
          tickets,
          surface: surface,
        ).then((_) {}, onError: (_) {}),
      );
    }
  }

  /// Pauses and rewinds every controller on [surface] (even currently mounted
  /// ones beneath a pushed route) and disposes un-leased entries so playback
  /// position never leaks across Home and ISPilo Social.
  void pauseAndResetSurface(String surface) {
    final prefix = '$surface|';
    for (final entry in _pool.entries.toList()) {
      if (!entry.key.startsWith(prefix)) continue;
      final c = entry.value.controller;
      if (c.value.isPlaying) {
        unawaited(c.pause());
      }
      if (_isLeased(entry.key)) {
        if (c.value.isInitialized &&
            c.value.duration > _kCoverFrameOffset * 4) {
          unawaited(c.seekTo(_kCoverFrameOffset).catchError((_) {}));
        } else if (c.value.isInitialized) {
          unawaited(c.seekTo(Duration.zero).catchError((_) {}));
        }
      } else {
        final removed = _pool.remove(entry.key);
        if (removed != null) _disposeEntry(entry.key, removed.controller);
      }
    }
    _positions.removeWhere((key, _) => key.startsWith(prefix));
  }

  /// Disposes every un-leased controller of [surface] and forgets its saved
  /// positions, so the next visit starts every video from the beginning.
  void disposeSurface(String surface) {
    pauseAndResetSurface(surface);
    _orderedBySurface.remove(surface);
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
    _leases.clear();
    _visibleCenterDistances.clear();
    _winnerId = null;
    _orderedBySurface.clear();
  }
}

typedef VoidCallback = void Function();
