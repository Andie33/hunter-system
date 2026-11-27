import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';
import '../domain/profile.dart';

class UsernameTakenException implements Exception {}

class ProfileRepository {
  ProfileRepository(this._db);
  final SupabaseClient _db;

  Future<Profile?> fetchMine() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    final row = await _db.from('profiles').select().eq('id', uid).maybeSingle();
    return row == null ? null : Profile.fromJson(row);
  }

  Future<List<Area>> fetchAreas() async {
    final rows = await _db.from('areas').select('id, city_id, name').eq('active', true).order('sort_order');
    return rows.map(Area.fromJson).toList();
  }

  /// Only personal columns are writable by the client (enforced in the database).
  Future<void> saveBasics({
    required String username,
    required String displayName,
    required String ageRange,
    required String gender,
    required Area area,
  }) async {
    final uid = _db.auth.currentUser!.id;
    try {
      await _db.from('profiles').update({
        'username': username,
        'display_name': displayName,
        'age_range': ageRange,
        'gender': gender,
        'city_id': area.cityId,
        'area_id': area.id,
      }).eq('id', uid);
    } on PostgrestException catch (e) {
      if (e.code == '23505') throw UsernameTakenException();
      rethrow;
    }
  }
}

final profileRepositoryProvider = Provider((ref) => ProfileRepository(ref.watch(supabaseProvider)));

final areasProvider = FutureProvider<List<Area>>((ref) => ref.watch(profileRepositoryProvider).fetchAreas());
