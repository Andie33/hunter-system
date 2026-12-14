import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'dart:convert';

import '../../../app/env.dart';
import '../../../core/push/push.dart';
import '../../../core/pwa/pwa.dart';
import '../../../core/supabase.dart';
import '../../social/data/social_repository.dart';

import '../../../app/theme.dart';
import '../../../core/feedback/feedback.dart';
import '../../deen/data/deen_repository.dart';
import '../../game/data/game_repository.dart';
import '../../game/domain/models.dart';
import '../../game/domain/today.dart';
import '../../auth/data/auth_repository.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fb = ref.watch(feedbackProvider);
    void save({bool? sound, bool? haptics}) {
      ref.read(feedbackProvider.notifier).set(sound: sound, haptics: haptics);
      final now = ref.read(feedbackProvider);
      if (now.sound) ref.read(feedbackProvider.notifier).play(Fx.tap);
      // Mirror to the database; failures are harmless (the local setting already applies).
      ref.read(gameRepositoryProvider).saveFeedbackSettings(sound: now.sound, haptics: now.haptics).ignore();
    }

    return Scaffold(
      appBar: AppBar(title: const Text('SETTINGS')),
      body: SafeArea(
        child: ListView(
          children: [
            const _ThemePicker(),
            const Divider(),
            SwitchListTile(
              secondary: const Icon(Icons.volume_up_outlined),
              title: const Text('Sound effects'),
              value: fb.sound,
              onChanged: (v) => save(sound: v),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.vibration),
              title: const Text('Vibration'),
              subtitle: const Text('Android only. iPhone browsers do not support it.'),
              value: fb.haptics,
              onChanged: (v) => save(haptics: v),
            ),
            Divider(color: HsColors.surfaceHigh),
            const _GameSettings(),
            const _DeenToggle(),
            const _ComparisonToggle(),
            const _PushToggle(),
            Divider(color: HsColors.surfaceHigh),
            ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: const Text('Edit profile'),
              onTap: () => context.push('/setup'),
            ),
            ListTile(
              leading: const Icon(Icons.install_mobile),
              title: const Text('Install on home screen'),
              onTap: () => context.push('/install'),
            ),
            Divider(color: HsColors.surfaceHigh),
            const _StartOver(),
            ListTile(
              leading: Icon(Icons.logout, color: HsColors.danger),
              title: Text('Sign out', style: TextStyle(color: HsColors.danger)),
              onTap: () => ref.read(authRepositoryProvider).signOut(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Daily-loop controls: wake time, focus stats, rest day and busy mode.
class _GameSettings extends ConsumerWidget {
  const _GameSettings();

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() f, String ok) async {
    try {
      await f();
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok)));
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save. Try again.')));
      }
    }
    refreshGame(ref);
  }

  Future<void> _pickWake(BuildContext context, WidgetRef ref, Today t) async {
    final parts = t.wakeTime.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
    );
    if (picked == null || !context.mounted) return;
    final hhmm = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    await _run(context, ref, () => ref.read(gameRepositoryProvider).setWakeTime(hhmm), 'Wake-up time set to $hhmm');
  }

  Future<void> _pickStats(BuildContext context, WidgetRef ref, Today t) async {
    final chosen = await showDialog<List<String>>(
      context: context,
      builder: (_) => _FocusStatsDialog(initial: t.focusStats),
    );
    if (chosen == null || !context.mounted) return;
    await _run(context, ref, () => ref.read(gameRepositoryProvider).setFocusStats(chosen),
        'Focus stats saved. New quests use them from tomorrow.');
  }

  Future<void> _rest(BuildContext context, WidgetRef ref) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: HsColors.surface,
        title: const Text('Take a rest day?'),
        content: const Text('Today has no quests and your streak is safe. You get one rest day per week.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('REST')),
        ],
      ),
    );
    if (yes == true && context.mounted) {
      await _run(context, ref, () => ref.read(gameRepositoryProvider).takeRestDay(), 'Rest day. Aaram karo, kal milte hain.');
    }
  }

  Future<void> _busy(BuildContext context, WidgetRef ref, bool active) async {
    final days = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        backgroundColor: HsColors.surface,
        title: const Text('Busy mode'),
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text('Exams, travel, sickness: one easy quest a day keeps your streak alive.',
                style: TextStyle(color: HsColors.textDim)),
          ),
          for (final d in [1, 3, 7, 14])
            SimpleDialogOption(onPressed: () => Navigator.pop(context, d), child: Text('$d day${d == 1 ? '' : 's'}')),
          if (active)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, 0),
              child: Text('Turn off', style: TextStyle(color: HsColors.danger)),
            ),
        ],
      ),
    );
    if (days == null || !context.mounted) return;
    await _run(context, ref, () => ref.read(gameRepositoryProvider).setBusyMode(days),
        days == 0 ? 'Busy mode off from tomorrow.' : 'Busy mode on for $days day${days == 1 ? '' : 's'}.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(todayProvider).value;
    if (t == null) return const SizedBox.shrink();
    final busy = t.busyUntil != null;
    return Column(children: [
      ListTile(
        leading: const Icon(Icons.alarm),
        title: const Text('Wake-up time'),
        subtitle: Text('${t.wakeTime}  (check in up to 1 hour before, 30 min after)'),
        onTap: () => _pickWake(context, ref, t),
      ),
      ListTile(
        leading: const Icon(Icons.track_changes),
        title: const Text('Focus stats'),
        subtitle: Text(t.focusStats.map((c) => statNames[c] ?? c).join(', ')),
        onTap: () => _pickStats(context, ref, t),
      ),
      ListTile(
        leading: const Icon(Icons.bedtime_outlined),
        title: const Text('Take a rest day'),
        subtitle: Text(t.mode == 'rest'
            ? 'Resting today'
            : t.restAvailable
                ? 'One per week. Streak stays safe.'
                : 'Already used this week'),
        enabled: t.restAvailable && t.mode != 'rest',
        onTap: () => _rest(context, ref),
      ),
      ListTile(
        leading: const Icon(Icons.work_history_outlined),
        title: const Text('Busy mode'),
        subtitle: Text(busy ? 'On until ${t.busyUntil}' : 'Off'),
        onTap: () => _busy(context, ref, busy),
      ),
    ]);
  }
}

