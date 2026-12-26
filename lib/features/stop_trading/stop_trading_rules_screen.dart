import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../core/data/journal_models.dart';
import '../../core/data/journal_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/state_views.dart';
import 'stop_trading_banner.dart';

class StopTradingRulesScreen extends ConsumerStatefulWidget {
  const StopTradingRulesScreen({super.key});

  @override
  ConsumerState<StopTradingRulesScreen> createState() =>
      _StopTradingRulesScreenState();
}

class _StopTradingRulesScreenState
    extends ConsumerState<StopTradingRulesScreen> {
  String? _selectedAccountId;

  @override
  Widget build(BuildContext context) {
    final asyncData = ref.watch(journalDataProvider);
    final loc = ref.watch(displayLocationProvider);
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('กฎหยุดเทรด (Stop-Trading)')),
      body: asyncData.when(
        loading: () => const AppLoadingSkeleton(),
        error: (e, _) => AppErrorView(
          message: e.toString(),
          onRetry: () => ref.read(journalDataProvider.notifier).refresh(),
        ),
        data: (data) {
          final accounts = data.activeAccounts;
          if (accounts.isEmpty) {
            return const AppEmptyView(
              icon: Icons.shield_outlined,
              title: 'ยังไม่มีบัญชีเทรด',
              subtitle: 'สร้างบัญชีเทรดก่อนตั้งค่ากฎหยุดเทรด',
            );
          }

          final accId = _selectedAccountId != null &&
                  accounts.any((a) => a.id == _selectedAccountId)
              ? _selectedAccountId!
              : accounts.first.id;
          final now = DateTime.now().toUtc();

          final status = StopTradingCalculator.evaluateAccount(
            accountId: accId,
            evalAt: now,
            allRules: data.rules,
            trades: data.trades,
            cashFlows: data.cashFlows,
            beThresholdUsd: data.profile.beThresholdUsd,
            location: loc,
          );

          final pendingRules = data.rules
              .where((r) => r.accountId == accId && r.effectiveFrom.isAfter(now))
              .toList()
            ..sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom));

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DropdownButtonFormField<String>(
                initialValue: accId,
                decoration: const InputDecoration(labelText: 'เลือกบัญชี'),
                items: accounts
                    .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                    .toList(),
                onChanged: (v) => setState(() => _selectedAccountId = v),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => _showRuleEditor(context, data, accId),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('เพิ่ม / แก้ไขกฎหยุดเทรด'),
              ),
              const SizedBox(height: 20),
              Text('กฎที่กำลังใช้งาน (${status.evaluations.length})', style: text.titleMedium),
              const SizedBox(height: 10),
              if (status.evaluations.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'ยังไม่มีกฎหยุดเทรดสำหรับบัญชีนี้ แนะนำให้ตั้งอย่างน้อย 1 กฎ เช่น ขาดทุนรายวันไม่เกิน 3% หรือแพ้ติดกันไม่เกิน 2 ไม้',
                      style: text.bodyMedium?.copyWith(color: c.textSecondary),
                    ),
                  ),
                )
              else
                ...status.evaluations.map((ev) {
                  final badgeColor = switch (ev.status) {
                    LimitStatus.hit => c.statusHit,
                    LimitStatus.warn => c.statusWarn,
                    LimitStatus.ok => c.textSecondary,
                  };
                  final statusLabel = switch (ev.status) {
                    LimitStatus.hit => 'HIT',
                    LimitStatus.warn => 'WARN',
                    LimitStatus.ok => 'OK',
                  };
                  final valueText = ev.rule.kind == LimitKind.lossPct
                      ? '${ev.rule.value}% (${AppFormatters.usd(ev.limitUsd)})'
                      : (ev.rule.kind == LimitKind.lossUsd
                          ? AppFormatters.usd(ev.rule.value)
                          : '${ev.rule.value.toBigInt()} ไม้');

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        title: Text(
                          '${limitPeriodThai(ev.rule.period)} · ${limitKindThai(ev.rule.kind)}',
                          style: text.titleMedium,
                        ),
                        subtitle: Text(
                          'เกณฑ์: $valueText${ev.remainingLossUsd != null ? ' · เหลือขาดทุนได้อีก ${AppFormatters.usd(ev.remainingLossUsd)}' : ''}',
                          style: text.bodySmall,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: badgeColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: badgeColor),
                              ),
                              child: Text(
                                statusLabel,
                                style: text.labelMedium?.copyWith(
                                  color: badgeColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'ปิดกฎนี้',
                              onPressed: () => _disableRule(context, ev.rule),
                              icon: Icon(Icons.block_rounded, size: 18, color: c.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              if (pendingRules.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('การเปลี่ยนแปลงที่รอมีผล', style: text.titleMedium),
                const SizedBox(height: 8),
                ...pendingRules.map(
                  (r) => Card(
                    child: ListTile(
                      leading: Icon(Icons.schedule_rounded, color: c.statusWarn),
                      title: Text(
                        '${limitPeriodThai(r.period)} · ${limitKindThai(r.kind)} → ${r.enabled ? r.value : 'ปิดกฎ'}',
                      ),
                      subtitle: Text(
                        'จะมีผลตั้งแต่ ${AppFormatters.thaiDateTime(r.effectiveFrom, loc)}',
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _disableRule(BuildContext context, TradingLimitRule rule) async {
    final loc = ref.read(displayLocationProvider);
    final now = DateTime.now().toUtc();
    final eff = StopTradingCalculator.computeEffectiveFrom(
      existingRule: rule,
      newValue: rule.value,
      newEnabled: false,
      period: rule.period,
      now: now,
      location: loc,
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ปิดกฎหยุดเทรด'),
        content: Text(
          'การปิดกฎถือเป็นการผ่อนปรน จะมีผลตั้งแต่ ${AppFormatters.thaiDateTime(eff, loc)} (ระหว่างช่วงนี้กฎเดิมยังคงทำงานอยู่)',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ยืนยัน')),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(journalDataProvider.notifier).runMutation(
            (repo) => repo.insertTradingLimit(
              accountId: rule.accountId,
              period: rule.period,
              kind: rule.kind,
              value: rule.value,
              enabled: false,
              warnAtPct: rule.warnAtPct,
              effectiveFrom: eff,
            ),
          );
    }
  }

  Future<void> _showRuleEditor(
    BuildContext context,
    JournalData data,
    String accountId,
  ) async {
    LimitPeriod period = LimitPeriod.day;
    LimitKind kind = LimitKind.lossPct;
    final valCtrl = TextEditingController(text: '3.0');
    final warnCtrl = TextEditingController(text: '80');
    final loc = ref.read(displayLocationProvider);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final now = DateTime.now().toUtc();
          final active = StopTradingCalculator.activeRulesAt(
            accountId: accountId,
            evalAt: now,
            allRules: data.rules,
          );
          final existing = active.where((r) => r.period == period && r.kind == kind).firstOrNull;
          final parsedVal = Decimal.tryParse(valCtrl.text.trim());

          final effPreview = parsedVal != null && parsedVal > Decimal.zero
              ? StopTradingCalculator.computeEffectiveFrom(
                  existingRule: existing,
                  newValue: parsedVal,
                  newEnabled: true,
                  period: period,
                  now: now,
                  location: loc,
                )
              : null;

          final isImmediate = effPreview != null && !effPreview.isAfter(now);

          final b0 = StopTradingCalculator.computeBaseB0(
            accountId: accountId,
            window: StopTradingCalculator.periodWindowFor(now, period, loc),
            evalAt: now,
            cashFlows: data.cashFlows,
            trades: data.trades,
            location: loc,
          );

          final previewUsd = (kind == LimitKind.lossPct && parsedVal != null)
              ? DecimalUtils.divideDecimal(b0 * parsedVal, DecimalUtils.hundred, scale: 2)
              : null;

          return Padding(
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
                  Text('ตั้งค่ากฎหยุดเทรด', style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<LimitPeriod>(
                    initialValue: period,
                    decoration: const InputDecoration(labelText: 'ช่วงเวลา'),
                    items: LimitPeriod.values
                        .map((p) => DropdownMenuItem(value: p, child: Text(limitPeriodThai(p))))
                        .toList(),
                    onChanged: (v) => setState(() => period = v!),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<LimitKind>(
                    initialValue: kind,
                    decoration: const InputDecoration(labelText: 'ชนิดกฎ'),
                    items: LimitKind.values
                        .map((k) => DropdownMenuItem(value: k, child: Text(limitKindThai(k))))
                        .toList(),
                    onChanged: (v) => setState(() => kind = v!),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: valCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: kind == LimitKind.lossPct
                          ? 'ค่าลิมิต (%)'
                          : (kind == LimitKind.lossUsd ? 'ค่าลิมิต (USD)' : 'จำนวนไม้'),
                      helperText: previewUsd != null
                          ? '= ${AppFormatters.usd(previewUsd)} จากฐานปัจจุบัน (${AppFormatters.usd(b0)})'
                          : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  if (kind == LimitKind.lossPct || kind == LimitKind.lossUsd) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: warnCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'เตือนสีเหลืองเมื่อถึง (% ของลิมิต)'),
                    ),
                  ],
                  if (effPreview != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      isImmediate
                          ? 'จะมีผลทันที (เข้มขึ้นหรือเปิดกฎใหม่)'
                          : 'จะมีผลตั้งแต่ ${AppFormatters.thaiDateTime(effPreview, loc)} (ผ่อนปรนลิมิต)',
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: isImmediate
                                ? ctx.colors.brandPrimary
                                : ctx.colors.statusWarn,
                          ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () async {
                      final v = Decimal.tryParse(valCtrl.text.trim());
                      if (v == null || v <= Decimal.zero) return;
                      final warn = int.tryParse(warnCtrl.text.trim()) ?? 80;
                      final eff = StopTradingCalculator.computeEffectiveFrom(
                        existingRule: existing,
                        newValue: v,
                        newEnabled: true,
                        period: period,
                        now: DateTime.now().toUtc(),
                        location: loc,
                      );
                      await ref.read(journalDataProvider.notifier).runMutation(
                            (repo) => repo.insertTradingLimit(
                              accountId: accountId,
                              period: period,
                              kind: kind,
                              value: v,
                              enabled: true,
                              warnAtPct: warn.clamp(1, 99),
                              effectiveFrom: eff,
                            ),
                          );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('บันทึกกฎ'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
