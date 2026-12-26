import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:trading_stats/trading_stats.dart';

import '../../core/data/journal_models.dart';
import '../../core/data/journal_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/state_views.dart';
import 'widgets/discipline_card.dart';
import 'widgets/growth_chart_card.dart';
import 'widgets/mini_calendar_card.dart';
import 'widgets/mistake_cost_card.dart';
import 'widgets/weekday_performance_card.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dataAsync = ref.watch(journalDataProvider);

    return dataAsync.when(
      loading: () => const AppLoadingSkeleton(itemCount: 4),
      error: (err, _) => AppErrorView(
        message: err.toString(),
        onRetry: () => ref.read(journalDataProvider.notifier).refresh(),
      ),
      data: (data) => _DashboardBody(data: data),
    );
  }
}

class _DashboardBody extends ConsumerWidget {
  const _DashboardBody({required this.data});

  final JournalData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(dashboardStatsProvider);
    final filter = ref.watch(dateRangeFilterProvider);
    final accountId = ref.watch(selectedAccountIdProvider);
    final loc = ref.watch(displayLocationProvider);
    final today = PortfolioCalculator.toLocalDate(DateTime.now().toUtc(), loc);

    if (stats == null) {
      return const AppLoadingSkeleton(itemCount: 4);
    }

    final portfolioAge = PortfolioCalculator.portfolioAge(
      cashFlows: data.cashFlows,
      asOfDate: today,
      location: loc,
      accountId: accountId,
    );

    // Current month mini-calendar stats (always scoped to current month & selected account)
    final monthStart = LocalDate(today.year, today.month, 1);
    final daysInMonth = DateTime.utc(today.year, today.month + 1, 0).day;
    final monthEnd = LocalDate(today.year, today.month, daysInMonth);
    final monthStats = PortfolioCalculator.calculateDashboard(
      trades: data.trades,
      cashFlows: data.cashFlows,
      tags: data.tags,
      beThresholdUsd: data.profile.beThresholdUsd,
      location: loc,
      accountId: accountId,
      startDate: monthStart,
      endDate: monthEnd,
    );

    // Stop-Trading Discipline summary (Spec §13.6)
    final disciplineSummary = _computeDisciplineSummary(
      data: data,
      accountId: accountId,
      filter: filter,
      today: today,
      loc: loc,
    );

    final sections = <Widget>[
      // 1) Portfolio Summary
      _PortfolioSummaryCard(
        stats: stats,
        portfolioAge: portfolioAge,
      ),
      // 2) Growth Chart
      GrowthChartCard(points: stats.equityCurve),
      // 3) Win Rate & Streaks
      _WinRateStreaksCard(stats: stats),
      // 4) Key Metrics Grid
      _KeyMetricsCard(stats: stats),
      // 5) Weekday Performance
      WeekdayPerformanceCard(weekdayStats: stats.weekdayStats),
      // 6) Mini Monthly P&L Calendar preview
      MiniCalendarCard(
        year: today.year,
        month: today.month,
        today: today,
        calendarDays: monthStats.calendarDays,
        monthNetPnl: monthStats.netProfit,
        monthClosedTrades: monthStats.totalTrades,
      ),
      // 7) Mistake Cost
      MistakeCostCard(summary: stats.mistakeSummary),
      // 8) Stop-Trading Discipline
      DisciplineCard(
        summary: disciplineSummary,
        isAllAccounts: accountId == null,
      ),
    ];

