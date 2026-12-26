import 'package:decimal/decimal.dart';
import 'package:timezone/timezone.dart' as tz;

import 'decimal_utils.dart';
import 'models.dart';
import 'portfolio_calculator.dart';
import 'trade_calculator.dart';

class PeriodWindow {
  const PeriodWindow({
    required this.startLocal,
    required this.endLocalInclusive,
    required this.resetAtLocal,
  });

  final LocalDate startLocal;
  final LocalDate endLocalInclusive;
  final tz.TZDateTime resetAtLocal;
}

class RuleEvaluation {
  const RuleEvaluation({
    required this.rule,
    required this.status,
    required this.window,
    required this.currentCount,
    required this.maxCountInPeriod,
    required this.baseB0,
    required this.limitUsd,
    required this.cNow,
    required this.minCk,
    required this.rOpen,
    required this.netExposureE,
    required this.remainingLossUsd,
    required this.approxTradesRemaining,
  });

  final TradingLimitRule rule;
  final LimitStatus status;
  final PeriodWindow window;
  final int? currentCount;
  final int? maxCountInPeriod;
  final Decimal? baseB0;
  final Decimal? limitUsd;
  final Decimal? cNow;
  final Decimal? minCk;
  final Decimal? rOpen;
  final Decimal? netExposureE;
  final Decimal? remainingLossUsd;
  final int? approxTradesRemaining;
}

class AccountStopTradingStatus {
  const AccountStopTradingStatus({
    required this.accountId,
    required this.overallStatus,
    required this.evaluations,
    required this.hasOpenTradeWithoutSl,
    required this.hitKinds,
  });

  final String accountId;
  final LimitStatus overallStatus;
  final List<RuleEvaluation> evaluations;
  final bool hasOpenTradeWithoutSl;
  final List<LimitKind> hitKinds;
}

class ProjectedRiskWarning {
  const ProjectedRiskWarning({
    required this.rule,
    required this.projectedExposure,
    required this.limitUsd,
    required this.projectedPctOfLimit,
  });

  final TradingLimitRule rule;
  final Decimal projectedExposure;
  final Decimal limitUsd;
  final double projectedPctOfLimit;
}

class StopTradingDisciplineSummary {
  const StopTradingDisciplineSummary({
    required this.hitEventsCount,
    required this.breachTradesCount,
    required this.breachNetPnl,
    required this.breachWinRate,
    required this.normalTradesCount,
    required this.normalNetPnl,
    required this.normalWinRate,
  });

  final int hitEventsCount;
  final int breachTradesCount;
  final Decimal breachNetPnl;
  final double? breachWinRate;
  final int normalTradesCount;
  final Decimal normalNetPnl;
  final double? normalWinRate;
}

class StopTradingCalculator {
  const StopTradingCalculator._();

  static const Duration liveEntryThreshold = Duration(minutes: 15);
  static const int confirmDelaySeconds = 10;

  /// Period boundaries in [location] (Spec §13.1).
  static PeriodWindow periodWindowFor(
    DateTime evalAt,
    LimitPeriod period,
    tz.Location location,
  ) {
    final z = tz.TZDateTime.from(evalAt.toUtc(), location);
    final today = LocalDate(z.year, z.month, z.day);

    switch (period) {
      case LimitPeriod.day:
        final nextDay = today.addDays(1);
        return PeriodWindow(
          startLocal: today,
          endLocalInclusive: today,
          resetAtLocal: tz.TZDateTime(location, nextDay.year, nextDay.month, nextDay.day),
        );
      case LimitPeriod.week:
        final monday = today.addDays(-(today.weekday - 1));
        final sunday = monday.addDays(6);
        final nextMonday = monday.addDays(7);
        return PeriodWindow(
          startLocal: monday,
          endLocalInclusive: sunday,
          resetAtLocal: tz.TZDateTime(
            location,
            nextMonday.year,
            nextMonday.month,
            nextMonday.day,
          ),
        );
      case LimitPeriod.month:
        final start = LocalDate(z.year, z.month, 1);
        final nextMonthYear = z.month == 12 ? z.year + 1 : z.year;
        final nextMonth = z.month == 12 ? 1 : z.month + 1;
        final nextMonthStart = LocalDate(nextMonthYear, nextMonth, 1);
        final end = nextMonthStart.addDays(-1);
        return PeriodWindow(
          startLocal: start,
          endLocalInclusive: end,
          resetAtLocal: tz.TZDateTime(
            location,
            nextMonthStart.year,
            nextMonthStart.month,
            nextMonthStart.day,
          ),
        );
    }
  }

