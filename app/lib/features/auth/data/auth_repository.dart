import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';

class AuthRepository {
  AuthRepository(this._db);
  final SupabaseClient _db;

  /// Redirects the browser to Google, then back to this app.
  Future<void> signInWithGoogle() => _db.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: '${Uri.base.origin}${Uri.base.path}',
      );

  Future<void> signOut() => _db.auth.signOut();
}

final authRepositoryProvider = Provider((ref) => AuthRepository(ref.watch(supabaseProvider)));
