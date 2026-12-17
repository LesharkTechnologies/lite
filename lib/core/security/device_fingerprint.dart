import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Generates and persists a stable per-install device identifier for
/// anti-fraud device fingerprinting (`X-Device-Fingerprint` header).
class DeviceFingerprintService {
  DeviceFingerprintService._();

  static const _storageKey = 'ispilo_device_fingerprint_id';
  static const _secureStorage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  static String? _cached;

  static String get platformName =>
      kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase();

  static String get deviceLabel =>
      kIsWeb ? 'Web Browser' : '${defaultTargetPlatform.name} App';

  static Future<String> getFingerprint() async {
    if (_cached != null && _cached!.isNotEmpty) return _cached!;

    String? existing;
    try {
      if (kIsWeb) {
        final prefs = await SharedPreferences.getInstance();
        existing = prefs.getString(_storageKey);
      } else {
        existing = await _secureStorage.read(key: _storageKey);
      }
    } catch (_) {}

    if (existing != null && existing.trim().isNotEmpty) {
      _cached = existing.trim();
      return _cached!;
    }

    final created = '${platformName}_${const Uuid().v4()}';
    _cached = created;
    try {
      if (kIsWeb) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_storageKey, created);
      } else {
        await _secureStorage.write(key: _storageKey, value: created);
      }
    } catch (_) {}
    return created;
  }
}
