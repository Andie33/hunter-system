import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/pwa/pwa.dart';
import '../../../core/widgets/system_panel.dart';

class InstallGuideScreen extends StatefulWidget {
  const InstallGuideScreen({super.key});

  @override
  State<InstallGuideScreen> createState() => _InstallGuideScreenState();
}

class _InstallGuideScreenState extends State<InstallGuideScreen> {
  late DevicePlatform _tab = pwaPlatform() == DevicePlatform.ios ? DevicePlatform.ios : DevicePlatform.android;

  @override
  Widget build(BuildContext context) {
    final installed = pwaIsStandalone();
    return Scaffold(
      appBar: AppBar(
        title: const Text('INSTALL APP'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/'),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (installed)
              const SystemPanel(
                title: 'INSTALLED',
                child: Text('You are using the installed app. Shabash!', textAlign: TextAlign.center),
              )
            else ...[
              const Text(
                'Install Hunter System on your home screen. It opens full-screen like a normal app '
                'and is needed for notifications on iPhone.',
                style: TextStyle(color: HsColors.textDim, height: 1.5),
              ),
              const SizedBox(height: 20),
              SegmentedButton<DevicePlatform>(
                segments: const [
                  ButtonSegment(value: DevicePlatform.android, label: Text('Android'), icon: Icon(Icons.android)),
                  ButtonSegment(value: DevicePlatform.ios, label: Text('iPhone'), icon: Icon(Icons.phone_iphone)),
                ],
                selected: {_tab},
                onSelectionChanged: (s) => setState(() => _tab = s.first),
              ),
              const SizedBox(height: 20),
              if (_tab == DevicePlatform.android) ...[
                if (pwaCanInstall()) ...[
                  FilledButton.icon(
                    onPressed: () => setState(pwaInstall),
                    icon: const Icon(Icons.download),
                    label: const Text('INSTALL NOW'),
                  ),
                  const SizedBox(height: 16),
                  const Text('Or do it manually:', style: TextStyle(color: HsColors.textDim)),
                  const SizedBox(height: 8),
                ],
                const _Steps([
                  'Open this page in Chrome.',
                  'Tap the ⋮ menu (top right).',
                  'Tap "Add to Home screen" or "Install app".',
                  'Tap "Install". The Hunter icon appears on your home screen.',
                ]),
              ] else
                const _Steps([
                  'Open this page in Safari (other iPhone browsers may not offer this).',
                  'Tap the Share button (square with an arrow ↑) at the bottom.',
                  'Scroll down and tap "Add to Home Screen".',
                  'Tap "Add". Open the app from the new Hunter icon.',
                ]),
            ],
          ],
        ),
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps(this.steps);
  final List<String> steps;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: HsColors.cyan.withValues(alpha: 0.15),
                  child: Text('${i + 1}', style: const TextStyle(color: HsColors.cyan, fontSize: 13)),
                ),
                const SizedBox(width: 12),
                Expanded(child: Padding(padding: const EdgeInsets.only(top: 4), child: Text(steps[i]))),
              ]),
            ),
        ],
      );
}
