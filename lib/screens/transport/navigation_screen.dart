import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:gharvest/services/location_service.dart';
import 'package:gharvest/services/map_tile_cache.dart';
import 'package:gharvest/services/routing_service.dart';
import 'package:gharvest/voice_assistant.dart';
import 'package:latlong2/latlong.dart';

class NavigationScreen extends StatefulWidget {
  const NavigationScreen({
    super.key,
    required this.origin,
    required this.destination,
    required this.route,
  });

  final LatLng origin;
  final LatLng destination;
  final RoadRoute route;

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen> {
  final _mapController = MapController();
  final _distance = const Distance();

  StreamSubscription<LatLng>? _locationSubscription;
  RoadRoute? _route;
  LatLng? _currentLocation;
  int _stepIndex = 0;
  bool _voiceEnabled = true;
  bool _isRerouting = false;
  bool _isLoading = true;
  bool _isMapReady = false;
  String _language = 'en-GH';
  String? _error;

  @override
  void initState() {
    super.initState();
    _route = widget.route;
    _isLoading = false;
    _startLocation();
  }

  @override
  void dispose() {
    _locationSubscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  void _safeMove(LatLng point, double zoom) {
    if (!LocationService.isInGhana(point) || !_isMapReady) return;
    _mapController.move(point, zoom.clamp(6.0, 18.0).toDouble());
  }

  Future<void> _startLocation() async {
    final lastKnown = await LocationService.instance.getLastKnownLocation();
    if (lastKnown != null && mounted) {
      setState(() => _currentLocation = lastKnown);
      _safeMove(lastKnown, 15);
    }

    await _locationSubscription?.cancel();
    _locationSubscription = LocationService.instance
        .watchCurrentLocation()
        .listen(
          _onLocation,
          onError: (_) {
            if (mounted) {
              setState(
                () => _error =
                    'GPS updates stopped. Navigation may not be accurate.',
              );
            }
          },
        );
  }

  void _onLocation(LatLng location) {
    if (!mounted) return;
    setState(() => _currentLocation = location);
    if (_isMapReady) {
      _safeMove(location, _mapController.camera.zoom);
    }
    _updateStep(location);
    _checkForReroute(location);
  }

  void _updateStep(LatLng location) {
    final route = _route;
    if (route == null || route.steps.isEmpty) return;

    var nearest = 0;
    var nearestDistance = double.infinity;
    for (var index = 0; index < route.steps.length; index++) {
      final distance = _distance.as(
        LengthUnit.Meter,
        location,
        route.steps[index].location,
      );
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearest = index;
      }
    }

    if (nearest == _stepIndex) return;
    setState(() => _stepIndex = nearest);
    if (_voiceEnabled) {
      VoiceAssistant.instance.speak(
        _instructionForLanguage(route.steps[nearest].instruction),
      );
    }
  }

  Future<void> _checkForReroute(LatLng location) async {
    final route = _route;
    if (route == null || route.points.isEmpty || _isRerouting || _isLoading) {
      return;
    }

    var nearest = double.infinity;
    for (final point in route.points) {
      final distance = _distance.as(LengthUnit.Meter, location, point);
      if (distance < nearest) nearest = distance;
    }

    if (nearest <= 150) return;

    setState(() {
      _isRerouting = true;
      _error = 'Recalculating route from your current location...';
    });

    final updated = await RoutingService.instance.fetchRoadRoute(
      location,
      widget.destination,
    );
    if (!mounted) return;

    setState(() {
      _route = updated ?? _route;
      _stepIndex = 0;
      _isRerouting = false;
      _error = updated == null
          ? 'Road route unavailable. Showing the previous route.'
          : null;
    });

    if (updated != null && _voiceEnabled) {
      VoiceAssistant.instance.speak('Route updated.');
    }
  }

  String _instructionForLanguage(String instruction) {
    if (_language != 'tw') return instruction;
    final lower = instruction.toLowerCase();
    if (lower.contains('right')) return 'Dane nifa.';
    if (lower.contains('left')) return 'Dane benkum.';
    if (lower.contains('continue')) return 'To so.';
    if (lower.contains('arrive')) return 'Wo adu wo beae.';
    return 'To so.';
  }

  void _toggleLanguage(String language) {
    setState(() => _language = language);
    VoiceAssistant.instance.setLanguage(language);
  }

  double _remainingMeters() {
    final route = _route;
    final location = _currentLocation;
    if (route == null || location == null || route.points.isEmpty) return 0;

    var nearestIndex = 0;
    var nearestDistance = double.infinity;
    for (var index = 0; index < route.points.length; index++) {
      final distance = _distance.as(
        LengthUnit.Meter,
        location,
        route.points[index],
      );
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearestIndex = index;
      }
    }

    var remaining = nearestDistance;
    for (var index = nearestIndex; index < route.points.length - 1; index++) {
      remaining += _distance.as(
        LengthUnit.Meter,
        route.points[index],
        route.points[index + 1],
      );
    }
    return remaining;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final route = _route;
    final step = route != null && route.steps.isNotEmpty
        ? route.steps[_stepIndex.clamp(0, route.steps.length - 1)]
        : null;
    final remainingMeters = _remainingMeters();
    final double remainingMinutes = route == null || route.distanceKm == 0
        ? 0
        : (remainingMeters / 1000 / route.distanceKm) * route.durationMinutes;

    final initialCenter = LocationService.isInGhana(widget.origin)
        ? widget.origin
        : LocationService.ghanaCenter;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: initialCenter,
                initialZoom: 15,
                minZoom: 6.0,
                maxZoom: 18.0,
                cameraConstraint: CameraConstraint.contain(
                  bounds: LocationService.ghanaBounds,
                ),
                onMapReady: () {
                  _isMapReady = true;
                  if (_currentLocation != null) {
                    _safeMove(_currentLocation!, 15);
                  }
                },
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.gharvest.app',
                  tileProvider: MapTileCache.instance.provider,
                  errorTileCallback: (_, _, _) {},
                ),
                if (route != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: route.points,
                        color: theme.colorScheme.primary,
                        strokeWidth: 8,
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    if (_currentLocation != null &&
                        LocationService.isInGhana(_currentLocation!))
                      Marker(
                        point: _currentLocation!,
                        width: 48,
                        height: 48,
                        child: const _NavigationLocationMarker(),
                      ),
                    if (LocationService.isInGhana(widget.destination))
                      Marker(
                        point: widget.destination,
                        width: 44,
                        height: 44,
                        child: const Icon(
                          Icons.location_on,
                          color: Colors.red,
                          size: 42,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 12,
            left: 16,
            right: 16,
            child: _InstructionPanel(
              instruction: step?.instruction ?? 'Follow the road route.',
              remainingMeters: remainingMeters,
              remainingMinutes: remainingMinutes,
              voiceEnabled: _voiceEnabled,
              language: _language,
              onToggleVoice: () =>
                  setState(() => _voiceEnabled = !_voiceEnabled),
              onLanguageChanged: _toggleLanguage,
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_error != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                  label: const Text('Exit navigation'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                ),
              ],
            ),
          ),
          if (_isLoading || _isRerouting)
            const Positioned.fill(
              child: ColoredBox(
                color: Colors.black26,
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }
}

class _InstructionPanel extends StatelessWidget {
  const _InstructionPanel({
    required this.instruction,
    required this.remainingMeters,
    required this.remainingMinutes,
    required this.voiceEnabled,
    required this.language,
    required this.onToggleVoice,
    required this.onLanguageChanged,
  });

  final String instruction;
  final double remainingMeters;
  final double remainingMinutes;
  final bool voiceEnabled;
  final String language;
  final VoidCallback onToggleVoice;
  final ValueChanged<String> onLanguageChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      elevation: 6,
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              instruction,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${(remainingMeters / 1000).toStringAsFixed(1)} km · '
              '${remainingMinutes.round()} min remaining',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                IconButton(
                  tooltip: voiceEnabled
                      ? 'Disable voice guidance'
                      : 'Enable voice guidance',
                  icon: Icon(voiceEnabled ? Icons.volume_up : Icons.volume_off),
                  onPressed: onToggleVoice,
                ),
                const Spacer(),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'en-GH', label: Text('EN')),
                    ButtonSegment(value: 'tw', label: Text('Twi')),
                  ],
                  selected: {language},
                  onSelectionChanged: (selected) =>
                      onLanguageChanged(selected.first),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NavigationLocationMarker extends StatelessWidget {
  const _NavigationLocationMarker();

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
    ),
    padding: const EdgeInsets.all(5),
    child: const DecoratedBox(
      decoration: BoxDecoration(
        color: Color(0xFF2F80ED),
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.navigation, color: Colors.white, size: 24),
    ),
  );
}
