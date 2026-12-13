/// Calls [onHidden] when the page/app goes to the background. Returns a function that stops listening.
void Function() listenPageHidden(void Function() onHidden) => () {};

/// Keeps the screen from sleeping (where the browser supports it).
void keepScreenOn(bool on) {}