class _FocusStatsDialog extends StatefulWidget {
  const _FocusStatsDialog({required this.initial});
  final List<String> initial;

  @override
  State<_FocusStatsDialog> createState() => _FocusStatsDialogState();
}

class _FocusStatsDialogState extends State<_FocusStatsDialog> {
  late final Set<String> _sel = {...widget.initial};
  static const _codes = ['STR', 'INT', 'DIS', 'WIS', 'AGI', 'VIT', 'CHA', 'WLT', 'CRF'];

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: HsColors.surface,
      title: const Text('Pick 3 focus stats'),
      content: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final c in _codes)
          FilterChip(
            label: Text(statNames[c] ?? c),
            selected: _sel.contains(c),
            onSelected: (v) => setState(() {
              if (v && _sel.length < 3) _sel.add(c);
              if (!v) _sel.remove(c);
            }),
          ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL')),
        TextButton(
          onPressed: _sel.length == 3 ? () => Navigator.pop(context, _sel.toList()) : null,
          child: Text('SAVE (${_sel.length}/3)'),
        ),
      ],
    );
  }
}

class _DeenToggle extends ConsumerWidget {
  const _DeenToggle();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(deenEnabledProvider).value;
    if (on == null) return const SizedBox.shrink();
    return SwitchListTile(
      secondary: const Icon(Icons.mosque_outlined),
      title: const Text('Private Deen tracker'),
      subtitle: const Text('Only you see it. Earns no XP. Turning it off keeps your data.'),
      value: on,
      onChanged: (v) async {
        await ref.read(deenRepositoryProvider).setEnabled(v);
        ref.invalidate(deenEnabledProvider);
      },
    );
  }
}

class _ComparisonToggle extends ConsumerWidget {
  const _ComparisonToggle();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(comparisonAlertsProvider).value;
    if (on == null) return const SizedBox.shrink();
    return SwitchListTile(
      secondary: const Icon(Icons.compare_arrows),
      title: const Text('Comparison alerts'),
      subtitle: const Text('"Your rival just passed you" and similar nudges.'),
      value: on,
      onChanged: (v) async {
        await ref.read(socialRepositoryProvider).setComparisonAlerts(v);
        ref.invalidate(comparisonAlertsProvider);
      },
    );
  }
}

final _pushStateProvider = FutureProvider<String>((ref) => pushState());

class _PushToggle extends ConsumerStatefulWidget {
  const _PushToggle();

  @override
  ConsumerState<_PushToggle> createState() => _PushToggleState();
}

class _PushToggleState extends ConsumerState<_PushToggle> {
  bool _busy = false;

