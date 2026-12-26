import 'package:decimal/decimal.dart';
import 'package:timezone/timezone.dart' as tz;

import 'decimal_utils.dart';
import 'models.dart';
import 'trade_calculator.dart';

class WeekdayStat {
  const WeekdayStat({
    required this.weekday,
    required this.netPnl,
    required this.closedTradesCount,
    required this.wins,
    required this.losses,
    required this.winRate,
  });

  final int weekday; // 1=Mon .. 7=Sun
  final Decimal netPnl;
  final int closedTradesCount;
  final int wins;
  final int losses;
  final double? winRate;
}

class CalendarDayStat {
  const CalendarDayStat({
    required this.date,
    required this.netPnl,
    required this.closedTradesCount,
    required this.closeEventsCount,
    required this.wins,
    required this.losses,
    required this.winRate,
  });

  final LocalDate date;
  final Decimal netPnl;
  final int closedTradesCount;
  final int closeEventsCount;
  final int wins;
  final int losses;
  final double? winRate;

  bool get hasPartialOnly => closeEventsCount > 0 && closedTradesCount == 0;
}

class EquityPoint {
  const EquityPoint({
    required this.date,
    required this.balance,
    required this.cumulativeNetProfit,
    required this.growthPct,
    required this.netCashFlow,
  });

  final LocalDate date;
  final Decimal balance;
  final Decimal cumulativeNetProfit;
  final double growthPct;
  final Decimal netCashFlow;
}

class MistakeTagStat {
  const MistakeTagStat({
    required this.tag,
    required this.tradeCount,
    required this.netPnl,
    required this.winRate,
  });

  final TagRecord tag;
  final int tradeCount;
  final Decimal netPnl;
  final double? winRate;
}

class MistakeSummary {
  const MistakeSummary({
    required this.byTag,
    required this.totalMistakeTrades,
    required this.totalMistakeNetPnl,
    required this.mistakeWinRate,
    required this.cleanTrades,
    required this.cleanNetPnl,
    required this.cleanWinRate,
  });

  final List<MistakeTagStat> byTag;
  final int totalMistakeTrades;
  final Decimal totalMistakeNetPnl;
  final double? mistakeWinRate;
  final int cleanTrades;
  final Decimal cleanNetPnl;
  final double? cleanWinRate;
}

class PortfolioAge {
  const PortfolioAge({
    required this.startDate,
    required this.years,
    required this.months,
    required this.days,
    required this.totalDays,
    required this.formattedThai,
  });

  final LocalDate startDate;
  final int years;
  final int months;
  final int days;
  final int totalDays;
  final String formattedThai;
}

class DashboardStats {
  const DashboardStats({
    required this.totalTrades,
    required this.wins,
    required this.losses,
    required this.breakevens,
    required this.closeEventsCount,
    required this.netProfit,
    required this.netDeposit,
    required this.balance,
    required this.winRate,
    required this.winRateIncludingBe,
    required this.avgWin,
    required this.avgLoss,
    required this.actualRR,
    required this.grossProfit,
    required this.grossLoss,
    required this.profitFactor,
    required this.expectancyUsd,
    required this.expectancyR,
    required this.maxWinStreak,
    required this.maxLossStreak,
    required this.currentStreakType,
    required this.currentStreakCount,
    required this.maxDrawdown,
    required this.bestTrade,
    required this.worstTrade,
    required this.growthPct,
    required this.profitOverNetDepositPct,
    required this.weekdayStats,
    required this.calendarDays,
    required this.equityCurve,
    required this.mistakeSummary,
  });

  final int totalTrades;
  final int wins;
  final int losses;
  final int breakevens;
  final int closeEventsCount;
  final Decimal netProfit;
  final Decimal netDeposit;
  final Decimal balance;
  final double? winRate;
  final double? winRateIncludingBe;
  final Decimal? avgWin;
  final Decimal? avgLoss;
  final double? actualRR;
  final Decimal grossProfit;
  final Decimal grossLoss;
  final double? profitFactor;
  final Decimal? expectancyUsd;
  final double? expectancyR;
  final int maxWinStreak;
  final int maxLossStreak;
  final StreakType currentStreakType;
  final int currentStreakCount;
  final Decimal maxDrawdown;
  final Decimal? bestTrade;
  final Decimal? worstTrade;
  final double growthPct;
  final double? profitOverNetDepositPct;
  final List<WeekdayStat> weekdayStats;
  final Map<LocalDate, CalendarDayStat> calendarDays;
  final List<EquityPoint> equityCurve;
  final MistakeSummary mistakeSummary;
}

