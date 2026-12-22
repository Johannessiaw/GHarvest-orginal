import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// A decoded road route returned by the OSRM routing API.
class RoadRoute {
  final List<LatLng> points;
  final double distanceKm;
  final double durationMinutes;
  final bool isEstimated;
  final List<RoadRouteStep> steps;

  const RoadRoute({
    required this.points,
    required this.distanceKm,
    required this.durationMinutes,
    this.isEstimated = false,
    this.steps = const [],
  });
}

class RoadRouteStep {
  const RoadRouteStep({
    required this.instruction,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.location,
    required this.type,
    required this.modifier,
    required this.name,
  });

  final String instruction;
  final double distanceMeters;
  final double durationSeconds;
  final LatLng location;
  final String type;
  final String modifier;
  final String name;
}

/// Fetches road-following routes (OSRM public API) so the map shows real
/// Ghanaian roads instead of straight lines.
class RoutingService {
  RoutingService._();
  static final RoutingService instance = RoutingService._();

  static const String _osrmBase =
      'https://router.project-osrm.org/route/v1/driving';

  /// Fetch a real road route between [origin] and [destination].
  Future<RoadRoute?> fetchRoadRoute(LatLng origin, LatLng destination) async {
    final url =
        '$_osrmBase/${origin.longitude},${origin.latitude};'
        '${destination.longitude},${destination.latitude}'
        '?overview=full&geometries=geojson&steps=true';

    try {
      final res = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) return null;

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final routes = data['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) return null;

      final route = routes.first as Map<String, dynamic>;
      final distanceMeters = (route['distance'] as num?)?.toDouble() ?? 0;
      final durationSeconds = (route['duration'] as num?)?.toDouble() ?? 0;
      final geometry =
          (route['geometry'] as Map<String, dynamic>?)?['coordinates']
              as List<dynamic>?;

      if (geometry == null || geometry.isEmpty) return null;

      final points = geometry.map((c) {
        final coords = c as List<dynamic>;
        return LatLng(
          (coords[1] as num).toDouble(),
          (coords[0] as num).toDouble(),
        );
      }).toList();

      final steps = <RoadRouteStep>[];
      final legs = route['legs'] as List<dynamic>? ?? const [];
      for (final leg in legs.whereType<Map<String, dynamic>>()) {
        final legSteps = leg['steps'] as List<dynamic>? ?? const [];
        for (final step in legSteps.whereType<Map<String, dynamic>>()) {
          final maneuver =
              step['maneuver'] as Map<String, dynamic>? ?? const {};
          final maneuverLocation =
              maneuver['location'] as List<dynamic>? ?? const [];
          if (maneuverLocation.length < 2) continue;
          steps.add(
            RoadRouteStep(
              instruction: (maneuver['instruction'] ?? step['name'] ?? '')
                  .toString(),
              distanceMeters: (step['distance'] as num?)?.toDouble() ?? 0,
              durationSeconds: (step['duration'] as num?)?.toDouble() ?? 0,
              location: LatLng(
                (maneuverLocation[1] as num).toDouble(),
                (maneuverLocation[0] as num).toDouble(),
              ),
              type: (maneuver['type'] ?? '').toString(),
              modifier: (maneuver['modifier'] ?? '').toString(),
              name: (step['name'] ?? '').toString(),
            ),
          );
        }
      }

      return RoadRoute(
        points: points,
        distanceKm: distanceMeters / 1000.0,
        durationMinutes: durationSeconds / 60.0,
        steps: steps,
      );
    } catch (_) {
      return null;
    }
  }

  /// Fallback straight-line route when the network is unavailable.
  static RoadRoute straightLineRoute(
    LatLng origin,
    LatLng destination,
    double avgSpeedKmh,
  ) {
    final distanceKm = _haversineKm(origin, destination);
    final minutes = (distanceKm / avgSpeedKmh) * 60;
    return RoadRoute(
      points: [origin, destination],
      distanceKm: distanceKm,
      durationMinutes: minutes,
      isEstimated: true,
    );
  }

  /// Haversine great-circle distance between two coordinates (km).
  static double _haversineKm(LatLng a, LatLng b) {
    const r = 6371.0;
    final dLat = _rad(b.latitude - a.latitude);
    final dLon = _rad(b.longitude - a.longitude);
    final h =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_rad(a.latitude)) *
            cos(_rad(b.latitude)) *
            sin(dLon / 2) *
            sin(dLon / 2);
    return 2 * r * asin(sqrt(h));
  }

  static double _rad(double deg) => deg * 3.141592653589793 / 180.0;
}
