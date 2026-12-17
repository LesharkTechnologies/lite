import 'dart:math';

import '../cache/local_json_cache.dart';

/// Remembers which feed items were already shown so refreshes can surface
/// fresh content first and long scrolls never repeat the same post/ad.
///
/// Seen ids are persisted per scope (e.g. `social_for_you`) with a bounded
/// LRU so storage never grows without limit.
class FeedSeenStore {
  FeedSeenStore._();
  static final FeedSeenStore instance = FeedSeenStore._();

  static const int _maxIdsPerScope = 300;
  final Map<String, List<String>> _scopes = {};
  final Set<String> _loaded = {};

  Future<void> _ensureLoaded(String scope) async {
    if (!_loaded.add(scope)) return;
    final data = await LocalJsonCache.readMap('feed_seen_$scope');
    final raw = data?['ids'];
    if (raw is List) {
      _scopes[scope] = raw.map((e) => e.toString()).toList();
    }
  }

  Future<Set<String>> seen(String scope) async {
    await _ensureLoaded(scope);
    return (_scopes[scope] ?? const <String>[]).toSet();
  }

  Future<void> markSeen(String scope, Iterable<String> ids) async {
    await _ensureLoaded(scope);
    final list = _scopes.putIfAbsent(scope, () => <String>[]);
    for (final id in ids) {
      if (id.isEmpty) continue;
      list.remove(id);
      list.add(id);
    }
    if (list.length > _maxIdsPerScope) {
      list.removeRange(0, list.length - _maxIdsPerScope);
    }
    await LocalJsonCache.writeMap('feed_seen_$scope', {'ids': list});
  }
}

abstract final class FeedShuffler {
  static final Random _rng = Random();

  /// Removes duplicate ids while preserving first occurrence.
  static List<T> dedupe<T>(Iterable<T> items, String Function(T) idOf) {
    final seen = <String>{};
    final out = <T>[];
    for (final item in items) {
      final id = idOf(item);
      if (id.isEmpty || seen.add(id)) out.add(item);
    }
    return out;
  }

  /// Items not already in [excludeIds] (used for pagination so a post that is
  /// already on screen is never appended again).
  static List<T> onlyNew<T>(
    Iterable<T> items,
    String Function(T) idOf,
    Set<String> excludeIds,
  ) {
    final out = <T>[];
    final local = <String>{};
    for (final item in items) {
      final id = idOf(item);
      if (id.isEmpty) {
        out.add(item);
        continue;
      }
      if (excludeIds.contains(id) || !local.add(id)) continue;
      out.add(item);
    }
    return out;
  }

  /// Deterministic shuffle: the same [seed] always gives the same order, so a
  /// widget can rebuild freely and only reorders when the seed changes
  /// (pull-to-refresh). Duplicates are removed first.
  static List<T> seededShuffle<T>(
    Iterable<T> items,
    String Function(T) idOf,
    int seed,
  ) {
    final list = dedupe(items, idOf);
    list.shuffle(Random(seed));
    return list;
  }

  /// Randomizes a refreshed page: never-seen items are shuffled to the top,
  /// previously seen items are shuffled and pushed after them.
  static List<T> shuffleForRefresh<T>(
    Iterable<T> items,
    String Function(T) idOf,
    Set<String> alreadySeen,
  ) {
    final unique = dedupe(items, idOf);
    final fresh = <T>[];
    final stale = <T>[];
    for (final item in unique) {
      (alreadySeen.contains(idOf(item)) ? stale : fresh).add(item);
    }
    fresh.shuffle(_rng);
    stale.shuffle(_rng);
    return [...fresh, ...stale];
  }
}