class PortfolioCalculator {
  const PortfolioCalculator._();

  static LocalDate toLocalDate(DateTime utcOrLocal, tz.Location location) {
    final z = tz.TZDateTime.from(utcOrLocal.toUtc(), location);
    return LocalDate(z.year, z.month, z.day);
  }

  /// Cash flow signed amount for single account vs all accounts (Spec §6.7).
  static Decimal signedCashFlow(CashFlowRecord cf, {required bool allAccounts}) {
    switch (cf.type) {
      case CashFlowType.deposit:
        return cf.amount;
      case CashFlowType.withdraw:
        return -cf.amount;
      case CashFlowType.transferIn:
        return allAccounts ? Decimal.zero : cf.amount;
      case CashFlowType.transferOut:
        return allAccounts ? Decimal.zero : -cf.amount;
    }
  }

  /// Balance at an exact instant (Spec §6.5 & §6.7).
  /// Cash flows with occurredAt <= [at] + trade_closes with closedAt < [at] (or <= if [inclusiveCloses]).
  static Decimal balanceAt({
    required DateTime at,
    required List<CashFlowRecord> cashFlows,
    required List<TradeRecord> trades,
    String? accountId,
    bool inclusiveCloses = false,
  }) {
    final allAccounts = accountId == null;
    final atUtc = at.toUtc();

    Decimal netDep = Decimal.zero;
    for (final cf in cashFlows) {
      if (cf.isDeleted) continue;
      if (!allAccounts && cf.accountId != accountId) continue;
      if (!cf.occurredAt.toUtc().isAfter(atUtc)) {
        netDep += signedCashFlow(cf, allAccounts: allAccounts);
      }
    }

    Decimal netPnl = Decimal.zero;
    for (final t in trades) {
      if (t.isDeleted) continue;
      if (!allAccounts && t.accountId != accountId) continue;
      for (final c in t.activeCloses) {
        final cUtc = c.closedAt.toUtc();
        final included = inclusiveCloses
            ? !cUtc.isAfter(atUtc)
            : cUtc.isBefore(atUtc);
        if (included) {
          netPnl += c.netPnl;
        }
      }
    }

    return netDep + netPnl;
  }

  /// Balance at end of local date [date] (inclusive of all events on [date]).
  static Decimal balanceAtEndOfDate({
    required LocalDate date,
    required tz.Location location,
    required List<CashFlowRecord> cashFlows,
    required List<TradeRecord> trades,
    String? accountId,
  }) {
    final allAccounts = accountId == null;
    Decimal netDep = Decimal.zero;
    for (final cf in cashFlows) {
      if (cf.isDeleted) continue;
      if (!allAccounts && cf.accountId != accountId) continue;
      if (toLocalDate(cf.occurredAt, location) <= date) {
        netDep += signedCashFlow(cf, allAccounts: allAccounts);
      }
    }

    Decimal netPnl = Decimal.zero;
    for (final t in trades) {
      if (t.isDeleted) continue;
      if (!allAccounts && t.accountId != accountId) continue;
      for (final c in t.activeCloses) {
        if (toLocalDate(c.closedAt, location) <= date) {
          netPnl += c.netPnl;
        }
      }
    }

    return netDep + netPnl;
  }

  /// Spec §6.14: Portfolio age using real calendar difference.
  static PortfolioAge? portfolioAge({
    required List<CashFlowRecord> cashFlows,
    required LocalDate asOfDate,
    required tz.Location location,
    String? accountId,
  }) {
    final allAccounts = accountId == null;
    LocalDate? earliest;
    for (final cf in cashFlows) {
      if (cf.isDeleted) continue;
      if (!allAccounts && cf.accountId != accountId) continue;
      final eligible = allAccounts
          ? cf.type == CashFlowType.deposit
          : (cf.type == CashFlowType.deposit || cf.type == CashFlowType.transferIn);
      if (!eligible) continue;
      final d = toLocalDate(cf.occurredAt, location);
      if (earliest == null || d < earliest) {
        earliest = d;
      }
    }
    if (earliest == null || asOfDate < earliest) return null;

    final startDt = DateTime.utc(earliest.year, earliest.month, earliest.day);
    final endDt = DateTime.utc(asOfDate.year, asOfDate.month, asOfDate.day);
    final totalDays = endDt.difference(startDt).inDays;

    int years = asOfDate.year - earliest.year;
    int months = asOfDate.month - earliest.month;
    int days = asOfDate.day - earliest.day;

    if (days < 0) {
      months -= 1;
      final prevMonthEnd = DateTime.utc(asOfDate.year, asOfDate.month, 0);
      days += prevMonthEnd.day;
    }
    if (months < 0) {
      years -= 1;
      months += 12;
    }

    final String formatted;
    if (totalDays < 30) {
      formatted = '$totalDays วัน';
    } else if (years < 1) {
      formatted = '$months เดือน $days วัน';
    } else {
      formatted = '$years ปี $months เดือน';
    }

    return PortfolioAge(
      startDate: earliest,
      years: years,
      months: months,
      days: days,
      totalDays: totalDays,
      formattedThai: formatted,
    );
  }

