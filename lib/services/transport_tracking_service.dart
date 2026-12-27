import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:gharvest/services/backend_api_service.dart';
import 'package:gharvest/services/offline_queue_service.dart';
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

class TransportJob {
  const TransportJob({
    required this.id,
    required this.status,
    required this.pickupLocation,
    required this.destination,
    required this.cargo,
    required this.createdAt,
    required this.updatedAt,
    this.bookingId,
    this.quantity,
    this.unit,
    this.pickupDeadline,
  });

  final String id;
  final String status;
  final String pickupLocation;
  final String destination;
  final String cargo;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? bookingId;
  final double? quantity;
  final String? unit;
  final DateTime? pickupDeadline;

  factory TransportJob.fromJson(Map<String, dynamic> json) => TransportJob(
    id: json['id'] as String,
    status: json['status'] as String,
    pickupLocation: json['pickup_location'] as String,
    destination: json['destination'] as String,
    cargo: json['cargo'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
    bookingId: json['booking_id'] as String?,
    quantity: (json['quantity'] as num?)?.toDouble(),
    unit: (json['unit'] as String?)?.isNotEmpty == true
        ? json['unit'] as String
        : null,
    pickupDeadline: json['pickup_deadline'] == null
        ? null
        : DateTime.parse(json['pickup_deadline'] as String),
  );
}

class TransportProviderOption {
  const TransportProviderOption({
    required this.id,
    required this.name,
    required this.capacity,
    required this.unit,
    required this.rating,
    required this.estimatedCost,
    required this.etaMinutes,
  });

  final String id;
  final String name;
  final double capacity;
  final String unit;
  final double rating;
  final double estimatedCost;
  final int etaMinutes;

  factory TransportProviderOption.fromJson(Map<String, dynamic> json) =>
      TransportProviderOption(
        id: json['id'] as String,
        name: json['name'] as String,
        capacity: (json['capacity'] as num).toDouble(),
        unit: json['unit'] as String,
        rating: (json['rating'] as num).toDouble(),
        estimatedCost: (json['estimated_cost'] as num).toDouble(),
        etaMinutes: (json['eta_minutes'] as num).toInt(),
      );
}

class TransportRequestResult {
  const TransportRequestResult({
    required this.requestId,
    required this.origin,
    required this.destination,
    required this.produce,
    required this.quantity,
    required this.unit,
    required this.providers,
  });

  final String requestId;
  final String origin;
  final String destination;
  final String produce;
  final double quantity;
  final String unit;
  final List<TransportProviderOption> providers;

  factory TransportRequestResult.fromJson(Map<String, dynamic> json) =>
      TransportRequestResult(
        requestId: json['request_id'] as String,
        origin: json['origin'] as String,
        destination: json['destination'] as String,
        produce: json['produce'] as String,
        quantity: (json['quantity'] as num).toDouble(),
        unit: json['unit'] as String,
        providers: (json['providers'] as List<dynamic>)
            .map(
              (provider) => TransportProviderOption.fromJson(
                Map<String, dynamic>.from(provider as Map),
              ),
            )
            .toList(),
      );
}

class CommercialOperationResult {
  const CommercialOperationResult({
    required this.id,
    required this.name,
    required this.crop,
    required this.requestedQuantity,
    required this.unit,
    required this.destination,
    required this.status,
    required this.summary,
  });

  final String id;
  final String name;
  final String crop;
  final double requestedQuantity;
  final String unit;
  final String destination;
  final String status;
  final Map<String, double> summary;

