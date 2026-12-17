import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../theme/app_tokens.dart';
import '../../config/map_config.dart';
import 'full_screen_map.dart';
import 'location_marker.dart';
import 'map_error_placeholder.dart';

class LocationPreview extends StatefulWidget {
  const LocationPreview({
    super.key,
    required this.latitude,
    required this.longitude,
    this.title = 'Saved location',
    this.description,
    this.county,
    this.town,
    this.height = MapConfig.previewHeight,
    this.initialZoom = MapConfig.defaultZoom,
    this.markerColor = Colors.red,
    this.markerIcon = Icons.location_on_rounded,
    this.allowFullScreen = true,
    this.showDirections = false,
    this.allowCoordinateCopy = false,
    this.interactive = true,
    this.authorized = true,
    this.loading = false,
  });

  final double? latitude;
  final double? longitude;
  final String title;
  final String? description;
  final String? county;
  final String? town;
  final double height;
  final double initialZoom;
  final Color markerColor;
  final IconData markerIcon;
  final bool allowFullScreen;
  final bool showDirections;
  final bool allowCoordinateCopy;
  final bool interactive;
  final bool authorized;
  final bool loading;

  @override
  State<LocationPreview> createState() => _LocationPreviewState();
}

class _LocationPreviewState extends State<LocationPreview> {
  int _tileErrors = 0;
  int _retryKey = 0;

  bool get _valid =>
      MapConfig.isValidCoordinate(widget.latitude, widget.longitude);

  void _openFullScreen() {
    if (!_valid || !widget.authorized || !widget.allowFullScreen) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FullScreenMap(
          latitude: widget.latitude!,
          longitude: widget.longitude!,
          title: widget.title,
          description: widget.description,
          county: widget.county,
          town: widget.town,
          initialZoom: widget.initialZoom,
          markerColor: widget.markerColor,
          markerIcon: widget.markerIcon,
          showDirections: widget.showDirections,
          allowCoordinateCopy: widget.allowCoordinateCopy,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.authorized) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final location = [
      widget.town?.trim() ?? '',
      widget.county?.trim() ?? '',
    ].where((value) => value.isNotEmpty).join(', ');
    final missing =
        widget.latitude == null ||
        widget.longitude == null ||
        (widget.latitude == 0 && widget.longitude == 0);
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
            child: Row(
              children: [
                Icon(Icons.location_on_outlined, color: widget.markerColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.title,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                if (_valid && widget.allowFullScreen)
                  IconButton(
                    tooltip: 'Expand map',
                    onPressed: _openFullScreen,
                    icon: const Icon(Icons.open_in_full_rounded),
                  ),
              ],
            ),
          ),
          if (widget.loading)
            MapErrorPlaceholder(
              message: 'Loading location…',
              height: widget.height,
            )
          else if (!_valid)
            MapErrorPlaceholder(
              message: missing ? 'Location unavailable' : 'Invalid location',
              height: widget.height,
            )
          else if (_tileErrors >= 3)
            MapErrorPlaceholder(
              message: 'Map temporarily unavailable',
              height: widget.height,
              onRetry: () => setState(() {
                _tileErrors = 0;
                _retryKey++;
              }),
            )
          else
            SizedBox(
              height: widget.height,
              child: FlutterMap(
                key: ValueKey(_retryKey),
                options: MapOptions(
                  initialCenter: LatLng(widget.latitude!, widget.longitude!),
                  initialZoom: widget.initialZoom,
                  minZoom: MapConfig.minimumZoom,
                  maxZoom: MapConfig.maximumZoom,
                  interactionOptions: InteractionOptions(
                    flags: widget.interactive
                        ? InteractiveFlag.all
                        : InteractiveFlag.none,
                  ),
                  onTap: widget.allowFullScreen
                      ? (_, _) => _openFullScreen()
                      : null,
                ),
                children: [
                  TileLayer(
                    urlTemplate: MapConfig.tileUrl,
                    userAgentPackageName: MapConfig.userAgentPackageName,
                    maxNativeZoom: 19,
                    panBuffer: 0,
                    errorTileCallback: (_, _, _) {
                      if (mounted && _tileErrors < 3) {
                        setState(() => _tileErrors++);
                      }
                    },
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: LatLng(widget.latitude!, widget.longitude!),
                        width: 48,
                        height: 48,
                        child: LocationMarker(
                          color: widget.markerColor,
                          icon: widget.markerIcon,
                        ),
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Material(
                      color: Colors.white.withValues(alpha: .88),
                      child: InkWell(
                        onTap: () =>
                            launchUrl(Uri.parse(MapConfig.attributionUrl)),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          child: Text(
                            MapConfig.attribution,
                            style: TextStyle(fontSize: 10),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (location.isNotEmpty) Text(location),
                if (widget.description?.trim().isNotEmpty == true) ...[
                  const SizedBox(height: 4),
                  Text(
                    widget.description!.trim(),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (_valid &&
                    (widget.allowFullScreen ||
                        widget.showDirections ||
                        widget.allowCoordinateCopy)) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (widget.allowFullScreen)
                        OutlinedButton.icon(
                          onPressed: _openFullScreen,
                          icon: const Icon(Icons.map_outlined),
                          label: const Text('View map'),
                        ),
                      if (widget.showDirections)
                        FilledButton.icon(
                          onPressed: () => openMapDirections(
                            widget.latitude!,
                            widget.longitude!,
                          ),
                          icon: const Icon(Icons.directions_rounded),
                          label: const Text('Directions'),
                        ),
                      if (widget.allowCoordinateCopy)
                        IconButton.outlined(
                          tooltip: 'Copy coordinates',
                          onPressed: () => copyMapCoordinates(
                            context,
                            widget.latitude!,
                            widget.longitude!,
                          ),
                          icon: const Icon(Icons.copy_rounded),
                        ),
                    ],
                  ),
                ],
                if (_valid) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Map tiles are provided by OpenStreetMap. Opening directions shares this destination with the external map service.',
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
