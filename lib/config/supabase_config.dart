/// Public connection settings for the Supabase backend.
///
/// The publishable key only grants the `anon` role, which row-level security in
/// `supabase/migrations/` restricts strictly to published editions and entries.
/// Both values can be overridden at build time with `--dart-define`:
///
/// ```
/// flutter build appbundle --release \
///   --dart-define=SUPABASE_URL=https://... \
///   --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
/// ```
class SupabaseConfig {
  SupabaseConfig._();

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://iuouyrlfqhqsnyhctncr.supabase.co',
  );

  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_0x-sjT1Eba79jQ2WDwlSxg_kZU6WUne',
  );
}
