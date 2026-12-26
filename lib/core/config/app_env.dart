import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Runtime configuration passed via `--dart-define` / `--dart-define-from-file=env.json`
/// OR saved on-device via [SharedPreferences] so the installed APK can connect to
/// Supabase Cloud without ever hardcoding keys in git (Spec §0 & §10).
class AppEnv {
  const AppEnv._();

  static const String defaultSupabaseUrl =
      'https://jmzdmdvtgsxugncmpjxv.supabase.co';

  static const String _envSupabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: defaultSupabaseUrl,
  );

  static const String _envSupabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static const String _prefUrlKey = 'supabase_url_override';
  static const String _prefAnonKey = 'supabase_anon_key_override';

  static String? _urlOverride;
  static String? _anonKeyOverride;
  static bool _supabaseInitialized = false;

  static String get supabaseUrl {
    final override = _urlOverride?.trim();
    if (override != null && override.isNotEmpty) return override;
    return _envSupabaseUrl.trim();
  }

  static String get supabaseAnonKey {
    final override = _anonKeyOverride?.trim();
    if (override != null && override.isNotEmpty) return override;
    return _envSupabaseAnonKey.trim();
  }

  static bool get hasSavedOverride =>
      _anonKeyOverride != null && _anonKeyOverride!.trim().isNotEmpty;

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey.isNotEmpty &&
      supabaseAnonKey != 'REPLACE_WITH_YOUR_SUPABASE_ANON_KEY' &&
      !isServiceRoleKey(supabaseAnonKey);

  static bool get isSupabaseReady =>
      _supabaseInitialized && isSupabaseConfigured;

  /// Spec §10: Reject `service_role` / secret keys in client apps.
  static bool isServiceRoleKey(String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty) return false;
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('sb_secret_') || lower.contains('service_role')) {
      return true;
    }

    final parts = trimmed.split('.');
    if (parts.length == 3) {
      try {
        final normalized = base64Url.normalize(parts[1]);
        final decoded = utf8.decode(base64Url.decode(normalized));
        final payload = jsonDecode(decoded);
        if (payload is Map<String, dynamic>) {
          final role = payload['role']?.toString().toLowerCase();
          if (role == 'service_role') return true;
        }
      } catch (_) {
        // Non-JWT publishable key (e.g. sb_publishable_...) is allowed.
      }
    }
    return false;
  }

  /// Loads any runtime Supabase URL / Anon Key saved in [SharedPreferences].
  static Future<void> loadSavedOverrides() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_prefUrlKey)?.trim();
    final savedKey = prefs.getString(_prefAnonKey)?.trim();

    if (savedUrl != null && savedUrl.isNotEmpty) {
      _urlOverride = savedUrl;
    }
    if (savedKey != null &&
        savedKey.isNotEmpty &&
        !isServiceRoleKey(savedKey)) {
      _anonKeyOverride = savedKey;
    }
  }

  /// Validates and persists runtime Supabase URL / Publishable (Anon) Key,
  /// then initializes Supabase safely if not yet initialized.
  static Future<void> saveOverrides({
    required String url,
    required String anonKey,
  }) async {
    final trimmedUrl = url.trim();
    final trimmedKey = anonKey.trim();

    final uri = Uri.tryParse(trimmedUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException(
        'กรุณากรอก Supabase URL ที่ถูกต้อง (ต้องขึ้นต้นด้วย https://)',
      );
    }

    if (trimmedKey.isEmpty ||
        trimmedKey == 'REPLACE_WITH_YOUR_SUPABASE_ANON_KEY') {
      throw const FormatException('กรุณากรอก Publishable / Anon Key');
    }

    if (isServiceRoleKey(trimmedKey)) {
      throw const FormatException(
        'ไม่อนุญาตให้ใช้ service_role หรือ secret key ในแอป — กรุณาใช้ Publishable / Anon Key เท่านั้น',
      );
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefUrlKey, trimmedUrl);
    await prefs.setString(_prefAnonKey, trimmedKey);

    _urlOverride = trimmedUrl;
    _anonKeyOverride = trimmedKey;

    await ensureSupabaseInitialized();
  }

  /// Calls `Supabase.initialize(...)` safely at most once when configured.
  static Future<void> ensureSupabaseInitialized() async {
    if (_supabaseInitialized || !isSupabaseConfigured) return;
    await Supabase.initialize(
      url: supabaseUrl,
      // ignore: deprecated_member_use
      anonKey: supabaseAnonKey,
    );
    _supabaseInitialized = true;
  }
}
