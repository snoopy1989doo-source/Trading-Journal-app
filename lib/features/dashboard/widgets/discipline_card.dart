import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';

class DisciplineCard extends StatelessWidget {
  const DisciplineCard({
    super.key,
    required this.summary,
    required this.isAllAccounts,
  });

  final StopTradingDisciplineSummary summary;
  final bool isAllAccounts;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('วินัยการหยุดเทรด (Stop-Trading)',
                      style: text.titleMedium),
                ),
                if (isAllAccounts)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: c.bgElevated,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: c.borderSubtle),
                    ),
                    child: Text(
                      'รวมทุกบัญชี',
                      style: text.bodySmall?.copyWith(fontSize: 11),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _StatPill(
                    label: 'จำนวนครั้งที่ HIT',
                    value: '${summary.hitEventsCount} ครั้ง',
                    valueColor: summary.hitEventsCount > 0
                        ? c.statusHit
                        : c.textPrimary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatPill(
                    label: 'ไม้ที่ฝ่าฝืนกฎ',
                    value: '${summary.breachTradesCount} ไม้',
                    valueColor: summary.breachTradesCount > 0
                        ? c.statusWarn
                        : c.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _DisciplineCompareTile(
                    title: 'ไม้ฝ่าฝืน (Breach)',
                    count: summary.breachTradesCount,
                    netPnl: summary.breachNetPnl,
                    winRate: summary.breachWinRate,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _DisciplineCompareTile(
                    title: 'ไม้ปกติ (Normal)',
                    count: summary.normalTradesCount,
                    netPnl: summary.normalNetPnl,
                    winRate: summary.normalWinRate,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.bgElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: text.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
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

class _DisciplineCompareTile extends StatelessWidget {
  const _DisciplineCompareTile({
    required this.title,
    required this.count,
    required this.netPnl,
    required this.winRate,
  });

  final String title;
  final int count;
  final Decimal netPnl;
  final double? winRate;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final pnlColor = netPnl > Decimal.zero
        ? c.pnlProfit
        : (netPnl < Decimal.zero ? c.pnlLoss : c.pnlBreakeven);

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
            title,
            style: text.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            AppFormatters.signedUsd(netPnl),
            style: AppTheme.tabular(
              text.titleMedium!.copyWith(
                color: pnlColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            '$count ไม้ • WR ${AppFormatters.percent(winRate)}',
            style: AppTheme.tabular(text.bodySmall!),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
