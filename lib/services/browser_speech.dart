import 'browser_speech_stub.dart'
    if (dart.library.js_interop) 'browser_speech_web.dart'
    as implementation;

Future<void> speakWithBrowserSpeech(String text, {required String language}) =>
    implementation.speakWithBrowserSpeech(text, language: language);

void cancelBrowserSpeech() => implementation.cancelBrowserSpeech();
