import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/data_models.dart';
import 'package:gharvest/services/routing_service.dart';
import 'package:gharvest/services/location_service.dart';
import 'package:gharvest/voice_assistant.dart';
import 'package:gharvest/screens/transport/rider_chat_screen.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'dart:async';
import 'package:gharvest/screens/transport/transport_type_screen.dart';
import 'dart:ui' as ui;

/// A live map focused on Ghana showing the user's location and nearby riders
/// of the selected transport type, with road-based routing, pricing and
/// Twi voice navigation.
class TransportMapScreen extends StatefulWidget {
  const TransportMapScreen({
    super.key,
    required this.transportType,
    required this.initialRiderIds,
    this.role = TransportRole.tracker,
  });

  final GhanaTransportType transportType;
  final List<String> initialRiderIds;
  final TransportRole role;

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
      _myLocation = location;
      _isLoadingLocation = false;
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
        _isLoadingLocation = true;
      });
      _mapController.move(lastKnown, 14);
    } else if (lastKnown == null) {
      setState(() {
        _myLocation = const LatLng(5.6037, -0.1870);
        _isLoadingLocation = false;
      });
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
              _route = null;
            });
            _mapController.move(location, _myLocation == null ? 14 : 14);
          },
          onError: (_) {
            if (mounted) setState(() => _isLoadingLocation = false);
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

    // Twi voice navigation guidance.
    VoiceAssistant.instance.speak(
      'Wo ahyia mu. Fa nifa kɔ yɛ wo kwan so. Fa benkum. Kɔ so. Wo ayɛ adwuma!',
    );
  }

  void _showRiderProfile(RiderProfile rider) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _RiderProfileSheet(
        rider: rider,
        transportType: widget.transportType,
        onChat: () {
          Navigator.pop(ctx);
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => RiderChatScreen(rider: rider)),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final riders = sampleRiders
        .where(
          (r) =>
              widget.initialRiderIds.contains(r.id) ||
              r.transportTypeId == widget.transportType.id,
        )
        .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          widget.role == TransportRole.driver
              ? 'Driver - ${widget.transportType.name}'
              : 'Tracker - ${widget.transportType.name}',
        ),
        backgroundColor: AppColors.primary,
      ),
      body: Column(
        children: [
          _buildLocationBanner(),
          Expanded(
            child: _myLocation == null
                ? _buildLocationRequiredState()
                : Stack(
                    children: [
                      const Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: Color(0xFFE8EFDF)),
                          child: CustomPaint(
                            painter: _OfflineGhanaMapPainter(),
                          ),
                        ),
                      ),
                      FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: _myLocation!,
                          initialZoom: 13,
                          minZoom: 5,
                          maxZoom: 17,
                          onTap: (_, point) => _fetchRoute(point),
                          interactionOptions: const InteractionOptions(
                            flags:
                                InteractiveFlag.all & ~InteractiveFlag.rotate,
                          ),
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.gharvest.app',
                            errorTileCallback: (_, _, _) {},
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
                              Marker(
                                width: 56,
                                height: 56,
                                point: _myLocation!,
                                child: _buildMyLocationMarker(),
                              ),
                              for (final rider in riders)
                                Marker(
                                  width: 48,
                                  height: 48,
                                  point: rider.location,
                                  child: GestureDetector(
                                    onTap: () => _showRiderProfile(rider),
                                    child: _buildRiderMarker(rider),
                                  ),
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
          _buildBottomBar(context, riders),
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
            : active
            ? widget.role == TransportRole.driver
                  ? 'Driver GPS active. Your position is saved for offline tracking.'
                  : 'Tracker active. Last known vehicle positions remain available offline.'
            : 'Live location is required. Allow location access to use this map.',
      ),
      leading: Icon(
        active ? Icons.my_location : Icons.location_disabled_outlined,
      ),
      actions: [
        TextButton(
          onPressed: _isLoadingLocation ? null : _loadCurrentLocation,
          child: Text(active ? 'Recenter' : 'Allow GPS'),
        ),
      ],
    );
  }

  Widget _buildLocationRequiredState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.location_searching,
              size: 56,
              color: AppColors.primary,
            ),
            const SizedBox(height: 16),
            const Text(
              'Your live location is needed',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Allow location access in your browser or device settings, then try again.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _loadCurrentLocation,
              icon: const Icon(Icons.my_location),
              label: const Text('Use my live location'),
            ),
          ],
        ),
      ),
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

  Widget _buildRiderMarker(RiderProfile rider) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.primary, width: 2),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
          ),
          child: ClipOval(
            child: Image.network(
              rider.photoUrl,
              width: 36,
              height: 36,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  Icon(Icons.person, color: AppColors.primary, size: 26),
            ),
          ),
        ),
        if (rider.isVerified)
          const Positioned(
            right: -4,
            bottom: -3,
            child: _RedVerifiedBadge(size: 19),
          ),
      ],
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
              const Text(
                'Route details',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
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
                label: '${_route!.distanceKm.toStringAsFixed(1)} km',
              ),
              const SizedBox(width: 12),
              _RouteStat(
                icon: Icons.timer_outlined,
                label: '${_route!.durationMinutes.round()} min ETA',
              ),
              const SizedBox(width: 12),
              _RouteStat(
                icon: Icons.payments_outlined,
                label: 'GH₵${totalFare.toStringAsFixed(2)}',
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Twi voice navigation will guide you ("Fa nifa", "Fa benkum").',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context, List<RiderProfile> riders) {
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
                  'Nearby riders',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 4),
                Text(
                  '${riders.length} ${widget.transportType.name} available · '
                  '${riders.where((rider) => rider.isVerified).length} verified',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          IconButton(
            icon: const Icon(Icons.notifications_active_outlined),
            onPressed: () {
              VoiceAssistant.instance.speak(
                'Wo ho asomdwoe. Riders bɛn wo reba.',
              );
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Live rider alerts enabled')),
              );
            },
            tooltip: 'Rider alerts',
          ),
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

