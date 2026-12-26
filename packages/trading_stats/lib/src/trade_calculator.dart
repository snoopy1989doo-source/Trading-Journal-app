import 'package:decimal/decimal.dart';

import 'decimal_utils.dart';
import 'models.dart';

class TargetValidationResult {
  const TargetValidationResult({
    required this.isValid,
    this.error,
    this.warning,
    required this.unplannedLot,
  });

  final bool isValid;
  final String? error;
  final String? warning;
  final Decimal unplannedLot;
}

class TradeCalculator {
  const TradeCalculator._();

  /// Spec §6.1: Outcome of a CLOSED trade.
  /// Returns null if the trade is not yet fully closed (Spec §14.4).
  static TradeOutcome? outcome(
    TradeRecord trade, {
    required Decimal beThresholdUsd,
  }) {
    if (!trade.isClosed) return null;
    if (trade.beMarked || trade.netPnl.abs() <= beThresholdUsd) {
      return TradeOutcome.breakeven;
    }
    return trade.netPnl > Decimal.zero ? TradeOutcome.win : TradeOutcome.loss;
  }

  /// Spec §6.5: risk_usd = |entry_price - sl_initial| * lot * contract_size.
  /// Always uses sl_initial and full lot.
  static Decimal? riskUsd(TradeRecord trade) {
    final sl = trade.slInitial;
    if (sl == null) return null;
    return (trade.entryPrice - sl).abs() * trade.lot * trade.contractSize;
  }

  /// Spec §6.5 & §14.4: R = net_pnl / risk_usd (null if risk_usd is null or 0, or trade open).
  static double? rMultiple(TradeRecord trade) {
    if (!trade.isClosed) return null;
    final risk = riskUsd(trade);
    if (risk == null || risk == Decimal.zero) return null;
    return DecimalUtils.ratio(trade.netPnl, risk);
  }

  /// Spec §6.5 & §14.7: Planned R:R.
  /// If trade_targets exist, uses weighted Planned R:R:
  ///   sum(lot_planned * |price - entry_price|) / (lot * |entry_price - sl_initial|)
  /// Otherwise falls back to single tp_initial:
  ///   |tp_initial - entry_price| / |entry_price - sl_initial|
  static double? plannedRR(TradeRecord trade) {
    final sl = trade.slInitial;
    if (sl == null) return null;
    final slDist = (trade.entryPrice - sl).abs();
    if (slDist == Decimal.zero) return null;

    final targets = trade.activeTargets;
    if (targets.isNotEmpty) {
      final numerator = targets.fold(
        Decimal.zero,
        (sum, t) => sum + (t.lotPlanned * (t.price - trade.entryPrice).abs()),
      );
      final denominator = trade.lot * slDist;
      if (denominator == Decimal.zero) return null;
      return DecimalUtils.ratio(numerator, denominator);
    }

    final tp = trade.tpInitial;
    if (tp == null) return null;
    final tpDist = (tp - trade.entryPrice).abs();
    return DecimalUtils.ratio(tpDist, slDist);
  }

  /// Spec §6.5: Risk % = risk_usd / balanceAtOpenTime * 100.
  static double? riskPct(TradeRecord trade, {required Decimal balanceAtOpenTime}) {
    final risk = riskUsd(trade);
    if (risk == null || balanceAtOpenTime <= Decimal.zero) return null;
    return DecimalUtils.ratio(risk * DecimalUtils.hundred, balanceAtOpenTime);
  }

  /// Spec §6.6: expected_gross = (close_price - entry_price) * lot_closed * contract_size * (+1 buy, -1 sell)
  static Decimal expectedGross({
    required TradeDirection direction,
    required Decimal entryPrice,
    required Decimal closePrice,
    required Decimal lotClosed,
    required Decimal contractSize,
  }) {
    final sign = direction == TradeDirection.buy ? Decimal.one : -Decimal.one;
    return (closePrice - entryPrice) * lotClosed * contractSize * sign;
  }

  /// Spec §6.6: Warns (does not block) if |profit - expected_gross| > 1.00 USD.
  static bool hasProfitMismatchWarning({
    required TradeDirection direction,
    required Decimal entryPrice,
    required Decimal closePrice,
    required Decimal lotClosed,
    required Decimal contractSize,
    required Decimal actualProfit,
  }) {
    final expected = expectedGross(
      direction: direction,
      entryPrice: entryPrice,
      closePrice: closePrice,
      lotClosed: lotClosed,
      contractSize: contractSize,
    );
    return (actualProfit - expected).abs() > Decimal.one;
  }

  /// Spec §14.7: Validate planned targets (TP1..TP3).
  static TargetValidationResult validateTargets({
    required TradeDirection direction,
    required Decimal entryPrice,
    required Decimal totalLot,
    required List<TradeTargetRecord> targets,
  }) {
    final sorted = [...targets]..sort((a, b) => a.level.compareTo(b.level));
    Decimal plannedSum = Decimal.zero;
    String? warning;
    Decimal? prevDist;

    for (final t in sorted) {
      if (t.lotPlanned <= Decimal.zero) {
        return TargetValidationResult(
          isValid: false,
          error: 'Lot ของ TP${t.level} ต้องมากกว่า 0',
          unplannedLot: totalLot,
        );
      }
      final validDir = direction == TradeDirection.buy
          ? t.price > entryPrice
          : t.price < entryPrice;
      if (!validDir) {
        return TargetValidationResult(
          isValid: false,
          error: 'ราคา TP${t.level} ผิดทิศทางจากราคาเข้า',
          unplannedLot: totalLot,
        );
      }
      final dist = (t.price - entryPrice).abs();
      if (prevDist != null && dist <= prevDist) {
        warning = 'ลำดับเป้า TP${t.level} อยู่ใกล้ราคาเข้ามากกว่าเป้าก่อนหน้า';
      }
      prevDist = dist;
      plannedSum += t.lotPlanned;
    }

    if (plannedSum > totalLot) {
      return TargetValidationResult(
        isValid: false,
        error: 'ผลรวม lot ของแผนเป้าเกิน lot ของไม้',
        unplannedLot: Decimal.zero,
      );
    }

    return TargetValidationResult(
      isValid: true,
      warning: warning,
      unplannedLot: totalLot - plannedSum,
    );
  }
}