  /// Main Dashboard & Period Statistics calculator (Spec §6 & §14.4).
  static DashboardStats calculateDashboard({
    required List<TradeRecord> trades,
    required List<CashFlowRecord> cashFlows,
    required List<TagRecord> tags,
    required Decimal beThresholdUsd,
    required tz.Location location,
    String? accountId,
    LocalDate? startDate,
    LocalDate? endDate,
  }) {
    final allAccounts = accountId == null;

    final filteredTrades = trades
        .where((t) => !t.isDeleted && (allAccounts || t.accountId == accountId))
        .toList();
    final filteredCashFlows = cashFlows
        .where((c) => !c.isDeleted && (allAccounts || c.accountId == accountId))
        .toList();

    bool inRange(LocalDate d) {
      if (startDate != null && d < startDate) return false;
      if (endDate != null && d > endDate) return false;
      return true;
    }

    // 1. Trade-level stats: CLOSED trades whose closeTime (last close) is in range (Spec §6.0 & §14.4)
    final closedTrades = filteredTrades.where((t) {
      if (!t.isClosed || t.closeTime == null) return false;
      return inRange(toLocalDate(t.closeTime!, location));
    }).toList()
      ..sort((a, b) {
        final cmp = a.closeTime!.compareTo(b.closeTime!);
        if (cmp != 0) return cmp;
        final cmpOpen = a.openTime.compareTo(b.openTime);
        if (cmpOpen != 0) return cmpOpen;
        return a.id.compareTo(b.id);
      });

    int wins = 0;
    int losses = 0;
    int bes = 0;
    Decimal winSum = Decimal.zero;
    Decimal lossSum = Decimal.zero;
    Decimal grossProfit = Decimal.zero;
    Decimal grossLoss = Decimal.zero;
    Decimal closedTradesNetPnlSum = Decimal.zero;
    Decimal? bestTrade;
    Decimal? worstTrade;
    final rValues = <double>[];

    // Streaks (Spec §6.9)
    int maxWinStreak = 0;
    int maxLossStreak = 0;
    StreakType currentStreakType = StreakType.none;
    int currentStreakCount = 0;

    for (final t in closedTrades) {
      final out = TradeCalculator.outcome(t, beThresholdUsd: beThresholdUsd)!;
      final pnl = t.netPnl;
      closedTradesNetPnlSum += pnl;

      if (pnl > Decimal.zero) grossProfit += pnl;
      if (pnl < Decimal.zero) grossLoss += pnl.abs();

      if (bestTrade == null || pnl > bestTrade) bestTrade = pnl;
      if (worstTrade == null || pnl < worstTrade) worstTrade = pnl;

      final r = TradeCalculator.rMultiple(t);
      if (r != null) rValues.add(r);

      switch (out) {
        case TradeOutcome.win:
          wins++;
          winSum += pnl;
          if (currentStreakType == StreakType.win) {
            currentStreakCount++;
          } else {
            currentStreakType = StreakType.win;
            currentStreakCount = 1;
          }
          if (currentStreakCount > maxWinStreak) {
            maxWinStreak = currentStreakCount;
          }
        case TradeOutcome.loss:
          losses++;
          lossSum += pnl;
          if (currentStreakType == StreakType.loss) {
            currentStreakCount++;
          } else {
            currentStreakType = StreakType.loss;
            currentStreakCount = 1;
          }
          if (currentStreakCount > maxLossStreak) {
            maxLossStreak = currentStreakCount;
          }
        case TradeOutcome.breakeven:
          bes++;
          // BE is skipped in streaks (does not reset or increment)
      }
    }

    final totalTrades = wins + losses + bes;
    final winRate = (wins + losses) == 0 ? null : (wins / (wins + losses)) * 100.0;
    final winRateIncludingBe = totalTrades == 0 ? null : (wins / totalTrades) * 100.0;

    final avgWin = wins == 0
        ? null
        : DecimalUtils.divideDecimal(winSum, Decimal.fromInt(wins));
    final avgLoss = losses == 0
        ? null
        : DecimalUtils.divideDecimal(lossSum, Decimal.fromInt(losses));

    final actualRR = (avgWin == null || avgLoss == null || avgLoss == Decimal.zero)
        ? null
        : DecimalUtils.ratio(avgWin, avgLoss.abs());

    double? profitFactor;
    if (grossLoss == Decimal.zero) {
      profitFactor = grossProfit > Decimal.zero ? double.infinity : null;
    } else {
      profitFactor = DecimalUtils.ratio(grossProfit, grossLoss);
    }

    final expectancyUsd = totalTrades == 0
        ? null
        : DecimalUtils.divideDecimal(
            closedTradesNetPnlSum,
            Decimal.fromInt(totalTrades),
          );
    final expectancyR = rValues.isEmpty
        ? null
        : rValues.reduce((a, b) => a + b) / rValues.length;

    // 2. Money-level stats: ALL trade_closes in range (including partial closes of open trades — Spec §14.4)
    final closesInRange = <TradeCloseRecord>[];
    for (final t in filteredTrades) {
      for (final c in t.activeCloses) {
        if (inRange(toLocalDate(c.closedAt, location))) {
          closesInRange.add(c);
        }
      }
    }
    closesInRange.sort((a, b) {
      final cmp = a.closedAt.compareTo(b.closedAt);
      if (cmp != 0) return cmp;
      return a.id.compareTo(b.id);
    });

    final netProfit = closesInRange.fold(
      Decimal.zero,
      (sum, c) => sum + c.netPnl,
    );

    // Max Drawdown (Spec §6.10): realized closes in range sorted by closedAt
    Decimal cumulative = Decimal.zero;
    Decimal peak = Decimal.zero;
    Decimal maxDrawdown = Decimal.zero;
    for (final c in closesInRange) {
      cumulative += c.netPnl;
      if (cumulative > peak) peak = cumulative;
      final dd = peak - cumulative;
      if (dd > maxDrawdown) maxDrawdown = dd;
    }

    // Net Deposit & Balance up to endDate (or all time if endDate == null)
    Decimal netDepositUpToEnd = Decimal.zero;
    for (final cf in filteredCashFlows) {
      final d = toLocalDate(cf.occurredAt, location);
      if (endDate == null || d <= endDate) {
        netDepositUpToEnd += signedCashFlow(cf, allAccounts: allAccounts);
      }
    }
    Decimal netProfitUpToEnd = Decimal.zero;
    for (final t in filteredTrades) {
      for (final c in t.activeCloses) {
        final d = toLocalDate(c.closedAt, location);
        if (endDate == null || d <= endDate) {
          netProfitUpToEnd += c.netPnl;
        }
      }
    }
    final balance = netDepositUpToEnd + netProfitUpToEnd;

    final profitOverNetDepositPct = netDepositUpToEnd <= Decimal.zero
        ? null
        : DecimalUtils.ratio(netProfit * DecimalUtils.hundred, netDepositUpToEnd);

    // 3. Time-weighted Growth % & Equity Curve (Spec §6.8)
    final dailyCf = <LocalDate, Decimal>{};
    final dailyPnl = <LocalDate, Decimal>{};
    final dailyCloseCount = <LocalDate, int>{};

    for (final cf in filteredCashFlows) {
      final d = toLocalDate(cf.occurredAt, location);
      if (inRange(d)) {
        dailyCf[d] = (dailyCf[d] ?? Decimal.zero) +
            signedCashFlow(cf, allAccounts: allAccounts);
      }
    }
    for (final c in closesInRange) {
      final d = toLocalDate(c.closedAt, location);
      dailyPnl[d] = (dailyPnl[d] ?? Decimal.zero) + c.netPnl;
      dailyCloseCount[d] = (dailyCloseCount[d] ?? 0) + 1;
    }

    final allDates = <LocalDate>{...dailyCf.keys, ...dailyPnl.keys};
    LocalDate? curveStart = startDate;
    LocalDate? curveEnd = endDate;
    if (allDates.isNotEmpty) {
      final sortedDates = allDates.toList()..sort();
      curveStart ??= sortedDates.first;
      curveEnd ??= sortedDates.last;
    }

    final equityCurve = <EquityPoint>[];
    double growthProduct = 1.0;

    if (curveStart != null && curveEnd != null && curveStart <= curveEnd) {
      Decimal runningBalance = balanceAtEndOfDate(
        date: curveStart.addDays(-1),
        location: location,
        cashFlows: filteredCashFlows,
        trades: filteredTrades,
        accountId: accountId,
      );
      Decimal runningCumProfit = Decimal.zero;

      LocalDate cursor = curveStart;
      while (cursor <= curveEnd) {
        final cfD = dailyCf[cursor] ?? Decimal.zero;
        final pD = dailyPnl[cursor] ?? Decimal.zero;
        final denom = runningBalance + cfD;

        if (denom > Decimal.zero && pD != Decimal.zero) {
          final rD = DecimalUtils.ratio(pD, denom);
          growthProduct *= (1.0 + rD);
        }

        runningBalance = denom + pD;
        runningCumProfit += pD;

        equityCurve.add(
          EquityPoint(
            date: cursor,
            balance: runningBalance,
            cumulativeNetProfit: runningCumProfit,
            growthPct: (growthProduct - 1.0) * 100.0,
            netCashFlow: cfD,
          ),
        );
        cursor = cursor.addDays(1);
      }
    }
    final growthPct = (growthProduct - 1.0) * 100.0;

    // 4. Calendar & Weekday Performance (Spec §6.11, §6.12, §14.4)
    final calendarDays = <LocalDate, CalendarDayStat>{};
    final dayClosedCount = <LocalDate, int>{};
    final dayWins = <LocalDate, int>{};
    final dayLosses = <LocalDate, int>{};

    for (final t in closedTrades) {
      final d = toLocalDate(t.closeTime!, location);
      dayClosedCount[d] = (dayClosedCount[d] ?? 0) + 1;
      final out = TradeCalculator.outcome(t, beThresholdUsd: beThresholdUsd)!;
      if (out == TradeOutcome.win) {
        dayWins[d] = (dayWins[d] ?? 0) + 1;
      } else if (out == TradeOutcome.loss) {
        dayLosses[d] = (dayLosses[d] ?? 0) + 1;
      }
    }

    final allActivityDays = <LocalDate>{
      ...dailyPnl.keys,
      ...dayClosedCount.keys,
    };
    for (final d in allActivityDays) {
      final w = dayWins[d] ?? 0;
      final l = dayLosses[d] ?? 0;
      calendarDays[d] = CalendarDayStat(
        date: d,
        netPnl: dailyPnl[d] ?? Decimal.zero,
        closedTradesCount: dayClosedCount[d] ?? 0,
        closeEventsCount: dailyCloseCount[d] ?? 0,
        wins: w,
        losses: l,
        winRate: (w + l) == 0 ? null : (w / (w + l)) * 100.0,
      );
    }

    final weekdayPnl = <int, Decimal>{for (int i = 1; i <= 7; i++) i: Decimal.zero};
    final weekdayClosed = <int, int>{for (int i = 1; i <= 7; i++) i: 0};
    final weekdayWins = <int, int>{for (int i = 1; i <= 7; i++) i: 0};
    final weekdayLosses = <int, int>{for (int i = 1; i <= 7; i++) i: 0};

    for (final entry in dailyPnl.entries) {
      final wd = entry.key.weekday;
      weekdayPnl[wd] = weekdayPnl[wd]! + entry.value;
    }
    for (final t in closedTrades) {
      final wd = toLocalDate(t.closeTime!, location).weekday;
      weekdayClosed[wd] = weekdayClosed[wd]! + 1;
      final out = TradeCalculator.outcome(t, beThresholdUsd: beThresholdUsd)!;
      if (out == TradeOutcome.win) weekdayWins[wd] = weekdayWins[wd]! + 1;
      if (out == TradeOutcome.loss) weekdayLosses[wd] = weekdayLosses[wd]! + 1;
    }

    final weekdayStats = <WeekdayStat>[];
    for (int wd = 1; wd <= 7; wd++) {
      final hasData =
          weekdayClosed[wd]! > 0 || weekdayPnl[wd]! != Decimal.zero;
      // Always show Mon-Fri (1..5); show Sat/Sun (6..7) only when data exists (Spec §6.11)
      if (wd <= 5 || hasData) {
        final w = weekdayWins[wd]!;
        final l = weekdayLosses[wd]!;
        weekdayStats.add(
          WeekdayStat(
            weekday: wd,
            netPnl: weekdayPnl[wd]!,
            closedTradesCount: weekdayClosed[wd]!,
            wins: w,
            losses: l,
            winRate: (w + l) == 0 ? null : (w / (w + l)) * 100.0,
          ),
        );
      }
    }

    // 5. Mistake Tag Cost (Spec §6.13)
    final mistakeTags = tags.where((t) => t.kind == TagKind.mistake).toList();
    final mistakeTagIdSet = mistakeTags.map((t) => t.id).toSet();

    final byTag = <MistakeTagStat>[];
    for (final tag in mistakeTags) {
      final matched = closedTrades.where((tr) => tr.tagIds.contains(tag.id)).toList();
      int mw = 0;
      int ml = 0;
      Decimal mPnl = Decimal.zero;
      for (final tr in matched) {
        mPnl += tr.netPnl;
        final out = TradeCalculator.outcome(tr, beThresholdUsd: beThresholdUsd)!;
        if (out == TradeOutcome.win) mw++;
        if (out == TradeOutcome.loss) ml++;
      }
      byTag.add(
        MistakeTagStat(
          tag: tag,
          tradeCount: matched.length,
          netPnl: mPnl,
          winRate: (mw + ml) == 0 ? null : (mw / (mw + ml)) * 100.0,
        ),
      );
    }

    // Deduplicated total mistake cost (each trade counted ONCE)
    int totalMistakeTrades = 0;
    Decimal totalMistakePnl = Decimal.zero;
    int mWins = 0;
    int mLosses = 0;

    int cleanTrades = 0;
    Decimal cleanPnl = Decimal.zero;
    int cWins = 0;
    int cLosses = 0;

    for (final tr in closedTrades) {
      final hasMistake = tr.tagIds.any(mistakeTagIdSet.contains);
      final out = TradeCalculator.outcome(tr, beThresholdUsd: beThresholdUsd)!;
      if (hasMistake) {
        totalMistakeTrades++;
        totalMistakePnl += tr.netPnl;
        if (out == TradeOutcome.win) mWins++;
        if (out == TradeOutcome.loss) mLosses++;
      } else {
        cleanTrades++;
        cleanPnl += tr.netPnl;
        if (out == TradeOutcome.win) cWins++;
        if (out == TradeOutcome.loss) cLosses++;
      }
    }

    final mistakeSummary = MistakeSummary(
      byTag: byTag,
      totalMistakeTrades: totalMistakeTrades,
      totalMistakeNetPnl: totalMistakePnl,
      mistakeWinRate:
          (mWins + mLosses) == 0 ? null : (mWins / (mWins + mLosses)) * 100.0,
      cleanTrades: cleanTrades,
      cleanNetPnl: cleanPnl,
      cleanWinRate:
          (cWins + cLosses) == 0 ? null : (cWins / (cWins + cLosses)) * 100.0,
    );

    return DashboardStats(
      totalTrades: totalTrades,
      wins: wins,
      losses: losses,
      breakevens: bes,
      closeEventsCount: closesInRange.length,
      netProfit: netProfit,
      netDeposit: netDepositUpToEnd,
      balance: balance,
      winRate: winRate,
      winRateIncludingBe: winRateIncludingBe,
      avgWin: avgWin,
      avgLoss: avgLoss,
      actualRR: actualRR,
      grossProfit: grossProfit,
      grossLoss: grossLoss,
      profitFactor: profitFactor,
      expectancyUsd: expectancyUsd,
      expectancyR: expectancyR,
      maxWinStreak: maxWinStreak,
      maxLossStreak: maxLossStreak,
      currentStreakType: currentStreakType,
      currentStreakCount: currentStreakCount,
      maxDrawdown: maxDrawdown,
      bestTrade: bestTrade,
      worstTrade: worstTrade,
      growthPct: growthPct,
      profitOverNetDepositPct: profitOverNetDepositPct,
      weekdayStats: weekdayStats,
      calendarDays: calendarDays,
      equityCurve: equityCurve,
      mistakeSummary: mistakeSummary,
    );
  }
}
