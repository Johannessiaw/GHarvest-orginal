import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gharvest/services/kofi_service.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class _CaptureClient extends http.BaseClient {
  http.BaseRequest? request;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    this.request = request;
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode('{"reply":"Akwaaba"}')),
      200,
      request: request,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('uses the Android emulator URL unless an AI URL is configured', () {
    expect(resolveKofiBaseUrl(isAndroid: true), 'http://10.0.2.2:3001');
    expect(
      resolveKofiBaseUrl(
        configured: 'https://kofi.example.test///',
        isAndroid: true,
      ),
      'https://kofi.example.test',
    );
  });

  test(
    'text chat defaults to Twi and includes the active app screen',
    () async {
      final client = _CaptureClient();
      final service = KofiService(client: client);
      addTearDown(service.dispose);

      final result = await service.chat(
        message: 'Help me find the market',
        screenName: 'Home',
      );

      expect(result['reply'], 'Akwaaba');
      final request = client.request! as http.Request;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['language'], 'tw');
      expect(body['screen_context'], {'screen_name': 'Home'});
      expect(body['session_id'], isNotEmpty);
    },
  );

  test('voice turns default to Twi and upload recorded audio', () async {
    final directory = await Directory.systemTemp.createTemp('kofi-test-');
    addTearDown(() => directory.delete(recursive: true));
    final audioFile = File('${directory.path}/turn.wav');
    await audioFile.writeAsBytes([0, 1, 2]);

    final client = _CaptureClient();
    final service = KofiService(client: client);
    addTearDown(service.dispose);

    final result = await service.voiceTurn(audioFile: audioFile);

    expect(result['reply'], 'Akwaaba');
    final request = client.request! as http.MultipartRequest;
    expect(request.fields['language'], 'tw');
    expect(request.fields['session_id'], isNotEmpty);
    expect(request.files.single.filename, 'turn.wav');
  });
}
