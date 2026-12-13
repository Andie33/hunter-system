// Shape returned by the server's `my_today()` RPC.

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

class DailyQuest {
  const DailyQuest({
    required this.id,
    required this.kind,
    required this.stat,
    required this.title,
    required this.subtitle,
    required this.xp,
    required this.verification,
    required this.target,
    required this.progress,
    required this.status,
  });
  final int id, xp, target, progress;
  final String kind, stat, title, subtitle, verification, status;
  bool get done => status == 'done';

  factory DailyQuest.fromJson(Map<String, dynamic> j) => DailyQuest(
        id: _i(j['id']),
        kind: j['kind'] as String,
        stat: j['stat'] as String,
        title: j['title'] as String,
        subtitle: j['subtitle'] as String,
        xp: _i(j['xp']),
        verification: j['verification'] as String,
        target: _i(j['target']),
        progress: _i(j['progress']),
        status: j['status'] as String,
      );
}

class FocusSession {
  const FocusSession({required this.id, required this.plannedMin, this.label, required this.startedAt});
  final int id, plannedMin;
  final String? label;
  final DateTime startedAt;
  DateTime get endsAt => startedAt.add(Duration(minutes: plannedMin));

  factory FocusSession.fromJson(Map<String, dynamic> j) => FocusSession(
        id: _i(j['id']),
        plannedMin: _i(j['planned_min']),
        label: j['label'] as String?,
        startedAt: DateTime.parse(j['started_at'] as String),
      );
}

class QuitHabit {
  const QuitHabit({
    required this.id,
    required this.name,
    required this.days,
    required this.bestDays,
    required this.claimedToday,
  });
  final int id, days, bestDays;
  final String name;
  final bool claimedToday;

  factory QuitHabit.fromJson(Map<String, dynamic> j) => QuitHabit(
        id: _i(j['id']),
        name: j['name'] as String,
        days: _i(j['days']),
        bestDays: _i(j['best_days']),
        claimedToday: j['claimed_today'] as bool? ?? false,
      );
}

class DayNews {
  const DayNews({required this.day, required this.result, required this.done, required this.quota});
  final String day, result;
  final int done, quota;
}

class Today {
  const Today({
    required this.day,
    required this.serverOffset,
    required this.mode,
    required this.busyUntil,
    required this.restAvailable,
    required this.quota,
    required this.quests,
    required this.streak,
    required this.best,
    required this.shields,
    required this.missedInRow,
    required this.news,
    required this.rankDrops,
    required this.activeFocus,
    required this.focusMinutesToday,
    required this.readingPagesToday,
    required this.wakeTime,
    required this.wakeChecked,
    required this.wakeWindowOpen,
    required this.wakeWindow,
    required this.habits,
    required this.focusStats,
    required this.balanceUnlocked,
  });

  final String day, mode, wakeTime, wakeWindow;
  final String? busyUntil;

  /// server clock minus device clock, so timers use the server's time.
  final Duration serverOffset;
  final bool restAvailable, wakeChecked, wakeWindowOpen, balanceUnlocked;
  final int quota, streak, best, shields, missedInRow, rankDrops, focusMinutesToday, readingPagesToday;
  final List<DailyQuest> quests;
  final List<DayNews> news;
  final FocusSession? activeFocus;
  final List<QuitHabit> habits;
  final List<String> focusStats;

  int get doneCount => quests.where((q) => q.done).length;
  bool get cleared => doneCount >= quota;
  DateTime get serverNow => DateTime.now().add(serverOffset);

  factory Today.fromJson(Map<String, dynamic> j) {
    final st = j['streak'] as Map<String, dynamic>;
    final news = j['news'] as Map<String, dynamic>;
    final focus = j['focus'] as Map<String, dynamic>;
    final wake = j['wake'] as Map<String, dynamic>;
    return Today(
      day: j['day'] as String,
      serverOffset: DateTime.parse(j['server_now'] as String).difference(DateTime.now()),
      mode: j['mode'] as String,
      busyUntil: j['busy_until'] as String?,
      restAvailable: j['rest_available'] as bool,
      quota: _i(j['quota']),
      quests: [for (final q in j['quests'] as List) DailyQuest.fromJson(q as Map<String, dynamic>)],
      streak: _i(st['current']),
      best: _i(st['best']),
      shields: _i(st['shields']),
      missedInRow: _i(st['missed_in_row']),
      news: [
        for (final d in news['days'] as List)
          DayNews(day: d['day'] as String, result: d['result'] as String, done: _i(d['done']), quota: _i(d['quota'])),
      ],
      rankDrops: _i(news['rank_drops']),
      activeFocus: focus['active'] == null ? null : FocusSession.fromJson(focus['active'] as Map<String, dynamic>),
      focusMinutesToday: _i(focus['minutes_today']),
      readingPagesToday: _i(j['reading_pages_today']),
      wakeTime: wake['time'] as String,
      wakeChecked: wake['checked'] as bool,
      wakeWindowOpen: wake['window_open'] as bool,
      wakeWindow: '${wake['window_start']}–${wake['window_end']}',
      habits: [for (final h in j['habits'] as List) QuitHabit.fromJson(h as Map<String, dynamic>)],
      focusStats: [for (final s in (j['focus_stats'] as List? ?? const [])) s as String],
      balanceUnlocked: j['balance_unlocked'] as bool? ?? false,
    );
  }
}
