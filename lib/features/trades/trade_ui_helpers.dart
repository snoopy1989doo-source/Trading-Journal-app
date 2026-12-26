import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../core/theme/app_colors.dart';

String closeLabelThai(TradeCloseLabel label) => switch (label) {
      TradeCloseLabel.tp1 => 'TP1',
      TradeCloseLabel.tp2 => 'TP2',
      TradeCloseLabel.tp3 => 'TP3',
      TradeCloseLabel.manual => 'ปิดเอง',
      TradeCloseLabel.sl => 'SL',
      TradeCloseLabel.breakeven => 'BE',
      TradeCloseLabel.other => 'อื่นๆ',
    };

String formatPrice(Decimal? price, {int decimals = 2}) {
  if (price == null) return '—';
  return price.toStringAsFixed(decimals);
}

String formatLot(Decimal lot) {
  final fixed = lot.toStringAsFixed(2);
  return fixed;
}

Color parseHexColor(String hex, Color fallback) {
  final cleaned = hex.replaceFirst('#', '').trim();
  if (cleaned.length == 6) {
    final v = int.tryParse('FF$cleaned', radix: 16);
    if (v != null) return Color(v);
  } else if (cleaned.length == 8) {
    final v = int.tryParse(cleaned, radix: 16);
    if (v != null) return Color(v);
  }
  return fallback;
}

Color pnlColor(Decimal value, AppSemanticColors c) {
  if (value > Decimal.zero) return c.pnlProfit;
  if (value < Decimal.zero) return c.pnlLoss;
  return c.pnlBreakeven;
}

class DirectionBadge extends StatelessWidget {
  const DirectionBadge({super.key, required this.direction});

  final TradeDirection direction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final isBuy = direction == TradeDirection.buy;
    final accent = isBuy ? c.infoAccent : c.brandPrimary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accent.withAlpha(36),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: accent.withAlpha(115)),
      ),
      child: Text(
        isBuy ? 'BUY' : 'SELL',
        style: text.labelMedium?.copyWith(
          color: accent,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class BreachBadge extends StatelessWidget {
  const BreachBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.pnlLossBg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.statusHit),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.gpp_bad_rounded, size: 13, color: c.statusHit),
          const SizedBox(width: 4),
          Text(
            'ฝ่าฝืนกฎ',
            style: text.labelMedium?.copyWith(
              color: c.statusHit,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class TagChipBadge extends StatelessWidget {
  const TagChipBadge({super.key, required this.tag});

  final TagRecord tag;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final dotColor = parseHexColor(tag.color, c.textSecondary);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.bgElevated,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              tag.name,
              style: text.labelMedium?.copyWith(color: c.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
