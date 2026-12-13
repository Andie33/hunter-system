import 'dart:typed_data';

/// Shares (or downloads) a PNG. Returns 'shared', 'downloaded' or 'failed'.
Future<String> sharePng(Uint8List bytes, String filename, String text) async => 'failed';
