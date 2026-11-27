// Browser/PWA helpers. On native builds (later) the stub is used instead.
export 'pwa_stub.dart' if (dart.library.js_interop) 'pwa_web.dart';

enum DevicePlatform { ios, android, other }
