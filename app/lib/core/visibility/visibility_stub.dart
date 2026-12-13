/// Calls [onHidden] when the page/app goes to the background. Returns a function that stops listening.
void Function() listenPageHidden(void Function() onHidden) => () {};
