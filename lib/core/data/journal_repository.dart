import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:trading_stats/trading_stats.dart';
import 'package:uuid/uuid.dart';

import 'journal_models.dart';

abstract class JournalRepository {
  Future<JournalData> loadAll();

  Future<void> updateProfile(ProfileModel profile);

  Future<AccountModel> createAccount({
    required String name,
    String broker,
    String platform,
    String? accountType,
    String? mt5Login,
  });

  Future<void> updateAccount({
    required String id,
    required String name,
    String? accountType,
    String? mt5Login,
    bool? isArchived,
  });

  Future<void> addCashFlow({
    required String accountId,
    required CashFlowType type,
    required Decimal amount,
    required DateTime occurredAt,
    String? note,
  });

  Future<void> createTransfer({
    required String fromAccountId,
    required String toAccountId,
    required Decimal amount,
    required DateTime occurredAt,
    String? note,
  });

  Future<void> deleteCashFlow(CashFlowRecord record);

  Future<AssetModel> createAsset({
    required String symbol,
    required String name,
    required Decimal contractSize,
    required int priceDecimals,
  });

  Future<TagRecord> createTag({
    required String name,
    required TagKind kind,
    required String color,
  });

  Future<void> deleteTag(String tagId);

  Future<TradeRecord> createTrade({
    required String accountId,
    required String assetId,
    required String assetSymbol,
    required TradeDirection direction,
    required Decimal lot,
    required Decimal contractSize,
    required DateTime openTime,
    required Decimal entryPrice,
    Decimal? slInitial,
    Decimal? tpInitial,
    String? groupId,
    bool? followedPlan,
    int? emotionBefore,
    String? reason,
    String? notes,
    bool limitBreach,
    List<LimitKind> limitBreachKinds,
    String? limitBreachReason,
    List<TradeTargetRecord> targets,
    List<String> tagIds,
  });

  Future<void> updateTradeMeta({
    required String tradeId,
    bool? beMarked,
    bool? followedPlan,
    int? emotionBefore,
    String? reason,
    String? notes,
    List<String>? tagIds,
    String? groupId,
  });

  Future<void> addTradeChange({
    required String tradeId,
    required DateTime changedAt,
    required TradeChangeKind kind,
    Decimal? oldValue,
    Decimal? newValue,
    bool isBreakeven,
    String? note,
  });

  Future<void> recordTradeClose({
    required String tradeId,
    required DateTime closedAt,
    required Decimal lotClosed,
    required Decimal closePrice,
    required Decimal profit,
    required Decimal swap,
    required Decimal commission,
    required TradeCloseLabel label,
    String? note,
    bool moveSlToBe,
  });

  Future<void> deleteTradeClose(String closeId);

  Future<void> deleteTrade(String tradeId);

  /// Append-only per Spec §13.3 & §13.8
  Future<void> insertTradingLimit({
    required String accountId,
    required LimitPeriod period,
    required LimitKind kind,
    required Decimal value,
    required bool enabled,
    required int warnAtPct,
    required DateTime effectiveFrom,
  });
}

// =============================================================================
// Supabase Implementation (Full Cloud + RLS + Atomic RPCs)
// =============================================================================
class SupabaseJournalRepository implements JournalRepository {
  SupabaseJournalRepository(this._client);

  final SupabaseClient _client;

  static Decimal _d(dynamic v) => Decimal.parse(v.toString());

  static Decimal? _dNull(dynamic v) => v == null ? null : _d(v);

  static CashFlowType _cfType(String s) => switch (s) {
        'deposit' => CashFlowType.deposit,
        'withdraw' => CashFlowType.withdraw,
        'transfer_in' => CashFlowType.transferIn,
        'transfer_out' => CashFlowType.transferOut,
        _ => CashFlowType.deposit,
      };

  static String _cfTypeStr(CashFlowType t) => switch (t) {
        CashFlowType.deposit => 'deposit',
        CashFlowType.withdraw => 'withdraw',
        CashFlowType.transferIn => 'transfer_in',
        CashFlowType.transferOut => 'transfer_out',
      };

  static TradeCloseLabel _closeLabel(String s) => switch (s) {
        'tp1' => TradeCloseLabel.tp1,
        'tp2' => TradeCloseLabel.tp2,
        'tp3' => TradeCloseLabel.tp3,
        'sl' => TradeCloseLabel.sl,
        'breakeven' => TradeCloseLabel.breakeven,
        'other' => TradeCloseLabel.other,
        _ => TradeCloseLabel.manual,
      };

  static LimitPeriod _limitPeriod(String s) => switch (s) {
        'week' => LimitPeriod.week,
        'month' => LimitPeriod.month,
        _ => LimitPeriod.day,
      };

  static LimitKind _limitKind(String s) => switch (s) {
        'trades_opened' => LimitKind.tradesOpened,
        'losing_trades' => LimitKind.losingTrades,
        'consecutive_losses' => LimitKind.consecutiveLosses,
        'loss_pct' => LimitKind.lossPct,
        'loss_usd' => LimitKind.lossUsd,
        _ => LimitKind.lossPct,
      };

  static String _limitKindStr(LimitKind k) => switch (k) {
        LimitKind.tradesOpened => 'trades_opened',
        LimitKind.losingTrades => 'losing_trades',
        LimitKind.consecutiveLosses => 'consecutive_losses',
        LimitKind.lossPct => 'loss_pct',
        LimitKind.lossUsd => 'loss_usd',
      };

