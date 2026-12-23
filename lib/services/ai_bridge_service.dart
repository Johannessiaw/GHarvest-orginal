import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'audio_object_url.dart';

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
    this.navTarget,
    this.settingAction,
  });

  final String message;
  final String? conversationId;
  final String? language;
  final String? toolUsed;
  final String? dataQuality;
  final String? navTarget;
  final Map<String, dynamic>? settingAction;

  factory AiReply.fromJson(Map<String, dynamic> json) => AiReply(
    message: json['message']?.toString() ?? '',
    language: json['language']?.toString(),
    toolUsed: json['tool_used']?.toString(),
    dataQuality: json['data_quality']?.toString(),
    conversationId: json['conversation_id']?.toString(),
    navTarget: json['nav_target']?.toString(),
    settingAction: json['setting_action'] is Map
        ? Map<String, dynamic>.from(json['setting_action'] as Map)
        : null,
  );
}

class VoiceReply {
  const VoiceReply({
    required this.transcript,
    required this.reply,
    this.conversationId,
    this.detectedLanguage,
    this.navTarget,
    this.settingAction,
    this.audioBytes,
  });

  final String transcript;
  final AiReply reply;
  final String? conversationId;
  final String? detectedLanguage;
  final String? navTarget;
  final Map<String, dynamic>? settingAction;
  final Uint8List? audioBytes;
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
  'GHARVEST_BACKEND_URL',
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

  VoiceReply _parseVoiceResponse(Map<String, dynamic> decoded) {
    final ai = decoded['ai'];
    if (ai is! Map) {
      throw const AiBridgeException(
        'GHarvest returned an incomplete voice response.',
      );
    }
    final aiMap = Map<String, dynamic>.from(ai);
    final rawAudio = decoded['audio_base64']?.toString();
    Uint8List? audioBytes;
    if (rawAudio != null && rawAudio.isNotEmpty) {
      try {
        audioBytes = Uint8List.fromList(base64Decode(rawAudio));
      } on FormatException catch (error) {
        throw AiBridgeException('Kofi returned invalid speech audio: $error');
      }
    }

    final navTarget =
        decoded['nav_target']?.toString() ?? aiMap['nav_target']?.toString();
    final settingRaw = decoded['setting_action'] ?? aiMap['setting_action'];
    final settingAction = settingRaw is Map
        ? Map<String, dynamic>.from(settingRaw)
        : null;

    return VoiceReply(
      transcript: decoded['transcript']?.toString() ?? '',
      reply: AiReply.fromJson(aiMap),
      conversationId: aiMap['conversation_id']?.toString(),
      detectedLanguage:
          decoded['detected_language']?.toString() ??
          aiMap['language']?.toString(),
      navTarget: (navTarget != null && navTarget.isNotEmpty) ? navTarget : null,
      settingAction: settingAction,
      audioBytes: audioBytes,
    );
  }

  Future<VoiceReply> voice({
    required File audioFile,
    required String language,
    String? conversationId,
    bool includeTts = true,
    double? latitude,
    double? longitude,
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
    request.fields['include_tts'] = includeTts.toString();
    if (conversationId != null) {
      request.fields['conversation_id'] = conversationId;
    }
    if (latitude != null) {
      request.fields['latitude'] = latitude.toString();
    }
    if (longitude != null) {
      request.fields['longitude'] = longitude.toString();
    }
    request.files.add(
      await http.MultipartFile.fromPath('audio', audioFile.path),
    );
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 25));
    final decoded = _decode(await http.Response.fromStream(response));
    return _parseVoiceResponse(decoded);
  }

  Future<VoiceReply> voiceFromRecordingUrl({
    required String recordingUrl,
    required String language,
    String? conversationId,
    bool includeTts = true,
  }) async {
    try {
      final recording = await http.get(Uri.parse(recordingUrl));
      if (recording.statusCode < 200 || recording.statusCode >= 300) {
        throw const AiBridgeException(
          'The browser recording could not be read.',
        );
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
      request.fields['include_tts'] = includeTts.toString();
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
      return _parseVoiceResponse(decoded);
    } finally {
      if (recordingUrl.startsWith('blob:')) {
        revokeAudioObjectUrl(recordingUrl);
      }
    }
  }

  Future<TtsAudio> tts({
    required String text,
    required String language,
    bool mixed = false,
    String? dialect,
    String? provider,
    String? voice,
    double speed = 1.12,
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
              'dialect': dialect,
              'provider': provider,
              'voice': voice,
              'speed': speed,
            }..removeWhere((_, value) => value == null),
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
    } on FormatException catch (error) {
      throw AiBridgeException('Kofi returned invalid speech audio: $error');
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
      } on FormatException {
        // The status code still provides a useful error when the body is not JSON.
      }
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
    } on FormatException {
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
  if (RegExp(
    r'\b(price|prices|market|cost|sika|boɔ|bo|gua)\b',
  ).hasMatch(prompt)) {
    return twi
        ? 'Merebue gua no so ama woahwɛ nnɔbae boɔ.'
        : 'Opening the market so you can check crop prices.';
  }
  if (RegExp(
    r'\b(buyer|buyers|tɔfo|tɔfoɔ|sell|sale|bɛtɔn)\b',
  ).hasMatch(prompt)) {
    return twi
        ? 'Sɛ wopɛ ɔtɔfo a, ka nnɔbae no ne dodow a wowɔ.'
        : 'Opening the market to help you sell your harvest and find buyers.';
  }
  if (RegExp(
    r'\b(transport|truck|rider|driver|lorry|lɔre|delivery|okada|aboboyaa)\b',
  ).hasMatch(prompt)) {
    return twi
        ? 'Merebue akwantuo faako ama woanya lɔre anaa okada.'
        : 'Opening transport so you can find a truck or rider.';
  }
  if (RegExp(r'\b(weather|rain|rainfall|wiase|nsuo|wim)\b').hasMatch(prompt)) {
    return twi
        ? 'Hwɛ wim tebea no wɔ fie ha.'
        : 'Showing the weather forecast on your home screen.';
  }
  if (RegExp(r'\b(order|delivery|package|shipment)\b').hasMatch(prompt)) {
    return twi
        ? 'Merebue wo nhyehyɛe ne orders.'
        : 'Opening your orders in GHarvest.';
  }
  return twi
      ? 'Mete wo. Ka sɛ bue gua, tɔn nnɔbae, hwehwɛ lɔre, anaa kɔ fie.'
      : 'I am listening. Say open market, sell crops, find transport, or go home.';
}
