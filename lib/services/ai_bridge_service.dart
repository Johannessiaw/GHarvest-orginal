import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AiBridgeException implements Exception {
  const AiBridgeException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

class AiReply {
  const AiReply({
    required this.message,
    this.language,
    this.toolUsed,
    this.dataQuality,
    this.conversationId,
  });
  final String message;
  final String? conversationId;
  final String? language;
  final String? toolUsed;
  final String? dataQuality;

  factory AiReply.fromJson(Map<String, dynamic> json) => AiReply(
    message: json['message']?.toString() ?? '',
    language: json['language']?.toString(),
    toolUsed: json['tool_used']?.toString(),
    dataQuality: json['data_quality']?.toString(),
    conversationId: json['conversation_id']?.toString(),
  );
}

class VoiceReply {
  const VoiceReply({
    required this.transcript,
    required this.reply,
    this.conversationId,
    this.detectedLanguage,
  });
  final String transcript;
  final AiReply reply;
  final String? conversationId;
  final String? detectedLanguage;
}

class TtsAudio {
  const TtsAudio({
    required this.bytes,
    required this.provider,
    this.dialect,
    this.voice,
  });

  final Uint8List bytes;
  final String provider;
  final String? dialect;
  final String? voice;
}

const _aiBackendUrlFromBuild = String.fromEnvironment(
  'GHarvest_AI_BACKEND_URL',
);
const _documentedAiBackendUrlFromBuild = String.fromEnvironment(
  'GHARVEST_AI_BACKEND_URL',
);
const _gHarvestBackendUrlFromBuild = String.fromEnvironment(
  'GHarvest_BACKEND_URL',
);
const _legacyBackendUrlFromBuild = String.fromEnvironment(
  'GHarvest_BACKEND_URL',
);

String resolveConfiguredBaseUrl({
  String aiBackend = _aiBackendUrlFromBuild,
  String documentedAiBackend = _documentedAiBackendUrlFromBuild,
  String legacyBackend = _legacyBackendUrlFromBuild,
  String gHarvestBackend = _gHarvestBackendUrlFromBuild,
}) {
  final configured =
      (documentedAiBackend.isNotEmpty
              ? documentedAiBackend
              : aiBackend.isNotEmpty
              ? aiBackend
              : legacyBackend.isNotEmpty
              ? legacyBackend
              : gHarvestBackend)
          .trim();
  if (configured.isEmpty) return '';
  return configured.replaceFirst(RegExp(r'/+$'), '');
}

class GHarvestAiBridge {
  GHarvestAiBridge({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  String? _clientId;
  Future<String>? _clientIdFuture;

  static const _clientIdKey = 'gharvest_ai_client_id';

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
        id = 'gh_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
        await prefs.setString(_clientIdKey, id);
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

  Future<AiReply> chat({
    required String message,
    required String language,
    String? conversationId,
    double? latitude,
    double? longitude,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/ai/chat'),
          headers: await _headers(json: true),
          body: jsonEncode({
            'message': message,
            'language': language,
            'conversation_id': conversationId,
            'latitude': latitude,
            'longitude': longitude,
          }),
        )
        .timeout(const Duration(seconds: 10));
    return AiReply.fromJson(_decode(response));
  }

  Future<Map<String, String>> suggestListingFromPhoto(
    Uint8List imageBytes,
  ) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/v1/produce/suggest-from-photo'),
    );
    request.headers.addAll({
      'Accept': 'application/json',
      'X-Client-ID': await _getClientId(),
    });
    request.files.add(
      http.MultipartFile.fromBytes(
        'image',
        imageBytes,
        filename: 'produce.jpg',
      ),
    );
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 25));
    final decoded = _decode(await http.Response.fromStream(response));
    return {
      'crop': decoded['crop']?.toString() ?? '',
      'category': decoded['category']?.toString() ?? 'staples',
      'description': decoded['description']?.toString() ?? '',
    };
  }

  Future<Map<String, dynamic>> publishListing({
    required String farmerName,
    required String crop,
    required String category,
    required String description,
    required double quantity,
    required String unit,
    required double askingPrice,
    required String market,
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

  Future<VoiceReply> voice({
    required File audioFile,
    required String language,
    String? conversationId,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/v1/ai/voice'),
    );
    request.headers.addAll({
      'Accept': 'application/json',
      'X-Client-ID': await _getClientId(),
    });
    request.fields['language'] = language;
    if (conversationId != null) {
      request.fields['conversation_id'] = conversationId;
    }
    request.files.add(
      await http.MultipartFile.fromPath('audio', audioFile.path),
    );

    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 25));
    final decoded = _decode(await http.Response.fromStream(response));
    final ai = decoded['ai'];
    if (ai is! Map) {
      throw const AiBridgeException(
        'GHarvest returned an incomplete voice response.',
      );
    }
    return VoiceReply(
      transcript: decoded['transcript']?.toString() ?? '',
      reply: AiReply.fromJson(Map<String, dynamic>.from(ai)),
      conversationId: ai['conversation_id']?.toString(),
      detectedLanguage:
          decoded['detected_language']?.toString() ??
          ai['language']?.toString(),
    );
  }

  Future<VoiceReply> voiceFromRecordingUrl({
    required String recordingUrl,
    required String language,
    String? conversationId,
  }) async {
    final recording = await http.get(Uri.parse(recordingUrl));
    if (recording.statusCode < 200 || recording.statusCode >= 300) {
      throw const AiBridgeException('The browser recording could not be read.');
    }
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/v1/ai/voice'),
    );
    request.headers.addAll({
      'Accept': 'application/json',
      'X-Client-ID': await _getClientId(),
    });
    request.fields['language'] = language;
    if (conversationId != null) {
      request.fields['conversation_id'] = conversationId;
    }
    request.files.add(
      http.MultipartFile.fromBytes(
        'audio',
        recording.bodyBytes,
        filename: 'gharvest_voice.wav',
      ),
    );
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 25));
    final decoded = _decode(await http.Response.fromStream(response));
    final ai = decoded['ai'];
    if (ai is! Map) {
      throw const AiBridgeException(
        'GHarvest returned an incomplete voice response.',
      );
    }
    return VoiceReply(
      transcript: decoded['transcript']?.toString() ?? '',
      reply: AiReply.fromJson(Map<String, dynamic>.from(ai)),
      conversationId: ai['conversation_id']?.toString(),
      detectedLanguage:
          decoded['detected_language']?.toString() ??
          ai['language']?.toString(),
    );
  }

  Future<TtsAudio> tts({
    required String text,
    required String language,
    bool mixed = false,
    String? dialect,
    String? provider,
    String? voice,
    double speed = 1.10,
  }) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/v1/ai/tts'),
          headers: await _headers(json: true),
          body: jsonEncode(
            {
              'text': text,
              'language': language,
              'mixed': mixed,
              // dialect: allows backend to route Asante vs Akuapem Twi correctly.
              // provider: hints which TTS engine to prefer (stable-twi-tts, poto-tts, etc.)
              // voice: selects specific voice within the chosen provider (e.g. twi-6 for pure Twi, twi-1 for code-switch).
              // Null values are omitted by the null-aware map entry syntax.
              'dialect': dialect,
              'provider': provider,
              'voice': voice,
              'speed': speed,
            }..removeWhere((_, v) => v == null),
          ),
        )
        .timeout(const Duration(seconds: 20));
    final decoded = _decode(response);
    final encoded = decoded['audio_base64']?.toString();
    if (encoded == null || encoded.isEmpty) {
      throw const AiBridgeException('Kofi returned empty speech audio.');
    }
    try {
      return TtsAudio(
        bytes: Uint8List.fromList(base64Decode(encoded)),
        provider: decoded['provider']?.toString() ?? 'backend',
        dialect: decoded['dialect']?.toString(),
        voice: decoded['voice']?.toString(),
      );
    } catch (_) {
      throw const AiBridgeException('Kofi returned invalid speech audio.');
    }
  }

  Map<String, dynamic> _decode(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'Kofi could not complete that request.';
      try {
        final body = jsonDecode(response.body);
        if (body is Map<String, dynamic> && body['detail'] != null) {
          message = body['detail'].toString();
        }
      } catch (_) {}
      throw AiBridgeException(message, statusCode: response.statusCode);
    }
    try {
      final body = jsonDecode(response.body);
      if (body is! Map) {
        throw const AiBridgeException('Kofi returned an invalid response.');
      }
      return Map<String, dynamic>.from(body);
    } on AiBridgeException {
      rethrow;
    } catch (_) {
      throw const AiBridgeException('Kofi returned unreadable data.');
    }
  }

  void dispose() => _client.close();
}