  @override
  Future<JournalData> loadAll() async {
    final uid = _client.auth.currentUser!.id;

    final results = await Future.wait([
      _client.from('profiles').select().eq('id', uid).maybeSingle(),
      _client.from('accounts').select().isFilter('deleted_at', null).order('created_at'),
      _client.from('assets').select().isFilter('deleted_at', null).order('symbol'),
      _client.from('cash_flows').select().isFilter('deleted_at', null).order('occurred_at'),
      _client.from('trades').select().isFilter('deleted_at', null).order('open_time', ascending: false),
      _client.from('trade_closes').select().isFilter('deleted_at', null).order('closed_at'),
      _client.from('trade_changes').select().isFilter('deleted_at', null).order('changed_at'),
      _client.from('trade_targets').select().isFilter('deleted_at', null).order('level'),
      _client.from('tags').select().isFilter('deleted_at', null).order('name'),
      _client.from('trade_tags').select().isFilter('deleted_at', null),
      _client.from('trading_limits').select().isFilter('deleted_at', null).order('effective_from'),
    ]);

    final profRow = results[0] as Map<String, dynamic>?;
    final profile = ProfileModel(
      id: uid,
      displayName: profRow?['display_name'] as String?,
      inputTimezone: (profRow?['input_timezone'] as String?) ?? 'Asia/Bangkok',
      displayTimezone: (profRow?['display_timezone'] as String?) ?? 'Asia/Bangkok',
      beThresholdUsd: profRow != null ? _d(profRow['be_threshold_usd']) : Decimal.one,
      maxLot: _dNull(profRow?['max_lot']),
    );

    final accounts = (results[1] as List).map((r) {
      final m = r as Map<String, dynamic>;
      return AccountModel(
        id: m['id'] as String,
        name: m['name'] as String,
        broker: (m['broker'] as String?) ?? 'XM',
        platform: (m['platform'] as String?) ?? 'MT5',
        accountType: m['account_type'] as String?,
        mt5Login: m['mt5_login'] as String?,
        currency: (m['currency'] as String?) ?? 'USD',
        isArchived: (m['is_archived'] as bool?) ?? false,
      );
    }).toList();

    final assets = (results[2] as List).map((r) {
      final m = r as Map<String, dynamic>;
      return AssetModel(
        id: m['id'] as String,
        symbol: m['symbol'] as String,
        name: m['name'] as String,
        contractSize: _d(m['contract_size']),
        priceDecimals: (m['price_decimals'] as int?) ?? 2,
        isActive: (m['is_active'] as bool?) ?? true,
      );
    }).toList();
    final assetById = {for (final a in assets) a.id: a};

    final cashFlows = (results[3] as List).map((r) {
      final m = r as Map<String, dynamic>;
      return CashFlowRecord(
        id: m['id'] as String,
        accountId: m['account_id'] as String,
        type: _cfType(m['type'] as String),
        amount: _d(m['amount']),
        occurredAt: DateTime.parse(m['occurred_at'] as String).toUtc(),
        transferGroupId: m['transfer_group_id'] as String?,
        note: m['note'] as String?,
      );
    }).toList();

    final closesByTrade = <String, List<TradeCloseRecord>>{};
    for (final r in (results[5] as List)) {
      final m = r as Map<String, dynamic>;
      final tid = m['trade_id'] as String;
      closesByTrade.putIfAbsent(tid, () => []).add(
            TradeCloseRecord(
              id: m['id'] as String,
              tradeId: tid,
              closedAt: DateTime.parse(m['closed_at'] as String).toUtc(),
              lotClosed: _d(m['lot_closed']),
              closePrice: _d(m['close_price']),
              profit: _d(m['profit']),
              swap: _d(m['swap']),
              commission: _d(m['commission']),
              label: _closeLabel(m['label'] as String),
              note: m['note'] as String?,
            ),
          );
    }

    final changesByTrade = <String, List<TradeChangeRecord>>{};
    for (final r in (results[6] as List)) {
      final m = r as Map<String, dynamic>;
      final tid = m['trade_id'] as String;
      changesByTrade.putIfAbsent(tid, () => []).add(
            TradeChangeRecord(
              id: m['id'] as String,
              tradeId: tid,
              changedAt: DateTime.parse(m['changed_at'] as String).toUtc(),
              kind: (m['kind'] as String) == 'tp'
                  ? TradeChangeKind.tp
                  : TradeChangeKind.sl,
              oldValue: _dNull(m['old_value']),
              newValue: _dNull(m['new_value']),
              isBreakeven: (m['is_breakeven'] as bool?) ?? false,
              note: m['note'] as String?,
            ),
          );
    }

    final targetsByTrade = <String, List<TradeTargetRecord>>{};
    for (final r in (results[7] as List)) {
      final m = r as Map<String, dynamic>;
      final tid = m['trade_id'] as String;
      targetsByTrade.putIfAbsent(tid, () => []).add(
            TradeTargetRecord(
              id: m['id'] as String,
              tradeId: tid,
              level: m['level'] as int,
              price: _d(m['price']),
              lotPlanned: _d(m['lot_planned']),
            ),
          );
    }

    final tags = (results[8] as List).map((r) {
      final m = r as Map<String, dynamic>;
      final kindStr = m['kind'] as String;
      return TagRecord(
        id: m['id'] as String,
        name: m['name'] as String,
        kind: kindStr == 'mistake'
            ? TagKind.mistake
            : (kindStr == 'setup' ? TagKind.setup : TagKind.other),
        color: (m['color'] as String?) ?? '#94A3B8',
        isSystem: (m['is_system'] as bool?) ?? false,
      );
    }).toList();

    final tagIdsByTrade = <String, List<String>>{};
    for (final r in (results[9] as List)) {
      final m = r as Map<String, dynamic>;
      tagIdsByTrade
          .putIfAbsent(m['trade_id'] as String, () => [])
          .add(m['tag_id'] as String);
    }

    final trades = (results[4] as List).map((r) {
      final m = r as Map<String, dynamic>;
      final tid = m['id'] as String;
      final asset = assetById[m['asset_id'] as String];
      final rawKinds = (m['limit_breach_kinds'] as List?)?.cast<String>() ?? const [];
      return TradeRecord(
        id: tid,
        accountId: m['account_id'] as String,
        assetSymbol: asset?.symbol ?? 'XAUUSD',
        direction: (m['direction'] as String) == 'sell'
            ? TradeDirection.sell
            : TradeDirection.buy,
        lot: _d(m['lot']),
        contractSize: _d(m['contract_size']),
        openTime: DateTime.parse(m['open_time'] as String).toUtc(),
        entryPrice: _d(m['entry_price']),
        slInitial: _dNull(m['sl_initial']),
        tpInitial: _dNull(m['tp_initial']),
        groupId: m['group_id'] as String?,
        beMarked: (m['be_marked'] as bool?) ?? false,
        followedPlan: m['followed_plan'] as bool?,
        emotionBefore: m['emotion_before'] as int?,
        reason: m['reason'] as String?,
        notes: m['notes'] as String?,
        limitBreach: (m['limit_breach'] as bool?) ?? false,
        limitBreachKinds: rawKinds.map(_limitKind).toList(),
        limitBreachReason: m['limit_breach_reason'] as String?,
        closes: closesByTrade[tid] ?? const [],
        changes: changesByTrade[tid] ?? const [],
        targets: targetsByTrade[tid] ?? const [],
        tagIds: tagIdsByTrade[tid] ?? const [],
      );
    }).toList();

    final rules = (results[10] as List).map((r) {
      final m = r as Map<String, dynamic>;
      return TradingLimitRule(
        id: m['id'] as String,
        accountId: m['account_id'] as String,
        period: _limitPeriod(m['period'] as String),
        kind: _limitKind(m['kind'] as String),
        value: _d(m['value']),
        enabled: (m['enabled'] as bool?) ?? true,
        warnAtPct: (m['warn_at_pct'] as int?) ?? 80,
        effectiveFrom: DateTime.parse(m['effective_from'] as String).toUtc(),
      );
    }).toList();

    return JournalData(
      profile: profile,
      accounts: accounts,
      assets: assets,
      cashFlows: cashFlows,
      trades: trades,
      tags: tags,
      rules: rules,
    );
  }

