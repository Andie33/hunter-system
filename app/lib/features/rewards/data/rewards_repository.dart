import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';
import '../../game/domain/models.dart';

class TitleInfo {
  const TitleInfo({required this.code, required this.name, required this.description, required this.mult, this.stat, required this.earned, required this.equipped});
  final String code, name, description;
  final double mult;
  final String? stat;
  final bool earned, equipped;
}

class Cosmetic {
  const Cosmetic({required this.code, required this.slot, required this.name, required this.rarity, required this.minRank, this.color, required this.owned});
  final String code, slot, name, rarity, minRank;
  final String? color;
  final bool owned;
}

class ChestInfo {
  const ChestInfo({required this.id, required this.rarity, required this.source});
  final int id;
  final String rarity, source;
}

class Rewards {
  const Rewards({required this.chests, required this.titles, required this.cosmetics, required this.avatar, required this.rank});
  final List<ChestInfo> chests;
  final List<TitleInfo> titles;
  final List<Cosmetic> cosmetics;
  final Map<String, String> avatar;
  final String rank;

  TitleInfo? get equipped => titles.where((t) => t.equipped).firstOrNull;
  Map<String, Cosmetic> get byCode => {for (final c in cosmetics) c.code: c};

  factory Rewards.fromJson(Map<String, dynamic> j) => Rewards(
        chests: [
          for (final c in j['chests'] as List)
            ChestInfo(id: (c['id'] as num).toInt(), rarity: c['rarity'] as String, source: c['source'] as String),
        ],
        titles: [
          for (final t in (j['titles'] as List? ?? const []))
            TitleInfo(
              code: t['code'] as String,
              name: t['name'] as String,
              description: t['description'] as String,
              mult: (t['xp_mult'] as num).toDouble(),
              stat: t['stat'] as String?,
              earned: t['earned'] as bool,
              equipped: t['equipped'] as bool? ?? false,
            ),
        ],
        cosmetics: [
          for (final c in (j['cosmetics'] as List? ?? const []))
            Cosmetic(
              code: c['code'] as String,
              slot: c['slot'] as String,
              name: c['name'] as String,
              rarity: c['rarity'] as String,
              minRank: c['min_rank'] as String,
              color: c['color'] as String?,
              owned: c['owned'] as bool,
            ),
        ],
        avatar: {for (final e in ((j['avatar'] as Map?) ?? const {}).entries) '${e.key}': '${e.value}'},
        rank: j['rank'] as String? ?? 'E',
      );
}

class ChestReward {
  const ChestReward({this.cosmetic, this.rarity, this.slot, this.award});
  final String? cosmetic, rarity, slot;
  final AwardResult? award;
}

class RewardsRepository {
  RewardsRepository(this._db);
  final SupabaseClient _db;

  Future<Rewards> rewards() async => Rewards.fromJson(await _db.rpc('my_rewards') as Map<String, dynamic>);

  Future<ChestReward> openChest(int id) async {
    final j = await _db.rpc('open_chest', params: {'p_id': id}) as Map<String, dynamic>;
    if (j['type'] == 'cosmetic') {
      return ChestReward(cosmetic: j['name'] as String, rarity: j['rarity'] as String, slot: j['slot'] as String);
    }
    return ChestReward(award: AwardResult.fromJson((j['award'] as Map<String, dynamic>)..['quest_title'] = 'Chest bonus'));
  }

  Future<void> equipTitle(String? code) => _db.rpc('equip_title', params: {'p_code': code});
  Future<void> saveAvatar(Map<String, String> config) => _db.rpc('save_avatar', params: {'p_config': config});
  Future<Map<String, dynamic>> recap() async => await _db.rpc('day_recap') as Map<String, dynamic>;
}

/// Dev previews may replace this (HS_DEV builds only).
RewardsRepository? devRewardsRepository;

final rewardsRepositoryProvider =
    Provider<RewardsRepository>((ref) => devRewardsRepository ?? RewardsRepository(ref.watch(supabaseProvider)));
final rewardsProvider = FutureProvider<Rewards>((ref) => ref.watch(rewardsRepositoryProvider).rewards());

const defaultAvatar = {
  'skin': 'skin_3', 'hair': 'hair_short', 'hair_color': 'hc_black', 'beard': 'beard_none', 'outfit': 'out_tshirt',
  'outfit_color': 'oc_navy', 'headwear': 'hw_none', 'aura': 'aura_none', 'background': 'bg_night', 'frame': 'frame_none',
};

const slotNames = {
  'skin': 'Skin', 'hair': 'Hair', 'hair_color': 'Hair colour', 'beard': 'Beard', 'outfit': 'Outfit',
  'outfit_color': 'Outfit colour', 'headwear': 'Headwear', 'aura': 'Aura', 'background': 'Background', 'frame': 'Frame',
};
