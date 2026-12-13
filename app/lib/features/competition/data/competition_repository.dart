import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';
import '../../game/domain/models.dart';
import '../../social/data/social_repository.dart';

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

class LadderRow {
  const LadderRow({required this.player, required this.place, required this.points, required this.me, required this.arrow, this.zone});
  final PlayerCard player;
  final int place, points, arrow;
  final bool me;
  final String? zone;

  factory LadderRow.fromJson(Map<String, dynamic> j) => LadderRow(
        player: PlayerCard.fromJson(j),
        place: _i(j['place']),
        points: _i(j['points']),
        me: j['me'] as bool? ?? false,
        arrow: _i(j['arrow']),
        zone: j['zone'] as String?,
      );
}

class League {
  const League({
    required this.tier,
    required this.tierName,
    required this.season,
    required this.seasonWeek,
    required this.seasonWeeks,
    required this.weekEnds,
    required this.zoneSize,
    required this.members,
    this.lastWeek,
  });
  final int tier, seasonWeek, seasonWeeks, zoneSize;
  final String tierName, season;
  final DateTime weekEnds;
  final List<LadderRow> members;
  final Map<String, dynamic>? lastWeek;

  factory League.fromJson(Map<String, dynamic> j) => League(
        tier: _i(j['tier']),
        tierName: j['tier_name'] as String,
        season: j['season'] as String,
        seasonWeek: _i(j['season_week']),
        seasonWeeks: _i(j['season_weeks']),
        weekEnds: DateTime.parse(j['week_ends'] as String),
        zoneSize: _i(j['zone_size']),
        members: [for (final m in j['members'] as List) LadderRow.fromJson(m as Map<String, dynamic>)],
        lastWeek: (j['last_week'] as Map?)?.cast<String, dynamic>(),
      );
}

class Ladder {
  const Ladder({
    this.hidden = false,
    this.reason,
    this.scopeName = '',
    this.count = 0,
    this.place,
    this.points = 0,
    this.arrow = 0,
    this.topPercent,
    this.nextName,
    this.nextGap = 0,
    this.passedMe = const [],
    this.rows = const [],
  });
  final bool hidden;
  final String? reason, nextName;
  final String scopeName;
  final int count, points, arrow, nextGap;
  final int? place, topPercent;
  final List<String> passedMe;
  final List<LadderRow> rows;

  factory Ladder.fromJson(Map<String, dynamic> j) => j['hidden'] == true
      ? Ladder(hidden: true, reason: j['reason'] as String?)
      : Ladder(
          scopeName: j['scope_name'] as String? ?? '',
          count: _i(j['count']),
          place: (j['place'] as num?)?.toInt(),
          points: _i(j['points']),
          arrow: _i(j['arrow']),
          topPercent: (j['top_percent'] as num?)?.toInt(),
          nextName: (j['next'] as Map?)?['name'] as String?,
          nextGap: _i((j['next'] as Map?)?['gap']),
          passedMe: [for (final n in j['passed_me'] as List) '$n'],
          rows: [for (final r in j['rows'] as List) LadderRow.fromJson(r as Map<String, dynamic>)],
        );
}

class AreaWar {
  const AreaWar({
    required this.daysLeft,
    required this.myArea,
    required this.myPoints,
    required this.standings,
    this.lastWinner,
    this.mvp,
    this.captain,
    this.statKings = const [],
  });
  final int daysLeft, myPoints;
  final String? myArea, lastWinner;
  final List<Map<String, dynamic>> standings;
  final PlayerCard? mvp, captain;
  final List<Map<String, dynamic>> statKings;

  Map<String, dynamic>? get mine => standings.where((s) => s['mine'] == true).firstOrNull;

  factory AreaWar.fromJson(Map<String, dynamic> j) => AreaWar(
        daysLeft: _i(j['days_left']),
        myArea: j['my_area'] as String?,
        myPoints: _i(j['my_points']),
        standings: [for (final s in j['standings'] as List) (s as Map).cast<String, dynamic>()],
        lastWinner: j['last_winner'] as String?,
        mvp: j['mvp'] == null ? null : PlayerCard.fromJson(j['mvp'] as Map<String, dynamic>),
        captain: j['captain'] == null ? null : PlayerCard.fromJson(j['captain'] as Map<String, dynamic>),
        statKings: [for (final s in j['stat_kings'] as List) (s as Map).cast<String, dynamic>()],
      );
}

