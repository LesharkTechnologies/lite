import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ispilo_lite/core/config/map_config.dart';
import 'package:ispilo_lite/core/widgets/maps/full_screen_map.dart';
import 'package:ispilo_lite/core/widgets/maps/location_marker.dart';
import 'package:ispilo_lite/core/widgets/maps/location_preview.dart';
import 'package:ispilo_lite/core/widgets/maps/map_error_placeholder.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('map configuration', () {
    test('validates finite coordinate ranges and missing sentinel', () {
      expect(MapConfig.isValidCoordinate(-1, 36), isTrue);
      expect(MapConfig.isValidCoordinate(91, 36), isFalse);
      expect(MapConfig.isValidCoordinate(-1, 181), isFalse);
      expect(MapConfig.isValidCoordinate(double.nan, 36), isFalse);
      expect(MapConfig.isValidCoordinate(0, 0), isFalse);
      expect(MapConfig.isValidCoordinate(null, 36), isFalse);
    });

    test('builds directions and browser fallback URLs', () {
      final directions = MapConfig.directionsUri(-1, 36);
      expect(directions.scheme, 'https');
      expect(directions.host, 'www.google.com');
      expect(directions.queryParameters['destination'], '-1.0,36.0');

      final fallback = MapConfig.viewUri(-1, 36);
      expect(fallback.host, 'www.openstreetmap.org');
      expect(fallback.fragment, contains('-1.0/36.0'));
    });

    test('uses an HTTPS configurable XYZ tile template', () {
      expect(MapConfig.tileUrl, startsWith('https://'));
      expect(MapConfig.tileUrl, contains('{z}'));
      expect(MapConfig.tileUrl, contains('{x}'));
      expect(MapConfig.tileUrl, contains('{y}'));
    });
  });

  testWidgets('renders a valid coordinate and marker', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LocationPreview(
            latitude: -1,
            longitude: 36,
            title: 'Synthetic customer location',
            interactive: false,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byType(LocationMarker), findsOneWidget);
    final layer = tester.widget<MarkerLayer>(find.byType(MarkerLayer));
    expect(layer.markers.single.point, const LatLng(-1, 36));
  });

  testWidgets('shows missing and invalid location states', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            LocationPreview(latitude: null, longitude: null, height: 80),
            LocationPreview(latitude: 95, longitude: 36, height: 80),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Location unavailable'), findsOneWidget);
    expect(find.text('Invalid location'), findsOneWidget);
    expect(find.byType(FlutterMap), findsNothing);
  });

  testWidgets('does not expose unauthorized coordinates', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LocationPreview(
          latitude: -1,
          longitude: 36,
          title: 'Restricted location',
          authorized: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Restricted location'), findsNothing);
    expect(find.byType(FlutterMap), findsNothing);
  });

  testWidgets('opens and disposes the full-screen map repeatedly', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LocationPreview(
            latitude: -1,
            longitude: 36,
            title: 'Customer location',
            interactive: false,
          ),
        ),
      ),
    );
    await tester.pump();

    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.tap(find.text('View map'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(FullScreenMap), findsOneWidget);
      expect(find.byTooltip('Zoom in'), findsOneWidget);
      expect(find.byTooltip('Zoom out'), findsOneWidget);
      expect(find.byTooltip('Recenter'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(FullScreenMap), findsNothing);
    }
  });

  testWidgets('map failure placeholder does not block surrounding UI', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            Text('Job details remain visible'),
            MapErrorPlaceholder(
              message: 'Map temporarily unavailable',
              height: 100,
            ),
          ],
        ),
      ),
    );
    expect(find.text('Job details remain visible'), findsOneWidget);
    expect(find.text('Map temporarily unavailable'), findsOneWidget);
  });
}
