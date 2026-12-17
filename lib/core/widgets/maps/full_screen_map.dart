import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/map_config.dart';
import 'location_marker.dart';

class FullScreenMap extends StatefulWidget {
  const FullScreenMap({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.title,
    this.description,
    this.county,
    this.town,
    this.initialZoom = MapConfig.defaultZoom,
    this.markerColor = Colors.red,
    this.markerIcon = Icons.location_on_rounded,
    this.showDirections = true,
    this.allowCoordinateCopy = true,
  });

  final double latitude;
  final double longitude;
  final String title;
  final String? description;
  final String? county;
  final String? town;
  final double initialZoom;
  final Color markerColor;
  final IconData markerIcon;
  final bool showDirections;
  final bool allowCoordinateCopy;

  @override
  State<FullScreenMap> createState() => _FullScreenMapState();
}

class _FullScreenMapState extends State<FullScreenMap> {
  final MapController _controller = MapController();

  LatLng get _point => LatLng(widget.latitude, widget.longitude);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _zoom(double delta) {
    final next = (_controller.camera.zoom + delta).clamp(
      MapConfig.minimumZoom,
      MapConfig.maximumZoom,
    );
    _controller.move(_controller.camera.center, next);
  }

  @override
  Widget build(BuildContext context) {
    final location = [
      widget.town?.trim() ?? '',
      widget.county?.trim() ?? '',
    ].where((value) => value.isNotEmpty).join(', ');
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _controller,
            options: MapOptions(
              initialCenter: _point,
              initialZoom: widget.initialZoom,
              minZoom: MapConfig.minimumZoom,
              maxZoom: MapConfig.maximumZoom,
            ),
            children: [
              TileLayer(
                urlTemplate: MapConfig.tileUrl,
                userAgentPackageName: MapConfig.userAgentPackageName,
                maxNativeZoom: 19,
                panBuffer: 0,
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: _point,
                    width: 48,
                    height: 48,
                    child: LocationMarker(
                      color: widget.markerColor,
                      icon: widget.markerIcon,
                    ),
                  ),
                ],
              ),
              const _MapAttribution(),
            ],
          ),
          Positioned(
            right: 12,
            top: 12,
            child: Column(
              children: [
                IconButton.filled(
                  tooltip: 'Zoom in',
                  onPressed: () => _zoom(1),
                  icon: const Icon(Icons.add_rounded),
                ),
                const SizedBox(height: 8),
                IconButton.filled(
                  tooltip: 'Zoom out',
                  onPressed: () => _zoom(-1),
                  icon: const Icon(Icons.remove_rounded),
                ),
                const SizedBox(height: 8),
                IconButton.filled(
                  tooltip: 'Recenter',
                  onPressed: () => _controller.move(_point, widget.initialZoom),
                  icon: const Icon(Icons.my_location_rounded),
                ),
              ],
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      if (location.isNotEmpty) Text(location),
                      if (widget.description?.trim().isNotEmpty == true)
                        Text(
                          widget.description!.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (widget.showDirections)
                            FilledButton.icon(
                              onPressed: () => openMapDirections(
                                widget.latitude,
                                widget.longitude,
                              ),
                              icon: const Icon(Icons.directions_rounded),
                              label: const Text('Directions'),
                            ),
                          if (widget.allowCoordinateCopy)
                            OutlinedButton.icon(
                              onPressed: () => copyMapCoordinates(
                                context,
                                widget.latitude,
                                widget.longitude,
                              ),
                              icon: const Icon(Icons.copy_rounded),
                              label: const Text('Copy coordinates'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MapAttribution extends StatelessWidget {
  const _MapAttribution();

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomRight,
    child: Material(
      color: Colors.white.withValues(alpha: .88),
      child: InkWell(
        onTap: () => launchUrl(Uri.parse(MapConfig.attributionUrl)),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          child: Text(MapConfig.attribution, style: TextStyle(fontSize: 10)),
        ),
      ),
    ),
  );
}

Future<void> openMapDirections(double latitude, double longitude) async {
  final directions = MapConfig.directionsUri(latitude, longitude);
  if (await canLaunchUrl(directions) &&
      await launchUrl(directions, mode: LaunchMode.externalApplication)) {
    return;
  }
  await launchUrl(
    MapConfig.viewUri(latitude, longitude),
    mode: LaunchMode.platformDefault,
  );
}

Future<void> showLocationMap(
  BuildContext context, {
  required double latitude,
  required double longitude,
  required String title,
  String? description,
  String? county,
  String? town,
  Color markerColor = Colors.red,
  IconData markerIcon = Icons.location_on_rounded,
  bool showDirections = true,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => FullScreenMap(
        latitude: latitude,
        longitude: longitude,
        title: title,
        description: description,
        county: county,
        town: town,
        markerColor: markerColor,
        markerIcon: markerIcon,
        showDirections: showDirections,
      ),
    ),
  );
}

Future<void> copyMapCoordinates(
  BuildContext context,
  double latitude,
  double longitude,
) async {
  await Clipboard.setData(
    ClipboardData(
      text: '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}',
    ),
  );
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Coordinates copied.')));
  }
}
