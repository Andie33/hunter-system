import 'dart:js_interop';

@JS('hsPushState')
external JSPromise<JSString> _state();
@JS('hsPushSubscribe')
external JSPromise<JSString> _subscribe(JSString key);
@JS('hsPushUnsubscribe')
external JSPromise<JSString> _unsubscribe();

/// unsupported | ios-install | denied | on | off
Future<String> pushState() async {
  try {
    return (await _state().toDart).toDart;
  } catch (_) {
    return 'unsupported';
  }
}

/// Subscription JSON, or 'denied' / 'failed'.
Future<String> pushSubscribe(String vapidKey) async {
  try {
    return (await _subscribe(vapidKey.toJS).toDart).toDart;
  } catch (_) {
    return 'failed';
  }
}

/// The endpoint that was removed ('' if none).
Future<String> pushUnsubscribe() async {
  try {
    return (await _unsubscribe().toDart).toDart;
  } catch (_) {
    return '';
  }
}
