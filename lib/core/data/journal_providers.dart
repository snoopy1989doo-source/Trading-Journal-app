import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:trading_stats/trading_stats.dart';

import '../../features/auth/auth_providers.dart';
import 'journal_models.dart';
import 'journal_repository.dart';

enum DateRangePreset { w1, m1, y1, all, manual }

class DateRangeFilter {
  const DateRangeFilter({
    this.preset = DateRangePreset.m1,
    this.manualStart,
    this.manualEnd,
  });

  final DateRangePreset preset;
  final LocalDate? manualStart;
  final LocalDate? manualEnd;

  ({LocalDate? start, LocalDate? end}) resolve(LocalDate today) {
    switch (preset) {
      case DateRangePreset.w1:
        return (start: today.addDays(-6), end: today); // 7 days incl today (Spec §6.0)
      case DateRangePreset.m1:
        return (start: today.addDays(-29), end: today); // 30 days incl today
      case DateRangePreset.y1:
        return (start: today.addDays(-364), end: today); // 365 days incl today
      case DateRangePreset.all:
        return (start: null, end: null);
      case DateRangePreset.manual:
        return (start: manualStart, end: manualEnd);
    }
  }
}

/// Allows using the app immediately on-device even when SUPABASE_ANON_KEY is not bundled.
final localModeProvider = StateProvider<bool>((ref) => false);

final isSignedInOrLocalProvider = Provider<bool>((ref) {
  final localMode = ref.watch(localModeProvider);
  if (localMode) return true;
  return ref.watch(currentUserProvider) != null;
});

final journalRepositoryProvider = Provider<JournalRepository>((ref) {
  final localMode = ref.watch(localModeProvider);
  final client = ref.watch(supabaseClientProvider);
  if (!localMode && client != null && client.auth.currentUser != null) {
    return SupabaseJournalRepository(client);
  }
  return LocalJournalRepository();
});

/// `null` means "ทุกบัญชี" (All Accounts).
final selectedAccountIdProvider = StateProvider<String?>((ref) => null);

final dateRangeFilterProvider =
    StateProvider<DateRangeFilter>((ref) => const DateRangeFilter());

/// Remember last-used account, asset, and lot for fast trade entry (Spec §5).
class LastTradeDefaults {
  const LastTradeDefaults({this.accountId, this.assetId, this.lot});

  final String? accountId;
  final String? assetId;
  final String? lot;
}

final lastTradeDefaultsProvider =
    StateProvider<LastTradeDefaults>((ref) => const LastTradeDefaults());

final journalDataProvider =
    AsyncNotifierProvider<JournalDataNotifier, JournalData>(
  JournalDataNotifier.new,
);

class JournalDataNotifier extends AsyncNotifier<JournalData> {
  @override
  Future<JournalData> build() async {
    final repo = ref.watch(journalRepositoryProvider);
    return repo.loadAll();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(journalRepositoryProvider);
      return repo.loadAll();
    });
  }

  Future<void> runMutation(Future<void> Function(JournalRepository repo) fn) async {
    final repo = ref.read(journalRepositoryProvider);
    await fn(repo);
    state = AsyncData(await repo.loadAll());
  }
}

final displayLocationProvider = Provider<tz.Location>((ref) {
  final tzName = ref.watch(journalDataProvider).valueOrNull?.profile.displayTimezone ??
      'Asia/Bangkok';
  try {
    return tz.getLocation(tzName);
  } catch (_) {
    return tz.getLocation('Asia/Bangkok');
  }
});

final dashboardStatsProvider = Provider<DashboardStats?>((ref) {
  final data = ref.watch(journalDataProvider).valueOrNull;
  if (data == null) return null;

  final loc = ref.watch(displayLocationProvider);
  final accountId = ref.watch(selectedAccountIdProvider);
  final filter = ref.watch(dateRangeFilterProvider);
  final today = PortfolioCalculator.toLocalDate(DateTime.now().toUtc(), loc);
  final bounds = filter.resolve(today);

  return PortfolioCalculator.calculateDashboard(
    trades: data.trades,
    cashFlows: data.cashFlows,
    tags: data.tags,
    beThresholdUsd: data.profile.beThresholdUsd,
    location: loc,
    accountId: accountId,
    startDate: bounds.start,
    endDate: bounds.end,
  );
});

final stopTradingStatusesProvider =
    Provider<Map<String, AccountStopTradingStatus>>((ref) {
  final data = ref.watch(journalDataProvider).valueOrNull;
  if (data == null) return const {};

  final loc = ref.watch(displayLocationProvider);
  final now = DateTime.now().toUtc();
  final map = <String, AccountStopTradingStatus>{};

  for (final acc in data.activeAccounts) {
    map[acc.id] = StopTradingCalculator.evaluateAccount(
      accountId: acc.id,
      evalAt: now,
      allRules: data.rules,
      trades: data.trades,
      cashFlows: data.cashFlows,
      beThresholdUsd: data.profile.beThresholdUsd,
      location: loc,
    );
  }
  return map;
});

final accountBalanceProvider = Provider.family<Decimal, String>((ref, accountId) {
  final data = ref.watch(journalDataProvider).valueOrNull;
  if (data == null) return Decimal.zero;
  return PortfolioCalculator.balanceAt(
    at: DateTime.now().toUtc().add(const Duration(days: 1)),
    cashFlows: data.cashFlows,
    trades: data.trades,
    accountId: accountId,
    inclusiveCloses: true,
  );
});
