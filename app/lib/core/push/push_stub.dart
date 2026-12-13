/// unsupported | ios-install | denied | on | off
Future<String> pushState() async => 'unsupported';

/// Subscription JSON, or 'denied' / 'failed'.
Future<String> pushSubscribe(String vapidKey) async => 'failed';

/// The endpoint that was removed ('' if none).
Future<String> pushUnsubscribe() async => '';