    return RefreshIndicator(
      onRefresh: () => ref.read(journalDataProvider.notifier).refresh(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DateRangeSelector(
                  filter: filter,
                  today: today,
                  onChanged: (next) {
                    ref.read(dateRangeFilterProvider.notifier).state = next;
                  },
                ),
                const SizedBox(height: 14),
                if (isWide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            sections[0],
                            const SizedBox(height: 14),
                            sections[2],
                            const SizedBox(height: 14),
                            sections[4],
                            const SizedBox(height: 14),
                            sections[6],
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          children: [
                            sections[1],
                            const SizedBox(height: 14),
                            sections[3],
                            const SizedBox(height: 14),
                            sections[5],
                            const SizedBox(height: 14),
                            sections[7],
                          ],
                        ),
                      ),
                    ],
                  )
                else
                  Column(
                    children: [
                      for (int i = 0; i < sections.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        sections[i],
                      ],
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  StopTradingDisciplineSummary _computeDisciplineSummary({
    required JournalData data,
    required String? accountId,
    required DateRangeFilter filter,
    required LocalDate today,
    required tz.Location loc,
  }) {
    final bounds = filter.resolve(today);
    final endDate = bounds.end ?? today;

    LocalDate? resolvedStart = bounds.start;
    if (resolvedStart == null) {
      LocalDate? earliest;
      for (final t in data.trades) {
        if (t.isDeleted) continue;
        if (accountId != null && t.accountId != accountId) continue;
        final d = PortfolioCalculator.toLocalDate(t.openTime, loc);
        if (earliest == null || d < earliest) earliest = d;
      }
      for (final r in data.rules) {
        if (r.isDeleted) continue;
        if (accountId != null && r.accountId != accountId) continue;
        final d = PortfolioCalculator.toLocalDate(r.effectiveFrom, loc);
        if (earliest == null || d < earliest) earliest = d;
      }
      resolvedStart = earliest ?? today;
    }
    if (resolvedStart > endDate) {
      resolvedStart = endDate;
    }

    if (accountId != null) {
      return StopTradingCalculator.calculateDisciplineSummary(
        accountId: accountId,
        startDate: resolvedStart,
        endDate: endDate,
        allRules: data.rules,
        trades: data.trades,
        cashFlows: data.cashFlows,
        beThresholdUsd: data.profile.beThresholdUsd,
        location: loc,
      );
    }

    // All Accounts: aggregate across all active accounts.
    final activeIds = data.activeAccounts.map((a) => a.id).toSet();
    int totalHits = 0;
    for (final acc in data.activeAccounts) {
      final s = StopTradingCalculator.calculateDisciplineSummary(
        accountId: acc.id,
        startDate: resolvedStart,
        endDate: endDate,
        allRules: data.rules,
        trades: data.trades,
        cashFlows: data.cashFlows,
        beThresholdUsd: data.profile.beThresholdUsd,
        location: loc,
      );
      totalHits += s.hitEventsCount;
    }

    int breachCount = 0;
    Decimal breachPnl = Decimal.zero;
    int bW = 0;
    int bL = 0;

    int normalCount = 0;
    Decimal normalPnl = Decimal.zero;
    int nW = 0;
    int nL = 0;

    for (final t in data.trades) {
      if (t.isDeleted || !t.isClosed || t.closeTime == null) continue;
      if (activeIds.isNotEmpty && !activeIds.contains(t.accountId)) continue;
      final d = PortfolioCalculator.toLocalDate(t.closeTime!, loc);
      if (d < resolvedStart || d > endDate) continue;
      final out = TradeCalculator.outcome(
        t,
        beThresholdUsd: data.profile.beThresholdUsd,
      )!;
      if (t.limitBreach) {
        breachCount++;
        breachPnl += t.netPnl;
        if (out == TradeOutcome.win) bW++;
        if (out == TradeOutcome.loss) bL++;
      } else {
        normalCount++;
        normalPnl += t.netPnl;
        if (out == TradeOutcome.win) nW++;
        if (out == TradeOutcome.loss) nL++;
      }
    }

    return StopTradingDisciplineSummary(
      hitEventsCount: totalHits,
      breachTradesCount: breachCount,
      breachNetPnl: breachPnl,
      breachWinRate: (bW + bL) == 0 ? null : (bW / (bW + bL)) * 100.0,
      normalTradesCount: normalCount,
      normalNetPnl: normalPnl,
      normalWinRate: (nW + nL) == 0 ? null : (nW / (nW + nL)) * 100.0,
    );
  }
}

class _DateRangeSelector extends StatelessWidget {
  const _DateRangeSelector({
    required this.filter,
    required this.today,
    required this.onChanged,
  });

  final DateRangeFilter filter;
  final LocalDate today;
  final ValueChanged<DateRangeFilter> onChanged;

  Future<void> _pickManualRange(BuildContext context) async {
    final initStart = filter.manualStart ?? today.addDays(-29);
    final initEnd = filter.manualEnd ?? today;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2015, 1, 1),
      lastDate: DateTime(today.year + 1, 12, 31),
      initialDateRange: DateTimeRange(
        start: DateTime(initStart.year, initStart.month, initStart.day),
        end: DateTime(initEnd.year, initEnd.month, initEnd.day),
      ),
      helpText: 'เลือกช่วงวันที่',
      saveText: 'ตกลง',
      cancelText: 'ยกเลิก',
    );
    if (picked == null) return;
    onChanged(
      DateRangeFilter(
        preset: DateRangePreset.manual,
        manualStart: LocalDate(
          picked.start.year,
          picked.start.month,
          picked.start.day,
        ),
        manualEnd: LocalDate(
          picked.end.year,
          picked.end.month,
          picked.end.day,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    String manualLabel = 'Manual';
    if (filter.preset == DateRangePreset.manual &&
        filter.manualStart != null &&
        filter.manualEnd != null) {
      manualLabel =
          '${AppFormatters.thaiDate(filter.manualStart!)} – ${AppFormatters.thaiDate(filter.manualEnd!)}';
    }

    const presets = <(DateRangePreset, String)>[
      (DateRangePreset.w1, '1W'),
      (DateRangePreset.m1, '1M'),
      (DateRangePreset.y1, '1Y'),
      (DateRangePreset.all, 'All'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final item in presets) ...[
            ChoiceChip(
              label: Text(item.$2),
              selected: filter.preset == item.$1,
              onSelected: (_) => onChanged(DateRangeFilter(preset: item.$1)),
              selectedColor: c.brandSubtle,
              backgroundColor: c.bgSurface,
              side: BorderSide(
                color: filter.preset == item.$1
                    ? c.brandPrimary
                    : c.borderSubtle,
              ),
              labelStyle: text.labelLarge?.copyWith(
                color: filter.preset == item.$1
                    ? c.brandPrimary
                    : c.textSecondary,
              ),
              showCheckmark: false,
            ),
            const SizedBox(width: 8),
          ],
          ChoiceChip(
            avatar: Icon(
              Icons.date_range_rounded,
              size: 16,
              color: filter.preset == DateRangePreset.manual
                  ? c.brandPrimary
                  : c.textSecondary,
            ),
            label: Text(manualLabel),
            selected: filter.preset == DateRangePreset.manual,
            onSelected: (_) => _pickManualRange(context),
            selectedColor: c.brandSubtle,
            backgroundColor: c.bgSurface,
            side: BorderSide(
              color: filter.preset == DateRangePreset.manual
                  ? c.brandPrimary
                  : c.borderSubtle,
            ),
            labelStyle: text.labelLarge?.copyWith(
              color: filter.preset == DateRangePreset.manual
                  ? c.brandPrimary
                  : c.textSecondary,
            ),
            showCheckmark: false,
          ),
        ],
      ),
    );
  }
}

