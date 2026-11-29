import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/data_models.dart';
import 'package:gharvest/services/routing_service.dart';
import 'package:gharvest/services/location_service.dart';
import 'package:gharvest/voice_assistant.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'dart:async';

/// A Ghana road map showing this device's GPS location and route estimates.
class TransportMapScreen extends StatefulWidget {
  const TransportMapScreen({super.key, required this.transportType});

  final GhanaTransportType transportType;

  @override
  State<TransportMapScreen> createState() => _TransportMapScreenState();
}

class _TransportMapScreenState extends State<TransportMapScreen>
    with SingleTickerProviderStateMixin {
  late final MapController _mapController;
  LatLng? _myLocation;
  RoadRoute? _route;
  bool _isLoadingRoute = false;
  bool _isLoadingLocation = true;
  bool _hasLiveLocation = false;
  late AnimationController _pulseController;
  StreamSubscription<LatLng>? _locationSubscription;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _startLiveLocation();
  }

  @override
  void dispose() {
    _mapController.dispose();
    _locationSubscription?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentLocation() async {
    setState(() {
      _isLoadingLocation = true;
      _route = null;
    });
    final location = await LocationService.instance.getCurrentLocation();
    if (!mounted) return;
    setState(() {
      _myLocation = location ?? _myLocation;
      _isLoadingLocation = false;
      _hasLiveLocation = location != null;
    });
    if (location != null) {
      _mapController.move(location, 14);
    }
  }

  Future<void> _startLiveLocation() async {
    final lastKnown = await LocationService.instance.getLastKnownLocation();
    if (!mounted) return;
    if (lastKnown != null && _myLocation == null) {
      setState(() {
        _myLocation = lastKnown;
        _isLoadingLocation = false;
        _hasLiveLocation = false;
      });
      _mapController.move(lastKnown, 14);
    }
    await _locationSubscription?.cancel();
    _locationSubscription = LocationService.instance
        .watchCurrentLocation()
        .listen(
          (location) {
            if (!mounted) return;
            setState(() {
              _myLocation = location;
              _isLoadingLocation = false;
              _hasLiveLocation = true;
              _route = null;
            });
            _mapController.move(location, 14);
          },
          onError: (error) {
            if (mounted) {
              setState(() {
                _isLoadingLocation = false;
                _hasLiveLocation = false;
              });
            }
          },
        );
  }

  Future<void> _fetchRoute(LatLng destination) async {
    final origin = _myLocation;
    if (origin == null) return;
    setState(() {
      _isLoadingRoute = true;
    });

    final route = await RoutingService.instance.fetchRoadRoute(
      origin,
      destination,
    );

    if (!mounted) return;

    setState(() {
      _route =
          route ??
          RoutingService.straightLineRoute(
            origin,
            destination,
            widget.transportType.avgSpeedKmh,
          );
      _isLoadingRoute = false;
    });

    if (_route!.isEstimated) {
      VoiceAssistant.instance.speak(
        'This is a straight-line distance estimate, not a road route.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(widget.transportType.name),
        backgroundColor: AppColors.primary,
      ),
      body: Column(
        children: [
          _buildLocationBanner(),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/map.jpg',
                    fit: BoxFit.cover,
                  ),
                ),
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _myLocation ?? const LatLng(7.9465, -1.0232),
                    initialZoom: 13,
                    minZoom: 5,
                    maxZoom: 17,
                    onTap: (_, point) {
                      if (_myLocation != null) _fetchRoute(point);
                    },
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                    ),
                  ),
                  children: [
                    Opacity(
                      opacity: 0.72,
                      child: TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.gharvest.app',
                        errorTileCallback: (_, _, _) {},
                      ),
                    ),
                    if (_route != null)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: _route!.points,
                            color: AppColors.accent,
                            strokeWidth: 6,
                          ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        if (_myLocation != null)
                          Marker(
                            width: 56,
                            height: 56,
                            point: _myLocation!,
                            child: _buildMyLocationMarker(),
                          ),
                      ],
                    ),
                  ],
                ),

                // ── Route summary overlay ──
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: _buildRouteSummaryCard(),
                ),
              ],
            ),
          ),
          _buildBottomBar(context),
        ],
      ),
    );
  }

  Widget _buildLocationBanner() {
    final active = _myLocation != null;
    return MaterialBanner(
      content: Text(
        _isLoadingLocation
            ? 'Requesting your live location...'
            : _hasLiveLocation
            ? 'Showing this device’s current GPS position. Other users are not connected to this map.'
            : active
            ? 'Showing a saved position from this device; it is not live.'
            : 'Your location is unavailable. Allow GPS to show your position.',
      ),
      leading: Icon(
        _hasLiveLocation ? Icons.my_location : Icons.location_disabled_outlined,
      ),
      actions: [
        TextButton(
          onPressed: _isLoadingLocation ? null : _loadCurrentLocation,
          child: Text(active ? 'Refresh GPS' : 'Allow GPS'),
        ),
      ],
    );
  }

  Widget _buildMyLocationMarker() {
    return ScaleTransition(
      scale: Tween(begin: 0.9, end: 1.1).animate(_pulseController),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.blue.withValues(alpha: 0.25),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.my_location, color: Colors.blue, size: 32),
      ),
    );
  }

  Widget _buildRouteSummaryCard() {
    if (_route == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 12)],
        ),
        child: const Row(
          children: [
            Expanded(
              child: Text(
                'Tap on the map to set your destination and see the price, route and ETA.',
                style: TextStyle(fontSize: 14, color: AppColors.muted),
              ),
            ),
          ],
        ),
      );
    }

    final totalFare =
        widget.transportType.baseFareGhc +
        _route!.distanceKm * widget.transportType.farePerKmGhc;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 12)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.route, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              Text(
                _route!.isEstimated
                    ? 'Straight-line estimate'
                    : 'Road route estimate',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const Spacer(),
              if (_isLoadingRoute)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _RouteStat(
                icon: Icons.straighten,
                label:
                    '${_route!.distanceKm.toStringAsFixed(1)} km${_route!.isEstimated ? ' direct' : ''}',
              ),
              const SizedBox(width: 12),
              _RouteStat(
                icon: Icons.timer_outlined,
                label: '${_route!.durationMinutes.round()} min estimate',
              ),
              const SizedBox(width: 12),
              _RouteStat(
                icon: Icons.payments_outlined,
                label: '~GH₵${totalFare.toStringAsFixed(2)}',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _route!.isEstimated
                ? 'This is not a drivable route. Connect to the internet to load road guidance.'
                : 'Prices and travel time are estimates. Turn-by-turn voice guidance is unavailable.',
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 8)],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Location status',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 4),
                Text(
                  _hasLiveLocation
                      ? 'GPS is shown on this device only. Map tiles require internet.'
                      : 'Waiting for GPS. Offline GPS may show a saved position.',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(Icons.info_outline, color: AppColors.muted),
        ],
      ),
    );
  }
}

class _RouteStat extends StatelessWidget {
  const _RouteStat({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, color: AppColors.primary, size: 18),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
