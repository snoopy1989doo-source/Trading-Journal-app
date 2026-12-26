import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';

class WeekdayPerformanceCard extends StatelessWidget {
  const WeekdayPerformanceCard({
    super.key,
    required this.weekdayStats,
  });

  final List<WeekdayStat> weekdayStats;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    Decimal maxAbsPnl = Decimal.zero;
    for (final s in weekdayStats) {
      final absVal = s.netPnl.abs();
      if (absVal > maxAbsPnl) maxAbsPnl = absVal;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ผลงานรายวันในสัปดาห์', style: text.titleMedium),
            const SizedBox(height: 4),
            Text(
              'สรุปกำไรขาดทุนสุทธิและอัตราชนะแยกตามวัน',
              style: text.bodySmall,
            ),
            const SizedBox(height: 14),
            if (weekdayStats.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    'ยังไม่มีข้อมูลการเทรดในช่วงเวลานี้',
                    style: text.bodyMedium?.copyWith(color: c.textSecondary),
                  ),
                ),
              )
            else
              Column(
                children: [
                  for (int i = 0; i < weekdayStats.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _WeekdayRow(
                      stat: weekdayStats[i],
                      maxAbsPnl: maxAbsPnl,
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _WeekdayRow extends StatelessWidget {
  const _WeekdayRow({
    required this.stat,
    required this.maxAbsPnl,
  });

  final WeekdayStat stat;
  final Decimal maxAbsPnl;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    final pnl = stat.netPnl;
    final Color pnlColor = pnl > Decimal.zero
        ? c.pnlProfit
        : (pnl < Decimal.zero ? c.pnlLoss : c.pnlBreakeven);

    final double fraction = maxAbsPnl > Decimal.zero
        ? DecimalUtils.ratio(pnl.abs(), maxAbsPnl).clamp(0.0, 1.0)
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox(
              width: 32,
              child: Text(
                AppFormatters.thaiWeekdayShort(stat.weekday),
                style: text.labelLarge?.copyWith(color: c.textPrimary),
              ),
            ),
            Expanded(
              child: Text(
                '${stat.closedTradesCount} ไม้ • WR ${AppFormatters.percent(stat.winRate)}',
                style: AppTheme.tabular(text.bodySmall!),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              AppFormatters.signedUsd(pnl),
              style: AppTheme.tabular(
                text.bodyMedium!.copyWith(
                  color: pnlColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Container(
            height: 7,
            width: double.infinity,
            color: c.bgElevated,
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: fraction == 0 ? 0 : fraction.clamp(0.03, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  color: pnlColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
