import 'package:decimal/decimal.dart';
import 'package:test/test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:trading_stats/trading_stats.dart';

Decimal d(String s) => Decimal.parse(s);

/// Helper to create a Bangkok local DateTime converted to UTC.
DateTime bkk(int y, int m, int day, [int hour = 10, int min = 0]) {
  final loc = tz.getLocation('Asia/Bangkok');
  return tz.TZDateTime(loc, y, m, day, hour, min).toUtc();
}

/// Builds a single-close trade matching Section 7 table.
TradeRecord makeSingleCloseTrade({
  required String id,
  required String accountId,
  required TradeDirection direction,
  required String lot,
  required String entry,
  required String? sl,
  String? tp,
  required String closePrice,
  required String profit,
  required DateTime openTime,
  required DateTime closeTime,
  List<TradeChangeRecord> changes = const [],
  bool limitBreach = false,
  List<LimitKind> limitBreachKinds = const [],
}) {
  return TradeRecord(
    id: id,
    accountId: accountId,
    assetSymbol: 'XAUUSD',
    direction: direction,
    lot: d(lot),
    contractSize: d('100'),
    openTime: openTime,
    entryPrice: d(entry),
    slInitial: sl == null ? null : d(sl),
    tpInitial: tp == null ? null : d(tp),
    changes: changes,
    limitBreach: limitBreach,
    limitBreachKinds: limitBreachKinds,
    closes: [
      TradeCloseRecord(
        id: 'c_$id',
        tradeId: id,
        closedAt: closeTime,
        lotClosed: d(lot),
        closePrice: d(closePrice),
        profit: d(profit),
        swap: Decimal.zero,
        commission: Decimal.zero,
      ),
    ],
  );
}

