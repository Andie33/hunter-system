import 'dart:js_interop';

import 'package:material_ui/material_ui.dart' show Color;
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

@JS('hsSetChrome')
external void _setChrome(JSString bg, JSString accent);

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Browser chrome (status bar colour, page background behind Flutter) follows the theme.
void platformSetChrome(Color bg, Color accent) {
  try {
    _setChrome(_hex(bg).toJS, _hex(accent).toJS);
  } catch (_) {}
}
