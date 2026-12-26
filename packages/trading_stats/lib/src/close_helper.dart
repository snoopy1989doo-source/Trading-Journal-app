import 'package:decimal/decimal.dart';

import 'decimal_utils.dart';
import 'models.dart';

class TargetChipPrefill {
  const TargetChipPrefill({
    required this.level,
    required this.lotClosed,
    required this.closePrice,
    required this.label,
  });

  final int level;
  final Decimal lotClosed;
  final Decimal closePrice;
  final TradeCloseLabel label;
}

/// Spec §14.8: Helper logic for Partial/Full Close form (TP chips, half-close shortcut, move SL to BE option).
class CloseHelper {
  const CloseHelper._();

  static TradeCloseLabel labelForTargetLevel(int level) {
    switch (level) {
      case 1:
        return TradeCloseLabel.tp1;
      case 2:
        return TradeCloseLabel.tp2;
      case 3:
        return TradeCloseLabel.tp3;
      default:
        return TradeCloseLabel.other;
    }
  }

  /// Spec §14.7 & §14.8: Target n is "reached" when trade_closes has a row with label == tpn.
  static bool isTargetReached(TradeRecord trade, int level) {
    final targetLabel = labelForTargetLevel(level);
    return trade.activeCloses.any((c) => c.label == targetLabel);
  }

  /// Returns unreached TP target chips with prefill values (Spec §14.8).
  static List<TargetChipPrefill> availableTargetChips(TradeRecord trade) {
    final rem = trade.lotRemaining;
    if (rem <= Decimal.zero) return const [];

    final chips = <TargetChipPrefill>[];
    for (final t in trade.activeTargets) {
      if (isTargetReached(trade, t.level)) continue;
      chips.add(
        TargetChipPrefill(
          level: t.level,
          lotClosed: DecimalUtils.min(t.lotPlanned, rem),
          closePrice: t.price,
          label: labelForTargetLevel(t.level),
        ),
      );
    }
    return chips;
  }

  /// Spec §14.8: Half-close shortcut = floor(lot_remaining / 2, 0.01), null if lot_remaining < 0.02.
  static Decimal? halfCloseLot(Decimal lotRemaining) {
    if (lotRemaining < DecimalUtils.minHalfCloseLot) return null;
    final half = DecimalUtils.divideDecimal(lotRemaining, Decimal.fromInt(2), scale: 4);
    final floored = DecimalUtils.floorToLotStep(half);
    return floored < DecimalUtils.lotStep ? DecimalUtils.lotStep : floored;
  }

  /// Spec §14.8: Show "Move remaining SL to BE" checkbox ONLY when:
  /// 1. lotRemainingAfterClose > 0
  /// 2. Current SL is NOT already at or better than entry_price.
  static bool shouldShowMoveSlToBeOption({
    required TradeRecord trade,
    required Decimal lotToClose,
  }) {
    final remainingAfter = trade.lotRemaining - lotToClose;
    if (remainingAfter <= Decimal.zero) return false;

    final sl = trade.currentSl;
    if (sl == null) return true;

    if (trade.direction == TradeDirection.buy) {
      return sl < trade.entryPrice;
    } else {
      return sl > trade.entryPrice;
    }
  }
}
