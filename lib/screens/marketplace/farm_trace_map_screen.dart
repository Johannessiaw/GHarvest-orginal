import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/models/marketplace_models.dart';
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
  RoadRoute? _route;
  bool _isLoading = false;

  // Derive a stable pseudo-location from the item id so each item maps to a
  // distinct point around Ghana.
  LatLng get _farmLocation {
    final hash = widget.item.id.hashCode.abs();
    final lat = 5.6 + (hash % 300) / 1000.0; // 5.6 – 5.9
    final lon = -0.3 + (hash % 250) / 1000.0; // -0.3 – -0.05
    return LatLng(lat, lon);
  }

  static final LatLng _myLocation = const LatLng(5.6037, -0.1870); // Accra

  Future<void> _fetchRoute() async {
    setState(() => _isLoading = true);
    final route = await RoutingService.instance.fetchRoadRoute(
      _myLocation,
      _farmLocation,
    );
    if (!mounted) return;
    setState(() {
      _route =
          route ??
          RoutingService.straightLineRoute(_myLocation, _farmLocation, 30);
      _isLoading = false;
    });
    VoiceAssistant.instance.speak(
      'Wo afuwa no na ɛwɔ ha. Na ɛbɛn kwan bɛyɛ kilomita 2.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Trace Farm on Map'),
        backgroundColor: AppColors.primary,
      ),
      body: Column(
        children: [
          Expanded(
            child: FlutterMap(
              options: MapOptions(
                initialCenter: _farmLocation,
                initialZoom: 13,
                minZoom: 5,
                maxZoom: 17,
                onTap: (_, _) => _fetchRoute(),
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
                    Marker(
                      width: 48,
                      height: 48,
                      point: _farmLocation,
                      child: const Icon(
                        Icons.agriculture,
                        color: AppColors.primary,
                        size: 40,
                      ),
                    ),
                    Marker(
                      width: 40,
                      height: 40,
                      point: _myLocation,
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
            decoration: const BoxDecoration(
              color: Colors.white,
              boxShadow: [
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
                    const Icon(
                      Icons.place_outlined,
                      color: AppColors.muted,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Seller location: ${item.location}',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _fetchRoute,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: _isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.route),
                        label: const Text('Show road route'),
                      ),
                    ),
                  ],
                ),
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
