import 'pwa.dart';

bool pwaIsStandalone() => true;
bool pwaCanInstall() => false;
void pwaInstall() {}
DevicePlatform pwaPlatform() => DevicePlatform.other;
void pwaRestart() {}