/// Rider profile bottom sheet with photo, rating, ETA and pricing.
class _RiderProfileSheet extends StatelessWidget {
  const _RiderProfileSheet({
    required this.rider,
    required this.transportType,
    required this.onChat,
  });

  final RiderProfile rider;
  final GhanaTransportType transportType;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    // Estimated arrival of rider to the user (based on ~1.2 km distance).
    final etaToUser = ((1.2 / transportType.avgSpeedKmh) * 60).round();
    final initialFare =
        transportType.baseFareGhc + 1.2 * transportType.farePerKmGhc;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.all(20),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundImage: NetworkImage(rider.photoUrl),
                      onBackgroundImageError: (_, _) {},
                      child: const Icon(Icons.person, color: Colors.white),
                    ),
                    if (rider.isVerified)
                      const Positioned(
                        right: -3,
                        bottom: -3,
                        child: _RedVerifiedBadge(size: 24),
                      ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rider.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (rider.isVerified)
                        const Text(
                          'Verified account',
                          style: TextStyle(
                            color: Colors.red,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.star, size: 16, color: Colors.amber),
                          const SizedBox(width: 4),
                          Text(
                            '${rider.rating.toStringAsFixed(1)} · ${rider.trips} trips',
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${rider.vehicleName} · ${rider.plateNumber}',
                        style: const TextStyle(
                          color: AppColors.secondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _ProfileStat(
                  icon: Icons.timer_outlined,
                  label: '$etaToUser min to you',
                ),
                const SizedBox(width: 10),
                _ProfileStat(
                  icon: Icons.payments_outlined,
                  label: 'GH₵${initialFare.toStringAsFixed(2)} start',
                ),
                const SizedBox(width: 10),
                _ProfileStat(
                  icon: Icons.verified,
                  label: rider.status == 'available' ? 'Available' : 'Busy',
                ),
              ],
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onChat,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(Icons.chat_bubble_outline),
              label: const Text('Chat with rider'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => VoiceAssistant.instance.speak(
                'Woahye wo rider no so. Mepa wo kyɛw, twɛn no kakra.',
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: const Icon(Icons.record_voice_over),
              label: const Text('Voice call (Twi)'),
            ),
          ],
        ),
      ),
    );
  }
}

class _OfflineGhanaMapPainter extends CustomPainter {
  const _OfflineGhanaMapPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final water = Paint()..color = const Color(0xFFC8DFE5);
    canvas.drawRect(
      Rect.fromLTRB(size.width * 0.72, 0, size.width, size.height),
      water,
    );
    final road = Paint()
      ..color = const Color(0xFF7F9F78).withValues(alpha: 0.45)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
      ui.Path()
        ..moveTo(size.width * 0.05, size.height * 0.82)
        ..quadraticBezierTo(
          size.width * 0.42,
          size.height * 0.52,
          size.width * 0.92,
          size.height * 0.18,
        ),
      road,
    );
    canvas.drawPath(
      ui.Path()
        ..moveTo(size.width * 0.12, size.height * 0.28)
        ..quadraticBezierTo(
          size.width * 0.48,
          size.height * 0.46,
          size.width * 0.86,
          size.height * 0.72,
        ),
      road,
    );

    final minor = Paint()
      ..color = const Color(0xFF8BA68A).withValues(alpha: 0.28)
      ..strokeWidth = 1.5;
    for (var index = 0; index < 7; index++) {
      final y = size.height * (0.15 + index * 0.11);
      canvas.drawLine(Offset(0, y), Offset(size.width, y - 18), minor);
    }

    final labelStyle = const TextStyle(
      color: Color(0xFF4D664D),
      fontSize: 11,
      fontWeight: FontWeight.w700,
    );
    for (final city in <(String, double, double)>[
      ('Accra', 0.66, 0.78),
      ('Kumasi', 0.43, 0.53),
      ('Tamale', 0.48, 0.27),
      ('Takoradi', 0.20, 0.75),
    ]) {
      final painter = TextPainter(
        text: TextSpan(text: city.$1, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        Offset(size.width * city.$2, size.height * city.$3),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RedVerifiedBadge extends StatelessWidget {
  const _RedVerifiedBadge({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.red,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: size >= 22 ? 2 : 1.5),
      ),
      child: Icon(Icons.check, color: Colors.white, size: size * 0.62),
    );
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, color: AppColors.secondary, size: 18),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.secondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
