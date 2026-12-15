import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/data_models.dart';
import 'package:gharvest/services/location_service.dart';
import 'package:gharvest/services/routing_service.dart';
import 'package:gharvest/services/transport_tracking_service.dart';
import 'package:gharvest/voice_assistant.dart';
import 'package:latlong2/latlong.dart' hide Path;

/// A Ghana transport map with live device location and route estimates.
class TransportMapScreen extends StatefulWidget {
  const TransportMapScreen({super.key, required this.transportType});

  final GhanaTransportType transportType;

  @override
  State<TransportMapScreen> createState() => _TransportMapScreenState();
}

class _TransportMapScreenState extends State<TransportMapScreen>
    with SingleTickerProviderStateMixin {
  static const _ghanaCenter = LatLng(7.9465, -1.0232);

  late final MapController _mapController;
  late final AnimationController _driverMovementController;
  LatLng? _myLocation;
  RoadRoute? _route;
  List<LiveTransportDriver> _drivers = const [];
  Map<String, LiveTransportDriver> _previousDrivers = const {};
  bool _isLoadingRoute = false;
  bool _isLoadingLocation = true;
  bool _hasLiveLocation = false;
  bool _isRefreshingDrivers = false;
  String? _driverError;
  String? _focusedDriverId;
  Timer? _driverRefreshTimer;
  bool _driverRefreshInProgress = false;
  StreamSubscription<LatLng>? _locationSubscription;

  LatLng get _mapCenter => _myLocation ?? _ghanaCenter;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _driverMovementController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..addListener(_followSelectedDriver);
    _driverRefreshTimer = Timer.periodic(
      const Duration(seconds: 7),
      (_) => _refreshNearbyDrivers(),
    );
    _startLiveLocation();
  }

  @override
  void dispose() {
    _mapController.dispose();
    _locationSubscription?.cancel();
    _driverRefreshTimer?.cancel();
    _driverMovementController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentLocation() async {
    setState(() {
      _isLoadingLocation = true;
      _route = null;
      _focusedDriverId = null;
    });
    final location = await LocationService.instance.getCurrentLocation();
    if (!mounted) return;
    setState(() {
      _myLocation = location ?? _myLocation;
      _isLoadingLocation = false;
      _hasLiveLocation = location != null;
    });
    if (location != null) {
      if (_focusedDriverId == null) _mapController.move(location, 15);
    } else {
      _showMessage('Could not get your location. Check GPS permissions.');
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
      _mapController.move(lastKnown, 15);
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
            _mapController.move(location, 15);
            _refreshNearbyDrivers();
          },
          onError: (Object error) {
            if (!mounted) return;
            setState(() {
              _isLoadingLocation = false;
              _hasLiveLocation = false;
            });
          },
        );
  }

  Future<void> _fetchRoute(LatLng destination) async {
    final origin = _myLocation;
    if (origin == null) {
      _showMessage('Allow location access to preview a route.');
      return;
    }
    setState(() {
      _isLoadingRoute = true;
      _route = null;
    });

    final route = await RoutingService.instance.fetchRoadRoute(
      origin,
      destination,
    );

    if (!mounted) return;

    final selectedRoute =
        route ??
        RoutingService.straightLineRoute(
          origin,
          destination,
          widget.transportType.avgSpeedKmh,
        );
    setState(() {
      _route = selectedRoute;
      _isLoadingRoute = false;
    });

    if (selectedRoute.isEstimated) {
      VoiceAssistant.instance.speak(
        'This is a straight-line distance estimate, not a road route.',
      );
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _showBookingNotice() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.info_outline, color: AppColors.primary),
        title: const Text('Ride booking is not connected yet'),
        content: const Text(
          'Nearby driver locations are live, but this app cannot request or '
          'assign a driver, or track an assigned trip yet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Future<void> _refreshNearbyDrivers() async {
    final location = _myLocation;
    if (location == null || _driverRefreshInProgress) return;
    _driverRefreshInProgress = true;
    if (!_isRefreshingDrivers && mounted) {
      setState(() {
        _isRefreshingDrivers = true;
        _driverError = null;
      });
    }
    try {
      final drivers = await TransportTrackingService.instance.getNearbyDrivers(
        location: location,
        vehicleType: widget.transportType.id,
      );
      if (!mounted) return;
      _previousDrivers = {for (final driver in _drivers) driver.id: driver};
      setState(() {
        _drivers = drivers;
        _driverError = null;
        _isRefreshingDrivers = false;
        if (_focusedDriverId != null &&
            !drivers.any((driver) => driver.id == _focusedDriverId)) {
          _focusedDriverId = null;
        }
      });
      _driverMovementController.forward(from: 0);
    } catch (error) {
      if (!mounted) return;
      final now = DateTime.now();
      _previousDrivers = const {};
      setState(() {
        _drivers = _drivers
            .where((driver) => now.difference(driver.updatedAt).inSeconds < 90)
            .toList();
        _driverError = 'Live driver service unavailable: $error';
        _isRefreshingDrivers = false;
      });
    } finally {
      _driverRefreshInProgress = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final safeTop = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _mapCenter,
                initialZoom: 14,
                minZoom: 5,
                maxZoom: 18,
                onTap: (_, point) => _fetchRoute(point),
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
                if (_route != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: _route!.points,
                        color: AppColors.primary,
                        strokeWidth: 9,
                      ),
                      Polyline(
                        points: _route!.points,
                        color: const Color(0xFF53B889),
                        strokeWidth: 5,
                      ),
                    ],
                  ),
                _buildMapMarkerLayer(),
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
            top: safeTop + 10,
            left: 16,
            right: 16,
            child: _buildTopPanel(),
          ),
          Positioned(
            right: 16,
            bottom: _route == null ? 304 : 350,
            child: _buildMapControls(),
          ),
          Positioned(left: 16, right: 16, bottom: 12, child: _buildRideCard()),
        ],
      ),
    );
  }

  void _followSelectedDriver() {
    final id = _focusedDriverId;
    if (id == null || !mounted) return;
    LiveTransportDriver? current;
    for (final driver in _drivers) {
      if (driver.id == id) {
        current = driver;
        break;
      }
    }
    if (current == null) return;
    final previous = _previousDrivers[id]?.location;
    final point = previous == null
        ? current.location
        : LatLng(
            previous.latitude +
                (current.location.latitude - previous.latitude) *
                    _driverMovementController.value,
            previous.longitude +
                (current.location.longitude - previous.longitude) *
                    _driverMovementController.value,
          );
    _mapController.move(point, _mapController.camera.zoom);
  }

  Widget _buildMapMarkerLayer() => AnimatedBuilder(
    animation: _driverMovementController,
    builder: (context, _) => MarkerLayer(markers: _buildMapMarkers()),
  );

  List<Marker> _buildMapMarkers() {
    final markers = <Marker>[];
    if (_myLocation != null) {
      markers.add(
        Marker(
          width: 44,
          height: 44,
          point: _myLocation!,
          child: const _CurrentLocationMarker(),
        ),
      );
    }

    if (_route != null && _route!.points.length > 1) {
      markers.add(
        Marker(
          width: 40,
          height: 48,
          point: _route!.points.last,
          alignment: Alignment.topCenter,
          child: const Icon(
            Icons.location_on,
            color: Color(0xFFE45D4D),
            size: 42,
          ),
        ),
      );
    }

    for (final driver in _drivers) {
      final previous = _previousDrivers[driver.id]?.location;
      final point = previous == null
          ? driver.location
          : LatLng(
              previous.latitude +
                  (driver.location.latitude - previous.latitude) *
                      _driverMovementController.value,
              previous.longitude +
                  (driver.location.longitude - previous.longitude) *
                      _driverMovementController.value,
            );
      markers.add(
        Marker(
          width: 56,
          height: 56,
          point: point,
          child: _LiveVehicleMarker(
            icon: _iconForVehicleType(driver.vehicleType),
            onTap: () => _showDriverUpdate(driver),
          ),
        ),
      );
    }
    return markers;
  }

  IconData _iconForVehicleType(String type) => switch (type) {
    'okada' => Icons.two_wheeler,
    'trotro' || 'mini_van' => Icons.directions_bus,
    'pickup' || 'cargo' => Icons.local_shipping,
    'bicycle' => Icons.directions_bike,
    'boat' => Icons.directions_boat,
    'taxi' => Icons.local_taxi,
    _ => Icons.electric_moped,
  };

  void _showDriverUpdate(LiveTransportDriver driver) {
    final age = DateTime.now().difference(driver.updatedAt).inSeconds;
    setState(() => _focusedDriverId = driver.id);
    _mapController.move(driver.location, _mapController.camera.zoom);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            '${widget.transportType.name} · location updated '
            '${age < 10 ? 'just now' : '$age sec ago'}',
          ),
        ),
      );
  }

  Widget _buildTopPanel() {
    return Column(
      children: [
        Row(
          children: [
            _MapIconButton(
              icon: Icons.arrow_back,
              tooltip: 'Go back',
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: _panelDecoration(),
                child: Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: _hasLiveLocation
                            ? const Color(0xFF36A875)
                            : AppColors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        _isLoadingLocation
                            ? 'Finding your location...'
                            : _hasLiveLocation
                            ? 'Your location'
                            : _myLocation != null
                            ? 'Saved location'
                            : 'Ghana · tap map to explore',
                        style: const TextStyle(
                          color: AppColors.text,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Icon(
                      _hasLiveLocation
                          ? Icons.gps_fixed
                          : Icons.location_searching,
                      color: AppColors.primary,
                      size: 19,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (_route == null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: _panelDecoration(),
            child: Row(
              children: [
                const Icon(Icons.place_outlined, color: AppColors.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _myLocation == null
                        ? 'Allow location, then tap a destination'
                        : 'Tap the map to choose your destination',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                    ),
                  ),
                ),
                const Icon(
                  Icons.touch_app_outlined,
                  size: 19,
                  color: AppColors.muted,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: _driverError != null
                  ? const Color(0xFFFFF0EE)
                  : const Color(0xFFEAF5EF),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _driverError != null
                      ? Icons.cloud_off_outlined
                      : _drivers.isNotEmpty
                      ? Icons.radar
                      : Icons.directions_car_outlined,
                  size: 14,
                  color: _driverError != null
                      ? const Color(0xFF9D3B34)
                      : AppColors.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  _focusedDriverId != null
                      ? 'Following selected live driver'
                      : _myLocation == null
                      ? 'Waiting for your location...'
                      : _driverError != null
                      ? 'Live driver connection unavailable'
                      : _isRefreshingDrivers && _drivers.isEmpty
                      ? 'Finding live drivers...'
                      : _drivers.isEmpty
                      ? 'No live drivers nearby'
                      : '${_drivers.length} live ${_drivers.length == 1 ? 'driver' : 'drivers'} nearby',
                  style: TextStyle(
                    fontSize: 11,
                    color: _driverError != null
                        ? const Color(0xFF9D3B34)
                        : AppColors.secondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMapControls() {
    return Column(
      children: [
        _MapIconButton(
          icon: _isLoadingLocation
              ? Icons.hourglass_top
              : _focusedDriverId == null
              ? Icons.my_location
              : Icons.location_searching,
          tooltip: 'Center on my location',
          onPressed: _isLoadingLocation ? null : _loadCurrentLocation,
        ),
        const SizedBox(height: 10),
        _MapIconButton(
          icon: Icons.add,
          onPressed: () => _mapController.move(
            _mapCenter,
            (_mapController.camera.zoom + 1).clamp(5.0, 18.0),
          ),
        ),
        const SizedBox(height: 8),
        _MapIconButton(
          icon: Icons.remove,
          onPressed: () => _mapController.move(
            _mapCenter,
            (_mapController.camera.zoom - 1).clamp(5.0, 18.0),
          ),
        ),
      ],
    );
  }

  Widget _buildRideCard() {
    final route = _route;
    final fare = route == null
        ? null
        : widget.transportType.baseFareGhc +
              route.distanceKm * widget.transportType.farePerKmGhc;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF14251C).withValues(alpha: .18),
            blurRadius: 28,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFDCE3DE),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: .09),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  widget.transportType.icon,
                  color: AppColors.primary,
                  size: 28,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.transportType.name,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${widget.transportType.capacity} capacity · ${widget.transportType.avgSpeedKmh.round()} km/h avg.',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (fare != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'EST. FARE',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .7,
                      ),
                    ),
                    Text(
                      'GH₵${fare.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                )
              else
                Text(
                  'GH₵${widget.transportType.baseFareGhc.toStringAsFixed(0)}+',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          if (route != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F7F4),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.route_outlined,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '${route.distanceKm.toStringAsFixed(1)} km · ${route.durationMinutes.round()} min${route.isEstimated ? ' direct estimate' : ''}',
                      style: const TextStyle(
                        color: AppColors.text,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (_isLoadingRoute)
                    const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              route.isEstimated
                  ? 'Straight-line estimate only; not a drivable route.'
                  : 'Travel time and fare are estimates.',
              style: const TextStyle(color: AppColors.muted, fontSize: 11),
            ),
          ] else ...[
            const SizedBox(height: 10),
            Text(
              _myLocation == null
                  ? 'Allow GPS to preview a route and estimated fare.'
                  : 'Choose a destination on the map to see your route and fare.',
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ],
          if (_driverError != null) ...[
            const SizedBox(height: 8),
            Text(
              _driverError!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF9D3B34), fontSize: 11),
            ),
          ] else if (_myLocation != null &&
              !_isRefreshingDrivers &&
              _drivers.isEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'No approved drivers are currently sharing a fresh location nearby.',
              style: TextStyle(color: AppColors.muted, fontSize: 11),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: route == null ? null : _showBookingNotice,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              disabledBackgroundColor: const Color(0xFFB7C7BE),
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            child: Text(
              route == null ? 'Choose a destination' : 'Request ride',
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            'Nearby GPS tracking is live · Ride requests and booking are not connected',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 10),
          ),
        ],
      ),
    );
  }

  BoxDecoration _panelDecoration() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(17),
    boxShadow: [
      BoxShadow(
        color: const Color(0xFF14251C).withValues(alpha: .12),
        blurRadius: 20,
        offset: const Offset(0, 4),
      ),
    ],
  );
}

class _MapIconButton extends StatelessWidget {
  const _MapIconButton({
    required this.icon,
    required this.onPressed,
    this.tooltip = 'Map control',
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: const Color(0xFF14251C).withValues(alpha: .18),
      shape: const CircleBorder(),
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, color: AppColors.primary, size: 21),
        constraints: const BoxConstraints.tightFor(width: 46, height: 46),
        tooltip: tooltip,
      ),
    );
  }
}

class _CurrentLocationMarker extends StatelessWidget {
  const _CurrentLocationMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF3789E8).withValues(alpha: .18),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: const Color(0xFF3789E8),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 5)],
          ),
        ),
      ),
    );
  }
}

class _LiveVehicleMarker extends StatelessWidget {
  const _LiveVehicleMarker({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Live driver location',
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF2E9D68), width: 2),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 7,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(icon, color: AppColors.primary, size: 21),
            ),
            const Text(
              'LIVE',
              style: TextStyle(
                color: Color(0xFF187449),
                fontSize: 8,
                fontWeight: FontWeight.w800,
                letterSpacing: .5,
                shadows: [Shadow(color: Colors.white, blurRadius: 4)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
