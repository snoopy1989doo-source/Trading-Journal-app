import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_env.dart';
import '../../core/data/journal_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'auth_providers.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();

  bool _isSignUp = false;
  bool _obscurePassword = true;
  String? _infoMessage;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _infoMessage = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final ctrl = ref.read(authControllerProvider.notifier);
    if (_isSignUp) {
      await ctrl.signUpWithEmail(
        email: _emailCtrl.text,
        password: _passwordCtrl.text,
        displayName: _nameCtrl.text,
      );
      if (mounted && !ref.read(authControllerProvider).hasError) {
        setState(() {
          _infoMessage = 'สมัครสมาชิกแล้ว กรุณาตรวจสอบอีเมลเพื่อยืนยันบัญชีก่อนเข้าสู่ระบบ';
        });
      }
    } else {
      await ctrl.signInWithEmail(
        email: _emailCtrl.text,
        password: _passwordCtrl.text,
      );
    }
  }

  Future<void> _resetPassword() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _infoMessage = 'กรุณากรอกอีเมลของคุณก่อนกดลืมรหัสผ่าน';
      });
      return;
    }
    await ref.read(authControllerProvider.notifier).sendPasswordReset(email);
    if (mounted && !ref.read(authControllerProvider).hasError) {
      setState(() {
        _infoMessage = 'ส่งลิงก์ตั้งรหัสผ่านใหม่ไปที่ $email แล้ว';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final authAsync = ref.watch(authControllerProvider);
    final isLoading = authAsync.isLoading;
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    ref.watch(supabaseConfigRevisionProvider);
    final isCloudReady = AppEnv.isSupabaseReady;

    String? errorText;
    if (authAsync.hasError) {
      final err = authAsync.error;
      errorText = err is AuthException ? err.message : err.toString();
    }

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: isDark ? 'สลับเป็นธีมสว่าง' : 'สลับเป็นธีมมืด',
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: c.brandSubtle,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: c.brandPrimary),
                        ),
                        child: Icon(
                          Icons.candlestick_chart_rounded,
                          color: c.brandPrimary,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Trading Journal List',
                              style: text.titleLarge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'บันทึกสถิติและคุมวินัยการเทรด Forex',
                              style: text.bodySmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  if (!isCloudReady) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: c.statusWarnBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: c.statusWarn),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.cloud_off_rounded,
                                color: c.statusWarn,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'ยังไม่ได้เชื่อมต่อ Supabase Cloud — วาง Publishable / Anon Key เพื่อเปิดใช้งานล็อกอินและซิงค์ข้ามอุปกรณ์',
                                  style: text.bodySmall?.copyWith(
                                    color: c.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: isLoading
                                ? null
                                : () => showSupabaseSetupDialog(context, ref),
                            icon: const Icon(Icons.cloud_sync_outlined, size: 18),
                            label: const Text('ตั้งค่าการเชื่อมต่อ Supabase Cloud'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: c.bgSurface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: c.borderSubtle),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.cloud_done_outlined,
                            color: c.infoAccent,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'เชื่อมต่อ Supabase Cloud แล้ว',
                              style: text.bodySmall?.copyWith(
                                color: c.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          TextButton(
                            onPressed: isLoading
                                ? null
                                : () => showSupabaseSetupDialog(context, ref),
                            child: const Text('ตั้งค่า'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment<bool>(
                                  value: false,
                                  label: Text('เข้าสู่ระบบ'),
                                ),
                                ButtonSegment<bool>(
                                  value: true,
                                  label: Text('สมัครสมาชิก'),
                                ),
                              ],
                              selected: {_isSignUp},
                              onSelectionChanged: isLoading
                                  ? null
                                  : (v) => setState(() {
                                        _isSignUp = v.first;
                                        _infoMessage = null;
                                      }),
                            ),
                            const SizedBox(height: 20),
                            if (_isSignUp) ...[
                              TextFormField(
                                controller: _nameCtrl,
                                textInputAction: TextInputAction.next,
                                decoration: const InputDecoration(
                                  labelText: 'ชื่อที่แสดง (ไม่บังคับ)',
                                  prefixIcon: Icon(Icons.person_outline_rounded),
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],
                            TextFormField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.email],
                              decoration: const InputDecoration(
                                labelText: 'อีเมล',
                                prefixIcon: Icon(Icons.mail_outline_rounded),
                              ),
                              validator: (v) {
                                final val = v?.trim() ?? '';
                                if (val.isEmpty || !val.contains('@')) {
                                  return 'กรุณากรอกอีเมลให้ถูกต้อง';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _passwordCtrl,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: 'รหัสผ่าน',
                                helperText: _isSignUp
                                    ? 'อย่างน้อย 10 ตัวอักษร'
                                    : null,
                                prefixIcon: const Icon(Icons.lock_outline_rounded),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                              validator: (v) {
                                final val = v ?? '';
                                if (val.isEmpty) {
                                  return 'กรุณากรอกรหัสผ่าน';
                                }
                                if (_isSignUp &&
                                    val.length <
                                        AuthController.minPasswordLength) {
                                  return 'รหัสผ่านต้องมีอย่างน้อย 10 ตัวอักษร';
                                }
                                return null;
                              },
                            ),
                            if (!_isSignUp) ...[
                              const SizedBox(height: 4),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: isLoading ? null : _resetPassword,
                                  child: const Text('ลืมรหัสผ่าน?'),
                                ),
                              ),
                            ] else
                              const SizedBox(height: 16),
                            if (errorText != null) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: c.pnlLossBg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: c.statusHit),
                                ),
                                child: Text(
                                  errorText,
                                  style: text.bodySmall?.copyWith(
                                    color: c.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],
                            if (_infoMessage != null) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: c.bgElevated,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: c.infoAccent),
                                ),
                                child: Text(
                                  _infoMessage!,
                                  style: text.bodySmall?.copyWith(
                                    color: c.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],
                            FilledButton(
                              onPressed: isLoading ? null : _submit,
                              child: isLoading
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: c.brandOnPrimary,
                                      ),
                                    )
                                  : Text(
                                      _isSignUp
                                          ? 'สร้างบัญชีผู้ใช้'
                                          : 'เข้าสู่ระบบ',
                                    ),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                const Expanded(child: Divider()),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  child: Text('หรือ', style: text.bodySmall),
                                ),
                                const Expanded(child: Divider()),
                              ],
                            ),
                            const SizedBox(height: 14),
                            OutlinedButton.icon(
                              onPressed: isLoading
                                  ? null
                                  : () => ref
                                      .read(authControllerProvider.notifier)
                                      .signInWithGoogle(),
                              icon: const Icon(Icons.login_rounded, size: 20),
                              label: const Text('ดำเนินการต่อด้วย Google'),
                            ),
                            const SizedBox(height: 10),
                            TextButton.icon(
                              onPressed: isLoading
                                  ? null
                                  : () {
                                      ref.read(localModeProvider.notifier).state = true;
                                    },
                              icon: const Icon(Icons.phone_android_rounded, size: 18),
                              label: const Text('ใช้งานโหมดออฟไลน์บนเครื่องนี้ทันที'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Interactive dialog allowing users to paste their Supabase Publishable / Anon Key
/// directly inside the installed APK without embedding secrets in git (Spec §0 & §10).
Future<bool> showSupabaseSetupDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final urlCtrl = TextEditingController(text: AppEnv.supabaseUrl);
  final keyCtrl = TextEditingController(
    text: AppEnv.hasSavedOverride ? AppEnv.supabaseAnonKey : '',
  );
  final wasAlreadyInitialized = AppEnv.isSupabaseReady;
  String? errorMsg;
  bool isSaving = false;

  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: const Text('ตั้งค่าการเชื่อมต่อ Supabase Cloud'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'วาง Publishable / Anon Key จากโปรเจกต์ Supabase ของคุณเพื่อเปิดใช้งานล็อกอินและซิงค์ข้อมูลข้ามอุปกรณ์ (ห้ามใช้ service_role หรือ secret key)',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              TextField(
                controller: urlCtrl,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Supabase Project URL',
                  hintText: AppEnv.defaultSupabaseUrl,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: keyCtrl,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Publishable / Anon Key',
                  helperText: 'Project Settings → API Keys → Publishable / anon public',
                ),
              ),
              if (errorMsg != null) ...[
                const SizedBox(height: 10),
                Text(
                  errorMsg!,
                  style: Theme.of(ctx)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: ctx.colors.statusHit),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: isSaving ? null : () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: isSaving
                ? null
                : () async {
                    setDialogState(() {
                      errorMsg = null;
                      isSaving = true;
                    });
                    try {
                      await AppEnv.saveOverrides(
                        url: urlCtrl.text,
                        anonKey: keyCtrl.text,
                      );
                      ref.read(supabaseConfigRevisionProvider.notifier).state++;
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      setDialogState(() {
                        isSaving = false;
                        errorMsg = e is FormatException
                            ? e.message
                            : 'เชื่อมต่อไม่สำเร็จ: $e';
                      });
                    }
                  },
            child: isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('บันทึกและเชื่อมต่อ'),
          ),
        ],
      ),
    ),
  );

  urlCtrl.dispose();
  keyCtrl.dispose();

  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          wasAlreadyInitialized
              ? 'บันทึกการตั้งค่า Supabase แล้ว (รีสตาร์ทแอปหากเปลี่ยนโปรเจกต์)'
              : 'เชื่อมต่อ Supabase Cloud สำเร็จ พร้อมเข้าสู่ระบบแล้ว',
        ),
      ),
    );
  }

  return saved == true;
}