void main() {
  late tz.Location bangkok;

  setUpAll(() {
    tzdata.initializeTimeZones();
    bangkok = tz.getLocation('Asia/Bangkok');
  });

  // ===========================================================================
  // Shared Section 7 Dataset
  // ===========================================================================
  List<CashFlowRecord> section7CashFlows() => [
        CashFlowRecord(
          id: 'cf1',
          accountId: 'acc1',
          type: CashFlowType.deposit,
          amount: d('1000.00'),
          occurredAt: bkk(2026, 11, 1, 9, 0),
        ),
        CashFlowRecord(
          id: 'cf2',
          accountId: 'acc2',
          type: CashFlowType.deposit,
          amount: d('300.00'),
          occurredAt: bkk(2026, 11, 7, 9, 0),
        ),
        CashFlowRecord(
          id: 'cf3',
          accountId: 'acc1',
          type: CashFlowType.deposit,
          amount: d('500.00'),
          occurredAt: bkk(2026, 11, 8, 9, 0),
        ),
        CashFlowRecord(
          id: 'cf4_out',
          accountId: 'acc1',
          type: CashFlowType.transferOut,
          amount: d('200.00'),
          occurredAt: bkk(2026, 11, 11, 9, 0),
          transferGroupId: 'tg1',
        ),
        CashFlowRecord(
          id: 'cf4_in',
          accountId: 'acc2',
          type: CashFlowType.transferIn,
          amount: d('200.00'),
          occurredAt: bkk(2026, 11, 11, 9, 0),
          transferGroupId: 'tg1',
        ),
      ];

  List<TradeRecord> section7Trades({bool markBreaches = false}) => [
        makeSingleCloseTrade(
          id: 'T1',
          accountId: 'acc1',
          direction: TradeDirection.buy,
          lot: '0.10',
          entry: '2000.00',
          sl: '1995.00',
          tp: '2010.00',
          closePrice: '2010.00',
          profit: '100.00',
          openTime: bkk(2026, 11, 2, 10, 0),
          closeTime: bkk(2026, 11, 2, 14, 0),
        ),
        makeSingleCloseTrade(
          id: 'T2',
          accountId: 'acc1',
          direction: TradeDirection.sell,
          lot: '0.10',
          entry: '2020.00',
          sl: '2025.00',
          closePrice: '2025.00',
          profit: '-50.00',
          openTime: bkk(2026, 11, 3, 10, 0),
          closeTime: bkk(2026, 11, 3, 14, 0),
        ),
        makeSingleCloseTrade(
          id: 'T3',
          accountId: 'acc1',
          direction: TradeDirection.buy,
          lot: '0.10',
          entry: '2030.00',
          sl: '2027.00',
          closePrice: '2030.00',
          profit: '0.00',
          openTime: bkk(2026, 11, 4, 10, 0),
          closeTime: bkk(2026, 11, 4, 14, 0),
          changes: [
            TradeChangeRecord(
              id: 'ch_t3',
              tradeId: 'T3',
              changedAt: bkk(2026, 11, 4, 12, 0),
              kind: TradeChangeKind.sl,
              oldValue: d('2027.00'),
              newValue: d('2030.00'),
              isBreakeven: true,
            ),
          ],
        ),
        makeSingleCloseTrade(
          id: 'T4',
          accountId: 'acc1',
          direction: TradeDirection.sell,
          lot: '0.10',
          entry: '2050.00',
          sl: '2054.00',
          closePrice: '2054.00',
          profit: '-40.00',
          openTime: bkk(2026, 11, 5, 10, 0),
          closeTime: bkk(2026, 11, 5, 14, 0),
        ),
        makeSingleCloseTrade(
          id: 'T5',
          accountId: 'acc1',
          direction: TradeDirection.buy,
          lot: '0.05',
          entry: '2040.00',
          sl: '2036.00',
          closePrice: '2048.00',
          profit: '40.00',
          openTime: bkk(2026, 11, 6, 9, 0),
          closeTime: bkk(2026, 11, 6, 11, 0),
          limitBreach: markBreaches,
          limitBreachKinds: markBreaches ? [LimitKind.consecutiveLosses] : const [],
        ),
        makeSingleCloseTrade(
          id: 'T6',
          accountId: 'acc1',
          direction: TradeDirection.sell,
          lot: '0.10',
          entry: '2060.00',
          sl: '2064.00',
          closePrice: '2064.00',
          profit: '-40.00',
          openTime: bkk(2026, 11, 6, 13, 0),
          closeTime: bkk(2026, 11, 6, 15, 0),
          limitBreach: markBreaches,
          limitBreachKinds: markBreaches ? [LimitKind.consecutiveLosses] : const [],
        ),
        makeSingleCloseTrade(
          id: 'T7',
          accountId: 'acc1',
          direction: TradeDirection.buy,
          lot: '0.20',
          entry: '2070.00',
          sl: '2068.00',
          closePrice: '2074.00',
          profit: '80.00',
          openTime: bkk(2026, 11, 9, 10, 0),
          closeTime: bkk(2026, 11, 9, 14, 0),
        ),
        makeSingleCloseTrade(
          id: 'T8',
          accountId: 'acc1',
          direction: TradeDirection.buy,
          lot: '0.10',
          entry: '2080.00',
          sl: '2076.00',
          closePrice: '2076.00',
          profit: '-40.00',
          openTime: bkk(2026, 11, 10, 10, 0),
          closeTime: bkk(2026, 11, 10, 14, 0),
        ),
      ];

  group('Spec §7 — Main Test Suite (T1–T8, Balances, Growth, Weekday, Calendar, Age)', () {
    test('All core metrics for Account 1 (2026-11-01 to 2026-11-10)', () {
      final trades = section7Trades();
      final cashFlows = section7CashFlows();

      final stats = PortfolioCalculator.calculateDashboard(
        trades: trades,
        cashFlows: cashFlows,
        tags: const [],
        beThresholdUsd: d('1.00'),
        location: bangkok,
        accountId: 'acc1',
        startDate: const LocalDate(2026, 11, 1),
        endDate: const LocalDate(2026, 11, 10),
      );

      expect(stats.totalTrades, 8);
      expect(stats.wins, 3);
      expect(stats.losses, 4);
      expect(stats.breakevens, 1);
      expect(stats.netProfit, d('50.00'));
      expect(stats.winRate!.toStringAsFixed(2), '42.86');
      expect(stats.winRateIncludingBe!.toStringAsFixed(2), '37.50');
      expect(stats.avgWin!.toStringAsFixed(2), '73.33');
      expect(stats.avgLoss!.toStringAsFixed(2), '-42.50');
      expect(stats.actualRR!.toStringAsFixed(2), '1.73');
      expect(stats.grossProfit, d('220.00'));
      expect(stats.grossLoss, d('170.00'));
      expect(stats.profitFactor!.toStringAsFixed(2), '1.29');
      expect(stats.expectancyUsd!.toStringAsFixed(2), '6.25');
      expect(stats.expectancyR!.toStringAsFixed(2), '0.25');

      // Individual R multiples for T1..T8
      final expectedRs = [2.0, -1.0, 0.0, -1.0, 2.0, -1.0, 2.0, -1.0];
      for (int i = 0; i < trades.length; i++) {
        expect(TradeCalculator.rMultiple(trades[i]), closeTo(expectedRs[i], 0.0001));
      }

      // Streaks
      expect(stats.maxWinStreak, 1);
      expect(stats.maxLossStreak, 2);
      expect(stats.currentStreakType, StreakType.loss);
      expect(stats.currentStreakCount, 1);

      // Max Drawdown & Best/Worst
      expect(stats.maxDrawdown, d('90.00'));
      expect(stats.bestTrade, d('100.00'));
      expect(stats.worstTrade, d('-50.00'));

      // T1 risk_usd, Risk %, Planned R:R
      final t1 = trades.first;
      expect(TradeCalculator.riskUsd(t1), d('50.00'));
      final balBeforeT1 = PortfolioCalculator.balanceAt(
        at: t1.openTime,
        cashFlows: cashFlows,
        trades: trades,
        accountId: 'acc1',
      );
      expect(balBeforeT1, d('1000.00'));
      expect(
        TradeCalculator.riskPct(t1, balanceAtOpenTime: balBeforeT1)!.toStringAsFixed(2),
        '5.00',
      );
      expect(TradeCalculator.plannedRR(t1)!.toStringAsFixed(2), '2.00');
      expect(TradeCalculator.plannedRR(trades[1]), isNull);

      // Weekday Performance
      expect(stats.weekdayStats.length, 5);
      final byWd = {for (final w in stats.weekdayStats) w.weekday: w};
      expect(byWd[1]!.netPnl, d('180.00'));
      expect(byWd[1]!.closedTradesCount, 2);
      expect(byWd[1]!.winRate!.toStringAsFixed(2), '100.00');

      expect(byWd[2]!.netPnl, d('-90.00'));
      expect(byWd[2]!.closedTradesCount, 2);
      expect(byWd[2]!.winRate!.toStringAsFixed(2), '0.00');

      expect(byWd[3]!.netPnl, d('0.00'));
      expect(byWd[3]!.closedTradesCount, 1);
      expect(byWd[3]!.winRate, isNull);

      expect(byWd[4]!.netPnl, d('-40.00'));
      expect(byWd[4]!.closedTradesCount, 1);
      expect(byWd[4]!.winRate!.toStringAsFixed(2), '0.00');

      expect(byWd[5]!.netPnl, d('0.00'));
      expect(byWd[5]!.closedTradesCount, 2);
      expect(byWd[5]!.winRate!.toStringAsFixed(2), '50.00');

      final wdTotal = stats.weekdayStats.fold(Decimal.zero, (s, w) => s + w.netPnl);
      expect(wdTotal, stats.netProfit);

      // Calendar
      expect(stats.calendarDays[const LocalDate(2026, 11, 2)]!.netPnl, d('100.00'));
      expect(stats.calendarDays[const LocalDate(2026, 11, 3)]!.netPnl, d('-50.00'));
      expect(stats.calendarDays[const LocalDate(2026, 11, 4)]!.netPnl, d('0.00'));
      expect(stats.calendarDays[const LocalDate(2026, 11, 5)]!.netPnl, d('-40.00'));
      expect(stats.calendarDays[const LocalDate(2026, 11, 6)]!.netPnl, d('0.00'));
      expect(stats.calendarDays[const LocalDate(2026, 11, 6)]!.closedTradesCount, 2);
      expect(stats.calendarDays[const LocalDate(2026, 11, 9)]!.netPnl, d('80.00'));
      expect(stats.calendarDays[const LocalDate(2026, 11, 10)]!.netPnl, d('-40.00'));

      // Balances & Time-Weighted Growth %
      expect(stats.balance, d('1550.00'));
      expect(stats.netDeposit, d('1500.00'));
      expect(stats.growthPct.toStringAsFixed(2), '3.68');
      expect(stats.profitOverNetDepositPct!.toStringAsFixed(2), '3.33');
    });

    test('Transfers on 2026-11-11 & All-Accounts aggregation & Portfolio Age', () {
      final trades = section7Trades();
      final cashFlows = section7CashFlows();

      final acc1 = PortfolioCalculator.calculateDashboard(
        trades: trades,
        cashFlows: cashFlows,
        tags: const [],
        beThresholdUsd: d('1.00'),
        location: bangkok,
        accountId: 'acc1',
        startDate: const LocalDate(2026, 11, 1),
        endDate: const LocalDate(2026, 11, 11),
      );
      expect(acc1.balance, d('1350.00'));
      expect(acc1.netDeposit, d('1300.00'));
      expect(acc1.growthPct.toStringAsFixed(2), '3.68');

      final acc2 = PortfolioCalculator.calculateDashboard(
        trades: trades,
        cashFlows: cashFlows,
        tags: const [],
        beThresholdUsd: d('1.00'),
        location: bangkok,
        accountId: 'acc2',
        startDate: const LocalDate(2026, 11, 1),
        endDate: const LocalDate(2026, 11, 11),
      );
      expect(acc2.balance, d('500.00'));
      expect(acc2.netDeposit, d('500.00'));

      final all = PortfolioCalculator.calculateDashboard(
        trades: trades,
        cashFlows: cashFlows,
        tags: const [],
        beThresholdUsd: d('1.00'),
        location: bangkok,
        accountId: null,
        startDate: const LocalDate(2026, 11, 1),
        endDate: const LocalDate(2026, 11, 11),
      );
      expect(all.netDeposit, d('1800.00'));
      expect(all.netProfit, d('50.00'));
      expect(all.balance, d('1850.00'));

      // Portfolio age on 2026-11-29
      final age1 = PortfolioCalculator.portfolioAge(
        cashFlows: cashFlows,
        asOfDate: const LocalDate(2026, 11, 29),
        location: bangkok,
        accountId: 'acc1',
      );
      final age2 = PortfolioCalculator.portfolioAge(
        cashFlows: cashFlows,
        asOfDate: const LocalDate(2026, 11, 29),
        location: bangkok,
        accountId: 'acc2',
      );
      final ageAll = PortfolioCalculator.portfolioAge(
        cashFlows: cashFlows,
        asOfDate: const LocalDate(2026, 11, 29),
        location: bangkok,
        accountId: null,
      );
      expect(age1!.formattedThai, '28 วัน');
      expect(age2!.formattedThai, '22 วัน');
      expect(ageAll!.formattedThai, '28 วัน');
    });

    test('Section 7 Edge Cases', () {
      // 1. Trade closed 2026-11-06 20:00 UTC = Sat 2026-11-07 03:00 Bangkok -> Saturday
      final satTrade = makeSingleCloseTrade(
        id: 'TSat',
        accountId: 'acc1',
        direction: TradeDirection.buy,
        lot: '0.10',
        entry: '2000.00',
        sl: null,
        closePrice: '2005.00',
        profit: '50.00',
        openTime: DateTime.utc(2026, 11, 6, 18, 0),
        closeTime: DateTime.utc(2026, 11, 6, 20, 0),
      );
      final satStats = PortfolioCalculator.calculateDashboard(
        trades: [satTrade],
        cashFlows: const [],
        tags: const [],
        beThresholdUsd: d('1.00'),
        location: bangkok,
      );
      expect(satStats.weekdayStats.any((w) => w.weekday == 6 && w.closedTradesCount == 1), isTrue);
      // 2. All wins -> Profit Factor = infinity
      expect(satStats.profitFactor, double.infinity);
      // 3. No sl_initial -> R = null, Expectancy R = null
      expect(TradeCalculator.rMultiple(satTrade), isNull);
      expect(satStats.expectancyR, isNull);

      // 4. Empty trades -> no NaN / div-by-zero
      final emptyStats = PortfolioCalculator.calculateDashboard(
        trades: const [],
        cashFlows: const [],
        tags: const [],
        beThresholdUsd: d('1.00'),
        location: bangkok,
      );
      expect(emptyStats.winRate, isNull);
      expect(emptyStats.profitFactor, isNull);
      expect(emptyStats.expectancyUsd, isNull);
      expect(emptyStats.expectancyR, isNull);

      // 5. Profit mismatch warning (> 1.00 USD)
      expect(
        TradeCalculator.hasProfitMismatchWarning(
          direction: TradeDirection.buy,
          entryPrice: d('2000.00'),
          closePrice: d('2010.00'),
          lotClosed: d('0.10'),
          contractSize: d('100'),
          actualProfit: d('105.00'),
        ),
        isTrue,
      );
      expect(
        TradeCalculator.hasProfitMismatchWarning(
          direction: TradeDirection.buy,
          entryPrice: d('2000.00'),
          closePrice: d('2010.00'),
          lotClosed: d('0.10'),
          contractSize: d('100'),
          actualProfit: d('100.50'),
        ),
        isFalse,
      );
    });
  });

  group('Spec §13.7 — Stop-Trading Engine & Edge Cases', () {
    List<TradingLimitRule> section13Rules() => [
          TradingLimitRule(
            id: 'r_a',
            accountId: 'acc1',
            period: LimitPeriod.day,
            kind: LimitKind.tradesOpened,
            value: d('2'),
            effectiveFrom: bkk(2026, 11, 1, 0, 0),
          ),
          TradingLimitRule(
            id: 'r_b',
            accountId: 'acc1',
            period: LimitPeriod.day,
            kind: LimitKind.lossPct,
            value: d('3.0'),
            warnAtPct: 80,
            effectiveFrom: bkk(2026, 11, 1, 0, 0),
          ),
          TradingLimitRule(
            id: 'r_c',
            accountId: 'acc1',
            period: LimitPeriod.week,
            kind: LimitKind.consecutiveLosses,
            value: d('2'),
            effectiveFrom: bkk(2026, 11, 1, 0, 0),
          ),
        ];

    RuleEvaluation findRule(AccountStopTradingStatus s, LimitKind kind) =>
        s.evaluations.firstWhere((e) => e.rule.kind == kind);

    test('Full Section 13.7 timeline table & Discipline summary', () {
      final trades = section7Trades(markBreaches: true);
      final cashFlows = section7CashFlows();
      final rules = section13Rules();

      // After closing T2 (Tue 11-03)
      final sAfterT2 = StopTradingCalculator.evaluateAccount(
        accountId: 'acc1',
        evalAt: bkk(2026, 11, 3, 14, 1),
        allRules: rules,
        trades: trades,
        cashFlows: cashFlows,
        beThresholdUsd: d('1.00'),
        location: bangkok,
      );
      expect(findRule(sAfterT2, LimitKind.tradesOpened).status, LimitStatus.warn);
      expect(findRule(sAfterT2, LimitKind.lossPct).baseB0, d('1100.00'));
      expect(findRule(sAfterT2, LimitKind.lossPct).limitUsd, d('33.00'));
      expect(findRule(sAfterT2, LimitKind.lossPct).status, LimitStatus.hit);
      expect(findRule(sAfterT2, LimitKind.consecutiveLosses).status, LimitStatus.warn);
      expect(sAfterT2.overallStatus, LimitStatus.hit);

      // After closing T4 (Thu 11-05)
      final sAfterT4 = StopTradingCalculator.evaluateAccount(
        accountId: 'acc1',
        evalAt: bkk(2026, 11, 5, 14, 1),
        allRules: rules,
        trades: trades,
        cashFlows: cashFlows,
        beThresholdUsd: d('1.00'),
        location: bangkok,
      );
      expect(findRule(sAfterT4, LimitKind.tradesOpened).status, LimitStatus.warn);
      expect(findRule(sAfterT4, LimitKind.lossPct).baseB0, d('1050.00'));
      expect(findRule(sAfterT4, LimitKind.lossPct).limitUsd, d('31.50'));
      expect(findRule(sAfterT4, LimitKind.lossPct).status, LimitStatus.hit);
      expect(findRule(sAfterT4, LimitKind.consecutiveLosses).status, LimitStatus.hit);
      expect(sAfterT4.overallStatus, LimitStatus.hit);

      // Before saving T5 (Fri 11-06 09:00)
      final sBeforeT5 = StopTradingCalculator.evaluateAccount(
        accountId: 'acc1',
        evalAt: bkk(2026, 11, 6, 9, 0),
        allRules: rules,
        trades: trades,
        cashFlows: cashFlows,
        beThresholdUsd: d('1.00'),
        location: bangkok,
        strictBeforeEvalAt: true,
      );
      expect(findRule(sBeforeT5, LimitKind.tradesOpened).status, LimitStatus.ok);
      expect(findRule(sBeforeT5, LimitKind.lossPct).status, LimitStatus.ok);
      expect(findRule(sBeforeT5, LimitKind.consecutiveLosses).status, LimitStatus.hit);
      expect(sBeforeT5.overallStatus, LimitStatus.hit);
      expect(sBeforeT5.hitKinds, [LimitKind.consecutiveLosses]);

      // Before saving T6 (Fri 11-06 13:00)
      final sBeforeT6 = StopTradingCalculator.evaluateAccount(
        accountId: 'acc1',
        evalAt: bkk(2026, 11, 6, 13, 0),
        allRules: rules,
        trades: trades,
        cashFlows: cashFlows,
        beThresholdUsd: d('1.00'),
        location: bangkok,
        strictBeforeEvalAt: true,
      );
      expect(findRule(sBeforeT6, LimitKind.tradesOpened).status, LimitStatus.warn);
      expect(findRule(sBeforeT6, LimitKind.lossPct).status, LimitStatus.ok);
      expect(findRule(sBeforeT6, LimitKind.consecutiveLosses).status, LimitStatus.hit);
      expect(sBeforeT6.hitKinds, [LimitKind.consecutiveLosses]);

      // After opening T6 (Fri 11-06 13:01) & after closing T6 (Fri 11-06 15:01)
      final sAfterCloseT6 = StopTradingCalculator.evaluateAccount(
        accountId: 'acc1',
        evalAt: bkk(2026, 11, 6, 15, 1),
        allRules: rules,
        trades: trades,
        cashFlows: cashFlows,
        beThresholdUsd: d('1.00'),
        location: bangkok,
      );
      expect(findRule(sAfterCloseT6, LimitKind.tradesOpened).status, LimitStatus.hit);
      expect(findRule(sAfterCloseT6, LimitKind.lossPct).status, LimitStatus.ok);
      expect(findRule(sAfterCloseT6, LimitKind.consecutiveLosses).status, LimitStatus.hit);

      // After closing T7 (Mon 11-09 — new week)
      final sAfterT7 = StopTradingCalculator.evaluateAccount(
        accountId: 'acc1',
        evalAt: bkk(2026, 11, 9, 14, 1),
        allRules: rules,
        trades: trades,
        cashFlows: cashFlows,
        beThresholdUsd: d('1.00'),
        location: bangkok,
      );
      expect(findRule(sAfterT7, LimitKind.tradesOpened).status, LimitStatus.warn);
      expect(findRule(sAfterT7, LimitKind.lossPct).status, LimitStatus.ok);
      expect(findRule(sAfterT7, LimitKind.consecutiveLosses).status, LimitStatus.ok);
      expect(sAfterT7.overallStatus, LimitStatus.warn);

      // Before saving T8 (Tue 11-10 10:00) -> OK, but projected risk warns at 83.86%
      final sBeforeT8 = StopTradingCalculator.evaluateAccount(
        accountId: 'acc1',
        evalAt: bkk(2026, 11, 10, 10, 0),
        allRules: rules,
        trades: trades,
        cashFlows: cashFlows,
        beThresholdUsd: d('1.00'),
        location: bangkok,
        strictBeforeEvalAt: true,
      );
      expect(sBeforeT8.overallStatus, LimitStatus.ok);
      expect(findRule(sBeforeT8, LimitKind.lossPct).baseB0, d('1590.00'));
      expect(findRule(sBeforeT8, LimitKind.lossPct).limitUsd, d('47.70'));
      final projectedWarnings = StopTradingCalculator.evaluateProjectedRisk(
        currentStatus: sBeforeT8,
        newTradeRiskUsd: d('40.00'),
      );
      expect(projectedWarnings.length, 1);
      expect(projectedWarnings.first.projectedPctOfLimit.toStringAsFixed(2), '83.86');

      // After closing T8 (Tue 11-10 14:01) -> all 3 WARN
      final sAfterT8 = StopTradingCalculator.evaluateAccount(
        accountId: 'acc1',
        evalAt: bkk(2026, 11, 10, 14, 1),
        allRules: rules,
        trades: trades,
        cashFlows: cashFlows,
        beThresholdUsd: d('1.00'),
        location: bangkok,
      );
      expect(findRule(sAfterT8, LimitKind.tradesOpened).status, LimitStatus.warn);
      expect(findRule(sAfterT8, LimitKind.lossPct).status, LimitStatus.warn);
      expect(findRule(sAfterT8, LimitKind.consecutiveLosses).status, LimitStatus.warn);
      expect(sAfterT8.overallStatus, LimitStatus.warn);

      // Discipline summary (2026-11-01 .. 2026-11-10)
      final disc = StopTradingCalculator.calculateDisciplineSummary(
        accountId: 'acc1',
        startDate: const LocalDate(2026, 11, 1),
        endDate: const LocalDate(2026, 11, 10),
        allRules: rules,
        trades: trades,
        cashFlows: cashFlows,
        beThresholdUsd: d('1.00'),
        location: bangkok,
      );
      expect(disc.hitEventsCount, 4);
      expect(disc.breachTradesCount, 2);
      expect(disc.breachNetPnl, d('0.00'));
      expect(disc.breachWinRate!.toStringAsFixed(2), '50.00');
      expect(disc.normalTradesCount, 6);
      expect(disc.normalNetPnl, d('50.00'));
      expect(disc.normalWinRate!.toStringAsFixed(2), '40.00');
    });

    test('Rule edit stricter vs looser, R_open, brand-new B0, account isolation', () {
      final existing = TradingLimitRule(
        id: 'r1',
        accountId: 'acc1',
        period: LimitPeriod.day,
        kind: LimitKind.lossPct,
        value: d('3.0'),
        effectiveFrom: bkk(2026, 11, 1, 0, 0),
      );
      final thu14 = bkk(2026, 11, 5, 14, 0);

      // Looser (3.0 -> 5.0) takes effect next day 00:00 Bangkok
      final looserEff = StopTradingCalculator.computeEffectiveFrom(
        existingRule: existing,
        newValue: d('5.0'),
        newEnabled: true,
        period: LimitPeriod.day,
        now: thu14,
        location: bangkok,
      );
      expect(looserEff, bkk(2026, 11, 6, 0, 0));

      // Stricter (3.0 -> 2.0) takes effect immediately
      final stricterEff = StopTradingCalculator.computeEffectiveFrom(
        existingRule: existing,
        newValue: d('2.0'),
        newEnabled: true,
        period: LimitPeriod.day,
        now: thu14,
        location: bangkok,
      );
      expect(stricterEff, thu14);

      // Disable mid-day takes effect next day 00:00
      final disableEff = StopTradingCalculator.computeEffectiveFrom(
        existingRule: existing,
        newValue: d('3.0'),
        newEnabled: false,
        period: LimitPeriod.day,
        now: thu14,
        location: bangkok,
      );
      expect(disableEff, bkk(2026, 11, 6, 0, 0));

      // R_open tests
      final openBuy = TradeRecord(
        id: 'ob1',
        accountId: 'acc1',
        assetSymbol: 'XAUUSD',
        direction: TradeDirection.buy,
        lot: d('0.10'),
        contractSize: d('100'),
        openTime: bkk(2026, 11, 5, 10, 0),
        entryPrice: d('2000.00'),
        slInitial: d('1995.00'),
      );
      expect(
        StopTradingCalculator.computeOpenRisk(accountId: 'acc1', trades: [openBuy]).rOpen,
        d('50.00'),
      );

      final openBuyBe = TradeRecord(
        id: 'ob1',
        accountId: 'acc1',
        assetSymbol: 'XAUUSD',
        direction: TradeDirection.buy,
        lot: d('0.10'),
        contractSize: d('100'),
        openTime: bkk(2026, 11, 5, 10, 0),
        entryPrice: d('2000.00'),
        slInitial: d('1995.00'),
        changes: [
          TradeChangeRecord(
            id: 'c1',
            tradeId: 'ob1',
            changedAt: bkk(2026, 11, 5, 11, 0),
            kind: TradeChangeKind.sl,
            oldValue: d('1995.00'),
            newValue: d('2000.00'),
            isBreakeven: true,
          ),
        ],
      );
      expect(
        StopTradingCalculator.computeOpenRisk(accountId: 'acc1', trades: [openBuyBe]).rOpen,
        d('0.00'),
      );

      // Brand-new account B0 on 2026-11-01 -> 1000.00 -> 3% = 30.00
      final newAccStatus = StopTradingCalculator.evaluateAccount(
        accountId: 'acc1',
        evalAt: bkk(2026, 11, 1, 12, 0),
        allRules: [existing],
        trades: const [],
        cashFlows: [section7CashFlows().first],
        beThresholdUsd: d('1.00'),
        location: bangkok,
      );
      expect(newAccStatus.evaluations.first.baseB0, d('1000.00'));
      expect(newAccStatus.evaluations.first.limitUsd, d('30.00'));

      // Live vs Backfill detection (15 min threshold)
      final now = bkk(2026, 11, 5, 15, 0);
      expect(StopTradingCalculator.isLiveEntry(openTime: bkk(2026, 11, 5, 14, 50), now: now), isTrue);
      expect(StopTradingCalculator.isLiveEntry(openTime: bkk(2026, 11, 5, 14, 30), now: now), isFalse);
    });
  });

  group('Spec §14.5 — Partial Close Test Suite (P1–P3)', () {
    test('All partial close metrics, daily calendar, and stop-trading interaction', () {
      final cashFlows = [
        CashFlowRecord(
          id: 'cfx1',
          accountId: 'accX',
          type: CashFlowType.deposit,
          amount: d('1000.00'),
          occurredAt: bkk(2026, 11, 15, 9, 0),
        ),
      ];

      final p1 = TradeRecord(
        id: 'P1',
        accountId: 'accX',
        assetSymbol: 'XAUUSD',
        direction: TradeDirection.buy,
        lot: d('0.20'),
        contractSize: d('100'),
        openTime: bkk(2026, 11, 16, 9, 0),
        entryPrice: d('2000.00'),
        slInitial: d('1995.00'),
        tpInitial: d('2020.00'),
        closes: [
          TradeCloseRecord(
            id: 'p1c1',
            tradeId: 'P1',
            closedAt: bkk(2026, 11, 16, 11, 0),
            lotClosed: d('0.10'),
            closePrice: d('2010.00'),
            profit: d('100.00'),
            swap: Decimal.zero,
            commission: Decimal.zero,
            label: TradeCloseLabel.tp1,
          ),
          TradeCloseRecord(
            id: 'p1c2',
            tradeId: 'P1',
            closedAt: bkk(2026, 11, 17, 11, 0),
            lotClosed: d('0.10'),
            closePrice: d('2000.00'),
            profit: d('0.00'),
            swap: Decimal.zero,
            commission: Decimal.zero,
            label: TradeCloseLabel.breakeven,
          ),
        ],
        changes: [
          TradeChangeRecord(
            id: 'p1ch1',
            tradeId: 'P1',
            changedAt: bkk(2026, 11, 16, 12, 0),
            kind: TradeChangeKind.sl,
            oldValue: d('1995.00'),
            newValue: d('2000.00'),
            isBreakeven: true,
          ),
        ],
      );

      final p2 = TradeRecord(
        id: 'P2',
        accountId: 'accX',
        assetSymbol: 'XAUUSD',
        direction: TradeDirection.sell,
        lot: d('0.30'),
        contractSize: d('100'),
        openTime: bkk(2026, 11, 18, 9, 0),
        entryPrice: d('2050.00'),
        slInitial: d('2055.00'),
        tpInitial: d('2035.00'),
        closes: [
          TradeCloseRecord(
            id: 'p2c1',
            tradeId: 'P2',
            closedAt: bkk(2026, 11, 18, 11, 0),
            lotClosed: d('0.10'),
            closePrice: d('2045.00'),
            profit: d('50.00'),
            swap: Decimal.zero,
            commission: Decimal.zero,
            label: TradeCloseLabel.tp1,
          ),
          TradeCloseRecord(
            id: 'p2c2',
            tradeId: 'P2',
            closedAt: bkk(2026, 11, 18, 15, 0),
            lotClosed: d('0.10'),
            closePrice: d('2040.00'),
            profit: d('100.00'),
            swap: Decimal.zero,
            commission: Decimal.zero,
            label: TradeCloseLabel.tp2,
          ),
          TradeCloseRecord(
            id: 'p2c3',
            tradeId: 'P2',
            closedAt: bkk(2026, 11, 19, 11, 0),
            lotClosed: d('0.10'),
            closePrice: d('2055.00'),
            profit: d('-50.00'),
            swap: Decimal.zero,
            commission: Decimal.zero,
            label: TradeCloseLabel.sl,
          ),
        ],
      );

      final p3 = makeSingleCloseTrade(
        id: 'P3',
        accountId: 'accX',
        direction: TradeDirection.buy,
        lot: '0.10',
        entry: '2060.00',
        sl: '2056.00',
        closePrice: '2056.00',
        profit: '-40.00',
        openTime: bkk(2026, 11, 20, 9, 0),
        closeTime: bkk(2026, 11, 20, 12, 0),
      );

      final trades = [p1, p2, p3];
      final stats = PortfolioCalculator.calculateDashboard(
        trades: trades,
        cashFlows: cashFlows,
        tags: const [],
        beThresholdUsd: d('1.00'),
        location: bangkok,
        accountId: 'accX',
        startDate: const LocalDate(2026, 11, 16),
        endDate: const LocalDate(2026, 11, 20),
      );

      expect(stats.totalTrades, 3);
      expect(stats.wins, 2);
      expect(stats.losses, 1);
      expect(stats.breakevens, 0);
      expect(stats.closeEventsCount, 6);
      expect(stats.netProfit, d('160.00'));
      expect(stats.balance, d('1160.00'));
      expect(stats.winRate!.toStringAsFixed(2), '66.67');
      expect(stats.avgWin!.toStringAsFixed(2), '100.00');
      expect(stats.avgLoss!.toStringAsFixed(2), '-40.00');
      expect(stats.actualRR!.toStringAsFixed(2), '2.50');
      expect(stats.profitFactor!.toStringAsFixed(2), '5.00');
      expect(stats.expectancyUsd!.toStringAsFixed(2), '53.33');
      expect(stats.expectancyR!.toStringAsFixed(2), '0.22');

      expect(TradeCalculator.riskUsd(p1), d('100.00'));
      expect(TradeCalculator.rMultiple(p1)!.toStringAsFixed(2), '1.00');
      expect(TradeCalculator.riskUsd(p2), d('150.00'));
      expect(TradeCalculator.rMultiple(p2)!.toStringAsFixed(2), '0.67');
      expect(TradeCalculator.riskUsd(p3), d('40.00'));
      expect(TradeCalculator.rMultiple(p3)!.toStringAsFixed(2), '-1.00');

      expect(TradeCalculator.plannedRR(p1)!.toStringAsFixed(2), '4.00');
      expect(TradeCalculator.plannedRR(p2)!.toStringAsFixed(2), '3.00');
      expect(TradeCalculator.plannedRR(p3), isNull);

      expect(stats.maxWinStreak, 2);
      expect(stats.maxLossStreak, 1);
      expect(stats.currentStreakType, StreakType.loss);
      expect(stats.currentStreakCount, 1);
      expect(stats.maxDrawdown, d('90.00'));

      // Daily table
      expect(stats.calendarDays[const LocalDate(2026, 11, 16)]!.netPnl, d('100.00'));
      expect(stats.calendarDays[const LocalDate(2026, 11, 16)]!.closedTradesCount, 0);
      expect(stats.calendarDays[const LocalDate(2026, 11, 16)]!.hasPartialOnly, isTrue);

      expect(stats.calendarDays[const LocalDate(2026, 11, 17)]!.netPnl, d('0.00'));
      expect(stats.calendarDays[const LocalDate(2026, 11, 17)]!.closedTradesCount, 1);
      expect(stats.calendarDays[const LocalDate(2026, 11, 17)]!.winRate!.toStringAsFixed(2), '100.00');

      expect(stats.calendarDays[const LocalDate(2026, 11, 18)]!.netPnl, d('150.00'));
      expect(stats.calendarDays[const LocalDate(2026, 11, 18)]!.closedTradesCount, 0);

      expect(stats.calendarDays[const LocalDate(2026, 11, 19)]!.netPnl, d('-50.00'));
      expect(stats.calendarDays[const LocalDate(2026, 11, 19)]!.closedTradesCount, 1);
      expect(stats.calendarDays[const LocalDate(2026, 11, 19)]!.winRate!.toStringAsFixed(2), '100.00');

      // Stop-trading interaction on Thu 11-19 (day / loss_pct = 3.0 -> B0=1250, limit=37.50, C_now=-50 -> HIT)
      final lossRule = TradingLimitRule(
        id: 'rx1',
        accountId: 'accX',
        period: LimitPeriod.day,
        kind: LimitKind.lossPct,
        value: d('3.0'),
        effectiveFrom: bkk(2026, 11, 15, 0, 0),
      );
      final thuStatus = StopTradingCalculator.evaluateAccount(
        accountId: 'accX',
        evalAt: bkk(2026, 11, 19, 12, 0),
        allRules: [lossRule],
        trades: trades,
        cashFlows: cashFlows,
        beThresholdUsd: d('1.00'),
        location: bangkok,
      );
      expect(thuStatus.evaluations.first.baseB0, d('1250.00'));
      expect(thuStatus.evaluations.first.limitUsd, d('37.50'));
      expect(thuStatus.overallStatus, LimitStatus.hit);

      // R_open of P1 right after 1st close (11:30) before SL moved -> 50.00; after SL moved (12:30) -> 0.00
      expect(
        StopTradingCalculator.computeOpenRisk(
          accountId: 'accX',
          trades: trades,
          asOf: bkk(2026, 11, 16, 11, 30),
        ).rOpen,
        d('50.00'),
      );
      expect(
        StopTradingCalculator.computeOpenRisk(
          accountId: 'accX',
          trades: trades,
          asOf: bkk(2026, 11, 16, 12, 30),
        ).rOpen,
        d('0.00'),
      );
    });
  });

  group('Spec §14.7 & §14.8 — Planned Targets (TP1–TP3) & Close Helper', () {
    final targets = [
      TradeTargetRecord(id: 'tg1', tradeId: 'T', level: 1, price: d('2005.00'), lotPlanned: d('0.03')),
      TradeTargetRecord(id: 'tg2', tradeId: 'T', level: 2, price: d('2010.00'), lotPlanned: d('0.02')),
      TradeTargetRecord(id: 'tg3', tradeId: 'T', level: 3, price: d('2020.00'), lotPlanned: d('0.05')),
    ];

    TradeRecord baseTrade({List<TradeCloseRecord> closes = const [], List<TradeChangeRecord> changes = const []}) =>
        TradeRecord(
          id: 'T',
          accountId: 'acc1',
          assetSymbol: 'XAUUSD',
          direction: TradeDirection.buy,
          lot: d('0.10'),
          contractSize: d('100'),
          openTime: bkk(2026, 11, 20, 9, 0),
          entryPrice: d('2000.00'),
          slInitial: d('1995.00'),
          targets: targets,
          closes: closes,
          changes: changes,
        );

    test('Weighted Planned R:R = 2.70 and scenarios ก/ข/ค/ง', () {
      final t = baseTrade();
      expect(t.effectiveTpInitial, d('2020.00'));
      expect(TradeCalculator.riskUsd(t), d('50.00'));
      expect(TradeCalculator.plannedRR(t)!.toStringAsFixed(2), '2.70');

      // ก. All 3 targets hit -> +135.00, Win, +2.70 R
      final caseA = baseTrade(closes: [
        TradeCloseRecord(id: '1', tradeId: 'T', closedAt: bkk(2026, 11, 20, 10), lotClosed: d('0.03'), closePrice: d('2005.00'), profit: d('15.00'), swap: Decimal.zero, commission: Decimal.zero, label: TradeCloseLabel.tp1),
        TradeCloseRecord(id: '2', tradeId: 'T', closedAt: bkk(2026, 11, 20, 11), lotClosed: d('0.02'), closePrice: d('2010.00'), profit: d('20.00'), swap: Decimal.zero, commission: Decimal.zero, label: TradeCloseLabel.tp2),
        TradeCloseRecord(id: '3', tradeId: 'T', closedAt: bkk(2026, 11, 20, 12), lotClosed: d('0.05'), closePrice: d('2020.00'), profit: d('100.00'), swap: Decimal.zero, commission: Decimal.zero, label: TradeCloseLabel.tp3),
      ]);
      expect(caseA.netPnl, d('135.00'));
      expect(TradeCalculator.outcome(caseA, beThresholdUsd: d('1.00')), TradeOutcome.win);
      expect(TradeCalculator.rMultiple(caseA)!.toStringAsFixed(2), '2.70');

      // ข. TP1 then rest SL -> -20.00, Loss, -0.40 R
      final caseB = baseTrade(closes: [
        TradeCloseRecord(id: '1', tradeId: 'T', closedAt: bkk(2026, 11, 20, 10), lotClosed: d('0.03'), closePrice: d('2005.00'), profit: d('15.00'), swap: Decimal.zero, commission: Decimal.zero, label: TradeCloseLabel.tp1),
        TradeCloseRecord(id: '2', tradeId: 'T', closedAt: bkk(2026, 11, 20, 11), lotClosed: d('0.07'), closePrice: d('1995.00'), profit: d('-35.00'), swap: Decimal.zero, commission: Decimal.zero, label: TradeCloseLabel.sl),
      ]);
      expect(caseB.netPnl, d('-20.00'));
      expect(TradeCalculator.outcome(caseB, beThresholdUsd: d('1.00')), TradeOutcome.loss);
      expect(TradeCalculator.rMultiple(caseB)!.toStringAsFixed(2), '-0.40');

      // ค. TP1 then BE -> +15.00, Win, +0.30 R
      final caseC = baseTrade(closes: [
        TradeCloseRecord(id: '1', tradeId: 'T', closedAt: bkk(2026, 11, 20, 10), lotClosed: d('0.03'), closePrice: d('2005.00'), profit: d('15.00'), swap: Decimal.zero, commission: Decimal.zero, label: TradeCloseLabel.tp1),
        TradeCloseRecord(id: '2', tradeId: 'T', closedAt: bkk(2026, 11, 20, 11), lotClosed: d('0.07'), closePrice: d('2000.00'), profit: d('0.00'), swap: Decimal.zero, commission: Decimal.zero, label: TradeCloseLabel.breakeven),
      ]);
      expect(caseC.netPnl, d('15.00'));
      expect(TradeCalculator.rMultiple(caseC)!.toStringAsFixed(2), '0.30');

      // ง. TP1 + TP2 then BE -> +35.00, Win, +0.70 R
      final caseD = baseTrade(closes: [
        TradeCloseRecord(id: '1', tradeId: 'T', closedAt: bkk(2026, 11, 20, 10), lotClosed: d('0.03'), closePrice: d('2005.00'), profit: d('15.00'), swap: Decimal.zero, commission: Decimal.zero, label: TradeCloseLabel.tp1),
        TradeCloseRecord(id: '2', tradeId: 'T', closedAt: bkk(2026, 11, 20, 11), lotClosed: d('0.02'), closePrice: d('2010.00'), profit: d('20.00'), swap: Decimal.zero, commission: Decimal.zero, label: TradeCloseLabel.tp2),
        TradeCloseRecord(id: '3', tradeId: 'T', closedAt: bkk(2026, 11, 20, 12), lotClosed: d('0.05'), closePrice: d('2000.00'), profit: d('0.00'), swap: Decimal.zero, commission: Decimal.zero, label: TradeCloseLabel.breakeven),
      ]);
      expect(caseD.netPnl, d('35.00'));
      expect(TradeCalculator.rMultiple(caseD)!.toStringAsFixed(2), '0.70');

      // Partial targets only (TP1 0.03) -> Planned R:R = 0.30, unplanned = 0.07
      final partialTargetTrade = TradeRecord(
        id: 'Tp',
        accountId: 'acc1',
        assetSymbol: 'XAUUSD',
        direction: TradeDirection.buy,
        lot: d('0.10'),
        contractSize: d('100'),
        openTime: bkk(2026, 11, 20, 9, 0),
        entryPrice: d('2000.00'),
        slInitial: d('1995.00'),
        targets: [targets.first],
      );
      expect(TradeCalculator.plannedRR(partialTargetTrade)!.toStringAsFixed(2), '0.30');
      final val = TradeCalculator.validateTargets(
        direction: TradeDirection.buy,
        entryPrice: d('2000.00'),
        totalLot: d('0.10'),
        targets: [targets.first],
      );
      expect(val.isValid, isTrue);
      expect(val.unplannedLot, d('0.07'));
    });

    test('CloseHelper chips, clamp to lot_remaining, half-close floor, BE option', () {
      // All 3 chips available initially
      final t0 = baseTrade();
      final chips0 = CloseHelper.availableTargetChips(t0);
      expect(chips0.map((c) => c.level).toList(), [1, 2, 3]);
      expect(chips0.first.lotClosed, d('0.03'));
      expect(chips0.first.closePrice, d('2005.00'));
      expect(chips0.first.label, TradeCloseLabel.tp1);

      // After TP1 closed -> TP1 chip disappears, TP2 & TP3 remain
      final t1 = baseTrade(closes: [
        TradeCloseRecord(id: '1', tradeId: 'T', closedAt: bkk(2026, 11, 20, 10), lotClosed: d('0.03'), closePrice: d('2005.00'), profit: d('15.00'), swap: Decimal.zero, commission: Decimal.zero, label: TradeCloseLabel.tp1),
      ]);
      expect(CloseHelper.availableTargetChips(t1).map((c) => c.level).toList(), [2, 3]);

      // When lot_remaining = 0.04, TP3 (0.05 planned) clamps to 0.04
      final tClamp = baseTrade(closes: [
        TradeCloseRecord(id: '1', tradeId: 'T', closedAt: bkk(2026, 11, 20, 10), lotClosed: d('0.06'), closePrice: d('2005.00'), profit: d('30.00'), swap: Decimal.zero, commission: Decimal.zero, label: TradeCloseLabel.manual),
      ]);
      final tp3Chip = CloseHelper.availableTargetChips(tClamp).firstWhere((c) => c.level == 3);
      expect(tp3Chip.lotClosed, d('0.04'));

      // Half-close floor rules (Spec §14.8)
      expect(CloseHelper.halfCloseLot(d('0.10')), d('0.05'));
      expect(CloseHelper.halfCloseLot(d('0.05')), d('0.02'));
      expect(CloseHelper.halfCloseLot(d('0.03')), d('0.01'));
      expect(CloseHelper.halfCloseLot(d('0.01')), isNull);

      // Move SL to BE option visibility
      expect(CloseHelper.shouldShowMoveSlToBeOption(trade: t0, lotToClose: d('0.03')), isTrue);
      expect(CloseHelper.shouldShowMoveSlToBeOption(trade: t0, lotToClose: d('0.10')), isFalse);

      final tAlreadyBe = baseTrade(changes: [
        TradeChangeRecord(id: 'c1', tradeId: 'T', changedAt: bkk(2026, 11, 20, 10), kind: TradeChangeKind.sl, oldValue: d('1995.00'), newValue: d('2000.00'), isBreakeven: true),
      ]);
      expect(CloseHelper.shouldShowMoveSlToBeOption(trade: tAlreadyBe, lotToClose: d('0.03')), isFalse);
    });
  });
}
