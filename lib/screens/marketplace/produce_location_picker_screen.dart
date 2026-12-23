import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:gharvest/services/location_service.dart';
import 'package:latlong2/latlong.dart';

class ProduceLocationPickerScreen extends StatefulWidget {
  const ProduceLocationPickerScreen({super.key, this.initialLocation});

  final LatLng? initialLocation;

  @override
  State<ProduceLocationPickerScreen> createState() =>
      _ProduceLocationPickerScreenState();
}

class _ProduceLocationPickerScreenState
    extends State<ProduceLocationPickerScreen> {
  late final MapController _mapController;
  LatLng? _location;
  bool _isLocating = false;
  bool _isMapReady = false;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    final initial = widget.initialLocation;
    _location = (initial != null && LocationService.isInGhana(initial))
        ? initial
        : null;
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _safeMove(LatLng point, double zoom) {
    if (!LocationService.isInGhana(point) || !_isMapReady) return;
    _mapController.move(point, zoom.clamp(6.0, 19.0).toDouble());
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _isLocating = true);
    final location = await LocationService.instance.getCurrentLocation();
    if (!mounted) return;
    setState(() => _isLocating = false);

    if (location == null) {
      _showMessage(
        LocationService.instance.lastError ??
            'Location unavailable. Tap the map to place the pin.',
      );
      return;
    }

    if (!LocationService.isInGhana(location)) {
      _showMessage(
        'Your GPS (${location.latitude.toStringAsFixed(2)}, ${location.longitude.toStringAsFixed(2)}) is outside Ghana. Tap inside Ghana to place the pin.',
      );
      return;
    }

    setState(() => _location = location);
    _safeMove(location, 16);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final initialCenter = _location ?? LocationService.ghanaCenter;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        title: const Text('Pin produce location'),
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: initialCenter,
                initialZoom: _location == null ? 6.5 : 15,
                minZoom: 6.0,
                maxZoom: 19.0,
                cameraConstraint: CameraConstraint.contain(
                  bounds: LocationService.ghanaBounds,
                ),
                onMapReady: () {
                  _isMapReady = true;
                  if (_location != null) {
                    _safeMove(_location!, 15);
                  }
                },
                onTap: (_, point) {
                  if (!LocationService.isInGhana(point)) {
                    _showMessage('Please place the pin inside Ghana.');
                    return;
                  }
                  setState(() => _location = point);
                },
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.gharvest.app',
                  errorTileCallback: (_, _, _) {},
                ),
                if (_location != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: _location!,
                        width: 48,
                        height: 52,
                        alignment: Alignment.topCenter,
                        child: const Icon(
                          Icons.location_on,
                          size: 46,
                          color: Color(0xFFD84D42),
                        ),
                      ),
                    ],
                  ),
                RichAttributionWidget(
                  alignment: AttributionAlignment.bottomRight,
                  attributions: const [
                    TextSourceAttribution('© OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Card(
              color: colors.surface,
              child: const Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'Tap the map to place the pin exactly where buyers should collect the produce.',
                  style: TextStyle(height: 1.4),
                ),
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 190,
            child: FloatingActionButton.small(
              heroTag: 'produce-location-gps',
              backgroundColor: colors.surface,
              foregroundColor: colors.primary,
              onPressed: _isLocating ? null : _useCurrentLocation,
              child: _isLocating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SafeArea(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(22),
                  ),
                  boxShadow: const [
                    BoxShadow(color: Colors.black12, blurRadius: 16),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _location == null
                          ? 'No precise location selected'
                          : 'Collection point pinned',
                      style: TextStyle(
                        color: colors.onSurface,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_location != null) ...[
                      const SizedBox(height: 5),
                      Text(
                        '${_location!.latitude.toStringAsFixed(6)}, '
                        '${_location!.longitude.toStringAsFixed(6)}',
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _location == null
                          ? null
                          : () => Navigator.of(context).pop(_location),
                      icon: const Icon(Icons.check),
                      label: const Text('Use this collection point'),
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: colors.onPrimary,
                        minimumSize: const Size.fromHeight(50),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
