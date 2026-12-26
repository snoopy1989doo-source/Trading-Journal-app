import 'package:decimal/decimal.dart';
import 'package:trading_stats/trading_stats.dart';

class ProfileModel {
  const ProfileModel({
    required this.id,
    this.displayName,
    this.inputTimezone = 'Asia/Bangkok',
    this.displayTimezone = 'Asia/Bangkok',
    required this.beThresholdUsd,
    this.maxLot,
  });

  final String id;
  final String? displayName;
  final String inputTimezone;
  final String displayTimezone;
  final Decimal beThresholdUsd;
  final Decimal? maxLot;

  ProfileModel copyWith({
    String? displayName,
    String? inputTimezone,
    String? displayTimezone,
    Decimal? beThresholdUsd,
    Decimal? maxLot,
    bool clearMaxLot = false,
  }) {
    return ProfileModel(
      id: id,
      displayName: displayName ?? this.displayName,
      inputTimezone: inputTimezone ?? this.inputTimezone,
      displayTimezone: displayTimezone ?? this.displayTimezone,
      beThresholdUsd: beThresholdUsd ?? this.beThresholdUsd,
      maxLot: clearMaxLot ? null : (maxLot ?? this.maxLot),
    );
  }
}

class AccountModel {
  const AccountModel({
    required this.id,
    required this.name,
    this.broker = 'XM',
    this.platform = 'MT5',
    this.accountType,
    this.mt5Login,
    this.currency = 'USD',
    this.isArchived = false,
  });

  final String id;
  final String name;
  final String broker;
  final String platform;
  final String? accountType; // 'standard' | 'ultra_low' | null
  final String? mt5Login;
  final String currency;
  final bool isArchived;
}

class AssetModel {
  const AssetModel({
    required this.id,
    required this.symbol,
    required this.name,
    required this.contractSize,
    this.priceDecimals = 2,
    this.isActive = true,
  });

  final String id;
  final String symbol;
  final String name;
  final Decimal contractSize;
  final int priceDecimals;
  final bool isActive;
}

class JournalData {
  const JournalData({
    required this.profile,
    required this.accounts,
    required this.assets,
    required this.cashFlows,
    required this.trades,
    required this.tags,
    required this.rules,
  });

  final ProfileModel profile;
  final List<AccountModel> accounts;
  final List<AssetModel> assets;
  final List<CashFlowRecord> cashFlows;
  final List<TradeRecord> trades;
  final List<TagRecord> tags;
  final List<TradingLimitRule> rules;

  List<AccountModel> get activeAccounts =>
      accounts.where((a) => !a.isArchived).toList();
}
