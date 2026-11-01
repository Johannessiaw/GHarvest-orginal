import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';

/// Provides the user's current GPS location with permission handling.
class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();

  LatLng? _current;
  bool _permissionGranted = false;
  bool _permissionDenied = false;

  LatLng? get current => _current;
  bool get permissionGranted => _permissionGranted;
  bool get permissionDenied => _permissionDenied;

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
      _current = LatLng(position.latitude, position.longitude);
      yield _current!;
    }
  }

  /// Requests location permission and fetches the current position.
  /// Returns null when a real position cannot be obtained.
  Future<LatLng?> getCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _permissionDenied = true;
        return null;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        _permissionDenied = true;
        _permissionGranted = false;
        return null;
      }

      if (permission == LocationPermission.deniedForever) {
        _permissionDenied = true;
        _permissionGranted = false;
        return null;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      _permissionGranted = true;
      _permissionDenied = false;
      _current = LatLng(position.latitude, position.longitude);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('gharvest_last_latitude', position.latitude);
      await prefs.setDouble('gharvest_last_longitude', position.longitude);
      await prefs.setString(
        'gharvest_last_location_time',
        DateTime.now().toIso8601String(),
      );
      return _current;
    } catch (_) {
      _permissionDenied = true;
      _permissionGranted = false;
      return null;
    }
  }

  Future<LatLng?> getLastKnownLocation() async {
    if (_current != null) return _current;
    final prefs = await SharedPreferences.getInstance();
    final latitude = prefs.getDouble('gharvest_last_latitude');
    final longitude = prefs.getDouble('gharvest_last_longitude');
    if (latitude == null || longitude == null) return null;
    _current = LatLng(latitude, longitude);
    return _current;
  }
}