  /// Spec §13.4: Effective time when modifying or adding a rule.
  /// Stricter -> immediate (`now`), Looser / Disable -> start of next period.
  static DateTime computeEffectiveFrom({
    required TradingLimitRule? existingRule,
    required Decimal newValue,
    required bool newEnabled,
    required LimitPeriod period,
    required DateTime now,
    required tz.Location location,
  }) {
    bool isStricter;
    if (existingRule == null) {
      isStricter = newEnabled;
    } else if (!existingRule.enabled && newEnabled) {
      isStricter = true;
    } else if (existingRule.enabled && !newEnabled) {
      isStricter = false;
    } else {
      isStricter = newValue < existingRule.value;
    }

    if (isStricter) {
      return now.toUtc();
    }
    return periodWindowFor(now, period, location).resetAtLocal.toUtc();
  }

  /// Returns active rules for [accountId] at [evalAt] (latest row per (period, kind) where effectiveFrom <= evalAt).
  static List<TradingLimitRule> activeRulesAt({
    required String accountId,
    required DateTime evalAt,
    required List<TradingLimitRule> allRules,
  }) {
    final evalUtc = evalAt.toUtc();
    final grouped = <(LimitPeriod, LimitKind), TradingLimitRule>{};

    for (final r in allRules) {
      if (r.isDeleted || r.accountId != accountId) continue;
      if (r.effectiveFrom.toUtc().isAfter(evalUtc)) continue;

      final key = (r.period, r.kind);
      final current = grouped[key];
      if (current == null ||
          r.effectiveFrom.toUtc().isAfter(current.effectiveFrom.toUtc()) ||
          (r.effectiveFrom.toUtc().isAtSameMomentAs(current.effectiveFrom.toUtc()) &&
              r.id.compareTo(current.id) > 0)) {
        grouped[key] = r;
      }
    }

    return grouped.values.where((r) => r.enabled).toList();
  }

  /// Spec §13.5: R_open for currently open trades using current SL and lot_remaining.
  static ({Decimal rOpen, bool hasOpenWithoutSl}) computeOpenRisk({
    required String accountId,
    required List<TradeRecord> trades,
    DateTime? asOf,
  }) {
    Decimal total = Decimal.zero;
    bool missingSl = false;

    for (final t in trades) {
      if (t.isDeleted || t.accountId != accountId) continue;
      if (asOf != null && t.openTime.toUtc().isAfter(asOf.toUtc())) continue;

      final closedSoFar = asOf == null
          ? t.lotClosedTotal
          : t.activeCloses
              .where((c) => !c.closedAt.toUtc().isAfter(asOf.toUtc()))
              .fold(Decimal.zero, (s, c) => s + c.lotClosed);
      final lotRem = t.lot - closedSoFar;
      if (lotRem <= Decimal.zero) continue;

      final slChanges = t.activeChanges.where((c) =>
          c.kind == TradeChangeKind.sl &&
          (asOf == null || !c.changedAt.toUtc().isAfter(asOf.toUtc())));
      final slCurrent = slChanges.isEmpty ? t.slInitial : slChanges.last.newValue;

      if (slCurrent == null) {
        missingSl = true;
        continue;
      }

      final sign = t.direction == TradeDirection.buy ? Decimal.one : -Decimal.one;
      final diff = sign * (t.entryPrice - slCurrent);
      if (diff > Decimal.zero) {
        total += diff * lotRem * t.contractSize;
      }
    }

    return (rOpen: total, hasOpenWithoutSl: missingSl);
  }

