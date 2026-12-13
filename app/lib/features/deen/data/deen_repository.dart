import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';

/// Pakistan calendar day (UTC+5, no DST) as yyyy-mm-dd.
String pktDay([DateTime? t]) => (t ?? DateTime.now()).toUtc().add(const Duration(hours: 5)).toIso8601String().substring(0, 10);

const prayers = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];
const prayerNames = {'fajr': 'Fajr', 'dhuhr': 'Dhuhr', 'asr': 'Asr', 'maghrib': 'Maghrib', 'isha': 'Isha'};

class DeenData {
  const DeenData({
    required this.madhab,
    required this.lat,
    required this.lng,
    required this.place,
    required this.salah,
    required this.adhkar,
    required this.tasbeeh,
    required this.quranPagesTotal,
    required this.quranPagesMonth,
    required this.quranToday,
    required this.hifz,
    required this.fasts,
    required this.deeds,
  });
  final String madhab, place;
  final double lat, lng;

  /// day -> prayer -> (status, jamaat), last 7 days.
  final Map<String, Map<String, (String, bool)>> salah;
  final ({bool morning, bool evening}) adhkar;
  final Map<String, int> tasbeeh; // today, dhikr -> count
  final int quranPagesTotal, quranPagesMonth, quranToday;
  final List<Map<String, dynamic>> hifz;
  final Map<String, String> fasts; // day -> kind (this month)
  final List<Map<String, dynamic>> deeds;
}

class DeenRepository {
  DeenRepository(this._db);
  final SupabaseClient _db;
  String get _uid => _db.auth.currentUser!.id;

  Future<bool> enabled() async {
    final r = await _db.from('user_settings').select('deen_enabled').maybeSingle();
    return r?['deen_enabled'] as bool? ?? false;
  }

