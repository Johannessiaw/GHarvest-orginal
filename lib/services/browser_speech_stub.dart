Future<void> speakWithBrowserSpeech(
  String text, {
  required String language,
}) async {
  throw UnsupportedError('Browser speech synthesis is only available on web.');
}

void cancelBrowserSpeech() {}
