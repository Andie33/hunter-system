import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/supabase.dart';
import '../features/profile/data/profile_repository.dart';
import '../features/profile/domain/profile.dart';

enum GateStatus { loading, signedOut, needsProfile, needsAwakening, ready, error }

/// Tracks "who is signed in and is their profile set up", and tells the
/// router when that changes.
class AppGate extends ChangeNotifier {
  AppGate(this._db, this._profiles) {
    _sub = _db.auth.onAuthStateChange.listen((s) {
      if (s.event == AuthChangeEvent.signedIn ||
          s.event == AuthChangeEvent.signedOut ||
          s.event == AuthChangeEvent.initialSession) {
        refresh();
      }
    });
  }

  final SupabaseClient _db;
  final ProfileRepository _profiles;
  late final StreamSubscription<AuthState> _sub;

  GateStatus status = GateStatus.loading;
  Profile? profile;
  int _token = 0;

  Future<void> refresh() async {
    final t = ++_token;
    if (_db.auth.currentSession == null) {
      profile = null;
      _set(GateStatus.signedOut);
      return;
    }
    try {
      final p = await _profiles.fetchMine();
      if (t != _token) return;
      profile = p;
      _set(p == null || !p.isComplete
          ? GateStatus.needsProfile
          : (p.awakened ? GateStatus.ready : GateStatus.needsAwakening));
    } catch (_) {
      if (t != _token) return;
      _set(GateStatus.error);
    }
  }

  void _set(GateStatus s) {
    status = s;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

final appGateProvider = Provider<AppGate>((ref) {
  final gate = AppGate(ref.watch(supabaseProvider), ref.watch(profileRepositoryProvider));
  ref.onDispose(gate.dispose);
  return gate;
});