  Future<void> _set(bool on) async {
    setState(() => _busy = true);
    final db = ref.read(supabaseProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (on) {
        final res = await pushSubscribe(Env.vapidPublicKey);
        if (res == 'denied' || res == 'failed') {
          messenger.showSnackBar(SnackBar(
              content: Text(res == 'denied'
                  ? 'Notifications are blocked. Allow them in your browser or phone settings.'
                  : 'Could not turn on notifications on this device.')));
        } else {
          final j = jsonDecode(res) as Map<String, dynamic>;
          final keys = j['keys'] as Map<String, dynamic>;
          await db.rpc('save_push_subscription',
              params: {'p_endpoint': j['endpoint'], 'p_p256dh': keys['p256dh'], 'p_auth': keys['auth']});
          messenger.showSnackBar(const SnackBar(content: Text('Notifications on. Quiet hours: 11 pm to 7 am.')));
        }
      } else {
        final ep = await pushUnsubscribe();
        if (ep.isNotEmpty) await db.from('push_subscriptions').delete().eq('endpoint', ep);
      }
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Something went wrong. Try again.')));
    } finally {
      ref.invalidate(_pushStateProvider);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(_pushStateProvider).value;
    if (state == null) return const SizedBox.shrink();
    final subtitle = switch (state) {
      'ios-install' => 'On iPhone: add the app to your Home Screen first, then turn this on there.',
      'unsupported' => 'This browser does not support notifications.',
      'denied' => 'Blocked. Allow notifications for this site in your browser settings.',
      _ => 'Quests waiting, vows, duels, rival alerts. Quiet 11 pm to 7 am.',
    };
    return SwitchListTile(
      secondary: const Icon(Icons.notifications_active_outlined),
      title: const Text('Push notifications'),
      subtitle: Text(subtitle),
      value: state == 'on',
      onChanged: _busy || state == 'unsupported' || state == 'ios-install' || state == 'denied' ? null : _set,
    );
  }
}

/// Wipes all progress (server-side) and restarts the app at the Awakening.
class _StartOver extends ConsumerWidget {
  const _StartOver();

  Future<void> _confirm(BuildContext context, WidgetRef ref) async {
    final text = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) => AlertDialog(
          backgroundColor: HsColors.surface,
          title: const Text('Start over from zero?'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(
              'This permanently deletes your XP, stats, ranks, streaks, quests, workouts, journal, Deen tracker, '
              'tasks, dungeons, titles, chests, avatar, friends, party and league. You will redo the Awakening.\n\n'
              'Kept: your Google sign-in, username, area and app settings. The bots start over too.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: text,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Type RESET to confirm'),
              onChanged: (_) => setState(() {}),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('CANCEL')),
            TextButton(
              onPressed: text.text.trim() == 'RESET' ? () => Navigator.pop(c, true) : null,
              child: Text('START OVER', style: TextStyle(color: HsColors.danger)),
            ),
          ],
        ),
      ),
    );
    text.dispose();
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(supabaseProvider).rpc('reset_my_progress', params: {'p_confirm': 'RESET'});
      messenger.showSnackBar(const SnackBar(content: Text('Progress erased. A new Awakening begins...')));
      await Future<void>.delayed(const Duration(milliseconds: 900));
      pwaRestart();
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not reset. Nothing was deleted. Try again.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
        leading: Icon(Icons.restart_alt, color: HsColors.danger),
        title: Text('Start over', style: TextStyle(color: HsColors.danger)),
        subtitle: const Text('Erase all progress and redo the Awakening'),
        onTap: () => _confirm(context, ref),
      );
}

/// Theme cards: tap to switch instantly (saved on this device).
class _ThemePicker extends ConsumerWidget {
  const _ThemePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(themeProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 0, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('THEME', style: TextStyle(color: HsColors.textDim, letterSpacing: 2, fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        SizedBox(
          height: 118,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final p in hsPalettes)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: _ThemeCard(
                  palette: p,
                  selected: p.id == current.id,
                  onTap: () {
                    ref.read(feedbackProvider.notifier).play(Fx.tap);
                    ref.read(themeProvider.notifier).select(p);
                  },
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.palette, required this.selected, required this.onTap});
  final HsPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Semantics(
      button: true,
      selected: selected,
      label: '${p.name} theme',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          width: 92,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: p.bg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? p.cyan : p.surfaceHigh, width: selected ? 2 : 1),
            boxShadow: selected ? [BoxShadow(color: p.cyan.withValues(alpha: 0.35), blurRadius: 14)] : const [],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // mini preview: a card with an accent bar and two text lines
            Container(
              height: 46,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(8)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(height: 5, width: 40, decoration: BoxDecoration(color: p.text, borderRadius: BorderRadius.circular(3))),
                const SizedBox(height: 4),
                Container(height: 4, width: 28, decoration: BoxDecoration(color: p.textDim, borderRadius: BorderRadius.circular(3))),
                const Spacer(),
                Container(height: 6, decoration: BoxDecoration(color: p.cyan, borderRadius: BorderRadius.circular(3))),
              ]),
            ),
            const Spacer(),
            Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: p.cyan, shape: BoxShape.circle)),
              const SizedBox(width: 3),
              Container(width: 10, height: 10, decoration: BoxDecoration(color: p.violet, shape: BoxShape.circle)),
              const Spacer(),
              if (selected) Icon(Icons.check_circle, size: 16, color: p.cyan),
            ]),
            const SizedBox(height: 4),
            Text(p.name, style: TextStyle(color: p.text, fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }
}
