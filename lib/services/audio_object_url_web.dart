import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

String createAudioObjectUrl(Uint8List bytes, {required String mimeType}) {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  return web.URL.createObjectURL(blob);
}

void revokeAudioObjectUrl(String url) => web.URL.revokeObjectURL(url);
