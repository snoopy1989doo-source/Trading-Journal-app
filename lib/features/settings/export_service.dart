import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:trading_stats/trading_stats.dart';

import '../../core/data/journal_models.dart';
import 'export_platform_stub.dart'
    if (dart.library.io) 'export_platform_io.dart' as platform_export;
import 'export_platform_stub.dart' show ExportDeliveryMethod;

export 'export_platform_stub.dart' show ExportDeliveryMethod;

/// Spec §10 & §11 data export helpers (CSV trades + closes summary & full JSON backup).
/// All monetary figures are serialized via [Decimal.toString] — never `double`.
class JournalExportService {
  const JournalExportService._();

  static String _csvCell(Object? value) {
    final raw = value?.toString() ?? '';
    if (raw.contains(',') ||
        raw.contains('"') ||
        raw.contains('\n') ||
        raw.contains('\r')) {
      return '"${raw.replaceAll('"', '""')}"';
    }
    return raw;
  }

  static String _formatTs(DateTime? utc, tz.Location loc) {
    if (utc == null) return '';
    final z = tz.TZDateTime.from(utc.toUtc(), loc);
    return DateFormat('yyyy-MM-dd HH:mm:ss').format(z);
  }

  static String _fileTimestamp() {
    return DateFormat('yyyyMMdd_HHmmss').format(DateTime.now().toUtc());
  }

  /// Builds CSV containing all trades with aggregated closes summary.
  static String buildTradesCsv(JournalData data, tz.Location loc) {
    final accById = {for (final a in data.accounts) a.id: a.name};
    final tagById = {for (final t in data.tags) t.id: t.name};

    final buf = StringBuffer();
    buf.writeln([
      'trade_id',
      'account',
      'asset',
      'direction',
      'lot',
      'lot_closed',
      'lot_remaining',
      'status',
      'open_time',
      'close_time',
      'entry_price',
      'avg_close_price',
      'sl_initial',
      'current_sl',
      'tp_initial',
      'profit_usd',
      'swap_usd',
      'commission_usd',
      'net_pnl_usd',
      'outcome',
      'followed_plan',
      'emotion_before',
      'be_marked',
      'limit_breach',
      'closes_count',
      'closes_summary',
      'tags',
      'reason',
      'notes',
    ].join(','));

    final sortedTrades = [...data.trades]
      ..sort((a, b) => b.openTime.compareTo(a.openTime));

    for (final t in sortedTrades) {
      final outcome = TradeCalculator.outcome(
            t,
            beThresholdUsd: data.profile.beThresholdUsd,
          )?.name ??
          'open';

      final closesSummary = t.activeCloses
          .map(
            (c) =>
                '${c.label.name}:${c.lotClosed}@${c.closePrice}(${c.netPnl.toStringAsFixed(2)})',
          )
          .join(' | ');

      final tagNames = t.tagIds
          .map((id) => tagById[id])
          .whereType<String>()
          .join('; ');

      final row = [
        t.id,
        accById[t.accountId] ?? t.accountId,
        t.assetSymbol,
        t.direction.name,
        t.lot.toString(),
        t.lotClosedTotal.toString(),
        t.lotRemaining.toString(),
        t.isClosed ? 'closed' : 'open',
        _formatTs(t.openTime, loc),
        _formatTs(t.closeTime, loc),
        t.entryPrice.toString(),
        t.avgClosePrice?.toString() ?? '',
        t.slInitial?.toString() ?? '',
        t.currentSl?.toString() ?? '',
        t.effectiveTpInitial?.toString() ?? '',
        t.profit.toStringAsFixed(2),
        t.swap.toStringAsFixed(2),
        t.commission.toStringAsFixed(2),
        t.netPnl.toStringAsFixed(2),
        outcome,
        t.followedPlan == null ? '' : (t.followedPlan! ? 'yes' : 'no'),
        t.emotionBefore?.toString() ?? '',
        t.beMarked ? 'yes' : 'no',
        t.limitBreach ? 'yes' : 'no',
        t.activeCloses.length.toString(),
        closesSummary,
        tagNames,
        t.reason ?? '',
        t.notes ?? '',
      ].map(_csvCell).join(',');

      buf.writeln(row);
    }

    return buf.toString();
  }

