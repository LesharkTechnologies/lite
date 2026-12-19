import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mall_models.dart';

const _kViewedStoriesPrefsKey = 'mall_viewed_story_ids_v1';
const _kMaxStoredViewedIds = 300;

/// Persists which 24h Mall stories the user has already watched so circular
/// shop rings turn from green to grey and reopen right where the user left off.
class MallStoryProgressStore extends ChangeNotifier {
  MallStoryProgressStore._();
  static final MallStoryProgressStore instance = MallStoryProgressStore._();

  final LinkedHashSet<String> _viewedIds = LinkedHashSet<String>();
  Future<void>? _loadFuture;
  bool _loaded = false;

  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loadFuture ??= _loadFromPrefs();
  }

  Future<void> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_kViewedStoriesPrefsKey) ?? const [];
      _viewedIds.addAll(saved);
    } on Object {
      // Keep in-memory tracking working even if preferences fail.
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  bool isViewed(String storyId) =>
      storyId.isNotEmpty && _viewedIds.contains(storyId);

  bool hasUnviewed(List<MallStory> shopStories) =>
      shopStories.any((s) => !isViewed(s.id));

  /// Returns the index of the first unviewed story in [shopStories], or `0`
  /// when all stories in the group have already been viewed.
  int firstUnviewedIndex(List<MallStory> shopStories) {
    for (var i = 0; i < shopStories.length; i++) {
      if (!isViewed(shopStories[i].id)) return i;
    }
    return 0;
  }

  void markViewed(String storyId) {
    final trimmed = storyId.trim();
    if (trimmed.isEmpty) return;
    final alreadyHad = _viewedIds.remove(trimmed);
    _viewedIds.add(trimmed);
    while (_viewedIds.length > _kMaxStoredViewedIds) {
      _viewedIds.remove(_viewedIds.first);
    }
    if (!alreadyHad) {
      notifyListeners();
    }
    unawaited(_persist());
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _kViewedStoriesPrefsKey,
        _viewedIds.toList(growable: false),
      );
    } on Object {
      // Ignore persistence failures; in-memory state stays intact.
    }
  }
}
