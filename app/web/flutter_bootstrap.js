{{flutter_js}}
{{flutter_build_config}}

// No serviceWorkerSettings: we use our own web/sw.js (registered in index.html).
// Flutter's deprecated worker would replace ours and unregister itself.
_flutter.loader.load();