  /// Builds full JSON backup of profile, accounts, assets, cash_flows, trades, tags, and rules.
  static String buildFullJsonBackup(JournalData data) {
    final payload = {
      'schema_version': 1,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'profile': {
        'id': data.profile.id,
        'display_name': data.profile.displayName,
        'input_timezone': data.profile.inputTimezone,
        'display_timezone': data.profile.displayTimezone,
        'be_threshold_usd': data.profile.beThresholdUsd.toString(),
        'max_lot': data.profile.maxLot?.toString(),
      },
      'accounts': data.accounts
          .map(
            (a) => {
              'id': a.id,
              'name': a.name,
              'broker': a.broker,
              'platform': a.platform,
              'account_type': a.accountType,
              'mt5_login': a.mt5Login,
              'currency': a.currency,
              'is_archived': a.isArchived,
            },
          )
          .toList(),
      'assets': data.assets
          .map(
            (a) => {
              'id': a.id,
              'symbol': a.symbol,
              'name': a.name,
              'contract_size': a.contractSize.toString(),
              'price_decimals': a.priceDecimals,
              'is_active': a.isActive,
            },
          )
          .toList(),
      'cash_flows': data.cashFlows
          .map(
            (cf) => {
              'id': cf.id,
              'account_id': cf.accountId,
              'type': cf.type.name,
              'amount': cf.amount.toString(),
              'occurred_at': cf.occurredAt.toUtc().toIso8601String(),
              'transfer_group_id': cf.transferGroupId,
              'note': cf.note,
            },
          )
          .toList(),
      'tags': data.tags
          .map(
            (t) => {
              'id': t.id,
              'name': t.name,
              'kind': t.kind.name,
              'color': t.color,
              'is_system': t.isSystem,
            },
          )
          .toList(),
      'rules': data.rules
          .map(
            (r) => {
              'id': r.id,
              'account_id': r.accountId,
              'period': r.period.name,
              'kind': r.kind.name,
              'value': r.value.toString(),
              'enabled': r.enabled,
              'warn_at_pct': r.warnAtPct,
              'effective_from': r.effectiveFrom.toUtc().toIso8601String(),
            },
          )
          .toList(),
      'trades': data.trades
          .map(
            (t) => {
              'id': t.id,
              'account_id': t.accountId,
              'asset_symbol': t.assetSymbol,
              'direction': t.direction.name,
              'lot': t.lot.toString(),
              'contract_size': t.contractSize.toString(),
              'open_time': t.openTime.toUtc().toIso8601String(),
              'entry_price': t.entryPrice.toString(),
              'sl_initial': t.slInitial?.toString(),
              'tp_initial': t.tpInitial?.toString(),
              'group_id': t.groupId,
              'be_marked': t.beMarked,
              'followed_plan': t.followedPlan,
              'emotion_before': t.emotionBefore,
              'reason': t.reason,
              'notes': t.notes,
              'limit_breach': t.limitBreach,
              'limit_breach_kinds':
                  t.limitBreachKinds.map((k) => k.name).toList(),
              'limit_breach_reason': t.limitBreachReason,
              'tag_ids': t.tagIds,
              'targets': t.activeTargets
                  .map(
                    (tg) => {
                      'id': tg.id,
                      'level': tg.level,
                      'price': tg.price.toString(),
                      'lot_planned': tg.lotPlanned.toString(),
                    },
                  )
                  .toList(),
              'changes': t.activeChanges
                  .map(
                    (ch) => {
                      'id': ch.id,
                      'changed_at': ch.changedAt.toUtc().toIso8601String(),
                      'kind': ch.kind.name,
                      'old_value': ch.oldValue?.toString(),
                      'new_value': ch.newValue?.toString(),
                      'is_breakeven': ch.isBreakeven,
                      'note': ch.note,
                    },
                  )
                  .toList(),
              'closes': t.activeCloses
                  .map(
                    (cl) => {
                      'id': cl.id,
                      'closed_at': cl.closedAt.toUtc().toIso8601String(),
                      'lot_closed': cl.lotClosed.toString(),
                      'close_price': cl.closePrice.toString(),
                      'profit': cl.profit.toString(),
                      'swap': cl.swap.toString(),
                      'commission': cl.commission.toString(),
                      'net_pnl': cl.netPnl.toString(),
                      'label': cl.label.name,
                      'note': cl.note,
                    },
                  )
                  .toList(),
            },
          )
          .toList(),
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static Future<ExportDeliveryMethod> exportTradesCsv(
    JournalData data,
    tz.Location loc,
  ) {
    final csv = buildTradesCsv(data, loc);
    return platform_export.deliverExportFile(
      content: csv,
      fileName: 'trading_journal_trades_${_fileTimestamp()}.csv',
      mimeType: 'text/csv',
      subject: 'Trading Journal — Trades CSV Export',
    );
  }

  static Future<ExportDeliveryMethod> exportFullJson(JournalData data) {
    final jsonStr = buildFullJsonBackup(data);
    return platform_export.deliverExportFile(
      content: jsonStr,
      fileName: 'trading_journal_backup_${_fileTimestamp()}.json',
      mimeType: 'application/json',
      subject: 'Trading Journal — Full JSON Backup',
    );
  }
}
