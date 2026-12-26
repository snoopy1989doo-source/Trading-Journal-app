import 'package:decimal/decimal.dart';

enum TradeDirection { buy, sell }

enum TradeOutcome { win, loss, breakeven }

enum CashFlowType { deposit, withdraw, transferIn, transferOut }

enum TradeCloseLabel { tp1, tp2, tp3, manual, sl, breakeven, other }

enum TradeChangeKind { sl, tp }

enum TagKind { mistake, setup, other }

enum LimitPeriod { day, week, month }

enum LimitKind {
  tradesOpened,
  losingTrades,
  consecutiveLosses,
  lossPct,
  lossUsd,
}

enum LimitStatus { ok, warn, hit }

enum StreakType { none, win, loss }

class CashFlowRecord {
  const CashFlowRecord({
    required this.id,
    required this.accountId,
    required this.type,
    required this.amount,
    required this.occurredAt,
    this.transferGroupId,
    this.note,
    this.deletedAt,
  });

  final String id;
  final String accountId;
  final CashFlowType type;
  final Decimal amount;
  final DateTime occurredAt;
  final String? transferGroupId;
  final String? note;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;
}

class TradeCloseRecord {
  const TradeCloseRecord({
    required this.id,
    required this.tradeId,
    required this.closedAt,
    required this.lotClosed,
    required this.closePrice,
    required this.profit,
    required this.swap,
    required this.commission,
    this.label = TradeCloseLabel.manual,
    this.note,
    this.deletedAt,
  });

  final String id;
  final String tradeId;
  final DateTime closedAt;
  final Decimal lotClosed;
  final Decimal closePrice;
  final Decimal profit;
  final Decimal swap;
  final Decimal commission;
  final TradeCloseLabel label;
  final String? note;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  /// Spec §6.0 & §14.2: net_pnl = profit + swap + commission
  Decimal get netPnl => profit + swap + commission;
}

class TradeChangeRecord {
  const TradeChangeRecord({
    required this.id,
    required this.tradeId,
    required this.changedAt,
    required this.kind,
    this.oldValue,
    this.newValue,
    this.isBreakeven = false,
    this.note,
    this.deletedAt,
  });

  final String id;
  final String tradeId;
  final DateTime changedAt;
  final TradeChangeKind kind;
  final Decimal? oldValue;
  final Decimal? newValue;
  final bool isBreakeven;
  final String? note;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;
}

class TradeTargetRecord {
  const TradeTargetRecord({
    required this.id,
    required this.tradeId,
    required this.level,
    required this.price,
    required this.lotPlanned,
    this.deletedAt,
  });

  final String id;
  final String tradeId;
  final int level;
  final Decimal price;
  final Decimal lotPlanned;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;
}

class TagRecord {
  const TagRecord({
    required this.id,
    required this.name,
    required this.kind,
    this.color = '#94A3B8',
    this.isSystem = false,
  });

  final String id;
  final String name;
  final TagKind kind;
  final String color;
  final bool isSystem;
}

class TradeRecord {
  const TradeRecord({
    required this.id,
    required this.accountId,
    required this.assetSymbol,
    required this.direction,
    required this.lot,
    required this.contractSize,
    required this.openTime,
    required this.entryPrice,
    this.slInitial,
    this.tpInitial,
    this.groupId,
    this.beMarked = false,
    this.followedPlan,
    this.emotionBefore,
    this.reason,
    this.notes,
    this.limitBreach = false,
    this.limitBreachKinds = const [],
    this.limitBreachReason,
    this.closes = const [],
    this.changes = const [],
    this.targets = const [],
    this.tagIds = const [],
    this.deletedAt,
  });

  final String id;
  final String accountId;
  final String assetSymbol;
  final TradeDirection direction;
  final Decimal lot;
  final Decimal contractSize;
  final DateTime openTime;
  final Decimal entryPrice;
  final Decimal? slInitial;
  final Decimal? tpInitial;
  final String? groupId;
  final bool beMarked;
  final bool? followedPlan;
  final int? emotionBefore;
  final String? reason;
  final String? notes;
  final bool limitBreach;
  final List<LimitKind> limitBreachKinds;
  final String? limitBreachReason;
  final List<TradeCloseRecord> closes;
  final List<TradeChangeRecord> changes;
  final List<TradeTargetRecord> targets;
  final List<String> tagIds;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  List<TradeCloseRecord> get activeCloses =>
      closes.where((c) => !c.isDeleted).toList()
        ..sort((a, b) => a.closedAt.compareTo(b.closedAt));

