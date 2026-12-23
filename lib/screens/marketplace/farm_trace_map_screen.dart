import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/models/marketplace_models.dart';
import 'package:gharvest/screens/transport/transport_type_screen.dart';
import 'package:gharvest/services/location_service.dart';
import 'package:gharvest/services/routing_service.dart';
import 'package:gharvest/voice_assistant.dart';
import 'package:latlong2/latlong.dart';

/// Map screen to trace the farm / seller location for a marketplace item.
class FarmTraceMapScreen extends StatefulWidget {
  const FarmTraceMapScreen({super.key, required this.item});

  final MarketplaceItem item;

  @override
  State<FarmTraceMapScreen> createState() => _FarmTraceMapScreenState();
}

class _FarmTraceMapScreenState extends State<FarmTraceMapScreen> {
  final _mapController = MapController();

  RoadRoute? _route;
  LatLng? _myLocation;
  bool _isLoading = false;
  bool _isMapReady = false;

  LatLng? get _farmLocation {
    if (widget.item.latitude == null || widget.item.longitude == null) {
      return null;
    }
    final point = LatLng(widget.item.latitude!, widget.item.longitude!);
    return LocationService.isInGhana(point) ? point : null;
  }

  @override
  void initState() {
    super.initState();
    _loadLocation();
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _safeMove(LatLng point, double zoom) {
    if (!LocationService.isInGhana(point) || !_isMapReady) return;
    _mapController.move(point, zoom.clamp(6.0, 17.0).toDouble());
  }

  Future<void> _loadLocation() async {
    final cached = await LocationService.instance.getLastKnownLocation();
    if (mounted && cached != null) {
      setState(() => _myLocation = cached);
      if (_farmLocation == null) {
        _safeMove(cached, 14);
      }
    }

    final location = await LocationService.instance.getCurrentLocation();
    if (!mounted) return;
    if (location != null) {
      setState(() => _myLocation = location);
      if (_farmLocation == null) {
        _safeMove(location, 14);
      }
    }
  }

  Future<void> _fetchRoute() async {
    final farmLocation = _farmLocation;
    final myLocation = _myLocation;
    if (farmLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The seller has not pinned an exact collection point.'),
        ),
      );
      return;
    }
    if (myLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Allow GPS to preview a route from you.')),
      );
      return;
    }
    if (!LocationService.isInGhana(myLocation)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Your GPS location is outside Ghana. Map is limited to Ghana.',
          ),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);
    final route = await RoutingService.instance.fetchRoadRoute(
      myLocation,
      farmLocation,
    );
    if (!mounted) return;

    setState(() {
      _route =
          route ??
          RoutingService.straightLineRoute(myLocation, farmLocation, 30);
      _isLoading = false;
    });

    VoiceAssistant.instance.speak(
      'Wo afuwa no na ɛwɔ ha. Na ɛbɛn kwan bɛyɛ kilomita 2.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final theme = Theme.of(context);
    final validMyLocation =
        (_myLocation != null && LocationService.isInGhana(_myLocation!))
        ? _myLocation!
        : null;
    final initialCenter =
        _farmLocation ?? validMyLocation ?? LocationService.ghanaCenter;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Produce collection point'),
        backgroundColor: theme.colorScheme.primary,
        foregroundColor: theme.colorScheme.onPrimary,
      ),
      body: Column(
        children: [
          Expanded(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: initialCenter,
                initialZoom: (_farmLocation == null && validMyLocation == null)
                    ? 6.5
                    : 14,
                minZoom: 6.0,
                maxZoom: 17.0,
                cameraConstraint: CameraConstraint.contain(
                  bounds: LocationService.ghanaBounds,
                ),
                onMapReady: () {
                  _isMapReady = true;
                  final target = _farmLocation ?? validMyLocation;
                  if (target != null) {
                    _safeMove(target, 14);
                  }
                },
                onTap: (_, _) => _fetchRoute(),
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.gharvest.app',
                ),
                if (_route != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: _route!.points,
                        color: AppColors.accent,
                        strokeWidth: 5,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    if (_farmLocation != null)
                      Marker(
                        width: 48,
                        height: 48,
                        point: _farmLocation!,
                        child: const Icon(
                          Icons.agriculture,
                          color: AppColors.primary,
                          size: 40,
                        ),
                      ),
                    if (validMyLocation != null)
                      Marker(
                        width: 40,
                        height: 40,
                        point: validMyLocation,
                        child: const Icon(
                          Icons.my_location,
                          color: Colors.blue,
                          size: 32,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              boxShadow: const [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 12,
                  offset: Offset(0, -2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.place_outlined,
                      color: theme.colorScheme.onSurfaceVariant,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _farmLocation == null
                            ? 'Exact collection point not pinned'
                            : 'Collection point: ${item.location}',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _farmLocation == null ? null : _fetchRoute,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: _isLoading
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: theme.colorScheme.onPrimary,
                                ),
                              )
                            : const Icon(Icons.route),
                        label: const Text('Route from my location'),
                      ),
                    ),
                  ],
                ),
                if (_farmLocation != null) ...[
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => TransportTypeScreen(
                            initialDestination: _farmLocation,
                            destinationLabel: item.location.isEmpty
                                ? item.title
                                : '${item.title} · ${item.location}',
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.local_shipping_outlined),
                    label: const Text('Find transport to this produce'),
                  ),
                ],
                if (_route != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _TraceStat(
                        icon: Icons.straighten,
                        label: '${_route!.distanceKm.toStringAsFixed(1)} km',
                      ),
                      _TraceStat(
                        icon: Icons.timer_outlined,
                        label: '${_route!.durationMinutes.round()} min drive',
                      ),
                    ],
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

class _TraceStat extends StatelessWidget {
  const _TraceStat({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.secondary, size: 18),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.secondary,
            ),
          ),
        ],
      ),
    );
  }
}
