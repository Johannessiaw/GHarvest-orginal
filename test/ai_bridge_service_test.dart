import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gharvest/services/ai_bridge_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('publishes the seller-pinned coordinates with a listing', () async {
    SharedPreferences.setMockInitialValues({});
    Map<String, dynamic>? requestBody;
    final service = GHarvestAiBridge(
      client: MockClient((request) async {
        requestBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({'listing_id': 'listing-123'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    try {
      await service.publishListing(
        farmerName: 'Ama',
        crop: 'Maize',
        category: 'cereals',
        description: 'Fresh maize',
        quantity: 3,
        unit: 'bags',
        askingPrice: 120,
        market: 'Techiman',
        latitude: 7.5864,
        longitude: -1.9382,
      );
    } finally {
      service.dispose();
    }

    expect(requestBody?['latitude'], 7.5864);
    expect(requestBody?['longitude'], -1.9382);
  });

  // ══════════════════════════════════════════════════════════════════════════
  // 1. Backend URL resolution
  // ══════════════════════════════════════════════════════════════════════════
  group('GHarvest AI backend URL resolution', () {
    test('prefers the AI backend URL when configured', () {
      final result = resolveConfiguredBaseUrl(
        aiBackend: 'https://ai.example.com/',
        legacyBackend: 'https://legacy.example.com/',
      );

      expect(result, 'https://ai.example.com');
    });

    test(
      'falls back to the legacy backend URL when the AI setting is empty',
      () {
        final result = resolveConfiguredBaseUrl(
          aiBackend: '',
          legacyBackend: 'http://10.0.2.2:8000/',
        );

        expect(result, 'http://10.0.2.2:8000');
      },
    );

    test('supports the Voice/Kofi project backend URL define', () {
      final result = resolveConfiguredBaseUrl(
        aiBackend: '',
        legacyBackend: '',
        gHarvestBackend: 'http://127.0.0.1:8000/',
      );

      expect(result, 'http://127.0.0.1:8000');
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // 2. TtsAudio model — dialect/voice fields
  // ══════════════════════════════════════════════════════════════════════════
  group('TtsAudio routing metadata', () {
    test('carries provider, dialect and voice', () {
      final audio = TtsAudio(
        bytes: Uint8List.fromList([1, 2, 3]),
        provider: 'stable-twi-tts',
        dialect: 'asante',
        voice: 'twi-6',
      );
      expect(audio.provider, 'stable-twi-tts');
      expect(audio.dialect, 'asante');
      expect(audio.voice, 'twi-6');
    });

    test('null dialect/voice are allowed', () {
      final audio = TtsAudio(bytes: Uint8List(0), provider: 'poto-tts');
      expect(audio.provider, 'poto-tts');
      expect(audio.dialect, isNull);
      expect(audio.voice, isNull);
    });
  });

  // ══════════════════════════════════════════════════════════════════════════
  // 3. AiReply / VoiceReply models
  // ══════════════════════════════════════════════════════════════════════════
  group('AiReply model', () {
    test('parses JSON with all fields', () {
      final reply = AiReply.fromJson({
        'message': 'Hello',
        'language': 'tw',
        'tool_used': 'check_price',
        'data_quality': 'tool_fallback',
        'conversation_id': 'cid-123',
      });
      expect(reply.message, 'Hello');
      expect(reply.language, 'tw');
      expect(reply.toolUsed, 'check_price');
      expect(reply.dataQuality, 'tool_fallback');
      expect(reply.conversationId, 'cid-123');
    });

    test('handles missing optional fields gracefully', () {
      final reply = AiReply.fromJson({'message': 'Hi'});
      expect(reply.message, 'Hi');
      expect(reply.language, isNull);
      expect(reply.toolUsed, isNull);
    });
  });

  group('VoiceReply model', () {
    test('wraps transcript and ai reply', () {
      final reply = VoiceReply(
        transcript: 'Mepe sɛ tomato',
        reply: const AiReply(message: 'Tomato bo yɛ...'),
        conversationId: 'cid-456',
      );
      expect(reply.transcript, 'Mepe sɛ tomato');
      expect(reply.reply.message, 'Tomato bo yɛ...');
      expect(reply.conversationId, 'cid-456');
    });
  });
}