  @override
  Future<void> updateProfile(ProfileModel profile) async {
    await _client.from('profiles').update({
      'display_name': profile.displayName,
      'input_timezone': profile.inputTimezone,
      'display_timezone': profile.displayTimezone,
      'be_threshold_usd': profile.beThresholdUsd.toString(),
      'max_lot': profile.maxLot?.toString(),
    }).eq('id', profile.id);
  }

  @override
  Future<AccountModel> createAccount({
    required String name,
    String broker = 'XM',
    String platform = 'MT5',
    String? accountType,
    String? mt5Login,
  }) async {
    final res = await _client
        .from('accounts')
        .insert({
          'name': name.trim(),
          'broker': broker,
          'platform': platform,
          'account_type': accountType,
          'mt5_login': mt5Login?.trim().isEmpty == true ? null : mt5Login?.trim(),
        })
        .select()
        .single();
    return AccountModel(
      id: res['id'] as String,
      name: res['name'] as String,
      broker: res['broker'] as String,
      platform: res['platform'] as String,
      accountType: res['account_type'] as String?,
      mt5Login: res['mt5_login'] as String?,
    );
  }

  @override
  Future<void> updateAccount({
    required String id,
    required String name,
    String? accountType,
    String? mt5Login,
    bool? isArchived,
  }) async {
    await _client.from('accounts').update({
      'name': name.trim(),
      'account_type': accountType,
      'mt5_login': mt5Login?.trim().isEmpty == true ? null : mt5Login?.trim(),
      if (isArchived != null) 'is_archived': isArchived,
    }).eq('id', id);
  }

  @override
  Future<void> addCashFlow({
    required String accountId,
    required CashFlowType type,
    required Decimal amount,
    required DateTime occurredAt,
    String? note,
  }) async {
    await _client.from('cash_flows').insert({
      'account_id': accountId,
      'type': _cfTypeStr(type),
      'amount': amount.toString(),
      'occurred_at': occurredAt.toUtc().toIso8601String(),
      'note': note?.trim().isEmpty == true ? null : note?.trim(),
    });
  }

  @override
  Future<void> createTransfer({
    required String fromAccountId,
    required String toAccountId,
    required Decimal amount,
    required DateTime occurredAt,
    String? note,
  }) async {
    await _client.rpc('create_account_transfer', params: {
      'p_from_account_id': fromAccountId,
      'p_to_account_id': toAccountId,
      'p_amount': amount.toString(),
      'p_occurred_at': occurredAt.toUtc().toIso8601String(),
      'p_note': note?.trim().isEmpty == true ? null : note?.trim(),
    });
  }

  @override
  Future<void> deleteCashFlow(CashFlowRecord record) async {
    if (record.transferGroupId != null) {
      await _client.rpc('soft_delete_transfer', params: {
        'p_transfer_group_id': record.transferGroupId,
      });
    } else {
      await _client
          .from('cash_flows')
          .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', record.id);
    }
  }

  @override
  Future<AssetModel> createAsset({
    required String symbol,
    required String name,
    required Decimal contractSize,
    required int priceDecimals,
  }) async {
    final res = await _client
        .from('assets')
        .insert({
          'symbol': symbol.trim().toUpperCase(),
          'name': name.trim(),
          'contract_size': contractSize.toString(),
          'price_decimals': priceDecimals,
        })
        .select()
        .single();
    return AssetModel(
      id: res['id'] as String,
      symbol: res['symbol'] as String,
      name: res['name'] as String,
      contractSize: _d(res['contract_size']),
      priceDecimals: res['price_decimals'] as int,
    );
  }

  @override
  Future<TagRecord> createTag({
    required String name,
    required TagKind kind,
    required String color,
  }) async {
    final res = await _client
        .from('tags')
        .insert({
          'name': name.trim(),
          'kind': kind.name,
          'color': color,
        })
        .select()
        .single();
    return TagRecord(
      id: res['id'] as String,
      name: res['name'] as String,
      kind: kind,
      color: color,
    );
  }

  @override
  Future<void> deleteTag(String tagId) async {
    await _client
        .from('tags')
        .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', tagId);
  }