String localAssistantAnswer(String rawPrompt, {String language = 'en-GH'}) {
  final prompt = rawPrompt.trim().toLowerCase();
  final twi = language == 'tw';
  if (prompt.isEmpty) {
    return twi
        ? 'Meka wo ase. Ka asɛm a wopɛ sɛ meboa wo mu.'
        : 'Tell me what you need help with.';
  }
  if (RegExp(r'\b(price|prices|market|cost|sika|boɔ|bo)\b').hasMatch(prompt)) {
    return twi
        ? 'Mɛboa wo ahwehwɛ gua so boɔ. Ma me nnɔbae no ne beae a wopɛ sɛ wobisa ho.'
        : 'I can help check a market price. Tell me the crop and the market or location.';
  }
  if (RegExp(
    r'\b(buyer|buyers|tɔfo|tɔfoɔ|sell|sale|bɛtɔn)\b',
  ).hasMatch(prompt)) {
    return twi
        ? 'Sɛ wopɛ ɔtɔfo a, ka nnɔbae no ne dodow a wowɔ. Mɛboa wo ahwehwɛ wɔn.'
        : 'I can help you find buyers. Tell me the crop, quantity and your location.';
  }
  if (RegExp(
    r'\b(transport|truck|rider|driver|lorry|delivery|kwan)\b',
  ).hasMatch(prompt)) {
    return twi
        ? 'Ma me nkwanta beae, baabi a wobɛkɔ, ne nnɔbae dodow. Mɛboa wo ahwehwɛ akwantuo ne boɔ.'
        : 'For transport, give me the pickup, destination, produce and quantity. I will help compare the available options.';
  }
  if (RegExp(r'\b(weather|rain|rainfall|wiase|nsuo)\b').hasMatch(prompt)) {
    return twi
        ? 'Ka wo kurow anaa mfuw beae no na mɛboa wo ahwehwɛ wim tebea.'
        : 'Tell me the farm or town and I can help check the weather.';
  }
  if (RegExp(
    r'\b(disease|pest|leaf|yellow|plant|crop|yare|mmoawa)\b',
  ).hasMatch(prompt)) {
    return twi
        ? 'Fa mfuw no ho nsɛm anaa ahaban no foto ma Kofi. Yɛbɛhwɛ no yie na yɛmma wo afotu a ɛbɛyɛ adwuma.'
        : 'You can send a plant photo or describe the symptoms. I will separate likely causes from what still needs field confirmation.';
  }
  if (RegExp(r'\b(order|delivery|package|deɛ|shipment)\b').hasMatch(prompt)) {
    return twi
        ? 'Mɛboa wo ahwɛ wo nhyehyɛe. Ma me order no nɔma sɛ wowɔ bi.'
        : 'I can help check an order. Give me the order number or open Orders in GHarvest.';
  }
  return twi
      ? 'Mete wo. Ka sɛ wopɛ sɛ meboa wo wɔ gua, tɔn, akwantuo, wim tebea, anaa nnɔbae ho.'
      : 'I can help with farming, market prices, buyers, transport, weather, orders and plant problems. Tell me what you need, in simple words.';
}
