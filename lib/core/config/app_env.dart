/// Runtime configuration passed via `--dart-define` or `--dart-define-from-file=env.json`.
/// Never embed secrets or `service_role` keys in application code (Spec §0 & §10).
class AppEnv {
  const AppEnv._();

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://jmzdmdvtgsxugncmpjxv.supabase.co',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static bool get isSupabaseConfigured =>
      supabaseUrl.trim().isNotEmpty &&
      supabaseAnonKey.trim().isNotEmpty &&
      supabaseAnonKey != 'REPLACE_WITH_YOUR_SUPABASE_ANON_KEY';
}
