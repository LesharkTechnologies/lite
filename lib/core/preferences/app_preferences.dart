import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum TextSizeOption { small, normal, big }

enum AppLocaleOption {
  enKe('en-KE', 'English', 'EN'),
  swKe('sw-KE', 'Kiswahili', 'SW');

  const AppLocaleOption(this.code, this.label, this.shortLabel);
  final String code;
  final String label;
  final String shortLabel;

  bool get isSwahili => this == AppLocaleOption.swKe;
}

enum TechnicianAvailabilityStatus {
  available('available', 'Available Now', 'Accepting new installation jobs'),
  busy('busy', 'Busy / On Job', 'Currently on site with a client'),
  offDuty('off_duty', 'Off-Duty', 'Not taking new jobs right now');

  const TechnicianAvailabilityStatus(this.apiValue, this.label, this.subtitle);
  final String apiValue;
  final String label;
  final String subtitle;
}

extension TextSizeOptionX on TextSizeOption {
  double get scale => switch (this) {
    TextSizeOption.small => 0.92,
    TextSizeOption.normal => 1.0,
    TextSizeOption.big => 1.15,
  };

  String get label => switch (this) {
    TextSizeOption.small => 'Small',
    TextSizeOption.normal => 'Normal',
    TextSizeOption.big => 'Big',
  };
}

/// Non-sensitive preferences. Tokens and PII never live here.
class AppPreferences {
  AppPreferences(this._prefs);

  static const _themeKey = 'settings.theme_mode';
  static const _textSizeKey = 'settings.text_size';
  static const _appLockKey = 'settings.app_lock';
  static const _privacyShieldKey = 'settings.privacy_shield';
  static const _countyKey = 'discovery.county';
  static const _localeKey = 'settings.locale';
  static const _recentSearchesKey = 'search.recent_queries';
  static const _techAvailabilityKey = 'technician.availability_status';
  static const _inAppNotifKey = 'settings.in_app_notifications';
  static const _notifCategoriesKey = 'settings.notification_categories';

  static const List<String> defaultNotificationCategories = [
    'messages',
    'jobs',
    'quotations',
    'social',
    'system',
  ];

  final SharedPreferences _prefs;

  /// Exposes the same non-sensitive preference store to public-data caches.
  SharedPreferences get sharedPreferences => _prefs;

  static Future<AppPreferences> load() async {
    return AppPreferences(await SharedPreferences.getInstance());
  }

  ThemeMode get themeMode {
    final raw = _prefs.getString(_themeKey);
    return ThemeMode.values.firstWhere(
      (mode) => mode.name == raw,
      orElse: () => ThemeMode.light,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    await _prefs.setString(_themeKey, mode.name);
  }

  TextSizeOption get textSize {
    final raw = _prefs.getString(_textSizeKey);
    return TextSizeOption.values.firstWhere(
      (option) => option.name == raw,
      orElse: () => TextSizeOption.normal,
    );
  }

  Future<void> setTextSize(TextSizeOption option) async {
    await _prefs.setString(_textSizeKey, option.name);
  }

  bool get appLockEnabled => _prefs.getBool(_appLockKey) ?? false;
  bool get privacyShieldEnabled => _prefs.getBool(_privacyShieldKey) ?? false;

  String? get selectedCounty => _prefs.getString(_countyKey);

  Future<void> setSelectedCounty(String? county) async {
    if (county == null || county.trim().isEmpty) {
      await _prefs.remove(_countyKey);
    } else {
      await _prefs.setString(_countyKey, county.trim());
    }
  }

  Future<void> setAppLockEnabled(bool enabled) async {
    await _prefs.setBool(_appLockKey, enabled);
  }

  Future<void> setPrivacyShieldEnabled(bool enabled) async {
    await _prefs.setBool(_privacyShieldKey, enabled);
  }

  AppLocaleOption get locale {
    final raw = _prefs.getString(_localeKey);
    return AppLocaleOption.values.firstWhere(
      (item) => item.code == raw || item.name == raw,
      orElse: () => AppLocaleOption.enKe,
    );
  }

  Future<void> setLocale(AppLocaleOption option) async {
    await _prefs.setString(_localeKey, option.code);
  }

  List<String> get recentSearches =>
      _prefs.getStringList(_recentSearchesKey) ?? const [];

  Future<void> addRecentSearch(String query) async {
    final clean = query.trim();
    if (clean.length < 2) return;
    final current = List<String>.from(recentSearches)
      ..removeWhere((item) => item.toLowerCase() == clean.toLowerCase())
      ..insert(0, clean);
    if (current.length > 8) {
      current.removeRange(8, current.length);
    }
    await _prefs.setStringList(_recentSearchesKey, current);
  }

  Future<void> clearRecentSearches() async {
    await _prefs.remove(_recentSearchesKey);
  }

  TechnicianAvailabilityStatus get technicianAvailability {
    final raw = _prefs.getString(_techAvailabilityKey);
    return TechnicianAvailabilityStatus.values.firstWhere(
      (item) => item.apiValue == raw || item.name == raw,
      orElse: () => TechnicianAvailabilityStatus.available,
    );
  }

  Future<void> setTechnicianAvailability(
    TechnicianAvailabilityStatus status,
  ) async {
    await _prefs.setString(_techAvailabilityKey, status.apiValue);
  }

  /// Disabled by default so in-app popups only appear when enabled by the user;
  /// unread badges always stay active.
  bool get inAppNotificationsEnabled => _prefs.getBool(_inAppNotifKey) ?? false;

  Future<void> setInAppNotificationsEnabled(bool enabled) async {
    await _prefs.setBool(_inAppNotifKey, enabled);
  }

  Set<String> get enabledNotificationCategories {
    final stored = _prefs.getStringList(_notifCategoriesKey);
    if (stored == null) return defaultNotificationCategories.toSet();
    return stored.toSet();
  }

  Future<void> setNotificationCategory(String category, bool enabled) async {
    final next = Set<String>.from(enabledNotificationCategories);
    if (enabled) {
      next.add(category);
    } else {
      next.remove(category);
    }
    await _prefs.setStringList(_notifCategoriesKey, next.toList(growable: false));
  }
}
