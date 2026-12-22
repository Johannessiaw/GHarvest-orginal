import 'dart:typed_data';

String createAudioObjectUrl(Uint8List bytes, {required String mimeType}) =>
    throw UnsupportedError('Audio object URLs are only available on the web.');

void revokeAudioObjectUrl(String url) {}
