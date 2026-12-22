import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<void> speakWithBrowserSpeech(
  String text, {
  required String language,
}) async {
  final synthesis = web.window.speechSynthesis;
  synthesis.cancel();

  final utterance = web.SpeechSynthesisUtterance(text)
    ..lang = language == 'tw' ? 'en-GH' : language;
  final completer = Completer<void>();
  utterance.onend = ((web.Event _) {
    if (!completer.isCompleted) completer.complete();
  }).toJS;
  utterance.onerror = ((web.Event event) {
    if (!completer.isCompleted) {
      completer.completeError(
        StateError('Browser speech synthesis failed: ${event.type}'),
      );
    }
  }).toJS;

  synthesis.speak(utterance);
  await completer.future.timeout(
    Duration(seconds: (text.length ~/ 8).clamp(10, 90).toInt()),
    onTimeout: () {
      synthesis.cancel();
      throw TimeoutException('Browser speech synthesis timed out.');
    },
  );
}

void cancelBrowserSpeech() => web.window.speechSynthesis.cancel();
