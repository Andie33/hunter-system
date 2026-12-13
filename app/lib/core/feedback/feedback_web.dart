import 'dart:js_interop';

import 'package:web/web.dart' as web;

@JS('hsSfx')
external void _sfx(JSString name);
@JS('hsHaptic')
external void _haptic(JSString name);

void platformSfx(String name) => _sfx(name.toJS);
void platformHaptic(String name) => _haptic(name.toJS);

// localStorage can throw in private mode; preferences then just don't persist.
String? platformPrefGet(String key) {
  try {
    return web.window.localStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

void platformPrefSet(String key, String value) {
  try {
    web.window.localStorage.setItem(key, value);
  } catch (_) {}
}
