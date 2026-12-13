import 'dart:js_interop';
import 'dart:typed_data';

@JS('hsSharePng')
external JSPromise<JSString> _share(JSUint8Array bytes, JSString filename, JSString text);

/// Shares (or downloads) a PNG via index.html's hsSharePng. Returns 'shared', 'downloaded' or 'failed'.
Future<String> sharePng(Uint8List bytes, String filename, String text) async {
  try {
    return (await _share(bytes.toJS, filename.toJS, text.toJS).toDart).toDart;
  } catch (_) {
    return 'failed';
  }
}
