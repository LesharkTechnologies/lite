import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class LiveLocationResult {
  const LiveLocationResult({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
  });

  final double latitude;
  final double longitude;
  final double accuracyMeters;
}

class LiveLocationFailure implements Exception {
  const LiveLocationFailure(
    this.message, {
    this.openAppSettings = false,
    this.openLocationSettings = false,
  });

  final String message;
  final bool openAppSettings;
  final bool openLocationSettings;
}

/// Captures the user's actual device GPS / browser location by triggering the
/// native app-level (Android/iOS) or browser-level (Chrome) permission prompt.
class LiveLocationService {
  const LiveLocationService._();

  static Future<LiveLocationResult> captureCurrentLocation() async {
    if (!kIsWeb) {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw const LiveLocationFailure(
          'Location services are turned off on this device. Turn on Location/GPS and try again.',
          openLocationSettings: true,
        );
      }
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw LiveLocationFailure(
        kIsWeb
            ? 'Location access was dismissed in your browser. Click the lock/site-settings icon in Chrome and allow Location.'
            : 'Location permission was denied. Tap Share again and allow location access.',
      );
    }

    if (permission == LocationPermission.deniedForever) {
      throw LiveLocationFailure(
        kIsWeb
            ? 'Location is blocked for this site in Chrome. Click the lock/tune icon next to the URL, set Location to Allow, and try again.'
            : 'Location permission is disabled for Ispilo. Open App Settings to allow location access.',
        openAppSettings: !kIsWeb,
      );
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );

    return LiveLocationResult(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMeters: position.accuracy,
    );
  }

  static Future<void> openAppSettings() async {
    if (!kIsWeb) {
      await Geolocator.openAppSettings();
    }
  }

  static Future<void> openLocationSettings() async {
    if (!kIsWeb) {
      await Geolocator.openLocationSettings();
    }
  }
}
