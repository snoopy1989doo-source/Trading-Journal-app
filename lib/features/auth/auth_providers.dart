import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_env.dart';

/// Incremented whenever runtime Supabase URL/Key config is saved so
/// [supabaseClientProvider] refreshes immediately without restarting the app.
final supabaseConfigRevisionProvider = StateProvider<int>((ref) => 0);

/// Exposes [SupabaseClient] when configured and initialized, or `null` otherwise.
final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  ref.watch(supabaseConfigRevisionProvider);
  if (!AppEnv.isSupabaseReady) return null;
  return Supabase.instance.client;
});

final authStateProvider = StreamProvider<Session?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) {
    return Stream<Session?>.value(null);
  }
  return client.auth.onAuthStateChange.map((event) => event.session);
});

final currentUserProvider = Provider<User?>((ref) {
  final session = ref.watch(authStateProvider).valueOrNull;
  if (session != null) return session.user;
  return ref.watch(supabaseClientProvider)?.auth.currentUser;
});

final authControllerProvider =
    AsyncNotifierProvider<AuthController, void>(AuthController.new);

class AuthController extends AsyncNotifier<void> {
  static const int minPasswordLength = 10;

  @override
  Future<void> build() async {}

  SupabaseClient _requireClient() {
    final client = ref.read(supabaseClientProvider);
    if (client == null) {
      throw const AuthException(
        'ยังไม่ได้ตั้งค่า SUPABASE_ANON_KEY กรุณาเพิ่มค่าใน env.json หรือ --dart-define',
      );
    }
    return client;
  }

  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final client = _requireClient();
      await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    });
  }

  Future<void> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    if (password.length < minPasswordLength) {
      state = AsyncError(
        const AuthException('รหัสผ่านต้องมีอย่างน้อย 10 ตัวอักษร'),
        StackTrace.current,
      );
      return;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final client = _requireClient();
      await client.auth.signUp(
        email: email.trim(),
        password: password,
        data: displayName != null && displayName.trim().isNotEmpty
            ? {'full_name': displayName.trim()}
            : null,
      );
    });
  }

  Future<void> signInWithGoogle() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final client = _requireClient();
      await client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb ? null : 'io.tradingjournal.app://login-callback/',
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
    });
  }

  Future<void> sendPasswordReset(String email) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final client = _requireClient();
      await client.auth.resetPasswordForEmail(email.trim());
    });
  }

  /// Signs out from ALL devices (Spec §10).
  Future<void> signOutAllDevices() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final client = _requireClient();
      await client.auth.signOut(scope: SignOutScope.global);
    });
  }
}
