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

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  int? _year;
  int? _month;

  void _ensureInit(LocalDate today) {
    _year ??= today.year;
    _month ??= today.month;
  }

  void _prevMonth() {
    setState(() {
      if (_month == 1) {
        _year = (_year ?? DateTime.now().year) - 1;
        _month = 12;
      } else {
        _month = (_month ?? DateTime.now().month) - 1;
      }
    });
  }

  void _nextMonth() {
    setState(() {
      if (_month == 12) {
        _year = (_year ?? DateTime.now().year) + 1;
        _month = 1;
      } else {
        _month = (_month ?? DateTime.now().month) + 1;
      }
    });
  }

  void _jumpToToday(LocalDate today) {
    setState(() {
      _year = today.year;
      _month = today.month;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dataAsync = ref.watch(journalDataProvider);

    return dataAsync.when(
      loading: () => const AppLoadingSkeleton(itemCount: 3),
      error: (err, _) => AppErrorView(
        message: err.toString(),
        onRetry: () => ref.read(journalDataProvider.notifier).refresh(),
      ),
      data: (data) => _buildContent(context, data),
    );
  }

  Widget _buildContent(BuildContext context, JournalData data) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final loc = ref.watch(displayLocationProvider);
    final accountId = ref.watch(selectedAccountIdProvider);
    final today = PortfolioCalculator.toLocalDate(DateTime.now().toUtc(), loc);
    _ensureInit(today);

    final year = _year!;
    final month = _month!;
    final isCurrentMonth = year == today.year && month == today.month;

    final firstDay = LocalDate(year, month, 1);
    final daysInMonth = DateTime.utc(year, month + 1, 0).day;
    final lastDay = LocalDate(year, month, daysInMonth);

    final monthStats = PortfolioCalculator.calculateDashboard(
      trades: data.trades,
      cashFlows: data.cashFlows,
      tags: data.tags,
      beThresholdUsd: data.profile.beThresholdUsd,
      location: loc,
      accountId: accountId,
      startDate: firstDay,
      endDate: lastDay,
    );

    final leadingBlanks = firstDay.weekday - 1; // Mon=1 .. Sun=7
    final totalCells = leadingBlanks + daysInMonth;
    final weekCount = (totalCells / 7).ceil();

    final weeks = <List<LocalDate?>>[];
    for (int w = 0; w < weekCount; w++) {
      final row = <LocalDate?>[];
      for (int col = 0; col < 7; col++) {
        final dayNum = w * 7 + col - leadingBlanks + 1;
        if (dayNum < 1 || dayNum > daysInMonth) {
          row.add(null);
        } else {
          row.add(LocalDate(year, month, dayNum));
        }
      }
      weeks.add(row);
    }

    final monthPnlColor = monthStats.netProfit > Decimal.zero
        ? c.pnlProfit
        : (monthStats.netProfit < Decimal.zero ? c.pnlLoss : c.pnlBreakeven);

    return RefreshIndicator(
      onRefresh: () => ref.read(journalDataProvider.notifier).refresh(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final showSideWeeklyCol = constraints.maxWidth >= 600;
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Month navigation bar
                Card(
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'เดือนก่อนหน้า',
                          onPressed: _prevMonth,
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        Expanded(
                          child: Center(
                            child: Text(
                              AppFormatters.thaiMonthYear(year, month),
                              style: text.titleLarge,
                            ),
                          ),
                        ),
                        if (!isCurrentMonth)
                          TextButton(
                            onPressed: () => _jumpToToday(today),
                            child: const Text('เดือนนี้'),
                          ),
                        IconButton(
                          tooltip: 'เดือนถัดไป',
                          onPressed: _nextMonth,
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Monthly total header
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Wrap(
                      spacing: 20,
                      runSpacing: 10,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('สรุปรายเดือน', style: text.bodySmall),
                            const SizedBox(height: 2),
                            Text(
                              AppFormatters.signedUsd(monthStats.netProfit),
                              style: AppTheme.tabular(
                                text.headlineMedium!.copyWith(
                                  color: monthPnlColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 16,
                          runSpacing: 8,
                          children: [
                            _HeaderStat(
                              label: 'ไม้ปิด',
                              value: '${monthStats.totalTrades} ไม้',
                            ),
                            _HeaderStat(
                              label: 'W / L / BE',
                              value:
                                  '${monthStats.wins} / ${monthStats.losses} / ${monthStats.breakevens}',
                            ),
                            _HeaderStat(
                              label: 'Win Rate',
                              value: AppFormatters.percent(monthStats.winRate),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Calendar grid card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        // Weekday headers
                        Row(
                          children: [
                            for (int wd = 1; wd <= 7; wd++)
                              Expanded(
                                child: Center(
                                  child: Text(
                                    AppFormatters.thaiWeekdayShort(wd),
                                    style: text.labelMedium?.copyWith(
                                      color: c.textMuted,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            if (showSideWeeklyCol)
                              Expanded(
                                flex: 2,
                                child: Center(
                                  child: Text(
                                    'รวมสัปดาห์',
                                    style: text.labelMedium?.copyWith(
                                      color: c.textMuted,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Week rows
                        for (int w = 0; w < weeks.length; w++) ...[
                          if (w > 0) const SizedBox(height: 6),
                          _buildWeekRow(
                            context,
                            weekIndex: w,
                            days: weeks[w],
                            today: today,
                            calendarDays: monthStats.calendarDays,
                            showSideWeeklyCol: showSideWeeklyCol,
                            onTapDay: (date, stat) => _openDaySheet(
                              context,
                              data: data,
                              accountId: accountId,
                              loc: loc,
                              date: date,
                              stat: stat,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // Legend for partial-close indicator
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Icon(
                      Icons.pie_chart_outline_rounded,
                      size: 14,
                      color: c.textMuted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'มีการแบ่งปิด (ไม้ยังไม่ปิดหมด)',
                      style: text.bodySmall?.copyWith(color: c.textMuted),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildWeekRow(
    BuildContext context, {
    required int weekIndex,
    required List<LocalDate?> days,
    required LocalDate today,
    required Map<LocalDate, CalendarDayStat> calendarDays,
    required bool showSideWeeklyCol,
    required void Function(LocalDate date, CalendarDayStat stat) onTapDay,
  }) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    Decimal weekPnl = Decimal.zero;
    int weekClosed = 0;
    int weekCloseEvents = 0;
    for (final d in days) {
      if (d == null) continue;
      final st = calendarDays[d];
      if (st != null) {
        weekPnl += st.netPnl;
        weekClosed += st.closedTradesCount;
        weekCloseEvents += st.closeEventsCount;
      }
    }
    final hasWeekActivity = weekCloseEvents > 0 || weekClosed > 0;
    final weekColor = !hasWeekActivity
        ? c.textMuted
        : (weekPnl > Decimal.zero
            ? c.pnlProfit
            : (weekPnl < Decimal.zero ? c.pnlLoss : c.pnlBreakeven));

    return Column(
      children: [
        Row(
          children: [
            for (final d in days)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: d == null
                      ? const SizedBox(height: 68)
                      : _DayCell(
                          date: d,
                          isToday: d == today,
                          stat: calendarDays[d],
                          onTap: calendarDays[d] == null
                              ? null
                              : () => onTapDay(d, calendarDays[d]!),
                        ),
                ),
              ),
            if (showSideWeeklyCol)
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Container(
                    height: 68,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: c.bgElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: c.borderSubtle),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          hasWeekActivity
                              ? AppFormatters.signedUsd(weekPnl)
                              : '—',
                          style: AppTheme.tabular(
                            text.bodySmall!.copyWith(
                              color: weekColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hasWeekActivity ? '$weekClosed ไม้' : 'W${weekIndex + 1}',
                          style: AppTheme.tabular(
                            text.bodySmall!.copyWith(
                              fontSize: 11,
                              color: c.textMuted,
                            ),
                          ),
                          maxLines: 1,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (!showSideWeeklyCol && hasWeekActivity) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: c.bgElevated.withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Text(
                  'รวมสัปดาห์ที่ ${weekIndex + 1}',
                  style: text.bodySmall?.copyWith(fontSize: 11),
                ),
                const Spacer(),
                Text(
                  '$weekClosed ไม้',
                  style: AppTheme.tabular(
                    text.bodySmall!.copyWith(
                      fontSize: 11,
                      color: c.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  AppFormatters.signedUsd(weekPnl),
                  style: AppTheme.tabular(
                    text.bodySmall!.copyWith(
                      color: weekColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  void _openDaySheet(
    BuildContext context, {
    required JournalData data,
    required String? accountId,
    required tz.Location loc,
    required LocalDate date,
    required CalendarDayStat stat,
  }) {
    final accountMap = {for (final a in data.accounts) a.id: a.name};
    final items = <_DayActivityItem>[];

    for (final t in data.trades) {
      if (t.isDeleted) continue;
      if (accountId != null && t.accountId != accountId) continue;

      final closesOnDay = t.activeCloses
          .where((cl) => PortfolioCalculator.toLocalDate(cl.closedAt, loc) == date)
          .toList();
      if (closesOnDay.isEmpty) continue;

      final isFinalCloseOnDay = t.isClosed &&
          t.closeTime != null &&
          PortfolioCalculator.toLocalDate(t.closeTime!, loc) == date;

      final dayPnl = closesOnDay.fold(Decimal.zero, (s, cl) => s + cl.netPnl);
      final dayLot =
          closesOnDay.fold(Decimal.zero, (s, cl) => s + cl.lotClosed);

      items.add(
        _DayActivityItem(
          trade: t,
          accountName: accountMap[t.accountId] ?? '',
          isFinalCloseOnDay: isFinalCloseOnDay,
          dayNetPnl: dayPnl,
          dayLotClosed: dayLot,
          latestCloseAt: closesOnDay.last.closedAt,
          outcome: isFinalCloseOnDay
              ? TradeCalculator.outcome(
                  t,
                  beThresholdUsd: data.profile.beThresholdUsd,
                )
              : null,
        ),
      );
    }

    items.sort((a, b) => b.latestCloseAt.compareTo(a.latestCloseAt));

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.colors.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => _DayDetailSheet(
        date: date,
        stat: stat,
        items: items,
        loc: loc,
        showAccountName: accountId == null,
      ),
    );
  }
}

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: text.bodySmall),
        Text(
          value,
          style: AppTheme.tabular(
            text.titleMedium!.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.isToday,
    required this.stat,
    required this.onTap,
  });

  final LocalDate date;
  final bool isToday;
  final CalendarDayStat? stat;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    Color bg = c.bgElevated.withValues(alpha: 0.35);
    Color fg = c.textSecondary;
    if (stat != null) {
      if (stat!.netPnl > Decimal.zero) {
        bg = c.pnlProfitBg;
        fg = c.pnlProfit;
      } else if (stat!.netPnl < Decimal.zero) {
        bg = c.pnlLossBg;
        fg = c.pnlLoss;
      } else {
        bg = c.pnlBreakevenBg;
        fg = c.pnlBreakeven;
      }
    }

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isToday ? c.brandPrimary : c.borderSubtle.withValues(alpha: 0.5),
              width: isToday ? 1.5 : 0.8,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${date.day}',
                    style: AppTheme.tabular(
                      text.bodySmall!.copyWith(
                        fontSize: 11,
                        fontWeight:
                            isToday ? FontWeight.w700 : FontWeight.w500,
                        color: isToday ? c.brandPrimary : c.textSecondary,
                        height: 1.1,
                      ),
                    ),
                  ),
                  if (stat != null && stat!.hasPartialOnly)
                    Icon(
                      Icons.pie_chart_outline_rounded,
                      size: 11,
                      color: fg,
                    ),
                ],
              ),
              const Spacer(),
              if (stat != null) ...[
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    AppFormatters.compactPnl(stat!.netPnl),
                    style: AppTheme.tabular(
                      text.labelMedium!.copyWith(
                        fontSize: 11,
                        color: fg,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  stat!.closedTradesCount > 0
                      ? '${stat!.closedTradesCount} ไม้'
                      : 'บางส่วน',
                  style: AppTheme.tabular(
                    text.bodySmall!.copyWith(
                      fontSize: 9,
                      color: c.textSecondary,
                      height: 1.1,
                    ),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DayActivityItem {
  const _DayActivityItem({
    required this.trade,
    required this.accountName,
    required this.isFinalCloseOnDay,
    required this.dayNetPnl,
    required this.dayLotClosed,
    required this.latestCloseAt,
    required this.outcome,
  });

  final TradeRecord trade;
  final String accountName;
  final bool isFinalCloseOnDay;
  final Decimal dayNetPnl;
  final Decimal dayLotClosed;
  final DateTime latestCloseAt;
  final TradeOutcome? outcome;
}

class _DayDetailSheet extends StatelessWidget {
  const _DayDetailSheet({
    required this.date,
    required this.stat,
    required this.items,
    required this.loc,
    required this.showAccountName,
  });

  final LocalDate date;
  final CalendarDayStat stat;
  final List<_DayActivityItem> items;
  final tz.Location loc;
  final bool showAccountName;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final pnlColor = stat.netPnl > Decimal.zero
        ? c.pnlProfit
        : (stat.netPnl < Decimal.zero ? c.pnlLoss : c.pnlBreakeven);

    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.35,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: c.borderSubtle,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppFormatters.thaiDate(date),
                          style: text.titleLarge,
                        ),
                        Text(
                          '${stat.closedTradesCount} ไม้ปิด • ${stat.closeEventsCount} ครั้งปิด • WR ${AppFormatters.percent(stat.winRate)}',
                          style: AppTheme.tabular(text.bodySmall!),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    AppFormatters.signedUsd(stat.netPnl),
                    style: AppTheme.tabular(
                      text.titleLarge!.copyWith(
                        color: pnlColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        'ไม่มีรายการปิดไม้ในวันนี้',
                        style: text.bodyMedium?.copyWith(color: c.textSecondary),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.all(16),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final itemColor = item.dayNetPnl > Decimal.zero
                            ? c.pnlProfit
                            : (item.dayNetPnl < Decimal.zero
                                ? c.pnlLoss
                                : c.pnlBreakeven);
                        final isBuy = item.trade.direction == TradeDirection.buy;

                        String badgeText;
                        Color badgeColor;
                        Color badgeBg;
                        if (!item.isFinalCloseOnDay) {
                          badgeText = 'แบ่งปิด';
                          badgeColor = c.infoAccent;
                          badgeBg = c.bgElevated;
                        } else {
                          switch (item.outcome) {
                            case TradeOutcome.win:
                              badgeText = 'WIN';
                              badgeColor = c.pnlProfit;
                              badgeBg = c.pnlProfitBg;
                            case TradeOutcome.loss:
                              badgeText = 'LOSS';
                              badgeColor = c.pnlLoss;
                              badgeBg = c.pnlLossBg;
                            case TradeOutcome.breakeven:
                            case null:
                              badgeText = 'BE';
                              badgeColor = c.pnlBreakeven;
                              badgeBg = c.pnlBreakevenBg;
                          }
                        }

                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: c.bgElevated,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: c.borderSubtle),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          item.trade.assetSymbol,
                                          style: text.titleMedium,
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: c.bgSurface,
                                            borderRadius:
                                                BorderRadius.circular(4),
                                            border: Border.all(
                                              color: c.borderSubtle,
                                            ),
                                          ),
                                          child: Text(
                                            isBuy ? 'BUY' : 'SELL',
                                            style: text.labelMedium?.copyWith(
                                              fontSize: 11,
                                              color: c.textPrimary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: badgeBg,
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            badgeText,
                                            style: text.labelMedium?.copyWith(
                                              fontSize: 11,
                                              color: badgeColor,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Lot ปิด ${item.dayLotClosed} • ${AppFormatters.thaiDateTime(item.latestCloseAt, loc)}${showAccountName && item.accountName.isNotEmpty ? ' • ${item.accountName}' : ''}',
                                      style: AppTheme.tabular(text.bodySmall!),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                AppFormatters.signedUsd(item.dayNetPnl),
                                style: AppTheme.tabular(
                                  text.titleMedium!.copyWith(
                                    color: itemColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