class Raid {
  const Raid({
    required this.id,
    required this.minutes,
    required this.status,
    required this.host,
    required this.members,
    required this.invited,
    this.endsAt,
    this.failedBy,
  });
  final int id, minutes;
  final String status;
  final bool host, invited;
  final List<(PlayerCard, bool)> members; // (player, joined)
  final DateTime? endsAt; // already shifted to this device's clock
  final String? failedBy;

  factory Raid.fromJson(Map<String, dynamic> j) {
    final serverNow = DateTime.parse(j['server_now'] as String);
    final skew = DateTime.now().difference(serverNow);
    return Raid(
      id: _i(j['id']),
      minutes: _i(j['minutes']),
      status: j['status'] as String,
      host: j['host'] as bool? ?? false,
      invited: j['invites'] as bool? ?? false,
      members: [
        for (final m in (j['members'] as List? ?? const []))
          (PlayerCard.fromJson(m as Map<String, dynamic>), m['joined'] as bool? ?? true),
      ],
      endsAt: j['ends_at'] == null ? null : DateTime.parse(j['ends_at'] as String).add(skew),
      failedBy: j['failed_by'] as String?,
    );
  }
}

class CompetitionRepository {
  CompetitionRepository(this._db);
  final SupabaseClient _db;

  Future<League> league() async => League.fromJson(await _db.rpc('my_league') as Map<String, dynamic>);
  Future<Ladder> ladder(String scope, String period) async =>
      Ladder.fromJson(await _db.rpc('my_ladder', params: {'p_scope': scope, 'p_period': period}) as Map<String, dynamic>);
  Future<AreaWar?> war() async {
    final j = await _db.rpc('area_war') as Map<String, dynamic>?;
    return j == null ? null : AreaWar.fromJson(j);
  }

  Future<Map<String, dynamic>> comparison() async => await _db.rpc('my_comparison') as Map<String, dynamic>;

  Future<Raid?> raid() async {
    final j = await _db.rpc('my_raid') as Map<String, dynamic>?;
    return j == null ? null : Raid.fromJson(j);
  }

  Future<void> createRaid(int minutes) => _db.rpc('create_raid', params: {'p_minutes': minutes});
  Future<String> invite(String user) async => await _db.rpc('invite_to_raid', params: {'p_user': user}) as String;
  Future<void> joinRaid(int id) => _db.rpc('join_raid', params: {'p_id': id});
  Future<void> startRaid(int id) => _db.rpc('start_raid', params: {'p_id': id});
  Future<void> ping(int id) => _db.rpc('raid_ping', params: {'p_id': id});
  Future<void> leaveRaid(int id) => _db.rpc('leave_raid', params: {'p_id': id});

  /// Returns [focus award (may be null), loot award] and the chest rarity.
  Future<(List<AwardResult>, String)> finishRaid(int id) async {
    final j = await _db.rpc('finish_raid', params: {'p_id': id}) as Map<String, dynamic>;
    return (
      [
        for (final k in const ['award', 'loot'])
          if (j[k] != null && (j[k] as Map)['awarded'] != null) AwardResult.fromJson(j[k] as Map<String, dynamic>),
      ],
      j['chest'] as String? ?? 'common',
    );
  }
}

/// Dev previews may replace this (HS_DEV builds only).
CompetitionRepository? devCompetitionRepository;

final competitionRepositoryProvider =
    Provider<CompetitionRepository>((ref) => devCompetitionRepository ?? CompetitionRepository(ref.watch(supabaseProvider)));
final leagueProvider = FutureProvider<League>((ref) => ref.watch(competitionRepositoryProvider).league());
final ladderProvider = FutureProvider.family<Ladder, (String, String)>(
    (ref, k) => ref.watch(competitionRepositoryProvider).ladder(k.$1, k.$2));
final areaWarProvider = FutureProvider<AreaWar?>((ref) => ref.watch(competitionRepositoryProvider).war());
final comparisonProvider = FutureProvider<Map<String, dynamic>>((ref) => ref.watch(competitionRepositoryProvider).comparison());
final raidProvider = FutureProvider<Raid?>((ref) => ref.watch(competitionRepositoryProvider).raid());

void refreshCompetition(WidgetRef ref) {
  ref.invalidate(leagueProvider);
  ref.invalidate(ladderProvider);
  ref.invalidate(areaWarProvider);
  ref.invalidate(comparisonProvider);
}
