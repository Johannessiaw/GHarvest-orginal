import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const _aiUrlFromBuild = String.fromEnvironment('GHARVEST_AI_URL');

String resolveKofiBaseUrl({
  String configured = _aiUrlFromBuild,
  bool? isAndroid,
}) {
  final url = configured.trim();
  if (url.isNotEmpty) return url.replaceFirst(RegExp(r'/+$'), '');
  if (isAndroid ?? (!kIsWeb && Platform.isAndroid)) {
    return 'http://10.0.2.2:3001';
  }
  return 'http://127.0.0.1:3001';
}

class KofiApiException implements Exception {
  const KofiApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class KofiService {
  KofiService({http.Client? client})
    : _client = client ?? http.Client(),
      baseUrl = resolveKofiBaseUrl();

  final http.Client _client;
  final String baseUrl;

  static const _sessionIdKey = 'gharvest_kofi_session_id';
  Future<String>? _sessionIdFuture;

  Future<String> _sessionId() {
    return _sessionIdFuture ??= () async {
      final prefs = await SharedPreferences.getInstance();
      var id = prefs.getString(_sessionIdKey);
      if (id == null || id.isEmpty) {
        id = 'kofi_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
        await prefs.setString(_sessionIdKey, id);
      }
      return id;
    }();
  }

  Future<Map<String, dynamic>> health() async {
    final response = await _client
        .get(Uri.parse('$baseUrl/health'))
        .timeout(const Duration(seconds: 8));
    return _decodeJson(response);
  }

  Future<Map<String, dynamic>> chat({
    required String message,
    String language = 'tw',
    required String screenName,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/chat'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({
            'message': message,
            'language': language,
            'session_id': await _sessionId(),
            'screen_context': {'screen_name': screenName},
          }),
        )
        .timeout(const Duration(seconds: 90));
    return _decodeJson(response);
  }

  Future<Map<String, dynamic>> voiceTurn({
    required File audioFile,
    String language = 'tw',
  }) async {
    final request =
        http.MultipartRequest('POST', Uri.parse('$baseUrl/api/v1/voice'))
          ..fields['language'] = language
          ..fields['session_id'] = await _sessionId()
          ..files.add(
            await http.MultipartFile.fromPath('audio', audioFile.path),
          );
    final streamedResponse = await _client
        .send(request)
        .timeout(const Duration(minutes: 3));
    final response = await http.Response.fromStream(streamedResponse);
    return _decodeJson(response);
  }

  Future<Uint8List> synthesize(String text) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/tts'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'text': text}),
        )
        .timeout(const Duration(minutes: 2));
    final body = _decodeJson(response);
    final encodedAudio = body['audio_base64'];
    if (encodedAudio is! String || encodedAudio.isEmpty) {
      throw const KofiApiException('Kofi did not return speech audio.');
    }
    try {
      return base64Decode(encodedAudio);
    } on FormatException {
      throw const KofiApiException('Kofi returned invalid speech audio.');
    }
  }

  Map<String, dynamic> _decodeJson(http.Response response) {
    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const KofiApiException('Kofi returned an unreadable response.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = decoded is Map ? decoded['detail'] : null;
      throw KofiApiException(
        detail is String && detail.isNotEmpty
            ? detail
            : 'Kofi could not complete that request (${response.statusCode}).',
      );
    }
    if (decoded is! Map) {
      throw const KofiApiException('Kofi returned an invalid response.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  void dispose() => _client.close();
}
