import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'pwa.dart';

@JS('hsIsStandalone')
external JSBoolean _isStandalone();
@JS('hsCanInstall')
external JSBoolean _canInstall();
@JS('hsInstall')
external void _install();

bool pwaIsStandalone() => _isStandalone().toDart;
bool pwaCanInstall() => _canInstall().toDart;
void pwaInstall() => _install();

DevicePlatform pwaPlatform() {
  final ua = web.window.navigator.userAgent.toLowerCase();
  final iPadOs = ua.contains('macintosh') && web.window.navigator.maxTouchPoints > 1;
  if (ua.contains('iphone') || ua.contains('ipad') || ua.contains('ipod') || iPadOs) {
    return DevicePlatform.ios;
  }
  if (ua.contains('android')) return DevicePlatform.android;
  return DevicePlatform.other;
}

/// Full reload from the start page (used after "Start over" so no stale data stays in memory).
void pwaRestart() => web.window.location.replace(web.document.baseURI);