  /// Spec §13.5: Base B0 for loss_pct (Balance at end of day before period P;
  /// if <= 0, Balance right after first deposit/transfer_in in P).
  static Decimal computeBaseB0({
    required String accountId,
    required PeriodWindow window,
    required DateTime evalAt,
    required List<CashFlowRecord> cashFlows,
    required List<TradeRecord> trades,
    required tz.Location location,
  }) {
    final prevDay = window.startLocal.addDays(-1);
    final b0 = PortfolioCalculator.balanceAtEndOfDate(
      date: prevDay,
      location: location,
      cashFlows: cashFlows,
      trades: trades,
      accountId: accountId,
    );
    if (b0 > Decimal.zero) return b0;

    // Fallback for brand-new account: balance right after first deposit/transfer_in inside period P
    final inPeriodDeposits = cashFlows.where((cf) {
      if (cf.isDeleted || cf.accountId != accountId) return false;
      if (cf.type != CashFlowType.deposit && cf.type != CashFlowType.transferIn) {
        return false;
      }
      if (cf.occurredAt.toUtc().isAfter(evalAt.toUtc())) return false;
      final d = PortfolioCalculator.toLocalDate(cf.occurredAt, location);
      return d >= window.startLocal && d <= window.endLocalInclusive;
    }).toList()
      ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));

    if (inPeriodDeposits.isEmpty) return Decimal.zero;

    return PortfolioCalculator.balanceAt(
      at: inPeriodDeposits.first.occurredAt,
      cashFlows: cashFlows,
      trades: trades,
      accountId: accountId,
      inclusiveCloses: true,
    );
  }

  /// Evaluate all active stop-trading rules for [accountId] at [evalAt].
  /// When checking before saving a new trade, pass [excludeTradeId] or filter trades strictly before open_time.
  static AccountStopTradingStatus evaluateAccount({
    required String accountId,
    required DateTime evalAt,
    required List<TradingLimitRule> allRules,
    required List<TradeRecord> trades,
    required List<CashFlowRecord> cashFlows,
    required Decimal beThresholdUsd,
    required tz.Location location,
    bool strictBeforeEvalAt = false,
  }) {
    final evalUtc = evalAt.toUtc();
    final rules = activeRulesAt(
      accountId: accountId,
      evalAt: evalAt,
      allRules: allRules,
    );

    bool timeIncluded(DateTime dt) {
      final u = dt.toUtc();
      return strictBeforeEvalAt ? u.isBefore(evalUtc) : !u.isAfter(evalUtc);
    }

    // Filter trades/closes up to evalAt
    final accountTrades = <TradeRecord>[];
    for (final t in trades) {
      if (t.isDeleted || t.accountId != accountId) continue;
      if (!timeIncluded(t.openTime)) continue;
      final filteredCloses =
          t.activeCloses.where((c) => timeIncluded(c.closedAt)).toList();
      final filteredChanges =
          t.activeChanges.where((c) => timeIncluded(c.changedAt)).toList();
      accountTrades.add(
        TradeRecord(
          id: t.id,
          accountId: t.accountId,
          assetSymbol: t.assetSymbol,
          direction: t.direction,
          lot: t.lot,
          contractSize: t.contractSize,
          openTime: t.openTime,
          entryPrice: t.entryPrice,
          slInitial: t.slInitial,
          tpInitial: t.tpInitial,
          groupId: t.groupId,
          beMarked: t.beMarked,
          followedPlan: t.followedPlan,
          emotionBefore: t.emotionBefore,
          reason: t.reason,
          notes: t.notes,
          limitBreach: t.limitBreach,
          limitBreachKinds: t.limitBreachKinds,
          limitBreachReason: t.limitBreachReason,
          closes: filteredCloses,
          changes: filteredChanges,
          targets: t.targets,
          tagIds: t.tagIds,
        ),
      );
    }

    final openRiskInfo = computeOpenRisk(
      accountId: accountId,
      trades: accountTrades,
    );

    // Latest trade with sl_initial for "approx N trades remaining"
    Decimal? latestRiskUsd;
    final tradesWithSl = accountTrades.where((t) => t.slInitial != null).toList()
      ..sort((a, b) => b.openTime.compareTo(a.openTime));
    if (tradesWithSl.isNotEmpty) {
      latestRiskUsd = TradeCalculator.riskUsd(tradesWithSl.first);
    }

    final evaluations = <RuleEvaluation>[];
    LimitStatus overall = LimitStatus.ok;
    final hitKinds = <LimitKind>[];

    for (final rule in rules) {
      final window = periodWindowFor(evalAt, rule.period, location);

      bool inWindow(DateTime dt) {
        final d = PortfolioCalculator.toLocalDate(dt, location);
        return d >= window.startLocal && d <= window.endLocalInclusive;
      }

      LimitStatus status = LimitStatus.ok;
      int? currentCount;
      int? maxCountInPeriod;
      Decimal? baseB0;
      Decimal? limitUsd;
      Decimal? cNow;
      Decimal? minCk;
      Decimal? netExposureE;
      Decimal? remainingLossUsd;
      int? approxTradesRem;

      switch (rule.kind) {
        case LimitKind.tradesOpened:
          final count = accountTrades.where((t) => inWindow(t.openTime)).length;
          final threshold = rule.value.toBigInt().toInt();
          currentCount = count;
          maxCountInPeriod = count;
          if (count >= threshold) {
            status = LimitStatus.hit;
          } else if (threshold > 1 && count == threshold - 1) {
            status = LimitStatus.warn;
          }

        case LimitKind.losingTrades:
          final closedInP = accountTrades.where(
            (t) => t.isClosed && t.closeTime != null && inWindow(t.closeTime!),
          );
          final lossCount = closedInP
              .where((t) =>
                  TradeCalculator.outcome(t, beThresholdUsd: beThresholdUsd) ==
                  TradeOutcome.loss)
              .length;
          final threshold = rule.value.toBigInt().toInt();
          currentCount = lossCount;
          maxCountInPeriod = lossCount;
          if (lossCount >= threshold) {
            status = LimitStatus.hit;
          } else if (threshold > 1 && lossCount == threshold - 1) {
            status = LimitStatus.warn;
          }

        case LimitKind.consecutiveLosses:
          final closedInP = accountTrades
              .where((t) =>
                  t.isClosed && t.closeTime != null && inWindow(t.closeTime!))
              .toList()
            ..sort((a, b) {
              final cmp = a.closeTime!.compareTo(b.closeTime!);
              if (cmp != 0) return cmp;
              return a.openTime.compareTo(b.openTime);
            });

          int maxLoss = 0;
          int curLoss = 0;
          for (final t in closedInP) {
            final out =
                TradeCalculator.outcome(t, beThresholdUsd: beThresholdUsd)!;
            if (out == TradeOutcome.loss) {
              curLoss++;
              if (curLoss > maxLoss) maxLoss = curLoss;
            } else if (out == TradeOutcome.win) {
              curLoss = 0;
            }
            // BE skipped
          }
          final threshold = rule.value.toBigInt().toInt();
          currentCount = curLoss;
          maxCountInPeriod = maxLoss;
          if (maxLoss >= threshold) {
            status = LimitStatus.hit;
          } else if (threshold > 1 && curLoss == threshold - 1) {
            status = LimitStatus.warn;
          }

        case LimitKind.lossPct:
        case LimitKind.lossUsd:
          if (rule.kind == LimitKind.lossPct) {
            baseB0 = computeBaseB0(
              accountId: accountId,
              window: window,
              evalAt: evalAt,
              cashFlows: cashFlows,
              trades: accountTrades,
              location: location,
            );
            limitUsd = DecimalUtils.divideDecimal(
              baseB0 * rule.value,
              DecimalUtils.hundred,
              scale: 4,
            );
          } else {
            limitUsd = rule.value;
          }

          final closesInP = <TradeCloseRecord>[];
          for (final t in accountTrades) {
            for (final c in t.activeCloses) {
              if (inWindow(c.closedAt)) closesInP.add(c);
            }
          }
          closesInP.sort((a, b) {
            final cmp = a.closedAt.compareTo(b.closedAt);
            if (cmp != 0) return cmp;
            return a.id.compareTo(b.id);
          });

          Decimal running = Decimal.zero;
          Decimal? lowest;
          for (final c in closesInP) {
            running += c.netPnl;
            if (lowest == null || running < lowest) {
              lowest = running;
            }
          }
          cNow = running;
          minCk = lowest;

          final e = DecimalUtils.max(
            Decimal.zero,
            openRiskInfo.rOpen - cNow,
          );
          netExposureE = e;

          if (limitUsd > Decimal.zero) {
            final warnThreshold = DecimalUtils.divideDecimal(
              limitUsd * Decimal.fromInt(rule.warnAtPct),
              DecimalUtils.hundred,
              scale: 4,
            );
            if (lowest != null && lowest <= -limitUsd) {
              status = LimitStatus.hit;
            } else if (e >= warnThreshold) {
              status = LimitStatus.warn;
            }

            remainingLossUsd = DecimalUtils.max(Decimal.zero, limitUsd - e);
            if (latestRiskUsd != null && latestRiskUsd > Decimal.zero) {
              approxTradesRem =
                  (remainingLossUsd / latestRiskUsd).floor().toInt();
            }
          }
      }

      if (status == LimitStatus.hit) {
        overall = LimitStatus.hit;
        if (!hitKinds.contains(rule.kind)) hitKinds.add(rule.kind);
      } else if (status == LimitStatus.warn && overall == LimitStatus.ok) {
        overall = LimitStatus.warn;
      }

      evaluations.add(
        RuleEvaluation(
          rule: rule,
          status: status,
          window: window,
          currentCount: currentCount,
          maxCountInPeriod: maxCountInPeriod,
          baseB0: baseB0,
          limitUsd: limitUsd,
          cNow: cNow,
          minCk: minCk,
          rOpen: openRiskInfo.rOpen,
          netExposureE: netExposureE,
          remainingLossUsd: remainingLossUsd,
          approxTradesRemaining: approxTradesRem,
        ),
      );
    }

    return AccountStopTradingStatus(
      accountId: accountId,
      overallStatus: overall,
      evaluations: evaluations,
      hasOpenTradeWithoutSl: openRiskInfo.hasOpenWithoutSl,
      hitKinds: hitKinds,
    );
  }

  /// Spec §13.6: Projected risk warning while filling the open-trade form (before HIT).
  static List<ProjectedRiskWarning> evaluateProjectedRisk({
    required AccountStopTradingStatus currentStatus,
    required Decimal newTradeRiskUsd,
  }) {
    if (newTradeRiskUsd <= Decimal.zero) return const [];
    final warnings = <ProjectedRiskWarning>[];

    for (final ev in currentStatus.evaluations) {
      if (ev.status == LimitStatus.hit) continue;
      if (ev.rule.kind != LimitKind.lossPct && ev.rule.kind != LimitKind.lossUsd) {
        continue;
      }
      final limitUsd = ev.limitUsd;
      if (limitUsd == null || limitUsd <= Decimal.zero) continue;

      final rOpen = ev.rOpen ?? Decimal.zero;
      final cNow = ev.cNow ?? Decimal.zero;
      final projected =
          DecimalUtils.max(Decimal.zero, rOpen + newTradeRiskUsd - cNow);
      final warnThreshold = DecimalUtils.divideDecimal(
        limitUsd * Decimal.fromInt(ev.rule.warnAtPct),
        DecimalUtils.hundred,
        scale: 4,
      );

      if (projected >= warnThreshold) {
        warnings.add(
          ProjectedRiskWarning(
            rule: ev.rule,
            projectedExposure: projected,
            limitUsd: limitUsd,
            projectedPctOfLimit: DecimalUtils.ratio(
              projected * DecimalUtils.hundred,
              limitUsd,
            ),
          ),
        );
      }
    }

    return warnings;
  }

  /// Spec §13.6: Live trade entry (open_time within last 15 min) vs backfill.
  static bool isLiveEntry({
    required DateTime openTime,
    required DateTime now,
  }) {
    final diff = now.toUtc().difference(openTime.toUtc());
    return !diff.isNegative && diff <= liveEntryThreshold;
  }

  /// Spec §13.6: Dashboard "Stop-Trading Discipline" card summary for a date range.
  static StopTradingDisciplineSummary calculateDisciplineSummary({
    required String accountId,
    required LocalDate startDate,
    required LocalDate endDate,
    required List<TradingLimitRule> allRules,
    required List<TradeRecord> trades,
    required List<CashFlowRecord> cashFlows,
    required Decimal beThresholdUsd,
    required tz.Location location,
  }) {
    // Count distinct (rule.period, rule.kind, window.startLocal) HIT events inside [startDate, endDate]
    final hitKeys = <(LimitPeriod, LimitKind, LocalDate)>{};
    LocalDate cursor = startDate;
    while (cursor <= endDate) {
      final endOfDay = tz.TZDateTime(
        location,
        cursor.year,
        cursor.month,
        cursor.day,
        23,
        59,
        59,
      );
      final status = evaluateAccount(
        accountId: accountId,
        evalAt: endOfDay.toUtc(),
        allRules: allRules,
        trades: trades,
        cashFlows: cashFlows,
        beThresholdUsd: beThresholdUsd,
        location: location,
      );
      for (final ev in status.evaluations) {
        if (ev.status == LimitStatus.hit) {
          hitKeys.add((ev.rule.period, ev.rule.kind, ev.window.startLocal));
        }
      }
      cursor = cursor.addDays(1);
    }

    final closedInRange = trades.where((t) {
      if (t.isDeleted || t.accountId != accountId || !t.isClosed || t.closeTime == null) {
        return false;
      }
      final d = PortfolioCalculator.toLocalDate(t.closeTime!, location);
      return d >= startDate && d <= endDate;
    });

    int breachCount = 0;
    Decimal breachPnl = Decimal.zero;
    int bW = 0;
    int bL = 0;

    int normalCount = 0;
    Decimal normalPnl = Decimal.zero;
    int nW = 0;
    int nL = 0;

    for (final t in closedInRange) {
      final out = TradeCalculator.outcome(t, beThresholdUsd: beThresholdUsd)!;
      if (t.limitBreach) {
        breachCount++;
        breachPnl += t.netPnl;
        if (out == TradeOutcome.win) bW++;
        if (out == TradeOutcome.loss) bL++;
      } else {
        normalCount++;
        normalPnl += t.netPnl;
        if (out == TradeOutcome.win) nW++;
        if (out == TradeOutcome.loss) nL++;
      }
    }

    return StopTradingDisciplineSummary(
      hitEventsCount: hitKeys.length,
      breachTradesCount: breachCount,
      breachNetPnl: breachPnl,
      breachWinRate: (bW + bL) == 0 ? null : (bW / (bW + bL)) * 100.0,
      normalTradesCount: normalCount,
      normalNetPnl: normalPnl,
      normalWinRate: (nW + nL) == 0 ? null : (nW / (nW + nL)) * 100.0,
    );
  }
}