  List<TradeChangeRecord> get activeChanges =>
      changes.where((c) => !c.isDeleted).toList()
        ..sort((a, b) => a.changedAt.compareTo(b.changedAt));

  List<TradeTargetRecord> get activeTargets =>
      targets.where((t) => !t.isDeleted).toList()
        ..sort((a, b) => a.level.compareTo(b.level));

  /// Spec §14.2: derived from trade_closes, never stored redundantly
  Decimal get lotClosedTotal => activeCloses.fold(
        Decimal.zero,
        (sum, c) => sum + c.lotClosed,
      );

  Decimal get lotRemaining => lot - lotClosedTotal;

  bool get isClosed => lotRemaining == Decimal.zero;

  bool get isOpen => !isClosed;

  DateTime? get closeTime =>
      activeCloses.isEmpty ? null : activeCloses.last.closedAt;

  Decimal get profit => activeCloses.fold(Decimal.zero, (s, c) => s + c.profit);

  Decimal get swap => activeCloses.fold(Decimal.zero, (s, c) => s + c.swap);

  Decimal get commission =>
      activeCloses.fold(Decimal.zero, (s, c) => s + c.commission);

  Decimal get netPnl => activeCloses.fold(Decimal.zero, (s, c) => s + c.netPnl);

  /// Weighted average close price across all closes (Spec §14.2)
  Decimal? get avgClosePrice {
    final totalLot = lotClosedTotal;
    if (totalLot == Decimal.zero) return null;
    final weightedSum = activeCloses.fold(
      Decimal.zero,
      (s, c) => s + (c.closePrice * c.lotClosed),
    );
    return (weightedSum / totalLot).toDecimal(scaleOnInfinitePrecision: 5);
  }

  /// Current SL = latest trade_changes(kind=sl).newValue or slInitial (Spec §4)
  Decimal? get currentSl {
    final slChanges =
        activeChanges.where((c) => c.kind == TradeChangeKind.sl).toList();
    if (slChanges.isEmpty) return slInitial;
    return slChanges.last.newValue;
  }

  /// Effective TP initial = farthest target price if targets exist, else tpInitial (Spec §14.7)
  Decimal? get effectiveTpInitial {
    final t = activeTargets;
    if (t.isEmpty) return tpInitial;
    TradeTargetRecord farthest = t.first;
    Decimal maxDist = (farthest.price - entryPrice).abs();
    for (final item in t.skip(1)) {
      final d = (item.price - entryPrice).abs();
      if (d > maxDist) {
        maxDist = d;
        farthest = item;
      }
    }
    return farthest.price;
  }
}

class TradingLimitRule {
  const TradingLimitRule({
    required this.id,
    required this.accountId,
    required this.period,
    required this.kind,
    required this.value,
    required this.effectiveFrom,
    this.enabled = true,
    this.warnAtPct = 80,
    this.deletedAt,
  });

  final String id;
  final String accountId;
  final LimitPeriod period;
  final LimitKind kind;
  final Decimal value;
  final DateTime effectiveFrom;
  final bool enabled;
  final int warnAtPct;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;
}

class LocalDate implements Comparable<LocalDate> {
  const LocalDate(this.year, this.month, this.day);

  final int year;
  final int month;
  final int day;

  /// Weekday: 1 = Monday .. 7 = Sunday (matches DateTime.weekday).
  int get weekday => DateTime.utc(year, month, day).weekday;

  LocalDate addDays(int days) {
    final dt = DateTime.utc(year, month, day).add(Duration(days: days));
    return LocalDate(dt.year, dt.month, dt.day);
  }

  @override
  int compareTo(LocalDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  bool operator <(LocalDate other) => compareTo(other) < 0;
  bool operator <=(LocalDate other) => compareTo(other) <= 0;
  bool operator >(LocalDate other) => compareTo(other) > 0;
  bool operator >=(LocalDate other) => compareTo(other) >= 0;

  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      year == other.year &&
      month == other.month &&
      day == other.day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}