  Future<void> setEnabled(bool on) =>
      _db.from('user_settings').update({'deen_enabled': on, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('user_id', _uid);

  Future<DeenData> load() async {
    final today = pktDay();
    final week = pktDay(DateTime.now().subtract(const Duration(days: 6)));
    final month = '${today.substring(0, 7)}-01';
    final res = await Future.wait<Object?>([
      _db.from('deen_settings').select().maybeSingle(),
      _db.from('deen_salah').select().gte('day', week),
      _db.from('deen_adhkar').select().eq('day', today).maybeSingle(),
      _db.from('deen_tasbeeh').select().eq('day', today),
      _db.from('deen_quran').select('day, pages'),
      _db.from('deen_hifz').select().order('surah'),
      _db.from('deen_fasts').select().gte('day', month),
      _db.from('deen_good_deeds').select().order('created_at', ascending: false).limit(20),
    ]);
    final s = res[0] as Map<String, dynamic>?;
    final salah = <String, Map<String, (String, bool)>>{};
    for (final r in res[1] as List) {
      salah.putIfAbsent(r['day'] as String, () => {})[r['prayer'] as String] = (r['status'] as String, r['jamaat'] as bool);
    }
    final a = res[2] as Map<String, dynamic>?;
    final quran = (res[4] as List).cast<Map<String, dynamic>>();
    int sum(Iterable<Map<String, dynamic>> l) => l.fold(0, (n, r) => n + (r['pages'] as num).toInt());
    return DeenData(
      madhab: s?['madhab'] as String? ?? 'hanafi',
      lat: (s?['latitude'] as num?)?.toDouble() ?? 33.6844,
      lng: (s?['longitude'] as num?)?.toDouble() ?? 73.0479,
      place: s?['place'] as String? ?? 'Islamabad',
      salah: salah,
      adhkar: (morning: a?['morning'] as bool? ?? false, evening: a?['evening'] as bool? ?? false),
      tasbeeh: {for (final r in res[3] as List) r['dhikr'] as String: (r['count'] as num).toInt()},
      quranPagesTotal: sum(quran),
      quranPagesMonth: sum(quran.where((r) => (r['day'] as String).compareTo(month) >= 0)),
      quranToday: sum(quran.where((r) => r['day'] == today)),
      hifz: (res[5] as List).cast<Map<String, dynamic>>(),
      fasts: {for (final r in res[6] as List) r['day'] as String: r['kind'] as String},
      deeds: (res[7] as List).cast<Map<String, dynamic>>(),
    );
  }

  Future<void> setSalah(String prayer, String? status, bool jamaat) async {
    if (status == null) {
      await _db.from('deen_salah').delete().match({'day': pktDay(), 'prayer': prayer});
      return;
    }
    await _db.from('deen_salah').upsert({'user_id': _uid, 'day': pktDay(), 'prayer': prayer, 'status': status, 'jamaat': jamaat});
  }

  Future<void> setAdhkar({required bool morning, required bool evening}) =>
      _db.from('deen_adhkar').upsert({'user_id': _uid, 'day': pktDay(), 'morning': morning, 'evening': evening});

  Future<void> setTasbeeh(String dhikr, int count) =>
      _db.from('deen_tasbeeh').upsert({'user_id': _uid, 'day': pktDay(), 'dhikr': dhikr, 'count': count});

  Future<void> logQuran(int pages, int? juz) =>
      _db.from('deen_quran').insert({'user_id': _uid, 'day': pktDay(), 'pages': pages, 'juz': juz});

  Future<void> addHifz(int surah, int from, int to) =>
      _db.from('deen_hifz').insert({'user_id': _uid, 'surah': surah, 'ayah_from': from, 'ayah_to': to});

  Future<void> setHifzStatus(int id, String status) => _db
      .from('deen_hifz')
      .update({'status': status, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);

  Future<void> deleteHifz(int id) => _db.from('deen_hifz').delete().eq('id', id);

  Future<void> setFast(String? kind) async {
    if (kind == null) {
      await _db.from('deen_fasts').delete().eq('day', pktDay());
    } else {
      await _db.from('deen_fasts').upsert({'user_id': _uid, 'day': pktDay(), 'kind': kind});
    }
  }

  Future<void> addDeed(String note) => _db.from('deen_good_deeds').insert({'user_id': _uid, 'day': pktDay(), 'note': note});
  Future<void> deleteDeed(int id) => _db.from('deen_good_deeds').delete().eq('id', id);

  Future<void> saveSettings({required String madhab}) =>
      _db.from('deen_settings').upsert({'user_id': _uid, 'madhab': madhab, 'updated_at': DateTime.now().toUtc().toIso8601String()});

  Future<void> deleteAll() => _db.rpc('delete_all_deen');
}

/// Dev previews may replace this (HS_DEV builds only).
DeenRepository? devDeenRepository;

final deenRepositoryProvider = Provider<DeenRepository>((ref) => devDeenRepository ?? DeenRepository(ref.watch(supabaseProvider)));
final deenEnabledProvider = FutureProvider<bool>((ref) => ref.watch(deenRepositoryProvider).enabled());
final deenProvider = FutureProvider<DeenData>((ref) => ref.watch(deenRepositoryProvider).load());

const surahNames = [
  'Al-Fatihah', 'Al-Baqarah', 'Ali Imran', 'An-Nisa', 'Al-Maidah', 'Al-Anam', 'Al-Araf', 'Al-Anfal', 'At-Tawbah', 'Yunus',
  'Hud', 'Yusuf', 'Ar-Rad', 'Ibrahim', 'Al-Hijr', 'An-Nahl', 'Al-Isra', 'Al-Kahf', 'Maryam', 'Ta-Ha',
  'Al-Anbiya', 'Al-Hajj', 'Al-Muminun', 'An-Nur', 'Al-Furqan', 'Ash-Shuara', 'An-Naml', 'Al-Qasas', 'Al-Ankabut', 'Ar-Rum',
  'Luqman', 'As-Sajdah', 'Al-Ahzab', 'Saba', 'Fatir', 'Ya-Sin', 'As-Saffat', 'Sad', 'Az-Zumar', 'Ghafir',
  'Fussilat', 'Ash-Shura', 'Az-Zukhruf', 'Ad-Dukhan', 'Al-Jathiyah', 'Al-Ahqaf', 'Muhammad', 'Al-Fath', 'Al-Hujurat', 'Qaf',
  'Adh-Dhariyat', 'At-Tur', 'An-Najm', 'Al-Qamar', 'Ar-Rahman', 'Al-Waqiah', 'Al-Hadid', 'Al-Mujadilah', 'Al-Hashr', 'Al-Mumtahanah',
  'As-Saff', 'Al-Jumuah', 'Al-Munafiqun', 'At-Taghabun', 'At-Talaq', 'At-Tahrim', 'Al-Mulk', 'Al-Qalam', 'Al-Haqqah', 'Al-Maarij',
  'Nuh', 'Al-Jinn', 'Al-Muzzammil', 'Al-Muddaththir', 'Al-Qiyamah', 'Al-Insan', 'Al-Mursalat', 'An-Naba', 'An-Naziat', 'Abasa',
  'At-Takwir', 'Al-Infitar', 'Al-Mutaffifin', 'Al-Inshiqaq', 'Al-Buruj', 'At-Tariq', 'Al-Ala', 'Al-Ghashiyah', 'Al-Fajr', 'Al-Balad',
  'Ash-Shams', 'Al-Layl', 'Ad-Duha', 'Ash-Sharh', 'At-Tin', 'Al-Alaq', 'Al-Qadr', 'Al-Bayyinah', 'Az-Zalzalah', 'Al-Adiyat',
  'Al-Qariah', 'At-Takathur', 'Al-Asr', 'Al-Humazah', 'Al-Fil', 'Quraysh', 'Al-Maun', 'Al-Kawthar', 'Al-Kafirun', 'An-Nasr',
  'Al-Masad', 'Al-Ikhlas', 'Al-Falaq', 'An-Nas',
];
