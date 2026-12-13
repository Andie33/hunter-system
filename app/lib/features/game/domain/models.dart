// Shapes returned by the server's `my_dashboard()` and XP-awarding RPCs.

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

class StatInfo {
  const StatInfo({
    required this.code,
    required this.name,
    required this.xp,
    required this.level,
    required this.rank,
    required this.levelXp,
    required this.levelXpNeeded,
  });
  final String code, name, rank;
  final int xp, level, levelXp, levelXpNeeded;
  double get progress => levelXpNeeded == 0 ? 0 : (levelXp / levelXpNeeded).clamp(0, 1);

  factory StatInfo.fromJson(Map<String, dynamic> j) => StatInfo(
        code: j['code'] as String,
        name: j['name'] as String,
        xp: _i(j['xp']),
        level: _i(j['level']),
        rank: j['rank'] as String,
        levelXp: _i(j['level_xp']),
        levelXpNeeded: _i(j['level_xp_needed']),
      );
}

class TutorialQuest {
  const TutorialQuest({
    required this.code,
    required this.stat,
    required this.xp,
    required this.title,
    required this.subtitle,
    required this.done,
  });
  final String code, stat, title, subtitle;
  final int xp;
  final bool done;

  factory TutorialQuest.fromJson(Map<String, dynamic> j) => TutorialQuest(
        code: j['code'] as String,
        stat: j['stat'] as String,
        xp: _i(j['xp']),
        title: j['title'] as String,
        subtitle: j['subtitle'] as String,
        done: j['done'] as bool,
      );
}

class Dashboard {
  const Dashboard({
    required this.displayName,
    required this.username,
    required this.mainGoal,
    required this.hunterLevel,
    required this.overallRank,
    required this.totalXp,
    required this.signupNumber,
    required this.className,
    required this.levelXp,
    required this.levelXpNeeded,
    required this.stats,
    required this.todayXp,
    required this.dailyCap,
    required this.combo,
    required this.tutorial,
  });

  final String? displayName, username, mainGoal, className;
  final int hunterLevel, totalXp, signupNumber, levelXp, levelXpNeeded, todayXp, dailyCap, combo;
  final String overallRank;
  final List<StatInfo> stats;
  final List<TutorialQuest> tutorial;

  double get levelProgress => levelXpNeeded == 0 ? 0 : (levelXp / levelXpNeeded).clamp(0, 1);

  factory Dashboard.fromJson(Map<String, dynamic> j) {
    final p = j['profile'] as Map<String, dynamic>;
    final t = j['today'] as Map<String, dynamic>;
    return Dashboard(
      displayName: p['display_name'] as String?,
      username: p['username'] as String?,
      mainGoal: p['main_goal'] as String?,
      hunterLevel: _i(p['hunter_level']),
      overallRank: p['overall_rank'] as String,
      totalXp: _i(p['total_xp']),
      signupNumber: _i(p['signup_number']),
      className: p['class_name'] as String?,
      levelXp: _i(p['level_xp']),
      levelXpNeeded: _i(p['level_xp_needed']),
      stats: [for (final s in j['stats'] as List) StatInfo.fromJson(s as Map<String, dynamic>)],
      todayXp: _i(t['xp']),
      dailyCap: _i(t['cap']),
      combo: _i(t['combo']),
      tutorial: [for (final q in j['tutorial'] as List) TutorialQuest.fromJson(q as Map<String, dynamic>)],
    );
  }
}

/// Something worth celebrating after XP is awarded.
class GameEvent {
  const GameEvent({required this.type, this.stat, required this.from, required this.to});
  final String type; // stat_level | stat_rank | hunter_level | overall_rank | class_change
  final String? stat;
  final String from, to;

  factory GameEvent.fromJson(Map<String, dynamic> j) => GameEvent(
        type: j['type'] as String,
        stat: j['stat'] as String?,
        from: '${j['from']}',
        to: '${j['to']}',
      );
}

class AwardResult {
  const AwardResult({
    required this.stat,
    required this.base,
    required this.awarded,
    required this.crit,
    required this.combo,
    required this.capped,
    required this.dailyXp,
    required this.dailyCap,
    required this.events,
    this.questTitle,
  });
  final String? questTitle;
  final String stat;
  final int base, awarded, combo, dailyXp, dailyCap;
  final bool crit, capped;
  final List<GameEvent> events;

  factory AwardResult.fromJson(Map<String, dynamic> j) => AwardResult(
        stat: j['stat'] as String,
        base: _i(j['base']),
        awarded: _i(j['awarded']),
        crit: j['crit'] as bool,
        combo: _i(j['combo']),
        capped: j['capped'] as bool,
        dailyXp: _i(j['daily_xp']),
        dailyCap: _i(j['daily_cap']),
        events: [for (final e in j['events'] as List) GameEvent.fromJson(e as Map<String, dynamic>)],
        questTitle: j['quest_title'] as String?,
      );

  /// For RPCs returning `{award, quests: [...]}`: every award, in order.
  static List<AwardResult> listFrom(Map<String, dynamic> j) => [
        if (j['award'] != null) AwardResult.fromJson(j['award'] as Map<String, dynamic>),
        for (final q in (j['quests'] as List? ?? const [])) AwardResult.fromJson(q as Map<String, dynamic>),
      ];
}

class AwakeningResult {
  const AwakeningResult({
    required this.stats,
    required this.hunterLevel,
    required this.overallRank,
    required this.classCode,
  });
  final List<({String stat, String rank, int level})> stats;
  final int hunterLevel;
  final String overallRank;
  final String? classCode;

  factory AwakeningResult.fromJson(Map<String, dynamic> j) => AwakeningResult(
        stats: [
          for (final s in j['stats'] as List)
            (stat: s['stat'] as String, rank: s['rank'] as String, level: _i(s['level'])),
        ],
        hunterLevel: _i(j['hunter_level']),
        overallRank: j['overall_rank'] as String,
        classCode: j['class'] as String?,
      );
}

/// Static info about stats and classes (names, descriptions).
const statNames = {
  'STR': 'Strength', 'INT': 'Intelligence', 'DIS': 'Discipline', 'WIS': 'Wisdom', 'AGI': 'Agility',
  'VIT': 'Vitality', 'CHA': 'Charisma', 'WLT': 'Wealth', 'CRF': 'Craft',
};
