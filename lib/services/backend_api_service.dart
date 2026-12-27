import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class BackendApiException implements Exception {
  const BackendApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

const _backendUrlFromBuild = String.fromEnvironment('GHARVEST_BACKEND_URL');
const _gHarvestBackendUrlFromBuild = String.fromEnvironment(
  'GHarvest_BACKEND_URL',
);

String resolveConfiguredBaseUrl({
  String backend = _backendUrlFromBuild,
  String gHarvestBackend = _gHarvestBackendUrlFromBuild,
}) {
  final configured = (backend.isNotEmpty ? backend : gHarvestBackend).trim();
  if (configured.isEmpty) return '';
  return configured.replaceFirst(RegExp(r'/+$'), '');
}

class GHarvestBackendApi {
  GHarvestBackendApi({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;
  String? _clientId;
  Future<String>? _clientIdFuture;

  static const _clientIdKey = 'gharvest_client_id';
  static const _legacyClientIdKey = 'gharvest_ai_client_id';

  String get baseUrl {
    final configured = resolveConfiguredBaseUrl();
    if (configured.isNotEmpty) return configured;
    if (kIsWeb) return 'http://127.0.0.1:8000';
    return Platform.isAndroid
        ? 'http://10.0.2.2:8000'
        : 'http://127.0.0.1:8000';
  }

  Future<String> _getClientId() {
    final cached = _clientId;
    if (cached != null) return Future.value(cached);
    return _clientIdFuture ??= () async {
      final prefs = await SharedPreferences.getInstance();
      var id = prefs.getString(_clientIdKey);
      if (id == null || id.isEmpty) {
        id = prefs.getString(_legacyClientIdKey);
        if (id != null && id.isNotEmpty) {
          await prefs.setString(_clientIdKey, id);
          await prefs.remove(_legacyClientIdKey);
        } else {
          id = 'gh_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
          await prefs.setString(_clientIdKey, id);
        }
      }
      _clientId = id;
      return id;
    }();
  }

  Future<Map<String, String>> _headers({bool json = false}) async => {
    'Accept': 'application/json',
    if (json) 'Content-Type': 'application/json',
    'X-Client-ID': await _getClientId(),
  };

  Future<Map<String, dynamic>> publishListing({
    required String farmerName,
    required String crop,
    required String category,
    required String description,
    required double quantity,
    required String unit,
    required double askingPrice,
    required String market,
    double? latitude,
    double? longitude,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/produce/listings'),
          headers: await _headers(json: true),
          body: jsonEncode({
            'farmer_name': farmerName,
            'crop': crop,
            'category': category,
            'description': description,
            'quantity': quantity,
            'unit': unit,
            'asking_price': askingPrice,
            'market': market,
            'latitude': latitude,
            'longitude': longitude,
          }),
        )
        .timeout(const Duration(seconds: 10));
    return _decode(response);
  }

  Future<Map<String, dynamic>> listListings() async {
    final response = await _client
        .get(
          Uri.parse('$baseUrl/api/v1/produce/listings'),
          headers: await _headers(),
        )
        .timeout(const Duration(seconds: 10));
    return _decode(response);
  }

  Future<Map<String, dynamic>> listOrders() async {
    final response = await _client
        .get(Uri.parse('$baseUrl/api/v1/orders'), headers: await _headers())
        .timeout(const Duration(seconds: 10));
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'GHarvest could not complete that request.';
      try {
        final body = jsonDecode(response.body);
        if (body is Map<String, dynamic> && body['detail'] != null) {
          message = body['detail'].toString();
        }
      } on FormatException {
        // The status code still provides a useful error when the body is not JSON.
      }
      throw BackendApiException(message, statusCode: response.statusCode);
    }
    try {
      final body = jsonDecode(response.body);
      if (body is! Map) {
        throw const BackendApiException('GHarvest returned an invalid response.');
      }
      return Map<String, dynamic>.from(body);
    } on BackendApiException {
      rethrow;
    } on FormatException {
      throw const BackendApiException('GHarvest returned unreadable data.');
    }
  }

  void dispose() => _client.close();
}
