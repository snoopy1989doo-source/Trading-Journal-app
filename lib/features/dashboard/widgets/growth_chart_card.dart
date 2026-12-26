import 'dart:math' as math;

import 'package:decimal/decimal.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';

enum GrowthChartMode { balance, cumulativeProfit, growthPct }

class GrowthChartCard extends StatefulWidget {
  const GrowthChartCard({
    super.key,
    required this.points,
  });

  final List<EquityPoint> points;

  @override
  State<GrowthChartCard> createState() => _GrowthChartCardState();
}

class _GrowthChartCardState extends State<GrowthChartCard> {
  GrowthChartMode _mode = GrowthChartMode.balance;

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
                  child: Text('กราฟการเติบโต', style: text.titleMedium),
                ),
                if (_mode == GrowthChartMode.balance &&
                    widget.points.any((p) => p.netCashFlow != Decimal.zero))
                  _CashFlowLegend(colors: c, text: text),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _ModeChip(
                  label: 'Balance',
                  selected: _mode == GrowthChartMode.balance,
                  onTap: () => setState(() => _mode = GrowthChartMode.balance),
                ),
                _ModeChip(
                  label: 'กำไรสะสมสุทธิ',
                  selected: _mode == GrowthChartMode.cumulativeProfit,
                  onTap: () => setState(
                    () => _mode = GrowthChartMode.cumulativeProfit,
                  ),
                ),
                _ModeChip(
                  label: 'Growth %',
                  selected: _mode == GrowthChartMode.growthPct,
                  onTap: () => setState(() => _mode = GrowthChartMode.growthPct),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 210,
              child: widget.points.isEmpty
                  ? _EmptyChart(colors: c, text: text)
                  : _buildChart(context, c, text),
            ),
          ],
        ),
      ),
    );
  }

  double _spotY(EquityPoint p) {
    switch (_mode) {
      case GrowthChartMode.balance:
        // Last-moment conversion to double strictly for fl_chart coordinates.
        return p.balance.toDouble();
      case GrowthChartMode.cumulativeProfit:
        return p.cumulativeNetProfit.toDouble();
      case GrowthChartMode.growthPct:
        return p.growthPct;
    }
  }

  String _formatTooltipValue(EquityPoint p) {
    switch (_mode) {
      case GrowthChartMode.balance:
        return AppFormatters.usd(p.balance);
      case GrowthChartMode.cumulativeProfit:
        return AppFormatters.signedUsd(p.cumulativeNetProfit);
      case GrowthChartMode.growthPct:
        return AppFormatters.percent(p.growthPct, signed: true);
    }
  }

  String _formatAxisY(double value) {
    if (_mode == GrowthChartMode.growthPct) {
      return '${value.toStringAsFixed(0)}%';
    }
    final absVal = value.abs();
    final sign = value < 0 ? '-' : '';
    if (absVal >= 1000000) {
      return '$sign\$${(absVal / 1000000).toStringAsFixed(1)}M';
    }
    if (absVal >= 1000) {
      return '$sign\$${(absVal / 1000).toStringAsFixed(1)}k';
    }
    return '$sign\$${absVal.toStringAsFixed(0)}';
  }

  Widget _buildChart(
    BuildContext context,
    AppSemanticColors c,
    TextTheme text,
  ) {
    final pts = widget.points;
    final spots = <FlSpot>[
      for (int i = 0; i < pts.length; i++) FlSpot(i.toDouble(), _spotY(pts[i])),
    ];

    double minY = spots.first.y;
    double maxY = spots.first.y;
    for (final s in spots) {
      if (s.y < minY) minY = s.y;
      if (s.y > maxY) maxY = s.y;
    }

    if (_mode != GrowthChartMode.balance) {
      minY = math.min(minY, 0.0);
      maxY = math.max(maxY, 0.0);
    }

    final span = maxY - minY;
    final pad = span == 0 ? (maxY == 0 ? 10.0 : maxY.abs() * 0.15) : span * 0.12;
    final chartMinY = minY - pad;
    final chartMaxY = maxY + pad;

    final isSingle = pts.length == 1;
    final chartMinX = isSingle ? -1.0 : 0.0;
    final chartMaxX = isSingle ? 1.0 : (pts.length - 1).toDouble();

    final last = pts.last;
    final Color lineColor;
    switch (_mode) {
      case GrowthChartMode.balance:
        lineColor = c.brandPrimary;
      case GrowthChartMode.cumulativeProfit:
        lineColor = last.cumulativeNetProfit > Decimal.zero
            ? c.pnlProfit
            : (last.cumulativeNetProfit < Decimal.zero
                ? c.pnlLoss
                : c.pnlBreakeven);
      case GrowthChartMode.growthPct:
        lineColor = last.growthPct > 0
            ? c.pnlProfit
            : (last.growthPct < 0 ? c.pnlLoss : c.pnlBreakeven);
    }

    final xStep = math.max(1, (pts.length / 4).ceil());

    return LineChart(
      LineChartData(
        minX: chartMinX,
        maxX: chartMaxX,
        minY: chartMinY,
        maxY: chartMaxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: (chartMaxY - chartMinY) / 4,
          getDrawingHorizontalLine: (_) => FlLine(
            color: c.borderSubtle,
            strokeWidth: 1,
            dashArray: const [4, 4],
          ),
        ),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            if (_mode != GrowthChartMode.balance)
              HorizontalLine(
                y: 0,
                color: c.textMuted.withValues(alpha: 0.6),
                strokeWidth: 1,
              ),
          ],
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 54,
              interval: (chartMaxY - chartMinY) / 4,
              getTitlesWidget: (value, meta) {
                if (value == meta.min || value == meta.max) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    _formatAxisY(value),
                    style: AppTheme.tabular(
                      text.bodySmall!.copyWith(fontSize: 11, color: c.textMuted),
                    ),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: xStep.toDouble(),
              getTitlesWidget: (value, meta) {
                final idx = value.round();
                if (idx < 0 || idx >= pts.length) {
                  return const SizedBox.shrink();
                }
                if (isSingle && value != 0) return const SizedBox.shrink();
                final d = pts[idx].date;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '${d.day}/${d.month}',
                    style: AppTheme.tabular(
                      text.bodySmall!.copyWith(fontSize: 11, color: c.textMuted),
                    ),
                    maxLines: 1,
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          handleBuiltInTouches: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => c.bgElevated,
            tooltipBorder: BorderSide(color: c.borderSubtle),
            tooltipRoundedRadius: 8,
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final idx = spot.x.round().clamp(0, pts.length - 1);
                final p = pts[idx];
                final cfLine = _mode == GrowthChartMode.balance &&
                        p.netCashFlow != Decimal.zero
                    ? '\nกระแสเงิน: ${AppFormatters.signedUsd(p.netCashFlow)}'
                    : '';
                return LineTooltipItem(
                  '${AppFormatters.thaiDate(p.date)}\n${_formatTooltipValue(p)}$cfLine',
                  AppTheme.tabular(
                    text.bodySmall!.copyWith(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              }).toList();
            },
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: pts.length > 2,
            curveSmoothness: 0.2,
            color: lineColor,
            barWidth: 2.5,
            isStrokeCapRound: true,
            belowBarData: BarAreaData(
              show: !isSingle,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  lineColor.withValues(alpha: 0.22),
                  lineColor.withValues(alpha: 0.0),
                ],
              ),
            ),
            dotData: FlDotData(
              show: true,
              checkToShowDot: (spot, barData) {
                if (isSingle) return true;
                if (_mode == GrowthChartMode.balance) {
                  final idx = spot.x.round();
                  if (idx >= 0 && idx < pts.length) {
                    return pts[idx].netCashFlow != Decimal.zero;
                  }
                }
                return false;
              },
              getDotPainter: (spot, percent, barData, index) {
                if (_mode == GrowthChartMode.balance &&
                    index >= 0 &&
                    index < pts.length &&
                    pts[index].netCashFlow != Decimal.zero) {
                  final isDeposit = pts[index].netCashFlow > Decimal.zero;
                  return FlDotCirclePainter(
                    radius: 4.5,
                    color: isDeposit ? c.infoAccent : c.statusWarn,
                    strokeWidth: 1.5,
                    strokeColor: c.bgSurface,
                  );
                }
                return FlDotCirclePainter(
                  radius: 4,
                  color: lineColor,
                  strokeWidth: 1.5,
                  strokeColor: c.bgSurface,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? c.brandSubtle : c.bgElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? c.brandPrimary : c.borderSubtle,
          ),
        ),
        child: Text(
          label,
          style: text.labelMedium?.copyWith(
            color: selected ? c.brandPrimary : c.textSecondary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _CashFlowLegend extends StatelessWidget {
  const _CashFlowLegend({required this.colors, required this.text});

  final AppSemanticColors colors;
  final TextTheme text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: colors.infoAccent,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text('ฝาก', style: text.bodySmall?.copyWith(fontSize: 11)),
        const SizedBox(width: 8),
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: colors.statusWarn,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text('ถอน', style: text.bodySmall?.copyWith(fontSize: 11)),
      ],
    );
  }
}

class _EmptyChart extends StatelessWidget {
  const _EmptyChart({required this.colors, required this.text});

  final AppSemanticColors colors;
  final TextTheme text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.show_chart_rounded, size: 32, color: colors.textMuted),
          const SizedBox(height: 8),
          Text(
            'ยังไม่มีข้อมูลในช่วงเวลานี้',
            style: text.bodyMedium?.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}
