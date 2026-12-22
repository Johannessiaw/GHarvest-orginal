import 'dart:typed_data';

import 'audio_object_url_stub.dart'
    if (dart.library.html) 'audio_object_url_web.dart' as implementation;

String createAudioObjectUrl(Uint8List bytes, {required String mimeType}) =>
    implementation.createAudioObjectUrl(bytes, mimeType: mimeType);

void revokeAudioObjectUrl(String url) =>
    implementation.revokeAudioObjectUrl(url);
