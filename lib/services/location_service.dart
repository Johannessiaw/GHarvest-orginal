import 'dart:async';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Provides the user's current GPS location with permission handling and Ghana bounds.
class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();

  // Shared Ghana center and geographic boundaries
  static const LatLng ghanaCenter = LatLng(7.9465, -1.0232);
  static final LatLngBounds ghanaBounds = LatLngBounds(
    const LatLng(4.5, -3.5), // Southwest Ghana
    const LatLng(11.5, 1.5), // Northeast Ghana
  );

  /// Returns true if [point] lies inside Ghana's geographic bounding box.
  static bool isInGhana(LatLng point) => ghanaBounds.contains(point);

  LatLng? _current;
  DateTime? _currentTimestamp;
  bool _permissionGranted = false;
  bool _permissionDenied = false;
  String? _lastError;

  LatLng? get current => _current;
  bool get permissionGranted => _permissionGranted;
  bool get permissionDenied => _permissionDenied;
  String? get lastError => _lastError;

  Stream<LatLng> watchCurrentLocation() async* {
    final initial = await getCurrentLocation();
    if (initial != null) yield initial;

    const settings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 5,
    );

    await for (final position in Geolocator.getPositionStream(
      locationSettings: settings,
    )) {
      _permissionGranted = true;
      _permissionDenied = false;
      _lastError = null;
      final point = LatLng(position.latitude, position.longitude);
      _current = point;
      _currentTimestamp = DateTime.now();
      yield point;
    }
  }

  /// Requests location permission and fetches the current position.
  Future<LatLng?> getCurrentLocation() async {
    try {
      _lastError = null;
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _lastError = 'Location services are disabled on this device.';
        return null;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _permissionDenied = true;
        _permissionGranted = false;
        _lastError = 'Location permission denied.';
        return null;
      }

      _permissionGranted = true;
      _permissionDenied = false;

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 20),
          ),
        );
      } on TimeoutException {
        position = await Geolocator.getLastKnownPosition();
        position ??= await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 10),
          ),
        );
      }

      if (position == null) {
        _lastError = 'Unable to get GPS fix.';
        return null;
      }

      final point = LatLng(position.latitude, position.longitude);
      _current = point;
      _currentTimestamp = DateTime.now();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('gharvest_last_latitude', point.latitude);
      await prefs.setDouble('gharvest_last_longitude', point.longitude);
      await prefs.setString(
        'gharvest_last_location_time',
        DateTime.now().toIso8601String(),
      );
      return _current;
    } catch (e) {
      _lastError = e.toString();
      return null;
    }
  }

  Future<LatLng?> getLastKnownLocation({
    Duration maxAge = const Duration(minutes: 15),
  }) async {
    final now = DateTime.now();
    if (_current != null &&
        _currentTimestamp != null &&
        now.difference(_currentTimestamp!) <= maxAge) {
      return _current;
    }
    final prefs = await SharedPreferences.getInstance();
    final latitude = prefs.getDouble('gharvest_last_latitude');
    final longitude = prefs.getDouble('gharvest_last_longitude');
    if (latitude == null || longitude == null) return null;
    final savedAt = DateTime.tryParse(
      prefs.getString('gharvest_last_location_time') ?? '',
    );
    if (savedAt == null || now.difference(savedAt) > maxAge) return null;
    _current = LatLng(latitude, longitude);
    _currentTimestamp = savedAt;
    return _current;
  }
}
