import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:gharvest/services/ai_bridge_service.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TransportTrackingException implements Exception {
  const TransportTrackingException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class LiveTransportDriver {
  const LiveTransportDriver({
    required this.id,
    required this.vehicleType,
    required this.location,
    required this.updatedAt,
    this.heading,
    this.distanceKm,
  });

  final String id;
  final String vehicleType;
  final LatLng location;
  final DateTime updatedAt;
  final double? heading;
  final double? distanceKm;

  factory LiveTransportDriver.fromJson(Map<String, dynamic> json) {
    final latitude = (json['latitude'] as num).toDouble();
    final longitude = (json['longitude'] as num).toDouble();
    return LiveTransportDriver(
      id: json['driver_id'] as String,
      vehicleType: json['vehicle_type'] as String,
      location: LatLng(latitude, longitude),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      heading: (json['heading'] as num?)?.toDouble(),
      distanceKm: (json['distance_km'] as num?)?.toDouble(),
    );
  }
}

class TransportDriverStatus {
  const TransportDriverStatus({
    required this.driverId,
    required this.verified,
    required this.isOnline,
    required this.status,
  });

  final String driverId;
  final bool verified;
  final bool isOnline;
  final String status;

  factory TransportDriverStatus.fromJson(Map<String, dynamic> json) =>
      TransportDriverStatus(
        driverId: json['driver_id'] as String,
        verified: json['verified'] as bool,
        isOnline: json['is_online'] as bool,
        status: json['status'] as String,
      );
}

class TransportTrackingService {
  TransportTrackingService._();

  static final instance = TransportTrackingService._();

  static const _driverTokenKey = 'gharvest_transport_driver_token';
  static const _driverIdKey = 'gharvest_transport_driver_id';
  static const _clientIdKey = 'gharvest_transport_client_id';
  static const _secureStorage = FlutterSecureStorage();

  final http.Client _client = http.Client();
  String? _clientId;
  Future<String>? _clientIdFuture;

  String get baseUrl {
    final configured = resolveConfiguredBaseUrl();
    if (configured.isNotEmpty) return configured;
    if (kIsWeb) return 'http://127.0.0.1:8000';
    return Platform.isAndroid
        ? 'http://10.0.2.2:8000'
        : 'http://127.0.0.1:8000';
  }

  Future<String?> get registeredDriverId =>
      _secureStorage.read(key: _driverIdKey);

  Future<String> registerDriver({
    required String name,
    required String phone,
    required String vehicleType,
    required String vehicleName,
    required String plateNumber,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/transport/drivers/register'),
          headers: await _headers(json: true),
          body: jsonEncode({
            'name': name,
            'phone': phone,
            'vehicle_type': vehicleType,
            'vehicle_name': vehicleName,
            'plate_number': plateNumber,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final body = _decode(response);
    final driverId = body['driver_id'] as String;
    final token = body['access_token'] as String;
    await _secureStorage.write(key: _driverIdKey, value: driverId);
    await _secureStorage.write(key: _driverTokenKey, value: token);
    return driverId;
  }

  Future<TransportDriverStatus> getDriverStatus() async {
    final response = await _client
        .get(
          Uri.parse('$baseUrl/api/v1/transport/drivers/me'),
          headers: await _authHeaders(),
        )
        .timeout(const Duration(seconds: 8));
    return TransportDriverStatus.fromJson(_decode(response));
  }

  Future<void> updateMyLocation({
    required LatLng? location,
    required bool isOnline,
    double? heading,
  }) async {
    if (isOnline && location == null) {
      throw ArgumentError.value(location, 'location', 'Required while online.');
    }
    final payload = <String, dynamic>{'is_online': isOnline};
    if (location != null) {
      payload['latitude'] = location.latitude;
      payload['longitude'] = location.longitude;
    }
    if (heading != null) payload['heading'] = heading;
    final response = await _client
        .put(
          Uri.parse('$baseUrl/api/v1/transport/drivers/me/location'),
          headers: await _authHeaders(json: true),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 8));
    _decode(response);
  }

  Future<List<LiveTransportDriver>> getNearbyDrivers({
    required LatLng location,
    required String vehicleType,
    double radiusKm = 15,
  }) async {
    final uri = Uri.parse('$baseUrl/api/v1/transport/drivers/nearby').replace(
      queryParameters: {
        'latitude': location.latitude.toString(),
        'longitude': location.longitude.toString(),
        'radius_km': radiusKm.toString(),
        'vehicle_type': vehicleType,
      },
    );
    final response = await _client
        .get(uri, headers: await _headers())
        .timeout(const Duration(seconds: 8));
    final body = _decode(response);
    return (body['drivers'] as List<dynamic>)
        .map(
          (driver) => LiveTransportDriver.fromJson(
            Map<String, dynamic>.from(driver as Map),
          ),
        )
        .toList();
  }

  Future<Map<String, String>> _headers({bool json = false}) async => {
    'Accept': 'application/json',
    if (json) 'Content-Type': 'application/json',
    'X-Client-ID': await _getClientId(),
  };

  Future<Map<String, String>> _authHeaders({bool json = false}) async {
    final token = await _secureStorage.read(key: _driverTokenKey);
    if (token == null || token.isEmpty) {
      throw const TransportTrackingException(
        'Register this transport as a driver before enabling location sharing.',
      );
    }
    return {
      'Accept': 'application/json',
      if (json) 'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  Future<String> _getClientId() {
    final cached = _clientId;
    if (cached != null) return Future.value(cached);
    return _clientIdFuture ??= () async {
      final prefs = await SharedPreferences.getInstance();
      var id = prefs.getString(_clientIdKey);
      if (id == null || id.isEmpty) {
        id =
            'gh_transport_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
        await prefs.setString(_clientIdKey, id);
      }
      _clientId = id;
      return id;
    }();
  }

  Map<String, dynamic> _decode(http.Response response) {
    Map<String, dynamic> body = const {};
    if (response.body.isNotEmpty) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) body = decoded;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = body['detail']?.toString() ?? 'Request failed.';
      throw TransportTrackingException(detail, statusCode: response.statusCode);
    }
    return body;
  }
}