  @override
  Future<TradeRecord> createTrade({
    required String accountId,
    required String assetId,
    required String assetSymbol,
    required TradeDirection direction,
    required Decimal lot,
    required Decimal contractSize,
    required DateTime openTime,
    required Decimal entryPrice,
    Decimal? slInitial,
    Decimal? tpInitial,
    String? groupId,
    bool? followedPlan,
    int? emotionBefore,
    String? reason,
    String? notes,
    bool limitBreach = false,
    List<LimitKind> limitBreachKinds = const [],
    String? limitBreachReason,
    List<TradeTargetRecord> targets = const [],
    List<String> tagIds = const [],
  }) async {
    Decimal? effectiveTp = tpInitial;
    if (targets.isNotEmpty) {
      TradeTargetRecord farthest = targets.first;
      Decimal maxDist = (farthest.price - entryPrice).abs();
      for (final t in targets.skip(1)) {
        final dist = (t.price - entryPrice).abs();
        if (dist > maxDist) {
          maxDist = dist;
          farthest = t;
        }
      }
      effectiveTp = farthest.price;
    }

    final res = await _client
        .from('trades')
        .insert({
          'account_id': accountId,
          'asset_id': assetId,
          'direction': direction.name,
          'lot': lot.toString(),
          'contract_size': contractSize.toString(),
          'open_time': openTime.toUtc().toIso8601String(),
          'entry_price': entryPrice.toString(),
          'sl_initial': slInitial?.toString(),
          'tp_initial': effectiveTp?.toString(),
          'group_id': groupId,
          'followed_plan': followedPlan,
          'emotion_before': emotionBefore,
          'reason': reason?.trim().isEmpty == true ? null : reason?.trim(),
          'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
          'limit_breach': limitBreach,
          'limit_breach_kinds': limitBreachKinds.isEmpty
              ? null
              : limitBreachKinds.map(_limitKindStr).toList(),
          'limit_breach_reason': limitBreachReason,
        })
        .select()
        .single();

    final tradeId = res['id'] as String;

    if (targets.isNotEmpty) {
      await _client.from('trade_targets').insert(
            targets
                .map((t) => {
                      'trade_id': tradeId,
                      'level': t.level,
                      'price': t.price.toString(),
                      'lot_planned': t.lotPlanned.toString(),
                    })
                .toList(),
          );
    }

    if (tagIds.isNotEmpty) {
      await _client.from('trade_tags').insert(
            tagIds
                .map((tid) => {'trade_id': tradeId, 'tag_id': tid})
                .toList(),
          );
    }

    return TradeRecord(
      id: tradeId,
      accountId: accountId,
      assetSymbol: assetSymbol,
      direction: direction,
      lot: lot,
      contractSize: contractSize,
      openTime: openTime.toUtc(),
      entryPrice: entryPrice,
      slInitial: slInitial,
      tpInitial: effectiveTp,
      groupId: groupId,
      followedPlan: followedPlan,
      emotionBefore: emotionBefore,
      reason: reason,
      notes: notes,
      limitBreach: limitBreach,
      limitBreachKinds: limitBreachKinds,
      limitBreachReason: limitBreachReason,
      targets: targets,
      tagIds: tagIds,
    );
  }

  @override
  Future<void> updateTradeMeta({
    required String tradeId,
    bool? beMarked,
    bool? followedPlan,
    int? emotionBefore,
    String? reason,
    String? notes,
    List<String>? tagIds,
    String? groupId,
  }) async {
    final updates = <String, dynamic>{};
    if (beMarked != null) updates['be_marked'] = beMarked;
    if (followedPlan != null) updates['followed_plan'] = followedPlan;
    if (emotionBefore != null) updates['emotion_before'] = emotionBefore;
    if (reason != null) updates['reason'] = reason;
    if (notes != null) updates['notes'] = notes;
    if (groupId != null) updates['group_id'] = groupId;
    if (updates.isNotEmpty) {
      await _client.from('trades').update(updates).eq('id', tradeId);
    }
    if (tagIds != null) {
      await _client.from('trade_tags').delete().eq('trade_id', tradeId);
      if (tagIds.isNotEmpty) {
        await _client.from('trade_tags').insert(
              tagIds.map((t) => {'trade_id': tradeId, 'tag_id': t}).toList(),
            );
      }
    }
  }

  @override
  Future<void> addTradeChange({
    required String tradeId,
    required DateTime changedAt,
    required TradeChangeKind kind,
    Decimal? oldValue,
    Decimal? newValue,
    bool isBreakeven = false,
    String? note,
  }) async {
    await _client.from('trade_changes').insert({
      'trade_id': tradeId,
      'changed_at': changedAt.toUtc().toIso8601String(),
      'kind': kind.name,
      'old_value': oldValue?.toString(),
      'new_value': newValue?.toString(),
      'is_breakeven': isBreakeven,
      'note': note?.trim().isEmpty == true ? null : note?.trim(),
    });
  }

  @override
  Future<void> recordTradeClose({
    required String tradeId,
    required DateTime closedAt,
    required Decimal lotClosed,
    required Decimal closePrice,
    required Decimal profit,
    required Decimal swap,
    required Decimal commission,
    required TradeCloseLabel label,
    String? note,
    bool moveSlToBe = false,
  }) async {
    await _client.rpc('record_trade_close', params: {
      'p_trade_id': tradeId,
      'p_closed_at': closedAt.toUtc().toIso8601String(),
      'p_lot_closed': lotClosed.toString(),
      'p_close_price': closePrice.toString(),
      'p_profit': profit.toString(),
      'p_swap': swap.toString(),
      'p_commission': commission.toString(),
      'p_label': label.name,
      'p_note': note?.trim().isEmpty == true ? null : note?.trim(),
      'p_move_sl_to_be': moveSlToBe,
    });
  }

  @override
  Future<void> deleteTradeClose(String closeId) async {
    await _client
        .from('trade_closes')
        .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', closeId);
  }

  @override
  Future<void> deleteTrade(String tradeId) async {
    await _client.rpc('soft_delete_trade', params: {'p_trade_id': tradeId});
  }

  @override
  Future<void> insertTradingLimit({
    required String accountId,
    required LimitPeriod period,
    required LimitKind kind,
    required Decimal value,
    required bool enabled,
    required int warnAtPct,
    required DateTime effectiveFrom,
  }) async {
    await _client.from('trading_limits').insert({
      'account_id': accountId,
      'period': period.name,
      'kind': _limitKindStr(kind),
      'value': value.toString(),
      'enabled': enabled,
      'warn_at_pct': warnAtPct,
      'effective_from': effectiveFrom.toUtc().toIso8601String(),
    });
  }
}

