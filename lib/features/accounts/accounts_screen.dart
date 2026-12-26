import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../core/data/journal_models.dart';
import '../../core/data/journal_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/state_views.dart';

class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(journalDataProvider);
    final loc = ref.watch(displayLocationProvider);
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('บัญชีและเงินเข้า-ออก'),
        actions: [
          IconButton(
            tooltip: 'เพิ่มบัญชีใหม่',
            onPressed: () => _showCreateAccountDialog(context, ref),
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
      ),
      body: asyncData.when(
        loading: () => const AppLoadingSkeleton(itemCount: 4),
        error: (e, _) => AppErrorView(
          message: e.toString(),
          onRetry: () => ref.read(journalDataProvider.notifier).refresh(),
        ),
        data: (data) {
          final today = PortfolioCalculator.toLocalDate(DateTime.now().toUtc(), loc);
          final accounts = data.accounts;
          final activeAccounts = data.activeAccounts;

          if (accounts.isEmpty) {
            return AppEmptyView(
              icon: Icons.account_balance_wallet_outlined,
              title: 'ยังไม่มีบัญชีเทรด',
              subtitle: 'สร้างบัญชีแรกของคุณ (เช่น XM Ultra Low) เพื่อเริ่มบันทึกเงินทุนและไม้เทรด',
              actionLabel: 'สร้างบัญชีแรก',
              onAction: () => _showCreateAccountDialog(context, ref),
            );
          }

          final sortedFlows = [...data.cashFlows]
            ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
          final accNameById = {for (final a in accounts) a.id: a.name};

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Quick Cash Flow actions
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: activeAccounts.isEmpty
                          ? null
                          : () => _showCashFlowSheet(
                                context,
                                ref,
                                data,
                                CashFlowType.deposit,
                              ),
                      icon: const Icon(Icons.south_west_rounded, size: 18),
                      label: const Text('เติมเงิน'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: activeAccounts.isEmpty
                          ? null
                          : () => _showCashFlowSheet(
                                context,
                                ref,
                                data,
                                CashFlowType.withdraw,
                              ),
                      icon: const Icon(Icons.north_east_rounded, size: 18),
                      label: const Text('ถอนเงิน'),
                    ),
                  ),
                ],
              ),
              if (activeAccounts.length >= 2) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _showTransferSheet(context, ref, data),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('โอนเงินระหว่างบัญชี'),
                ),
              ],
              const SizedBox(height: 20),
              Text('รายการบัญชี (${accounts.length})', style: text.titleMedium),
              const SizedBox(height: 10),
              ...accounts.map((acc) {
                final stats = PortfolioCalculator.calculateDashboard(
                  trades: data.trades,
                  cashFlows: data.cashFlows,
                  tags: data.tags,
                  beThresholdUsd: data.profile.beThresholdUsd,
                  location: loc,
                  accountId: acc.id,
                );
                final age = PortfolioCalculator.portfolioAge(
                  cashFlows: data.cashFlows,
                  asOfDate: today,
                  location: loc,
                  accountId: acc.id,
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  acc.name,
                                  style: text.titleMedium?.copyWith(
                                    color: acc.isArchived ? c.textMuted : c.textPrimary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (acc.isArchived)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: c.bgElevated,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text('เก็บถาวร', style: text.labelMedium),
                                ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'แก้ไขบัญชี',
                                onPressed: () => _showEditAccountDialog(context, ref, acc),
                                icon: Icon(Icons.edit_outlined, size: 18, color: c.textSecondary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${acc.broker} · ${acc.platform}${acc.accountType != null ? ' · ${acc.accountType}' : ''}${acc.mt5Login != null ? ' · #${acc.mt5Login}' : ''}',
                            style: text.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Balance', style: text.bodySmall),
                                    Text(
                                      AppFormatters.usd(stats.balance),
                                      style: AppTheme.tabular(text.headlineSmall!),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Net Deposit', style: text.bodySmall),
                                    Text(
                                      AppFormatters.usd(stats.netDeposit),
                                      style: AppTheme.tabular(text.titleMedium!),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('อายุพอร์ต', style: text.bodySmall),
                                  Text(
                                    age?.formattedThai ?? '—',
                                    style: text.bodyMedium,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 16),
              Text('ประวัติเงินเข้า-ออก (${sortedFlows.length})', style: text.titleMedium),
              const SizedBox(height: 10),
              if (sortedFlows.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'ยังไม่มีรายการเติม ถอน หรือโอนเงิน',
                      style: text.bodyMedium?.copyWith(color: c.textSecondary),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else
                ...sortedFlows.map((cf) {
                  final isIn = cf.type == CashFlowType.deposit ||
                      cf.type == CashFlowType.transferIn;
                  final label = switch (cf.type) {
                    CashFlowType.deposit => 'เติมเงิน',
                    CashFlowType.withdraw => 'ถอนเงิน',
                    CashFlowType.transferIn => 'รับโอน',
                    CashFlowType.transferOut => 'โอนออก',
                  };
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: c.bgElevated,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            cf.transferGroupId != null
                                ? Icons.swap_horiz_rounded
                                : (isIn
                                    ? Icons.south_west_rounded
                                    : Icons.north_east_rounded),
                            size: 20,
                            color: cf.transferGroupId != null
                                ? c.infoAccent
                                : c.brandPrimary,
                          ),
                        ),
                        title: Text(
                          '$label · ${accNameById[cf.accountId] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${AppFormatters.thaiDateTime(cf.occurredAt, loc)}${cf.note != null ? ' · ${cf.note}' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${isIn ? '+' : '-'}${AppFormatters.usd(cf.amount)}',
                              style: AppTheme.tabular(text.titleMedium!),
                            ),
                            IconButton(
                              tooltip: 'ลบรายการ',
                              onPressed: () => _confirmDeleteCashFlow(context, ref, cf),
                              icon: Icon(Icons.delete_outline_rounded, size: 18, color: c.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showCreateAccountDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final loginCtrl = TextEditingController();
    String accountType = 'ultra_low';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('สร้างบัญชีเทรดใหม่'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'ชื่อบัญชี (เช่น บัญชี 2)'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: accountType,
                  decoration: const InputDecoration(labelText: 'ประเภทบัญชี XM'),
                  items: const [
                    DropdownMenuItem(value: 'ultra_low', child: Text('Ultra Low')),
                    DropdownMenuItem(value: 'standard', child: Text('Standard')),
                  ],
                  onChanged: (v) => setState(() => accountType = v ?? 'ultra_low'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: loginCtrl,
                  decoration: const InputDecoration(
                    labelText: 'เลขบัญชี MT5 (อ้างอิงเท่านั้น ไม่เก็บพาสเวิร์ด)',
                  ),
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
                      (repo) => repo.createAccount(
                        name: nameCtrl.text,
                        accountType: accountType,
                        mt5Login: loginCtrl.text,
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
  }

  Future<void> _showEditAccountDialog(
    BuildContext context,
    WidgetRef ref,
    AccountModel acc,
  ) async {
    final nameCtrl = TextEditingController(text: acc.name);
    final loginCtrl = TextEditingController(text: acc.mt5Login ?? '');
    bool archived = acc.isArchived;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('แก้ไขบัญชี'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'ชื่อบัญชี'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: loginCtrl,
                decoration: const InputDecoration(labelText: 'เลขบัญชี MT5'),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('เก็บถาวร (Archive)'),
                value: archived,
                onChanged: (v) => setState(() => archived = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                await ref.read(journalDataProvider.notifier).runMutation(
                      (repo) => repo.updateAccount(
                        id: acc.id,
                        name: nameCtrl.text,
                        accountType: acc.accountType,
                        mt5Login: loginCtrl.text,
                        isArchived: archived,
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
  }

  Future<void> _showCashFlowSheet(
    BuildContext context,
    WidgetRef ref,
    JournalData data,
    CashFlowType type,
  ) async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String selectedAccountId = data.activeAccounts.first.id;
    final DateTime selectedTime = DateTime.now();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final parsed = Decimal.tryParse(amountCtrl.text.trim());
          final balNow = PortfolioCalculator.balanceAt(
            at: selectedTime,
            cashFlows: data.cashFlows,
            trades: data.trades,
            accountId: selectedAccountId,
            inclusiveCloses: true,
          );
          final willBeNegative = type == CashFlowType.withdraw &&
              parsed != null &&
              (balNow - parsed) < Decimal.zero;

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.viewInsetsOf(ctx).bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  type == CashFlowType.deposit ? 'เติมเงินเข้าบัญชี (USD)' : 'ถอนเงินออกจากบัญชี (USD)',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: selectedAccountId,
                  decoration: const InputDecoration(labelText: 'บัญชี'),
                  items: data.activeAccounts
                      .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (v) => setState(() => selectedAccountId = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'จำนวนเงิน (USD)'),
                  onChanged: (_) => setState(() {}),
                ),
                if (willBeNegative) ...[
                  const SizedBox(height: 8),
                  Text(
                    'คำเตือน: ยอดคงเหลือ ณ เวลานั้นจะติดลบ (Balance ปัจจุบัน ${AppFormatters.usd(balNow)})',
                    style: Theme.of(ctx)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: ctx.colors.statusWarn),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'หมายเหตุ (ไม่บังคับ)'),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () async {
                    final amt = Decimal.tryParse(amountCtrl.text.trim());
                    if (amt == null || amt <= Decimal.zero) return;
                    await ref.read(journalDataProvider.notifier).runMutation(
                          (repo) => repo.addCashFlow(
                            accountId: selectedAccountId,
                            type: type,
                            amount: amt,
                            occurredAt: selectedTime.toUtc(),
                            note: noteCtrl.text,
                          ),
                        );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('บันทึกรายการ'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showTransferSheet(
    BuildContext context,
    WidgetRef ref,
    JournalData data,
  ) async {
    final active = data.activeAccounts;
    String fromId = active[0].id;
    String toId = active[1].id;
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final parsed = Decimal.tryParse(amountCtrl.text.trim());
          final balFrom = PortfolioCalculator.balanceAt(
            at: DateTime.now(),
            cashFlows: data.cashFlows,
            trades: data.trades,
            accountId: fromId,
            inclusiveCloses: true,
          );
          final willBeNegative = parsed != null && (balFrom - parsed) < Decimal.zero;

          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.viewInsetsOf(ctx).bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('โอนเงินระหว่างบัญชี (USD)', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: fromId,
                  decoration: const InputDecoration(labelText: 'จากบัญชี'),
                  items: active
                      .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (v) => setState(() => fromId = v!),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: toId,
                  decoration: const InputDecoration(labelText: 'ไปยังบัญชี'),
                  items: active
                      .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (v) => setState(() => toId = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'จำนวนเงิน (USD)'),
                  onChanged: (_) => setState(() {}),
                ),
                if (fromId == toId) ...[
                  const SizedBox(height: 8),
                  Text(
                    'บัญชีต้นทางและปลายทางต้องต่างกัน',
                    style: Theme.of(ctx)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: ctx.colors.statusHit),
                  ),
                ],
                if (willBeNegative) ...[
                  const SizedBox(height: 8),
                  Text(
                    'คำเตือน: ยอดคงเหลือบัญชีต้นทางจะติดลบ (${AppFormatters.usd(balFrom)})',
                    style: Theme.of(ctx)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: ctx.colors.statusWarn),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(labelText: 'หมายเหตุ (ไม่บังคับ)'),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: fromId == toId
                      ? null
                      : () async {
                          final amt = Decimal.tryParse(amountCtrl.text.trim());
                          if (amt == null || amt <= Decimal.zero) return;
                          await ref.read(journalDataProvider.notifier).runMutation(
                                (repo) => repo.createTransfer(
                                  fromAccountId: fromId,
                                  toAccountId: toId,
                                  amount: amt,
                                  occurredAt: DateTime.now().toUtc(),
                                  note: noteCtrl.text,
                                ),
                              );
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                  child: const Text('ยืนยันการโอน'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmDeleteCashFlow(
    BuildContext context,
    WidgetRef ref,
    CashFlowRecord cf,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันการลบรายการ'),
        content: Text(
          cf.transferGroupId != null
              ? 'รายการนี้เป็นการโอนระหว่างบัญชี ระบบจะลบทั้งฝั่งโอนออกและฝั่งรับโอนพร้อมกัน'
              : 'ต้องการลบรายการเงินเข้า-ออกนี้ใช่หรือไม่?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ลบรายการ'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(journalDataProvider.notifier)
          .runMutation((repo) => repo.deleteCashFlow(cf));
    }
  }
}
