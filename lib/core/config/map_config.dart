abstract final class MapConfig {
  static const String _configuredTileUrl = String.fromEnvironment(
    'MAP_TILE_URL',
    defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  );

  static const String attribution = '© OpenStreetMap contributors';
  static const String attributionUrl =
      'https://www.openstreetmap.org/copyright';
  static const String userAgentPackageName = 'ke.co.ispilo.lite';
  static const double defaultZoom = 16;
  static const double previewHeight = 200;
  static const double minimumZoom = 3;
  static const double maximumZoom = 19;

  static String get tileUrl {
    final uri = Uri.tryParse(_configuredTileUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        !_configuredTileUrl.contains('{z}') ||
        !_configuredTileUrl.contains('{x}') ||
        !_configuredTileUrl.contains('{y}')) {
      throw StateError('MAP_TILE_URL must be a valid HTTPS XYZ tile template');
    }
    return _configuredTileUrl;
  }

  static bool isValidCoordinate(double? latitude, double? longitude) {
    if (latitude == null || longitude == null) return false;
    if (!latitude.isFinite || !longitude.isFinite) return false;
    if (latitude < -90 || latitude > 90) return false;
    if (longitude < -180 || longitude > 180) return false;
    // ISPilo treats the Null Island sentinel as an unavailable saved location.
    if (latitude == 0 && longitude == 0) return false;
    return true;
  }

  static Uri directionsUri(double latitude, double longitude) => Uri.https(
    'www.google.com',
    '/maps/dir/',
    {'api': '1', 'destination': '$latitude,$longitude'},
  );

  static Uri viewUri(double latitude, double longitude, {double zoom = 16}) =>
      Uri(
        scheme: 'https',
        host: 'www.openstreetmap.org',
        path: '/',
        queryParameters: {
          'mlat': '$latitude',
          'mlon': '$longitude',
          'zoom': '${zoom.round()}',
        },
        fragment: 'map=${zoom.round()}/$latitude/$longitude',
      );
}