// =============================================================================
// Local On-Device Implementation (SharedPreferences JSON — instant APK usage)
// =============================================================================
class LocalJournalRepository implements JournalRepository {
  static const _storageKey = 'trading_journal_local_v1';
  static const _uuid = Uuid();

  Future<Map<String, dynamic>> _readRaw() async {
    final prefs = await SharedPreferences.getInstance();
    final str = prefs.getString(_storageKey);
    if (str != null && str.isNotEmpty) {
      return jsonDecode(str) as Map<String, dynamic>;
    }
    final seeded = _seedDefaultData();
    await _writeRaw(seeded);
    return seeded;
  }

  Future<void> _writeRaw(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(data));
  }

  Map<String, dynamic> _seedDefaultData() {
    final accId = _uuid.v4();
    final xauId = _uuid.v4();
    return {
      'profile': {
        'id': 'local-user',
        'display_name': 'Trader',
        'input_timezone': 'Asia/Bangkok',
        'display_timezone': 'Asia/Bangkok',
        'be_threshold_usd': '1.00',
        'max_lot': null,
      },
      'accounts': [
        {
          'id': accId,
          'name': 'บัญชี 1 (XM Ultra Low)',
          'broker': 'XM',
          'platform': 'MT5',
          'account_type': 'ultra_low',
          'mt5_login': null,
          'currency': 'USD',
          'is_archived': false,
        },
      ],
      'assets': [
        {
          'id': xauId,
          'symbol': 'XAUUSD',
          'name': 'Gold / US Dollar',
          'contract_size': '100',
          'price_decimals': 2,
          'is_active': true,
        },
      ],
      'cash_flows': <Map<String, dynamic>>[],
      'trades': <Map<String, dynamic>>[],
      'tags': [
        {'id': _uuid.v4(), 'name': 'FOMO', 'kind': 'mistake', 'color': '#F59E0B', 'is_system': true},
        {'id': _uuid.v4(), 'name': 'Revenge Trading', 'kind': 'mistake', 'color': '#EF4444', 'is_system': true},
        {'id': _uuid.v4(), 'name': 'Over Lot', 'kind': 'mistake', 'color': '#F97316', 'is_system': true},
        {'id': _uuid.v4(), 'name': 'Over Trade', 'kind': 'mistake', 'color': '#EC4899', 'is_system': true},
      ],
      'rules': <Map<String, dynamic>>[],
    };
  }

  static Decimal _d(dynamic v) => Decimal.parse(v.toString());
  static Decimal? _dNull(dynamic v) => v == null ? null : _d(v);

  @override
  Future<JournalData> loadAll() async {
    final raw = await _readRaw();
    final p = raw['profile'] as Map<String, dynamic>;
    final profile = ProfileModel(
      id: p['id'] as String,
      displayName: p['display_name'] as String?,
      inputTimezone: (p['input_timezone'] as String?) ?? 'Asia/Bangkok',
      displayTimezone: (p['display_timezone'] as String?) ?? 'Asia/Bangkok',
      beThresholdUsd: _d(p['be_threshold_usd']),
      maxLot: _dNull(p['max_lot']),
    );

    final accounts = (raw['accounts'] as List).map((e) {
      final m = e as Map<String, dynamic>;
      return AccountModel(
        id: m['id'] as String,
        name: m['name'] as String,
        broker: (m['broker'] as String?) ?? 'XM',
        platform: (m['platform'] as String?) ?? 'MT5',
        accountType: m['account_type'] as String?,
        mt5Login: m['mt5_login'] as String?,
        currency: (m['currency'] as String?) ?? 'USD',
        isArchived: (m['is_archived'] as bool?) ?? false,
      );
    }).toList();

    final assets = (raw['assets'] as List).map((e) {
      final m = e as Map<String, dynamic>;
      return AssetModel(
        id: m['id'] as String,
        symbol: m['symbol'] as String,
        name: m['name'] as String,
        contractSize: _d(m['contract_size']),
        priceDecimals: (m['price_decimals'] as int?) ?? 2,
        isActive: (m['is_active'] as bool?) ?? true,
      );
    }).toList();

    final cashFlows = (raw['cash_flows'] as List)
        .where((e) => (e as Map<String, dynamic>)['deleted_at'] == null)
        .map((e) {
      final m = e as Map<String, dynamic>;
      return CashFlowRecord(
        id: m['id'] as String,
        accountId: m['account_id'] as String,
        type: CashFlowType.values.byName(m['type'] as String),
        amount: _d(m['amount']),
        occurredAt: DateTime.parse(m['occurred_at'] as String).toUtc(),
        transferGroupId: m['transfer_group_id'] as String?,
        note: m['note'] as String?,
      );
    }).toList();

    final tags = (raw['tags'] as List)
        .where((e) => (e as Map<String, dynamic>)['deleted_at'] == null)
        .map((e) {
      final m = e as Map<String, dynamic>;
      return TagRecord(
        id: m['id'] as String,
        name: m['name'] as String,
        kind: TagKind.values.byName(m['kind'] as String),
        color: (m['color'] as String?) ?? '#94A3B8',
        isSystem: (m['is_system'] as bool?) ?? false,
      );
    }).toList();

    final trades = (raw['trades'] as List)
        .where((e) => (e as Map<String, dynamic>)['deleted_at'] == null)
        .map((e) {
      final m = e as Map<String, dynamic>;
      final closes = ((m['closes'] as List?) ?? const [])
          .where((c) => (c as Map<String, dynamic>)['deleted_at'] == null)
          .map((c) {
        final cm = c as Map<String, dynamic>;
        return TradeCloseRecord(
          id: cm['id'] as String,
          tradeId: m['id'] as String,
          closedAt: DateTime.parse(cm['closed_at'] as String).toUtc(),
          lotClosed: _d(cm['lot_closed']),
          closePrice: _d(cm['close_price']),
          profit: _d(cm['profit']),
          swap: _d(cm['swap']),
          commission: _d(cm['commission']),
          label: TradeCloseLabel.values.byName(cm['label'] as String),
          note: cm['note'] as String?,
        );
      }).toList();

      final changes = ((m['changes'] as List?) ?? const [])
          .where((c) => (c as Map<String, dynamic>)['deleted_at'] == null)
          .map((c) {
        final cm = c as Map<String, dynamic>;
        return TradeChangeRecord(
          id: cm['id'] as String,
          tradeId: m['id'] as String,
          changedAt: DateTime.parse(cm['changed_at'] as String).toUtc(),
          kind: TradeChangeKind.values.byName(cm['kind'] as String),
          oldValue: _dNull(cm['old_value']),
          newValue: _dNull(cm['new_value']),
          isBreakeven: (cm['is_breakeven'] as bool?) ?? false,
          note: cm['note'] as String?,
        );
      }).toList();

      final targets = ((m['targets'] as List?) ?? const [])
          .map((t) {
        final tm = t as Map<String, dynamic>;
        return TradeTargetRecord(
          id: tm['id'] as String,
          tradeId: m['id'] as String,
          level: tm['level'] as int,
          price: _d(tm['price']),
          lotPlanned: _d(tm['lot_planned']),
        );
      }).toList();

      final rawKinds = ((m['limit_breach_kinds'] as List?) ?? const []).cast<String>();

      return TradeRecord(
        id: m['id'] as String,
        accountId: m['account_id'] as String,
        assetSymbol: m['asset_symbol'] as String,
        direction: TradeDirection.values.byName(m['direction'] as String),
        lot: _d(m['lot']),
        contractSize: _d(m['contract_size']),
        openTime: DateTime.parse(m['open_time'] as String).toUtc(),
        entryPrice: _d(m['entry_price']),
        slInitial: _dNull(m['sl_initial']),
        tpInitial: _dNull(m['tp_initial']),
        groupId: m['group_id'] as String?,
        beMarked: (m['be_marked'] as bool?) ?? false,
        followedPlan: m['followed_plan'] as bool?,
        emotionBefore: m['emotion_before'] as int?,
        reason: m['reason'] as String?,
        notes: m['notes'] as String?,
        limitBreach: (m['limit_breach'] as bool?) ?? false,
        limitBreachKinds: rawKinds.map(LimitKind.values.byName).toList(),
        limitBreachReason: m['limit_breach_reason'] as String?,
        closes: closes,
        changes: changes,
        targets: targets,
        tagIds: ((m['tag_ids'] as List?) ?? const []).cast<String>(),
      );
    }).toList();

    final rules = (raw['rules'] as List).map((e) {
      final m = e as Map<String, dynamic>;
      return TradingLimitRule(
        id: m['id'] as String,
        accountId: m['account_id'] as String,
        period: LimitPeriod.values.byName(m['period'] as String),
        kind: LimitKind.values.byName(m['kind'] as String),
        value: _d(m['value']),
        enabled: (m['enabled'] as bool?) ?? true,
        warnAtPct: (m['warn_at_pct'] as int?) ?? 80,
        effectiveFrom: DateTime.parse(m['effective_from'] as String).toUtc(),
      );
    }).toList();

    return JournalData(
      profile: profile,
      accounts: accounts,
      assets: assets,
      cashFlows: cashFlows,
      trades: trades,
      tags: tags,
      rules: rules,
    );
  }

  @override
  Future<void> updateProfile(ProfileModel profile) async {
    final raw = await _readRaw();
    raw['profile'] = {
      'id': profile.id,
      'display_name': profile.displayName,
      'input_timezone': profile.inputTimezone,
      'display_timezone': profile.displayTimezone,
      'be_threshold_usd': profile.beThresholdUsd.toString(),
      'max_lot': profile.maxLot?.toString(),
    };
    await _writeRaw(raw);
  }

  @override
  Future<AccountModel> createAccount({
    required String name,
    String broker = 'XM',
    String platform = 'MT5',
    String? accountType,
    String? mt5Login,
  }) async {
    final raw = await _readRaw();
    final id = _uuid.v4();
    (raw['accounts'] as List).add({
      'id': id,
      'name': name.trim(),
      'broker': broker,
      'platform': platform,
      'account_type': accountType,
      'mt5_login': mt5Login?.trim().isEmpty == true ? null : mt5Login?.trim(),
      'currency': 'USD',
      'is_archived': false,
    });
    await _writeRaw(raw);
    return AccountModel(
      id: id,
      name: name.trim(),
      broker: broker,
      platform: platform,
      accountType: accountType,
      mt5Login: mt5Login,
    );
  }

  @override
  Future<void> updateAccount({
    required String id,
    required String name,
    String? accountType,
    String? mt5Login,
    bool? isArchived,
  }) async {
    final raw = await _readRaw();
    for (final a in (raw['accounts'] as List)) {
      final m = a as Map<String, dynamic>;
      if (m['id'] == id) {
        m['name'] = name.trim();
        m['account_type'] = accountType;
        m['mt5_login'] = mt5Login?.trim().isEmpty == true ? null : mt5Login?.trim();
        if (isArchived != null) m['is_archived'] = isArchived;
        break;
      }
    }
    await _writeRaw(raw);
  }

  @override
  Future<void> addCashFlow({
    required String accountId,
    required CashFlowType type,
    required Decimal amount,
    required DateTime occurredAt,
    String? note,
  }) async {
    final raw = await _readRaw();
    (raw['cash_flows'] as List).add({
      'id': _uuid.v4(),
      'account_id': accountId,
      'type': type.name,
      'amount': amount.toString(),
      'occurred_at': occurredAt.toUtc().toIso8601String(),
      'transfer_group_id': null,
      'note': note?.trim().isEmpty == true ? null : note?.trim(),
      'deleted_at': null,
    });
    await _writeRaw(raw);
  }

  @override
  Future<void> createTransfer({
    required String fromAccountId,
    required String toAccountId,
    required Decimal amount,
    required DateTime occurredAt,
    String? note,
  }) async {
    if (fromAccountId == toAccountId) {
      throw ArgumentError('บัญชีต้นทางและปลายทางต้องต่างกัน');
    }
    final raw = await _readRaw();
    final groupId = _uuid.v4();
    final iso = occurredAt.toUtc().toIso8601String();
    final cleanNote = note?.trim().isEmpty == true ? null : note?.trim();
    (raw['cash_flows'] as List).addAll([
      {
        'id': _uuid.v4(),
        'account_id': fromAccountId,
        'type': CashFlowType.transferOut.name,
        'amount': amount.toString(),
        'occurred_at': iso,
        'transfer_group_id': groupId,
        'note': cleanNote,
        'deleted_at': null,
      },
      {
        'id': _uuid.v4(),
        'account_id': toAccountId,
        'type': CashFlowType.transferIn.name,
        'amount': amount.toString(),
        'occurred_at': iso,
        'transfer_group_id': groupId,
        'note': cleanNote,
        'deleted_at': null,
      },
    ]);
    await _writeRaw(raw);
  }

  @override
  Future<void> deleteCashFlow(CashFlowRecord record) async {
    final raw = await _readRaw();
    final nowIso = DateTime.now().toUtc().toIso8601String();
    for (final c in (raw['cash_flows'] as List)) {
      final m = c as Map<String, dynamic>;
      if (record.transferGroupId != null &&
          m['transfer_group_id'] == record.transferGroupId) {
        m['deleted_at'] = nowIso;
      } else if (m['id'] == record.id) {
        m['deleted_at'] = nowIso;
      }
    }
    await _writeRaw(raw);
  }

  @override
  Future<AssetModel> createAsset({
    required String symbol,
    required String name,
    required Decimal contractSize,
    required int priceDecimals,
  }) async {
    final raw = await _readRaw();
    final id = _uuid.v4();
    (raw['assets'] as List).add({
      'id': id,
      'symbol': symbol.trim().toUpperCase(),
      'name': name.trim(),
      'contract_size': contractSize.toString(),
      'price_decimals': priceDecimals,
      'is_active': true,
    });
    await _writeRaw(raw);
    return AssetModel(
      id: id,
      symbol: symbol.trim().toUpperCase(),
      name: name.trim(),
      contractSize: contractSize,
      priceDecimals: priceDecimals,
    );
  }

  @override
  Future<TagRecord> createTag({
    required String name,
    required TagKind kind,
    required String color,
  }) async {
    final raw = await _readRaw();
    final id = _uuid.v4();
    (raw['tags'] as List).add({
      'id': id,
      'name': name.trim(),
      'kind': kind.name,
      'color': color,
      'is_system': false,
      'deleted_at': null,
    });
    await _writeRaw(raw);
    return TagRecord(id: id, name: name.trim(), kind: kind, color: color);
  }

  @override
  Future<void> deleteTag(String tagId) async {
    final raw = await _readRaw();
    final nowIso = DateTime.now().toUtc().toIso8601String();
    for (final t in (raw['tags'] as List)) {
      final m = t as Map<String, dynamic>;
      if (m['id'] == tagId) m['deleted_at'] = nowIso;
    }
    await _writeRaw(raw);
  }

  @override
  Future<TradeRecord> createTrade({
    required String accountId,
    required String assetId,
    required String assetSymbol,
    required TradeDirection direction,
    required Decimal lot,
    required Decimal contractSize,
    required DateTime openTime,
    required Decimal entryPrice,
    Decimal? slInitial,
    Decimal? tpInitial,
    String? groupId,
    bool? followedPlan,
    int? emotionBefore,
    String? reason,
    String? notes,
    bool limitBreach = false,
    List<LimitKind> limitBreachKinds = const [],
    String? limitBreachReason,
    List<TradeTargetRecord> targets = const [],
    List<String> tagIds = const [],
  }) async {
    final raw = await _readRaw();
    final id = _uuid.v4();

    Decimal? effectiveTp = tpInitial;
    if (targets.isNotEmpty) {
      TradeTargetRecord farthest = targets.first;
      Decimal maxDist = (farthest.price - entryPrice).abs();
      for (final t in targets.skip(1)) {
        final dist = (t.price - entryPrice).abs();
        if (dist > maxDist) {
          maxDist = dist;
          farthest = t;
        }
      }
      effectiveTp = farthest.price;
    }

    (raw['trades'] as List).insert(0, {
      'id': id,
      'account_id': accountId,
      'asset_symbol': assetSymbol,
      'direction': direction.name,
      'lot': lot.toString(),
      'contract_size': contractSize.toString(),
      'open_time': openTime.toUtc().toIso8601String(),
      'entry_price': entryPrice.toString(),
      'sl_initial': slInitial?.toString(),
      'tp_initial': effectiveTp?.toString(),
      'group_id': groupId,
      'be_marked': false,
      'followed_plan': followedPlan,
      'emotion_before': emotionBefore,
      'reason': reason?.trim().isEmpty == true ? null : reason?.trim(),
      'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      'limit_breach': limitBreach,
      'limit_breach_kinds': limitBreachKinds.map((e) => e.name).toList(),
      'limit_breach_reason': limitBreachReason,
      'closes': <Map<String, dynamic>>[],
      'changes': <Map<String, dynamic>>[],
      'targets': targets
          .map((t) => {
                'id': _uuid.v4(),
                'level': t.level,
                'price': t.price.toString(),
                'lot_planned': t.lotPlanned.toString(),
              })
          .toList(),
      'tag_ids': tagIds,
      'deleted_at': null,
    });
    await _writeRaw(raw);

    return TradeRecord(
      id: id,
      accountId: accountId,
      assetSymbol: assetSymbol,
      direction: direction,
      lot: lot,
      contractSize: contractSize,
      openTime: openTime.toUtc(),
      entryPrice: entryPrice,
      slInitial: slInitial,
      tpInitial: effectiveTp,
      groupId: groupId,
      followedPlan: followedPlan,
      emotionBefore: emotionBefore,
      reason: reason,
      notes: notes,
      limitBreach: limitBreach,
      limitBreachKinds: limitBreachKinds,
      limitBreachReason: limitBreachReason,
      targets: targets,
      tagIds: tagIds,
    );
  }

  @override
  Future<void> updateTradeMeta({
    required String tradeId,
    bool? beMarked,
    bool? followedPlan,
    int? emotionBefore,
    String? reason,
    String? notes,
    List<String>? tagIds,
    String? groupId,
  }) async {
    final raw = await _readRaw();
    for (final t in (raw['trades'] as List)) {
      final m = t as Map<String, dynamic>;
      if (m['id'] == tradeId) {
        if (beMarked != null) m['be_marked'] = beMarked;
        if (followedPlan != null) m['followed_plan'] = followedPlan;
        if (emotionBefore != null) m['emotion_before'] = emotionBefore;
        if (reason != null) m['reason'] = reason;
        if (notes != null) m['notes'] = notes;
        if (tagIds != null) m['tag_ids'] = tagIds;
        if (groupId != null) m['group_id'] = groupId;
        break;
      }
    }
    await _writeRaw(raw);
  }

  @override
  Future<void> addTradeChange({
    required String tradeId,
    required DateTime changedAt,
    required TradeChangeKind kind,
    Decimal? oldValue,
    Decimal? newValue,
    bool isBreakeven = false,
    String? note,
  }) async {
    final raw = await _readRaw();
    for (final t in (raw['trades'] as List)) {
      final m = t as Map<String, dynamic>;
      if (m['id'] == tradeId) {
        (m['changes'] as List).add({
          'id': _uuid.v4(),
          'changed_at': changedAt.toUtc().toIso8601String(),
          'kind': kind.name,
          'old_value': oldValue?.toString(),
          'new_value': newValue?.toString(),
          'is_breakeven': isBreakeven,
          'note': note?.trim().isEmpty == true ? null : note?.trim(),
          'deleted_at': null,
        });
        break;
      }
    }
    await _writeRaw(raw);
  }

  @override
  Future<void> recordTradeClose({
    required String tradeId,
    required DateTime closedAt,
    required Decimal lotClosed,
    required Decimal closePrice,
    required Decimal profit,
    required Decimal swap,
    required Decimal commission,
    required TradeCloseLabel label,
    String? note,
    bool moveSlToBe = false,
  }) async {
    final raw = await _readRaw();
    for (final t in (raw['trades'] as List)) {
      final m = t as Map<String, dynamic>;
      if (m['id'] == tradeId) {
        final tradeLot = _d(m['lot']);
        final openTime = DateTime.parse(m['open_time'] as String).toUtc();
        if (closedAt.toUtc().isBefore(openTime)) {
          throw ArgumentError('เวลาปิดต้องมากกว่าหรือเท่ากับเวลาเปิด');
        }
        final closes = (m['closes'] as List);
        Decimal alreadyClosed = Decimal.zero;
        for (final c in closes) {
          final cm = c as Map<String, dynamic>;
          if (cm['deleted_at'] == null) {
            alreadyClosed += _d(cm['lot_closed']);
          }
        }
        if (alreadyClosed + lotClosed > tradeLot) {
          throw ArgumentError('lot ที่ปิดรวมเกิน lot ของไม้');
        }

        // Atomic in-memory before persisting to SharedPreferences (Spec §14.8)
        closes.add({
          'id': _uuid.v4(),
          'closed_at': closedAt.toUtc().toIso8601String(),
          'lot_closed': lotClosed.toString(),
          'close_price': closePrice.toString(),
          'profit': profit.toString(),
          'swap': swap.toString(),
          'commission': commission.toString(),
          'label': label.name,
          'note': note?.trim().isEmpty == true ? null : note?.trim(),
          'deleted_at': null,
        });

        final remainingAfter = tradeLot - (alreadyClosed + lotClosed);
        if (moveSlToBe && remainingAfter > Decimal.zero) {
          final changes = m['changes'] as List;
          Decimal? currentSl = _dNull(m['sl_initial']);
          for (final ch in changes) {
            final chm = ch as Map<String, dynamic>;
            if (chm['deleted_at'] == null && chm['kind'] == 'sl') {
              currentSl = _dNull(chm['new_value']);
            }
          }
          changes.add({
            'id': _uuid.v4(),
            'changed_at': closedAt.toUtc().toIso8601String(),
            'kind': TradeChangeKind.sl.name,
            'old_value': currentSl?.toString(),
            'new_value': m['entry_price'].toString(),
            'is_breakeven': true,
            'note': 'ขยับ SL มา BE หลังแบ่งปิด',
            'deleted_at': null,
          });
        }
        break;
      }
    }
    await _writeRaw(raw);
  }

  @override
  Future<void> deleteTradeClose(String closeId) async {
    final raw = await _readRaw();
    final nowIso = DateTime.now().toUtc().toIso8601String();
    for (final t in (raw['trades'] as List)) {
      final m = t as Map<String, dynamic>;
      for (final c in (m['closes'] as List)) {
        final cm = c as Map<String, dynamic>;
        if (cm['id'] == closeId) cm['deleted_at'] = nowIso;
      }
    }
    await _writeRaw(raw);
  }

  @override
  Future<void> deleteTrade(String tradeId) async {
    final raw = await _readRaw();
    final nowIso = DateTime.now().toUtc().toIso8601String();
    for (final t in (raw['trades'] as List)) {
      final m = t as Map<String, dynamic>;
      if (m['id'] == tradeId) {
        m['deleted_at'] = nowIso;
        for (final c in (m['closes'] as List)) {
          (c as Map<String, dynamic>)['deleted_at'] = nowIso;
        }
        for (final ch in (m['changes'] as List)) {
          (ch as Map<String, dynamic>)['deleted_at'] = nowIso;
        }
        break;
      }
    }
    await _writeRaw(raw);
  }

  @override
  Future<void> insertTradingLimit({
    required String accountId,
    required LimitPeriod period,
    required LimitKind kind,
    required Decimal value,
    required bool enabled,
    required int warnAtPct,
    required DateTime effectiveFrom,
  }) async {
    final raw = await _readRaw();
    (raw['rules'] as List).add({
      'id': _uuid.v4(),
      'account_id': accountId,
      'period': period.name,
      'kind': kind.name,
      'value': value.toString(),
      'enabled': enabled,
      'warn_at_pct': warnAtPct,
      'effective_from': effectiveFrom.toUtc().toIso8601String(),
    });
    await _writeRaw(raw);
  }
}
