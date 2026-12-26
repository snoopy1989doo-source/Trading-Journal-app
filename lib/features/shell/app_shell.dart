import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/journal_models.dart';
import '../../core/data/journal_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../auth/auth_providers.dart';
import '../stop_trading/stop_trading_banner.dart';
import '../trades/open_trade_sheet.dart';

/// Responsive navigation shell (Spec §8):
/// - Mobile (< 900dp): 5-slot bottom bar (ภาพรวม · ไม้ · ➕ เพิ่ม · ปฏิทิน · เพิ่มเติม)
/// - Tablet/Web (>= 900dp): Side NavigationRail + 2-column ready layout
class AppShell extends ConsumerWidget {
  const AppShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  static const double desktopBreakpoint = 900;

  void _onOpenAddTrade(BuildContext context, WidgetRef ref) {
    showOpenTradeSheet(context, ref);
  }

  Future<void> _showAccountSwitcherSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Consumer(
        builder: (ctx, sheetRef, _) {
          final data = sheetRef.watch(journalDataProvider).valueOrNull;
          final activeAccounts = data?.activeAccounts ?? const <AccountModel>[];
          final selectedId = sheetRef.watch(selectedAccountIdProvider);
          final c = ctx.colors;
          final text = Theme.of(ctx).textTheme;

          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'เลือกบัญชีเทรด',
                          style: text.titleLarge,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          context.push('/accounts');
                        },
                        icon: const Icon(Icons.tune_rounded, size: 18),
                        label: const Text('จัดการบัญชี'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ListTile(
                          leading: Icon(
                            Icons.all_inclusive_rounded,
                            color: selectedId == null
                                ? c.brandPrimary
                                : c.textSecondary,
                          ),
                          title: Text(
                            'ทุกบัญชี',
                            style: text.titleMedium?.copyWith(
                              color: selectedId == null
                                  ? c.brandPrimary
                                  : c.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            'รวมข้อมูลทุกบัญชีที่ใช้งาน (${activeAccounts.length} บัญชี)',
                            style: text.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: selectedId == null
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  color: c.brandPrimary,
                                )
                              : null,
                          onTap: () {
                            sheetRef
                                .read(selectedAccountIdProvider.notifier)
                                .state = null;
                            Navigator.pop(ctx);
                          },
                        ),
                        for (final acc in activeAccounts) ...[
                          const Divider(height: 1),
                          _AccountSwitcherTile(
                            account: acc,
                            selected: selectedId == acc.id,
                            onTap: () {
                              sheetRef
                                  .read(selectedAccountIdProvider.notifier)
                                  .state = acc.id;
                              Navigator.pop(ctx);
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final isWide = MediaQuery.sizeOf(context).width >= desktopBreakpoint;
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final user = ref.watch(currentUserProvider);
    final isLocalMode = ref.watch(localModeProvider);
    final data = ref.watch(journalDataProvider).valueOrNull;
    final selectedAccountId = ref.watch(selectedAccountIdProvider);

    final activeAccounts = data?.activeAccounts ?? const <AccountModel>[];
    AccountModel? selectedAccount;
    if (selectedAccountId != null) {
      for (final a in activeAccounts) {
        if (a.id == selectedAccountId) {
          selectedAccount = a;
          break;
        }
      }
    }
    final accountLabel = selectedAccount?.name ?? 'ทุกบัญชี';

    final topBar = AppBar(
      title: Row(
        children: [
          Flexible(
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => _showAccountSwitcherSheet(context, ref),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: c.bgElevated,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selectedAccount != null
                        ? c.brandPrimary
                        : c.borderSubtle,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 16,
                      color: c.brandPrimary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        accountLabel,
                        style: Theme.of(context).textTheme.labelLarge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: c.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: isDark ? 'สลับเป็นธีมสว่าง' : 'สลับเป็นธีมมืด',
          onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
          icon: Icon(
            isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          ),
        ),
        if (!isLocalMode && user != null)
          IconButton(
            tooltip: 'ออกจากระบบทุกอุปกรณ์',
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOutAllDevices(),
            icon: const Icon(Icons.logout_rounded),
          ),
        const SizedBox(width: 4),
      ],
    );

    if (isWide) {
      return Scaffold(
        appBar: topBar,
        body: Column(
          children: [
            const StopTradingBanner(),
            Expanded(
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: navigationShell.currentIndex,
                    onDestinationSelected: (i) => navigationShell.goBranch(i),
                    backgroundColor: c.bgSurface,
                    indicatorColor: c.brandSubtle,
                    labelType: NavigationRailLabelType.all,
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: FilledButton.icon(
                        onPressed: () => _onOpenAddTrade(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 20),
                        label: const Text('เพิ่มไม้'),
                      ),
                    ),
                    destinations: const [
                      NavigationRailDestination(
                        icon: Icon(Icons.dashboard_outlined),
                        selectedIcon: Icon(Icons.dashboard_rounded),
                        label: Text('ภาพรวม'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.receipt_long_outlined),
                        selectedIcon: Icon(Icons.receipt_long_rounded),
                        label: Text('ไม้'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.calendar_month_outlined),
                        selectedIcon: Icon(Icons.calendar_month_rounded),
                        label: Text('ปฏิทิน'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.tune_outlined),
                        selectedIcon: Icon(Icons.tune_rounded),
                        label: Text('เพิ่มเติม'),
                      ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: navigationShell),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: topBar,
      body: Column(
        children: [
          const StopTradingBanner(),
          Expanded(child: navigationShell),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: c.bgSurface,
          border: Border(top: BorderSide(color: c.borderSubtle)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 68,
            child: Row(
              children: [
                _NavSlot(
                  label: 'ภาพรวม',
                  icon: Icons.dashboard_outlined,
                  activeIcon: Icons.dashboard_rounded,
                  selected: navigationShell.currentIndex == 0,
                  onTap: () => navigationShell.goBranch(0),
                ),
                _NavSlot(
                  label: 'ไม้',
                  icon: Icons.receipt_long_outlined,
                  activeIcon: Icons.receipt_long_rounded,
                  selected: navigationShell.currentIndex == 1,
                  onTap: () => navigationShell.goBranch(1),
                ),
                Expanded(
                  child: Center(
                    child: Tooltip(
                      message: 'เพิ่มไม้ใหม่',
                      child: InkWell(
                        onTap: () => _onOpenAddTrade(context, ref),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          width: 52,
                          height: 44,
                          decoration: BoxDecoration(
                            color: c.brandPrimary,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            Icons.add_rounded,
                            color: c.brandOnPrimary,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                _NavSlot(
                  label: 'ปฏิทิน',
                  icon: Icons.calendar_month_outlined,
                  activeIcon: Icons.calendar_month_rounded,
                  selected: navigationShell.currentIndex == 2,
                  onTap: () => navigationShell.goBranch(2),
                ),
                _NavSlot(
                  label: 'เพิ่มเติม',
                  icon: Icons.tune_outlined,
                  activeIcon: Icons.tune_rounded,
                  selected: navigationShell.currentIndex == 3,
                  onTap: () => navigationShell.goBranch(3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountSwitcherTile extends ConsumerWidget {
  const _AccountSwitcherTile({
    required this.account,
    required this.selected,
    required this.onTap,
  });

  final AccountModel account;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = ref.watch(accountBalanceProvider(account.id));
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    return ListTile(
      leading: Icon(
        Icons.account_balance_wallet_outlined,
        color: selected ? c.brandPrimary : c.textSecondary,
      ),
      title: Text(
        account.name,
        style: text.titleMedium?.copyWith(
          color: selected ? c.brandPrimary : c.textPrimary,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${account.broker} · ${account.platform}${account.mt5Login != null ? ' · #${account.mt5Login}' : ''}',
        style: text.bodySmall,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            AppFormatters.usd(balance),
            style: AppTheme.tabular(text.labelLarge!),
          ),
          if (selected) ...[
            const SizedBox(width: 8),
            Icon(
              Icons.check_circle_rounded,
              color: c.brandPrimary,
              size: 20,
            ),
          ],
        ],
      ),
      onTap: onTap,
    );
  }
}

class _NavSlot extends StatelessWidget {
  const _NavSlot({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = selected ? c.brandPrimary : c.textSecondary;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(selected ? activeIcon : icon, size: 22, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
