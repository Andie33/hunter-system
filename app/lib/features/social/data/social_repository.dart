import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';

int _i(Object? v) => (v as num?)?.toInt() ?? 0;

/// What other players may see about someone (built server-side by private.player_card).
class PlayerCard {
  const PlayerCard({
    required this.id,
    required this.username,
    required this.name,
    required this.isBot,
    required this.level,
    required this.rank,
    required this.totalXp,
    required this.avatar,
    required this.inactiveDays,
    this.className,
    this.title,
    this.area,
    this.extra = const {},
  });
  final String id, username, name, rank;
  final bool isBot;
  final int level, totalXp, inactiveDays;
  final String? className, title, area;
  final Map<String, String> avatar;

  /// Extra fields the calling function added (week_xp, friend_status, ...).
  final Map<String, dynamic> extra;

  /// Inactive for 3+ days: the avatar is drawn dusty.
  bool get dusty => inactiveDays >= 3;

  factory PlayerCard.fromJson(Map<String, dynamic> j) => PlayerCard(
        id: j['id'] as String,
        username: j['username'] as String? ?? '',
        name: (j['name'] as String?)?.trim().isNotEmpty == true ? j['name'] as String : (j['username'] as String? ?? '?'),
        isBot: j['is_bot'] as bool? ?? false,
        level: _i(j['level']),
        rank: j['rank'] as String? ?? 'E',
        totalXp: _i(j['total_xp']),
        avatar: {for (final e in ((j['avatar'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
        inactiveDays: _i(j['inactive_days']),
        className: j['class'] as String?,
        title: j['title'] as String?,
        area: j['area'] as String?,
        extra: j,
      );
}

class FeedEvent {
  const FeedEvent({
    required this.id,
    required this.kind,
    required this.payload,
    required this.at,
    required this.mine,
    required this.player,
    required this.reactions,
    this.myReaction,
  });
  final int id;
  final String kind;
  final Map<String, dynamic> payload;
  final DateTime at;
  final bool mine;
  final PlayerCard player;
  final Map<String, int> reactions;
  final String? myReaction;

  factory FeedEvent.fromJson(Map<String, dynamic> j) => FeedEvent(
        id: _i(j['id']),
        kind: j['kind'] as String,
        payload: (j['payload'] as Map?)?.cast<String, dynamic>() ?? const {},
        at: DateTime.parse(j['at'] as String).toLocal(),
        mine: j['mine'] as bool? ?? false,
        player: PlayerCard.fromJson(j['player'] as Map<String, dynamic>),
        reactions: {for (final e in ((j['reactions'] as Map?) ?? const {}).entries) '${e.key}': _i(e.value)},
        myReaction: j['my_reaction'] as String?,
      );
}

class BoardRow {
  const BoardRow({required this.player, required this.me, required this.weekXp, required this.streak, required this.done, required this.total});
  final PlayerCard player;
  final bool me;
  final int weekXp, streak, done, total;
}

class FriendsBoard {
  const FriendsBoard({required this.rows, required this.requests});
  final List<BoardRow> rows;
  final List<PlayerCard> requests;

  factory FriendsBoard.fromJson(Map<String, dynamic> j) => FriendsBoard(
        rows: [
          for (final r in j['board'] as List)
            BoardRow(
              player: PlayerCard.fromJson(r as Map<String, dynamic>),
              me: r['me'] as bool? ?? false,
              weekXp: _i(r['week_xp']),
              streak: _i(r['streak']),
              done: _i(r['quests_done']),
              total: _i(r['quests_total']),
            ),
        ],
        requests: [for (final r in j['requests'] as List) PlayerCard.fromJson(r as Map<String, dynamic>)],
      );
}

class Rival {
  const Rival({required this.player, required this.myWeek, required this.theirWeek});
  final PlayerCard player;
  final int myWeek, theirWeek;
}

class Duel {
  const Duel({
    required this.id,
    required this.days,
    required this.status,
    required this.incoming,
    required this.opponent,
    required this.myXp,
    required this.theirXp,
    required this.won,
    required this.draw,
    this.endsAt,
  });
  final int id, days, myXp, theirXp;
  final String status;
  final bool incoming, won, draw;
  final PlayerCard opponent;
  final DateTime? endsAt;

  factory Duel.fromJson(Map<String, dynamic> j) => Duel(
        id: _i(j['id']),
        days: _i(j['days']),
        status: j['status'] as String,
        incoming: j['incoming'] as bool? ?? false,
        opponent: PlayerCard.fromJson(j['opponent'] as Map<String, dynamic>),
        myXp: _i(j['my_xp']),
        theirXp: _i(j['their_xp']),
        won: j['won'] as bool? ?? false,
        draw: j['draw'] as bool? ?? false,
        endsAt: j['ends_at'] == null ? null : DateTime.parse(j['ends_at'] as String).toLocal(),
      );
}

class Vow {
  const Vow({
    required this.id,
    required this.text,
    required this.days,
    required this.status,
    required this.mine,
    required this.owner,
    required this.done,
    required this.checkedToday,
  });
  final int id, days, done;
  final String text, status, owner;
  final bool mine, checkedToday;
}

class PartyMember {
  const PartyMember({required this.player, required this.questsDone, required this.cleared});
  final PlayerCard player;
  final int questsDone;
  final bool cleared;
}

class Party {
  const Party({required this.name, required this.streak, required this.members, required this.vows});
  final String name;
  final int streak;
  final List<PartyMember> members;
  final List<Vow> vows;

  factory Party.fromJson(Map<String, dynamic> j) => Party(
        name: j['name'] as String,
        streak: _i(j['streak']),
        members: [
          for (final m in j['members'] as List)
            PartyMember(
              player: PlayerCard.fromJson(m as Map<String, dynamic>),
              questsDone: _i(m['quests_done']),
              cleared: m['cleared_today'] as bool? ?? false,
            ),
        ],
        vows: [
          for (final v in j['vows'] as List)
            Vow(
              id: _i(v['id']),
              text: v['text'] as String,
              days: _i(v['days']),
              status: v['status'] as String,
              mine: v['mine'] as bool? ?? false,
              owner: v['owner'] as String? ?? '',
              done: _i(v['done']),
              checkedToday: v['checked_today'] as bool? ?? false,
            ),
        ],
      );
}

class StatCompare {
  const StatCompare({required this.code, required this.name, required this.me, required this.them, required this.meRank, required this.themRank});
  final String code, name, meRank, themRank;
  final int me, them;
}

class Comparison {
  const Comparison({required this.me, required this.them, required this.stats, required this.myWeek, required this.theirWeek});
  final PlayerCard me, them;
  final List<StatCompare> stats;
  final int myWeek, theirWeek;

  factory Comparison.fromJson(Map<String, dynamic> j) => Comparison(
        me: PlayerCard.fromJson(j['me'] as Map<String, dynamic>),
        them: PlayerCard.fromJson(j['them'] as Map<String, dynamic>),
        stats: [
          for (final s in j['stats'] as List)
            StatCompare(
              code: s['code'] as String,
              name: s['name'] as String,
              me: _i(s['me']),
              them: _i(s['them']),
              meRank: s['me_rank'] as String? ?? 'E',
              themRank: s['them_rank'] as String? ?? 'E',
            ),
        ],
        myWeek: _i(j['week']['me']),
        theirWeek: _i(j['week']['them']),
      );
}

class AppNotification {
  const AppNotification({required this.id, required this.kind, required this.title, required this.body, required this.at, required this.read});
  final int id;
  final String kind, title, body;
  final DateTime at;
  final bool read;
}

class SocialRepository {
  SocialRepository(this._db);
  final SupabaseClient _db;

  Future<List<FeedEvent>> feed() async =>
      [for (final e in await _db.rpc('my_feed') as List) FeedEvent.fromJson(e as Map<String, dynamic>)];
  Future<void> react(int event, String? kind) => _db.rpc('react', params: {'p_event': event, 'p_kind': kind});

  Future<FriendsBoard> board() async => FriendsBoard.fromJson(await _db.rpc('friends_board') as Map<String, dynamic>);
  Future<List<PlayerCard>> search(String q) async =>
      [for (final p in await _db.rpc('search_players', params: {'p_query': q}) as List) PlayerCard.fromJson(p as Map<String, dynamic>)];
  Future<String> sendRequest(String id) async => await _db.rpc('send_friend_request', params: {'p_user': id}) as String;
  Future<void> respond(String id, bool accept) => _db.rpc('respond_friend_request', params: {'p_user': id, 'p_accept': accept});
  Future<void> removeFriend(String id) => _db.rpc('remove_friend', params: {'p_user': id});
  Future<Comparison> compare(String id) async => Comparison.fromJson(await _db.rpc('compare_with', params: {'p_user': id}) as Map<String, dynamic>);

  Future<Rival?> rival() async {
    final j = await _db.rpc('my_rival') as Map<String, dynamic>?;
    if (j == null) return null;
    return Rival(player: PlayerCard.fromJson(j['rival'] as Map<String, dynamic>), myWeek: _i(j['my_week']), theirWeek: _i(j['their_week']));
  }

  Future<List<Duel>> duels() async => [for (final d in await _db.rpc('my_duels') as List) Duel.fromJson(d as Map<String, dynamic>)];
  Future<void> challenge(String id, int days) => _db.rpc('challenge_duel', params: {'p_user': id, 'p_days': days});
  Future<void> respondDuel(int id, bool accept) => _db.rpc('respond_duel', params: {'p_id': id, 'p_accept': accept});

  Future<Party?> party() async {
    final j = await _db.rpc('my_party') as Map<String, dynamic>?;
    return j == null ? null : Party.fromJson(j);
  }

  Future<void> createParty(String name) => _db.rpc('create_party', params: {'p_name': name});
  Future<void> addMember(String id) => _db.rpc('add_party_member', params: {'p_user': id});
  Future<void> leaveParty() => _db.rpc('leave_party');
  Future<void> makeVow(String text, int days) => _db.rpc('make_vow', params: {'p_text': text, 'p_days': days});
  Future<void> checkinVow(int id) => _db.rpc('checkin_vow', params: {'p_id': id});
  Future<void> breakVow(int id) => _db.rpc('break_vow', params: {'p_id': id});

  Future<List<AppNotification>> notifications() async => [
        for (final n in await _db.from('notifications').select().order('created_at', ascending: false).limit(30))
          AppNotification(
            id: _i(n['id']),
            kind: n['kind'] as String,
            title: n['title'] as String,
            body: n['body'] as String? ?? '',
            at: DateTime.parse(n['created_at'] as String).toLocal(),
            read: n['read_at'] != null,
          ),
      ];
  Future<void> markRead() => _db.rpc('mark_notifications_read');

  Future<bool> comparisonAlerts() async {
    final r = await _db.from('user_settings').select('comparison_alerts').maybeSingle();
    return r?['comparison_alerts'] as bool? ?? true;
  }

  Future<void> setComparisonAlerts(bool on) => _db
      .from('user_settings')
      .update({'comparison_alerts': on, 'updated_at': DateTime.now().toUtc().toIso8601String()})
      .eq('user_id', _db.auth.currentUser!.id);
}

/// Dev previews may replace this (HS_DEV builds only).
SocialRepository? devSocialRepository;

final socialRepositoryProvider = Provider<SocialRepository>((ref) => devSocialRepository ?? SocialRepository(ref.watch(supabaseProvider)));
final feedProvider = FutureProvider<List<FeedEvent>>((ref) => ref.watch(socialRepositoryProvider).feed());
final friendsBoardProvider = FutureProvider<FriendsBoard>((ref) => ref.watch(socialRepositoryProvider).board());
final rivalProvider = FutureProvider<Rival?>((ref) => ref.watch(socialRepositoryProvider).rival());
final duelsProvider = FutureProvider<List<Duel>>((ref) => ref.watch(socialRepositoryProvider).duels());
final partyProvider = FutureProvider<Party?>((ref) => ref.watch(socialRepositoryProvider).party());
final notificationsProvider = FutureProvider<List<AppNotification>>((ref) => ref.watch(socialRepositoryProvider).notifications());
final comparisonAlertsProvider = FutureProvider<bool>((ref) => ref.watch(socialRepositoryProvider).comparisonAlerts());

void refreshSocial(WidgetRef ref) {
  ref.invalidate(feedProvider);
  ref.invalidate(friendsBoardProvider);
  ref.invalidate(rivalProvider);
  ref.invalidate(duelsProvider);
  ref.invalidate(partyProvider);
  ref.invalidate(notificationsProvider);
}
