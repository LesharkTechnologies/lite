import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app_lock.dart';

/// App-only (`!kIsWeb`) device-local PIN + biometric (fingerprint) gate for
/// Admin soft-logout.
///
/// The PIN hash and salt live in encrypted Keychain/Keystore storage via
/// [FlutterSecureStorage] while keeping the server session intact on soft-lock.
class AdminPinLock {
  AdminPinLock({FlutterSecureStorage? storage, AppLock? appLock})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          ),
      _appLock = appLock ?? AppLock();

  static const _pinKeyPrefix = 'admin_pin_hash_';
  static const _softLockKey = 'admin_soft_locked';

  final FlutterSecureStorage _storage;
  final AppLock _appLock;

  bool get isSupported => !kIsWeb;

  Future<bool> hasPin(String userId) async {
    if (!isSupported || userId.trim().isEmpty) return false;
    final stored = await _storage.read(key: '$_pinKeyPrefix${userId.trim()}');
    return stored != null && stored.contains(':');
  }

  Future<void> setPin(String userId, String pin) async {
    if (!isSupported) return;
    final clean = pin.trim();
    if (clean.length < 4 || clean.length > 6) {
      throw ArgumentError('PIN must be 4 to 6 digits');
    }
    final rng = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final salt = base64UrlEncode(saltBytes);
    final digest = _stretchedDigest(salt, clean);
    await _storage.write(
      key: '$_pinKeyPrefix${userId.trim()}',
      value: '$salt:$digest',
    );
  }

  Future<bool> verifyPin(String userId, String pin) async {
    if (!isSupported || userId.trim().isEmpty) return false;
    final stored = await _storage.read(key: '$_pinKeyPrefix${userId.trim()}');
    if (stored == null || !stored.contains(':')) return false;
    final parts = stored.split(':');
    if (parts.length != 2) return false;
    final expected = _stretchedDigest(parts[0], pin.trim());
    return _constantTimeEquals(parts[1], expected);
  }

  Future<void> clearPin(String userId) async {
    if (!isSupported || userId.trim().isEmpty) return;
    await _storage.delete(key: '$_pinKeyPrefix${userId.trim()}');
  }

  Future<bool> isSoftLocked() async {
    if (!isSupported) return false;
    return (await _storage.read(key: _softLockKey)) == 'true';
  }

  Future<void> setSoftLocked(bool locked) async {
    if (!isSupported) return;
    if (locked) {
      await _storage.write(key: _softLockKey, value: 'true');
    } else {
      await _storage.delete(key: _softLockKey);
    }
  }

  Future<bool> isBiometricAvailable() async {
    if (!isSupported) return false;
    return _appLock.isAvailable();
  }

  Future<bool> authenticateBiometric() async {
    if (!isSupported) return false;
    return _appLock.authenticate(
      reason: 'Unlock Ispilo Admin with fingerprint or biometrics',
    );
  }

  String _stretchedDigest(String salt, String pin) {
    var state = utf8.encode('$salt|$pin|ispilo-admin-pin-v1');
    var h1 = 0x811c9dc5;
    var h2 = 0x01000193;
    for (var round = 0; round < 1000; round++) {
      for (final b in state) {
        h1 ^= b;
        h1 = (h1 * 0x01000193) & 0xffffffff;
        h2 = ((h2 << 5) - h2 + b + round) & 0xffffffff;
      }
      state = utf8.encode('$h1:$h2:$salt');
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}

/// Masks sensitive strings keeping initials and endings with `xxxx` in the middle.
String maskPrivateRecord(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final runes = trimmed.runes.toList(growable: false);
  final n = runes.length;
  if (n <= 2) return 'xxxx';
  if (n <= 4) {
    return '${String.fromCharCode(runes.first)}xxxx${String.fromCharCode(runes.last)}';
  }
  final start = String.fromCharCodes(runes.take(2));
  final end = String.fromCharCodes(runes.skip(n - 2));
  return '${start}xxxx$end';
}