  factory CommercialOperationResult.fromJson(Map<String, dynamic> json) =>
      CommercialOperationResult(
        id: json['id'] as String,
        name: json['name'] as String,
        crop: json['crop'] as String,
        requestedQuantity: (json['requested_quantity'] as num).toDouble(),
        unit: json['unit'] as String,
        destination: json['destination'] as String,
        status: json['status'] as String,
        summary: Map<String, double>.from(
          (json['summary'] as Map).map(
            (key, value) => MapEntry(key.toString(), (value as num).toDouble()),
          ),
        ),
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

  Future<String> registerProvider({
    required String registrationType,
    required List<String> roles,
    required String name,
    required String phone,
    required String identityType,
    required String identityNumber,
    required String drivingLicense,
    required String address,
    required String operatingArea,
    required String operatingRegions,
    required String preferredRoutes,
    required String goodsTypes,
    required bool multiplePickup,
    required bool returnTrip,
    required String schedule,
    required List<Map<String, dynamic>> vehicles,
    required List<Map<String, dynamic>> documents,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/transport/providers/register'),
          headers: await _headers(json: true),
          body: jsonEncode({
            'registration_type': registrationType,
            'roles': roles,
            'name': name,
            'phone': phone,
            'identity_type': identityType,
            'identity_number': identityNumber,
            'driving_license': drivingLicense,
            'address': address,
            'operating_area': operatingArea,
            'operating_regions': operatingRegions,
            'preferred_routes': preferredRoutes,
            'goods_types': goodsTypes,
            'multiple_pickup': multiplePickup,
            'return_trip': returnTrip,
            'schedule': schedule,
            'vehicles': vehicles,
            'documents': documents,
          }),
        )
        .timeout(const Duration(seconds: 15));
    final body = _decode(response);
    return body['application_id'] as String;
  }

  Future<TransportRequestResult> createTransportationRequest({
    required String sourceType,
    required String sourceId,
    required String origin,
    required String destination,
    required String produce,
    required double quantity,
    required String unit,
    String? pickupDeadline,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/transport/requests'),
          headers: await _headers(json: true),
          body: jsonEncode({
            'source_type': sourceType,
            'source_id': sourceId,
            'origin': origin,
            'destination': destination,
            'produce': produce,
            'quantity': quantity,
            'unit': unit,
            'pickup_deadline': pickupDeadline,
          }),
        )
        .timeout(const Duration(seconds: 12));
    return TransportRequestResult.fromJson(_decode(response));
  }

  Future<void> bookTransportationRequest({
    required String requestId,
    required String transporterId,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/transport/requests/$requestId/book'),
          headers: await _headers(json: true),
          body: jsonEncode({'transporter_id': transporterId}),
        )
        .timeout(const Duration(seconds: 12));
    _decode(response);
  }

  Future<String> createCommercialOperation({
    required String name,
    required String crop,
    required double requestedQuantity,
    required String unit,
    required String destination,
    required List<Map<String, dynamic>> allocations,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/commercial/operations'),
          headers: await _headers(json: true),
          body: jsonEncode({
            'name': name,
            'crop': crop,
            'requested_quantity': requestedQuantity,
            'unit': unit,
            'destination': destination,
            'allocations': allocations,
          }),
        )
        .timeout(const Duration(seconds: 12));
    return (_decode(response)['operation_id'] as String);
  }

  Future<List<CommercialOperationResult>> getCommercialOperations() async {
    final response = await _client
        .get(
          Uri.parse('$baseUrl/api/v1/commercial/operations'),
          headers: await _headers(),
        )
        .timeout(const Duration(seconds: 8));
    final body = _decode(response);
    return (body['operations'] as List<dynamic>)
        .map(
          (operation) => CommercialOperationResult.fromJson(
            Map<String, dynamic>.from(operation as Map),
          ),
        )
        .toList();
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

  Future<List<TransportJob>> getMyJobs() async {
    final response = await _client
        .get(
          Uri.parse('$baseUrl/api/v1/transport/drivers/me/jobs'),
          headers: await _authHeaders(),
        )
        .timeout(const Duration(seconds: 8));
    final body = _decode(response);
    return (body['jobs'] as List<dynamic>)
        .map(
          (job) => TransportJob.fromJson(Map<String, dynamic>.from(job as Map)),
        )
        .toList();
  }

  Future<void> acceptJob(String jobId) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/transport/drivers/me/jobs/$jobId/accept'),
          headers: await _authHeaders(),
        )
        .timeout(const Duration(seconds: 8));
    _decode(response);
  }

  Future<void> declineJob(String jobId) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/transport/drivers/me/jobs/$jobId/decline'),
          headers: await _authHeaders(),
        )
        .timeout(const Duration(seconds: 8));
    _decode(response);
  }

  Future<void> updateJobStatus(String jobId, String status) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/transport/drivers/me/jobs/$jobId/status'),
          headers: await _authHeaders(json: true),
          body: jsonEncode({'status': status}),
        )
        .timeout(const Duration(seconds: 8));
    _decode(response);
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
    try {
      await _sendLocationUpdate(payload);
      await _flushPendingLocationUpdates();
    } on http.ClientException {
      await OfflineQueueService.instance.enqueueLocationUpdate(
        payload: payload,
      );
    } on SocketException {
      await OfflineQueueService.instance.enqueueLocationUpdate(
        payload: payload,
      );
    } on TimeoutException {
      await OfflineQueueService.instance.enqueueLocationUpdate(
        payload: payload,
      );
    }
  }

  Future<void> _sendLocationUpdate(Map<String, dynamic> payload) async {
    final response = await _client
        .put(
          Uri.parse('$baseUrl/api/v1/transport/drivers/me/location'),
          headers: await _authHeaders(json: true),
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 8));
    _decode(response);
  }

  Future<void> _flushPendingLocationUpdates() async {
    final pending = await OfflineQueueService.instance.getLocationUpdates();
    for (final payload in pending) {
      await _sendLocationUpdate(payload);
      await OfflineQueueService.instance.removeLocationUpdate(payload);
    }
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
