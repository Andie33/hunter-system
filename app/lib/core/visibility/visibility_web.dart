import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Calls [onHidden] when the tab/app goes to the background. Returns a function that stops listening.
void Function() listenPageHidden(void Function() onHidden) {
  final handler = ((web.Event _) {
    if (web.document.visibilityState == 'hidden') onHidden();
  }).toJS;
  web.document.addEventListener('visibilitychange', handler);
  return () => web.document.removeEventListener('visibilitychange', handler);
}
