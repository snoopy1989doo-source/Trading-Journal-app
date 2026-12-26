import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';

class MistakeCostCard extends StatelessWidget {
  const MistakeCostCard({
    super.key,
    required this.summary,
  });

  final MistakeSummary summary;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    final activeTags = summary.byTag.where((t) => t.tradeCount > 0).toList()
      ..sort((a, b) => a.netPnl.compareTo(b.netPnl));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ต้นทุนความผิดพลาด (Mistake Cost)', style: text.titleMedium),
            const SizedBox(height: 4),
            Text(
              'เปรียบเทียบไม้ที่มีแท็กผิดพลาดกับไม้ที่ทำตามแผน',
              style: text.bodySmall,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _CompareTile(
                    title: 'ไม้ผิดพลาด',
                    tradesCount: summary.totalMistakeTrades,
                    netPnl: summary.totalMistakeNetPnl,
                    winRate: summary.mistakeWinRate,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _CompareTile(
                    title: 'ไม้ปกติ (Clean)',
                    tradesCount: summary.cleanTrades,
                    netPnl: summary.cleanNetPnl,
                    winRate: summary.cleanWinRate,
                  ),
                ),
              ],
            ),
            if (activeTags.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Divider(),
              const SizedBox(height: 12),
              Text(
                'แยกตามแท็กความผิดพลาด',
                style: text.labelLarge?.copyWith(color: c.textSecondary),
              ),
              const SizedBox(height: 10),
              for (int i = 0; i < activeTags.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                _MistakeTagRow(stat: activeTags[i]),
              ],
            ] else ...[
              const SizedBox(height: 12),
              Text(
                'ยังไม่มีไม้ที่ติดแท็กความผิดพลาดในช่วงเวลานี้',
                style: text.bodySmall?.copyWith(color: c.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CompareTile extends StatelessWidget {
  const _CompareTile({
    required this.title,
    required this.tradesCount,
    required this.netPnl,
    required this.winRate,
  });

  final String title;
  final int tradesCount;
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
            '$tradesCount ไม้ • WR ${AppFormatters.percent(winRate)}',
            style: AppTheme.tabular(text.bodySmall!),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _MistakeTagRow extends StatelessWidget {
  const _MistakeTagRow({required this.stat});

  final MistakeTagStat stat;

  Color _parseTagColor(String hex, Color fallback) {
    final clean = hex.replaceFirst('#', '');
    if (clean.length == 6) {
      final parsed = int.tryParse('FF$clean', radix: 16);
      if (parsed != null) return Color(parsed);
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final pnlColor = stat.netPnl > Decimal.zero
        ? c.pnlProfit
        : (stat.netPnl < Decimal.zero ? c.pnlLoss : c.pnlBreakeven);

    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: _parseTagColor(stat.tag.color, c.statusWarn),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                stat.tag.name,
                style: text.bodyMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                '${stat.tradeCount} ไม้ • WR ${AppFormatters.percent(stat.winRate)}',
                style: AppTheme.tabular(text.bodySmall!),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          AppFormatters.signedUsd(stat.netPnl),
          style: AppTheme.tabular(
            text.bodyMedium!.copyWith(
              color: pnlColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
