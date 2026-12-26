import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../core/config/app_env.dart';
import '../../core/data/journal_models.dart';
import '../../core/data/journal_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/state_views.dart';
import '../auth/auth_providers.dart';
import '../auth/auth_screen.dart';
import 'export_service.dart';

const List<String> _commonTimezones = [
  'Asia/Bangkok',
  'UTC',
  'Europe/Athens',
  'Europe/London',
  'America/New_York',
  'Asia/Tokyo',
  'Asia/Singapore',
];

const List<String> _tagColorPalette = [
  '#F59E0B',
  '#3B82F6',
  '#8B5CF6',
  '#14B8A6',
  '#E5A93C',
  '#EC4899',
  '#94A3B8',
];

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isExporting = false;
  bool _isRefreshing = false;

  Future<void> _refreshSync() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      await ref.read(journalDataProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ซิงก์ข้อมูลล่าสุดเรียบร้อยแล้ว')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ซิงก์ข้อมูลไม่สำเร็จ: $e')),
      );
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  Future<void> _exportCsv(JournalData data) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final loc = ref.read(displayLocationProvider);
      final result = await JournalExportService.exportTradesCsv(data, loc);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result == ExportDeliveryMethod.shared
                ? 'ส่งออกไฟล์ CSV เรียบร้อยแล้ว (${data.trades.length} ไม้)'
                : 'คัดลอกข้อมูล CSV ไปยังคลิปบอร์ดแล้ว (${data.trades.length} ไม้)',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ส่งออก CSV ไม่สำเร็จ: $e')),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _exportJson(JournalData data) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final result = await JournalExportService.exportFullJson(data);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result == ExportDeliveryMethod.shared
                ? 'สำรองข้อมูล JSON เรียบร้อยแล้ว'
                : 'คัดลอกไฟล์สำรอง JSON ไปยังคลิปบอร์ดแล้ว',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ส่งออก JSON ไม่สำเร็จ: $e')),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncData = ref.watch(journalDataProvider);
    final stopStatuses = ref.watch(stopTradingStatusesProvider);
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final isLocalMode = ref.watch(localModeProvider);
    final user = ref.watch(currentUserProvider);
    ref.watch(supabaseConfigRevisionProvider);
    final isCloudReady = AppEnv.isSupabaseReady;
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    return asyncData.when(
      loading: () => const AppLoadingSkeleton(itemCount: 5),
      error: (e, _) => AppErrorView(
        message: e.toString(),
        onRetry: () => ref.read(journalDataProvider.notifier).refresh(),
      ),
      data: (data) {
        final activeAssets = data.assets.where((a) => a.isActive).toList();
        final activeRulesCount = stopStatuses.values.fold<int>(
          0,
          (sum, st) => sum + st.evaluations.length,
        );

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            // -----------------------------------------------------------------
            // 1. Quick Navigation
            // -----------------------------------------------------------------
            const _SectionHeader(title: 'จัดการพอร์ตและวินัย'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: _TileIcon(
                      icon: Icons.account_balance_wallet_outlined,
                      color: c.brandPrimary,
                    ),
                    title: Text(
                      'บัญชีและเงินเข้า-ออก',
                      style: text.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${data.activeAccounts.length} บัญชีที่ใช้งาน · ${data.cashFlows.length} รายการเงินเข้า-ออก',
                      style: text.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: c.textSecondary,
                    ),
                    onTap: () => context.push('/accounts'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: _TileIcon(
                      icon: Icons.shield_outlined,
                      color: c.statusWarn,
                    ),
                    title: Text(
                      'กฎหยุดเทรด (Stop-Trading)',
                      style: text.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      activeRulesCount > 0
                          ? 'ตั้งค่าไว้ $activeRulesCount กฎ'
                          : 'ยังไม่ได้ตั้งกฎหยุดเทรด',
                      style: text.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: c.textSecondary,
                    ),
                    onTap: () => context.push('/stop-trading-rules'),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // -----------------------------------------------------------------
            // 2. Trading Preferences
            // -----------------------------------------------------------------
            const _SectionHeader(title: 'ตั้งค่าการเทรด'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: _TileIcon(
                      icon: Icons.balance_rounded,
                      color: c.infoAccent,
                    ),
                    title: const Text('เกณฑ์เท่าทุน (BE Threshold)'),
                    subtitle: Text(
                      'ไม้ที่กำไร/ขาดทุนไม่เกินค่านี้จะถูกนับเป็นเท่าทุน (BE)',
                      style: text.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(
                      AppFormatters.usd(data.profile.beThresholdUsd),
                      style: AppTheme.tabular(
                        text.titleMedium!.copyWith(color: c.brandPrimary),
                      ),
                    ),
                    onTap: () => _showTradingPreferencesSheet(
                      context,
                      data.profile,
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: _TileIcon(
                      icon: Icons.speed_rounded,
                      color: c.statusWarn,
                    ),
                    title: const Text('แจ้งเตือน Over Lot (Max Lot)'),
                    subtitle: Text(
                      data.profile.maxLot != null
                          ? 'เตือนเมื่อเปิดไม้เกิน ${data.profile.maxLot} Lot'
                          : 'ปิดใช้งาน (ไม่จำกัด Lot)',
                      style: text.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Text(
                      data.profile.maxLot != null
                          ? '${data.profile.maxLot} Lot'
                          : '—',
                      style: AppTheme.tabular(text.titleMedium!),
                    ),
                    onTap: () => _showTradingPreferencesSheet(
                      context,
                      data.profile,
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: _TileIcon(
                      icon: Icons.schedule_rounded,
                      color: c.textSecondary,
                    ),
                    title: const Text('เขตเวลา (Timezone)'),
                    subtitle: Text(
                      'กรอก: ${data.profile.inputTimezone} · แสดงผล: ${data.profile.displayTimezone}',
                      style: text.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: c.textSecondary,
                    ),
                    onTap: () => _showTradingPreferencesSheet(
                      context,
                      data.profile,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // -----------------------------------------------------------------
            // 3. Manage Assets & Tags
            // -----------------------------------------------------------------
            const _SectionHeader(title: 'สินทรัพย์และแท็ก'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: _TileIcon(
                      icon: Icons.candlestick_chart_outlined,
                      color: c.brandPrimary,
                    ),
                    title: const Text('จัดการสินทรัพย์ (Assets)'),
                    subtitle: Text(
                      activeAssets.map((a) => a.symbol).join(', '),
                      style: text.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${activeAssets.length}',
                          style: AppTheme.tabular(text.labelLarge!),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: c.textSecondary,
                        ),
                      ],
                    ),
                    onTap: () => _showManageAssetsSheet(context),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: _TileIcon(
                      icon: Icons.sell_outlined,
                      color: c.infoAccent,
                    ),
                    title: const Text('จัดการแท็ก (Tags)'),
                    subtitle: Text(
                      'ความผิดพลาด, เซ็ตอัพ และแท็กกำหนดเอง',
                      style: text.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${data.tags.length}',
                          style: AppTheme.tabular(text.labelLarge!),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: c.textSecondary,
                        ),
                      ],
                    ),
                    onTap: () => _showManageTagsSheet(context),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // -----------------------------------------------------------------
            // 4. Export Data (Spec §10 & §11)
            // -----------------------------------------------------------------
            const _SectionHeader(title: 'ส่งออกและสำรองข้อมูล'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    enabled: !_isExporting,
                    leading: _TileIcon(
                      icon: Icons.table_view_outlined,
                      color: c.brandPrimary,
                    ),
                    title: const Text('ส่งออก CSV'),
                    subtitle: Text(
                      'รายการไม้เทรดทั้งหมดพร้อมสรุปการแบ่งปิด (${data.trades.length} ไม้)',
                      style: text.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: _isExporting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Icons.ios_share_rounded,
                            size: 20,
                            color: c.textSecondary,
                          ),
                    onTap: () => _exportCsv(data),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    enabled: !_isExporting,
                    leading: _TileIcon(
                      icon: Icons.data_object_rounded,
                      color: c.infoAccent,
                    ),
                    title: const Text('ส่งออก JSON (สำรองข้อมูลทั้งหมด)'),
                    subtitle: Text(
                      'บัญชี เงินเข้า-ออก ไม้เทรด แท็ก และกฎหยุดเทรดครบชุด',
                      style: text.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: _isExporting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Icons.ios_share_rounded,
                            size: 20,
                            color: c.textSecondary,
                          ),
                    onTap: () => _exportJson(data),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // -----------------------------------------------------------------
            // 5. Account / Session & Appearance
            // -----------------------------------------------------------------
            const _SectionHeader(title: 'บัญชีและการแสดงผล'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: _TileIcon(
                      icon: isDark
                          ? Icons.dark_mode_outlined
                          : Icons.light_mode_outlined,
                      color: c.brandPrimary,
                    ),
                    title: const Text('โหมดมืด (Dark Mode)'),
                    subtitle: Text(
                      isDark ? 'กำลังใช้งานธีมมืด' : 'กำลังใช้งานธีมสว่าง',
                      style: text.bodySmall,
                    ),
                    value: isDark,
                    onChanged: (_) =>
                        ref.read(themeModeProvider.notifier).toggle(),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: _TileIcon(
                      icon: isLocalMode
                          ? Icons.phone_android_rounded
                          : Icons.cloud_done_outlined,
                      color: isLocalMode ? c.statusWarn : c.infoAccent,
                    ),
                    title: Text(
                      isLocalMode
                          ? 'โหมดออฟไลน์บนเครื่อง (Local Mode)'
                          : 'เชื่อมต่อ Supabase Cloud',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      isLocalMode
                          ? (isCloudReady
                              ? 'ตั้งค่า Supabase Cloud แล้ว · กลับไปหน้าเข้าสู่ระบบเพื่อซิงค์คลาวด์'
                              : 'ข้อมูลเก็บในเครื่องนี้เท่านั้น แนะนำให้เชื่อมต่อ Supabase Cloud หรือสำรอง JSON')
                          : (user?.email ?? 'เข้าสู่ระบบแล้ว'),
                      style: text.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    enabled: !_isRefreshing,
                    leading: _TileIcon(
                      icon: Icons.sync_rounded,
                      color: c.infoAccent,
                    ),
                    title: const Text('ซิงก์ข้อมูลล่าสุด (Refresh Sync)'),
                    subtitle: Text(
                      isLocalMode
                          ? 'โหลดข้อมูลล่าสุดจากฐานข้อมูลในเครื่อง'
                          : 'ดึงข้อมูลล่าสุดจาก Supabase Cloud',
                      style: text.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: _isRefreshing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Icons.refresh_rounded,
                            size: 20,
                            color: c.textSecondary,
                          ),
                    onTap: _refreshSync,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: _TileIcon(
                      icon: Icons.cloud_sync_outlined,
                      color: c.brandPrimary,
                    ),
                    title: Text(
                      isCloudReady
                          ? 'ตั้งค่า Supabase Cloud'
                          : 'เชื่อมต่อ Supabase Cloud',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      isCloudReady
                          ? AppEnv.supabaseUrl
                          : 'วาง Publishable / Anon Key เพื่อเปิดใช้งานซิงค์ข้ามอุปกรณ์',
                      style: text.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: c.textSecondary,
                    ),
                    onTap: () => showSupabaseSetupDialog(context, ref),
                  ),
                  const Divider(height: 1),
                  if (isLocalMode)
                    ListTile(
                      leading: _TileIcon(
                        icon: Icons.login_rounded,
                        color: c.brandPrimary,
                      ),
                      title: const Text('กลับไปหน้าเข้าสู่ระบบ'),
                      subtitle: Text(
                        'เข้าสู่ระบบด้วยอีเมลหรือ Google เพื่อซิงค์ข้อมูลขึ้นคลาวด์',
                        style: text.bodySmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: c.textSecondary,
                      ),
                      onTap: () {
                        ref.read(localModeProvider.notifier).state = false;
                      },
                    )
                  else
                    ListTile(
                      leading: _TileIcon(
                        icon: Icons.logout_rounded,
                        color: c.textSecondary,
                      ),
                      title: const Text('ออกจากระบบทุกอุปกรณ์'),
                      subtitle: Text(
                        'ยกเลิกเซสชันที่ล็อกอินอยู่ทั้งหมดบนทุกเครื่อง',
                        style: text.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => _confirmSignOutAll(context),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showTradingPreferencesSheet(
    BuildContext context,
    ProfileModel profile,
  ) async {
    final beCtrl = TextEditingController(
      text: profile.beThresholdUsd.toStringAsFixed(2),
    );
    final maxLotCtrl = TextEditingController(
      text: profile.maxLot?.toString() ?? '',
    );
    String inputTz = profile.inputTimezone;
    String displayTz = profile.displayTimezone;
    String? validationError;

    final tzOptions = {
      ..._commonTimezones,
      profile.inputTimezone,
      profile.displayTimezone,
    }.toList();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.viewInsetsOf(ctx).bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'ตั้งค่าการเทรด',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: beCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'เกณฑ์เท่าทุน BE Threshold (USD)',
                    helperText: 'ค่าเริ่มต้น 1.00 USD (|Net P&L| <= ค่านี้ = BE)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: maxLotCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'แจ้งเตือน Over Lot — Max Lot (ไม่บังคับ)',
                    helperText: 'เว้นว่างหากไม่ต้องการแจ้งเตือน',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: inputTz,
                  decoration: const InputDecoration(
                    labelText: 'เขตเวลาตอนกรอกข้อมูล (Input Timezone)',
                    helperText: 'เช่น Asia/Bangkok หรือ Europe/Athens (XM MT5)',
                  ),
                  items: tzOptions
                      .map((z) => DropdownMenuItem(value: z, child: Text(z)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => inputTz = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: displayTz,
                  decoration: const InputDecoration(
                    labelText: 'เขตเวลาแสดงผลและตัดรอบวัน (Display Timezone)',
                  ),
                  items: tzOptions
                      .map((z) => DropdownMenuItem(value: z, child: Text(z)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => displayTz = v);
                  },
                ),
                if (validationError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    validationError!,
                    style: Theme.of(ctx)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: ctx.colors.statusHit),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () async {
                    final beVal = Decimal.tryParse(beCtrl.text.trim());
                    if (beVal == null || beVal < Decimal.zero) {
                      setModalState(
                        () => validationError = 'กรุณากรอกเกณฑ์ BE >= 0',
                      );
                      return;
                    }
                    final rawMaxLot = maxLotCtrl.text.trim();
                    Decimal? maxLotVal;
                    if (rawMaxLot.isNotEmpty) {
                      maxLotVal = Decimal.tryParse(rawMaxLot);
                      if (maxLotVal == null || maxLotVal <= Decimal.zero) {
                        setModalState(
                          () => validationError = 'Max Lot ต้องมากกว่า 0',
                        );
                        return;
                      }
                    }

                    final updated = profile.copyWith(
                      beThresholdUsd: beVal,
                      maxLot: maxLotVal,
                      clearMaxLot: rawMaxLot.isEmpty,
                      inputTimezone: inputTz,
                      displayTimezone: displayTz,
                    );

                    await ref
                        .read(journalDataProvider.notifier)
                        .runMutation((repo) => repo.updateProfile(updated));

                    if (ctx.mounted) {
                      Navigator.pop(ctx);
                    }
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('บันทึกตั้งค่าการเทรดแล้ว')),
                      );
                    }
                  },
                  child: const Text('บันทึกตั้งค่า'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    beCtrl.dispose();
    maxLotCtrl.dispose();
  }

  Future<void> _showManageAssetsSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (ctx, scrollController) => Consumer(
          builder: (ctx, sheetRef, _) {
            final data = sheetRef.watch(journalDataProvider).valueOrNull;
            final assets =
                data?.assets.where((a) => a.isActive).toList() ?? const [];
            final c = ctx.colors;
            final text = Theme.of(ctx).textTheme;

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'จัดการสินทรัพย์ (${assets.length})',
                          style: text.titleLarge,
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () => _showAddAssetDialog(ctx),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('เพิ่มสินทรัพย์'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      itemCount: assets.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (ctx, index) {
                        final asset = assets[index];
                        return Card(
                          child: ListTile(
                            leading: _TileIcon(
                              icon: Icons.candlestick_chart_rounded,
                              color: c.brandPrimary,
                            ),
                            title: Text(
                              asset.symbol,
                              style: text.titleMedium,
                            ),
                            subtitle: Text(
                              asset.name,
                              style: text.bodySmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  'CS ${asset.contractSize}',
                                  style: AppTheme.tabular(text.labelLarge!),
                                ),
                                Text(
                                  '${asset.priceDecimals} ทศนิยม',
                                  style: text.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _showAddAssetDialog(BuildContext context) async {
    final symbolCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final csCtrl = TextEditingController(text: '100000');
    final decCtrl = TextEditingController(text: '5');
    String? errorMsg;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('เพิ่มสินทรัพย์ใหม่'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: symbolCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'สัญลักษณ์ (เช่น EURUSD, XAUUSD)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'ชื่อสินทรัพย์ (เช่น Euro / US Dollar)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: csCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Contract Size (ทอง=100, Forex=100000)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: decCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'จำนวนทศนิยมราคา (0–8)',
                  ),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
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
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ยกเลิก'),
            ),
            FilledButton(
              onPressed: () async {
                final sym = symbolCtrl.text.trim().toUpperCase();
                final name = nameCtrl.text.trim();
                final cs = Decimal.tryParse(csCtrl.text.trim());
                final dec = int.tryParse(decCtrl.text.trim());

                if (sym.isEmpty || name.isEmpty) {
                  setDialogState(
                    () => errorMsg = 'กรุณากรอกสัญลักษณ์และชื่อสินทรัพย์',
                  );
                  return;
                }
                if (cs == null || cs <= Decimal.zero) {
                  setDialogState(
                    () => errorMsg = 'Contract Size ต้องมากกว่า 0',
                  );
                  return;
                }
                if (dec == null || dec < 0 || dec > 8) {
                  setDialogState(
                    () => errorMsg = 'จำนวนทศนิยมต้องอยู่ระหว่าง 0 ถึง 8',
                  );
                  return;
                }

                await ref.read(journalDataProvider.notifier).runMutation(
                      (repo) => repo.createAsset(
                        symbol: sym,
                        name: name,
                        contractSize: cs,
                        priceDecimals: dec,
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('บันทึก'),
            ),
          ],
        ),
      ),
    );

    symbolCtrl.dispose();
    nameCtrl.dispose();
    csCtrl.dispose();
    decCtrl.dispose();
  }

  Future<void> _showManageTagsSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        builder: (ctx, scrollController) => Consumer(
          builder: (ctx, sheetRef, _) {
            final tags =
                sheetRef.watch(journalDataProvider).valueOrNull?.tags ??
                    const <TagRecord>[];
            final c = ctx.colors;
            final text = Theme.of(ctx).textTheme;

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'จัดการแท็ก (${tags.length})',
                          style: text.titleLarge,
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () => _showAddTagDialog(ctx),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('เพิ่มแท็ก'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      itemCount: tags.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (ctx, index) {
                        final tag = tags[index];
                        final tagColor = _parseHexColor(tag.color, c.infoAccent);
                        return Card(
                          child: ListTile(
                            leading: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: tagColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            title: Text(
                              tag.name,
                              style: text.titleMedium,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              '${_tagKindThai(tag.kind)}${tag.isSystem ? ' · แท็กระบบ' : ''}',
                              style: text.bodySmall,
                            ),
                            trailing: tag.isSystem
                                ? Tooltip(
                                    message: 'แท็กระบบไม่สามารถลบได้',
                                    child: Icon(
                                      Icons.lock_outline_rounded,
                                      size: 18,
                                      color: c.textMuted,
                                    ),
                                  )
                                : IconButton(
                                    tooltip: 'ลบแท็ก',
                                    onPressed: () =>
                                        _confirmDeleteTag(ctx, tag),
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 20,
                                      color: c.textSecondary,
                                    ),
                                  ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _showAddTagDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    TagKind kind = TagKind.mistake;
    String selectedColor = _tagColorPalette.first;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('เพิ่มแท็กใหม่'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'ชื่อแท็ก (เช่น เข้าก่อนแท่งปิด)',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<TagKind>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'หมวดหมู่'),
                  items: TagKind.values
                      .map(
                        (k) => DropdownMenuItem(
                          value: k,
                          child: Text(_tagKindThai(k)),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => kind = v);
                  },
                ),
                const SizedBox(height: 14),
                Text(
                  'สีแท็ก',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _tagColorPalette.map((hex) {
                    final color = _parseHexColor(hex, ctx.colors.brandPrimary);
                    final isSelected = selectedColor == hex;
                    return InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => setDialogState(() => selectedColor = hex),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: isSelected
                              ? Border.all(
                                  color: ctx.colors.textPrimary,
                                  width: 2.5,
                                )
                              : null,
                        ),
                        child: isSelected
                            ? const Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ยกเลิก'),
            ),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                await ref.read(journalDataProvider.notifier).runMutation(
                      (repo) => repo.createTag(
                        name: nameCtrl.text,
                        kind: kind,
                        color: selectedColor,
                      ),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('บันทึก'),
            ),
          ],
        ),
      ),
    );

    nameCtrl.dispose();
  }

  Future<void> _confirmDeleteTag(BuildContext context, TagRecord tag) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ลบแท็ก'),
        content: Text('ต้องการลบแท็ก "${tag.name}" ใช่หรือไม่?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ลบแท็ก'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(journalDataProvider.notifier)
          .runMutation((repo) => repo.deleteTag(tag.id));
    }
  }

  Future<void> _confirmSignOutAll(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ออกจากระบบทุกอุปกรณ์'),
        content: const Text(
          'คุณต้องการออกจากระบบบนอุปกรณ์นี้และอุปกรณ์อื่นทั้งหมดใช่หรือไม่?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ออกจากระบบ'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(authControllerProvider.notifier).signOutAllDevices();
    }
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: context.colors.textSecondary,
            ),
      ),
    );
  }
}

class _TileIcon extends StatelessWidget {
  const _TileIcon({
    required this.icon,
    required this.color,
  });

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 20, color: color),
    );
  }
}

String _tagKindThai(TagKind kind) => switch (kind) {
      TagKind.mistake => 'ความผิดพลาด',
      TagKind.setup => 'เซ็ตอัพ',
      TagKind.other => 'อื่นๆ',
    };

Color _parseHexColor(String hex, Color fallback) {
  final cleaned = hex.replaceFirst('#', '').trim();
  if (cleaned.length == 6) {
    final parsed = int.tryParse('FF$cleaned', radix: 16);
    if (parsed != null) return Color(parsed);
  }
  return fallback;
}