class _PortfolioSummaryCard extends StatelessWidget {
  const _PortfolioSummaryCard({
    required this.stats,
    required this.portfolioAge,
  });

  final DashboardStats stats;
  final PortfolioAge? portfolioAge;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    final netPnl = stats.netProfit;
    final bool isProfit = netPnl > Decimal.zero;
    final bool isLoss = netPnl < Decimal.zero;
    final Color pnlColor =
        isProfit ? c.pnlProfit : (isLoss ? c.pnlLoss : c.pnlBreakeven);
    final String arrow = isProfit ? '▲ ' : (isLoss ? '▼ ' : '');

    final Color growthColor = stats.growthPct > 0
        ? c.pnlProfit
        : (stats.growthPct < 0 ? c.pnlLoss : c.pnlBreakeven);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text('ยอดเงินในพอร์ต (Balance)',
                      style: text.bodySmall),
                ),
                if (portfolioAge != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: c.brandSubtle,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: c.brandPrimary.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      'อายุพอร์ต ${portfolioAge!.formattedThai}',
                      style: text.labelMedium?.copyWith(
                        color: c.brandPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                AppFormatters.usd(stats.balance),
                style: AppTheme.tabular(text.headlineLarge!),
              ),
            ),
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              children: [
                _SummaryMetric(
                  label: 'กำไร/ขาดทุนสุทธิ',
                  value: '$arrow${AppFormatters.signedUsd(netPnl)}',
                  valueColor: pnlColor,
                ),
                _SummaryMetric(
                  label: 'Growth % (TWR)',
                  value: AppFormatters.percent(stats.growthPct, signed: true),
                  valueColor: growthColor,
                ),
                _SummaryMetric(
                  label: 'เงินฝากสุทธิ',
                  value: AppFormatters.usd(stats.netDeposit),
                  valueColor: c.textPrimary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.bodySmall),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTheme.tabular(
              text.titleMedium!.copyWith(
                color: valueColor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WinRateStreaksCard extends StatelessWidget {
  const _WinRateStreaksCard({required this.stats});

  final DashboardStats stats;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    String currentStreakLabel;
    Color currentStreakColor;
    switch (stats.currentStreakType) {
      case StreakType.win:
        currentStreakLabel = 'ชนะติดกัน ${stats.currentStreakCount} ไม้';
        currentStreakColor = c.pnlProfit;
      case StreakType.loss:
        currentStreakLabel = 'แพ้ติดกัน ${stats.currentStreakCount} ไม้';
        currentStreakColor = c.pnlLoss;
      case StreakType.none:
        currentStreakLabel = '—';
        currentStreakColor = c.textSecondary;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('อัตราชนะและสถิติต่อเนื่อง', style: text.titleMedium),
            const SizedBox(height: 12),
            Text('Win Rate', style: text.bodySmall),
            Text(
              AppFormatters.percent(stats.winRate),
              style: AppTheme.tabular(text.headlineMedium!),
            ),
            Text(
              'รวม BE: ${AppFormatters.percent(stats.winRateIncludingBe)}',
              style: AppTheme.tabular(text.bodySmall!),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _CountChip(
                  label: 'W',
                  count: stats.wins,
                  color: c.pnlProfit,
                  bg: c.pnlProfitBg,
                ),
                _CountChip(
                  label: 'L',
                  count: stats.losses,
                  color: c.pnlLoss,
                  bg: c.pnlLossBg,
                ),
                _CountChip(
                  label: 'BE',
                  count: stats.breakevens,
                  color: c.pnlBreakeven,
                  bg: c.pnlBreakevenBg,
                ),
                _CountChip(
                  label: 'รวม',
                  count: stats.totalTrades,
                  color: c.textPrimary,
                  bg: c.bgElevated,
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _SummaryMetric(
                  label: 'สตรีคปัจจุบัน',
                  value: currentStreakLabel,
                  valueColor: currentStreakColor,
                ),
                _SummaryMetric(
                  label: 'ชนะติดกันสูงสุด',
                  value: '${stats.maxWinStreak} ไม้',
                  valueColor: c.pnlProfit,
                ),
                _SummaryMetric(
                  label: 'แพ้ติดกันสูงสุด',
                  value: '${stats.maxLossStreak} ไม้',
                  valueColor: c.pnlLoss,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.label,
    required this.count,
    required this.color,
    required this.bg,
  });

  final String label;
  final int count;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label $count',
        style: AppTheme.tabular(
          text.labelMedium!.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _KeyMetricsCard extends StatelessWidget {
  const _KeyMetricsCard({required this.stats});

  final DashboardStats stats;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    final expColor = stats.expectancyUsd == null
        ? c.textPrimary
        : (stats.expectancyUsd! > Decimal.zero
            ? c.pnlProfit
            : (stats.expectancyUsd! < Decimal.zero
                ? c.pnlLoss
                : c.pnlBreakeven));

    final items = <_MetricTileData>[
      _MetricTileData(
        label: 'R:R เฉลี่ย (จริง)',
        value: stats.actualRR == null
            ? '—'
            : '1 : ${AppFormatters.ratio(stats.actualRR)}',
        valueColor: c.textPrimary,
      ),
      _MetricTileData(
        label: 'Expectancy / ไม้',
        value: AppFormatters.signedUsd(stats.expectancyUsd),
        subtitle: stats.expectancyR == null
            ? null
            : AppFormatters.ratio(stats.expectancyR, signed: true, suffix: 'R'),
        valueColor: expColor,
      ),
      _MetricTileData(
        label: 'Profit Factor',
        value: AppFormatters.ratio(stats.profitFactor),
        valueColor: c.textPrimary,
      ),
      _MetricTileData(
        label: 'Max Drawdown',
        value: stats.maxDrawdown > Decimal.zero
            ? AppFormatters.signedUsd(-stats.maxDrawdown)
            : AppFormatters.usd(Decimal.zero),
        subtitle: 'Realized',
        valueColor:
            stats.maxDrawdown > Decimal.zero ? c.pnlLoss : c.pnlBreakeven,
      ),
      _MetricTileData(
        label: 'Avg Win / Avg Loss',
        value: AppFormatters.signedUsd(stats.avgWin),
        subtitle: AppFormatters.signedUsd(stats.avgLoss),
        valueColor: c.pnlProfit,
        subtitleColor: c.pnlLoss,
      ),
      _MetricTileData(
        label: 'Best / Worst Trade',
        value: AppFormatters.signedUsd(stats.bestTrade),
        subtitle: AppFormatters.signedUsd(stats.worstTrade),
        valueColor: stats.bestTrade != null && stats.bestTrade! > Decimal.zero
            ? c.pnlProfit
            : c.textPrimary,
        subtitleColor:
            stats.worstTrade != null && stats.worstTrade! < Decimal.zero
                ? c.pnlLoss
                : c.textSecondary,
      ),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ตัวชี้วัดหลัก (Key Metrics)', style: text.titleMedium),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 10.0;
                final cols = constraints.maxWidth >= 520 ? 3 : 2;
                final tileWidth =
                    (constraints.maxWidth - (spacing * (cols - 1))) / cols;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final item in items)
                      SizedBox(
                        width: tileWidth,
                        child: _MetricTile(data: item),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTileData {
  const _MetricTileData({
    required this.label,
    required this.value,
    required this.valueColor,
    this.subtitle,
    this.subtitleColor,
  });

  final String label;
  final String value;
  final Color valueColor;
  final String? subtitle;
  final Color? subtitleColor;
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.data});

  final _MetricTileData data;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.bgElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            data.label,
            style: text.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            data.value,
            style: AppTheme.tabular(
              text.titleMedium!.copyWith(
                color: data.valueColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (data.subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              data.subtitle!,
              style: AppTheme.tabular(
                text.bodySmall!.copyWith(
                  color: data.subtitleColor ?? c.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}
