/// Public configuration. These values are safe to ship in the app: the
/// database is protected by row-level security, not by hiding the key.
class Env {
  /// Dev-only screens (/dev/...). Never set in the deployed build.
  static const dev = bool.fromEnvironment('HS_DEV');

  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://tpdruaepnvuqlmofgbhj.supabase.co',
  );
  static const supabaseKey = String.fromEnvironment(
    'SUPABASE_KEY',
    defaultValue: 'sb_publishable_av6IXvtRtDsytDH5xzMayQ_oQI8KxIR',
  );

  /// Web push VAPID public key (the private half lives only in Supabase secrets).
  static const vapidPublicKey = 'BEqDVAob8-ZFyqzPRXYZGzNbOHCyyRM1i-QC9PC_5VF9l0kvsRQiTktzsdF1EJr1vvOODe1ie5uqBRIARWV4cXw';
}
