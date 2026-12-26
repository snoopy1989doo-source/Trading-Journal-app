import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';

class MiniCalendarCard extends StatelessWidget {
  const MiniCalendarCard({
    super.key,
    required this.year,
    required this.month,
    required this.today,
    required this.calendarDays,
    required this.monthNetPnl,
    required this.monthClosedTrades,
  });

  final int year;
  final int month;
  final LocalDate today;
  final Map<LocalDate, CalendarDayStat> calendarDays;
  final Decimal monthNetPnl;
  final int monthClosedTrades;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    final firstDay = LocalDate(year, month, 1);
    final daysInMonth = DateTime.utc(year, month + 1, 0).day;
    final leadingBlanks = firstDay.weekday - 1; // Mon=1 -> 0 blanks
    final totalCells = leadingBlanks + daysInMonth;
    final rowCount = (totalCells / 7).ceil();

    final pnlColor = monthNetPnl > Decimal.zero
        ? c.pnlProfit
        : (monthNetPnl < Decimal.zero ? c.pnlLoss : c.pnlBreakeven);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ปฏิทิน P&L (${AppFormatters.thaiMonthYear(year, month)})',
                        style: text.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            AppFormatters.signedUsd(monthNetPnl),
                            style: AppTheme.tabular(
                              text.bodyMedium!.copyWith(
                                color: pnlColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '$monthClosedTrades ไม้ปิด',
                            style: text.bodySmall,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => context.go('/calendar'),
                  icon: const Icon(Icons.calendar_month_rounded, size: 18),
                  label: const Text('ดูเต็ม'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (int wd = 1; wd <= 7; wd++)
                  Expanded(
                    child: Center(
                      child: Text(
                        AppFormatters.thaiWeekdayShort(wd),
                        style: text.bodySmall?.copyWith(
                          fontSize: 11,
                          color: c.textMuted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            for (int r = 0; r < rowCount; r++) ...[
              if (r > 0) const SizedBox(height: 4),
              Row(
                children: [
                  for (int col = 0; col < 7; col++)
                    Expanded(
                      child: _buildCell(
                        context,
                        c,
                        text,
                        cellIndex: r * 7 + col,
                        leadingBlanks: leadingBlanks,
                        daysInMonth: daysInMonth,
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCell(
    BuildContext context,
    AppSemanticColors c,
    TextTheme text, {
    required int cellIndex,
    required int leadingBlanks,
    required int daysInMonth,
  }) {
    final dayNum = cellIndex - leadingBlanks + 1;
    if (dayNum < 1 || dayNum > daysInMonth) {
      return const SizedBox(height: 36);
    }

    final d = LocalDate(year, month, dayNum);
    final stat = calendarDays[d];
    final isToday = d == today;

    Color bg = c.bgElevated.withValues(alpha: 0.5);
    Color fg = c.textMuted;
    if (stat != null) {
      if (stat.netPnl > Decimal.zero) {
        bg = c.pnlProfitBg;
        fg = c.pnlProfit;
      } else if (stat.netPnl < Decimal.zero) {
        bg = c.pnlLossBg;
        fg = c.pnlLoss;
      } else {
        bg = c.pnlBreakevenBg;
        fg = c.pnlBreakeven;
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: InkWell(
        onTap: () => context.go('/calendar'),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 36,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isToday ? c.brandPrimary : Colors.transparent,
              width: isToday ? 1.2 : 0,
            ),
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '$dayNum',
                style: AppTheme.tabular(
                  text.bodySmall!.copyWith(
                    fontSize: 11,
                    color: stat != null ? fg : c.textSecondary,
                    fontWeight: stat != null || isToday
                        ? FontWeight.w600
                        : FontWeight.w400,
                    height: 1.1,
                  ),
                ),
              ),
              if (stat != null)
                Text(
                  AppFormatters.compactPnl(stat.netPnl),
                  style: AppTheme.tabular(
                    text.bodySmall!.copyWith(
                      fontSize: 9,
                      color: fg,
                      fontWeight: FontWeight.w600,
                      height: 1.1,
                    ),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
