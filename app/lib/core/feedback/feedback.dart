import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'feedback_platform.dart';

/// Sound + vibration. Preferences are cached in the browser so they apply instantly,
/// and mirrored to `user_settings` in the database.
enum Fx { tap, open, quest, crit, levelup, rankup, reveal, scan }

class FeedbackSettings {
  const FeedbackSettings({this.sound = true, this.haptics = true});
  final bool sound;
  final bool haptics;
}

class FeedbackController extends Notifier<FeedbackSettings> {
  static const _kSound = 'hs.sfx', _kHaptics = 'hs.haptics';

  @override
  FeedbackSettings build() {
    return FeedbackSettings(
      sound: platformPrefGet(_kSound) != '0',
      haptics: platformPrefGet(_kHaptics) != '0',
    );
  }

  void set({bool? sound, bool? haptics}) {
    state = FeedbackSettings(sound: sound ?? state.sound, haptics: haptics ?? state.haptics);
    platformPrefSet(_kSound, state.sound ? '1' : '0');
    platformPrefSet(_kHaptics, state.haptics ? '1' : '0');
  }

  void play(Fx fx) {
    if (state.sound) platformSfx(fx.name);
    if (state.haptics) platformHaptic(fx.name);
  }
}

final feedbackProvider = NotifierProvider<FeedbackController, FeedbackSettings>(FeedbackController.new);
