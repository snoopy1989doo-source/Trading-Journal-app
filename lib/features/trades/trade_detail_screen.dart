import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../core/data/journal_models.dart';
import '../../core/data/journal_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/state_views.dart';
import 'close_trade_sheet.dart';
import 'move_sl_dialog.dart';
import 'open_trade_sheet.dart';
import 'trade_ui_helpers.dart';

class TradeDetailScreen extends ConsumerWidget {
  const TradeDetailScreen({super.key, required this.tradeId});

  final String tradeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncData = ref.watch(journalDataProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('รายละเอียดไม้เทรด'),
        actions: [
          if (asyncData.valueOrNull != null)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: 'ลบไม้นี้',
              onPressed: () => _confirmDeleteTrade(context, ref),
            ),
        ],
      ),
      body: asyncData.when(
        loading: () => const AppLoadingSkeleton(itemCount: 4),
        error: (err, _) => AppErrorView(
          message: err.toString(),
          onRetry: () => ref.read(journalDataProvider.notifier).refresh(),
        ),
        data: (data) {
          TradeRecord? trade;
          for (final t in data.trades) {
            if (t.id == tradeId) {
              trade = t;
              break;
            }
          }
          if (trade == null) {
            return AppEmptyView(
              icon: Icons.receipt_long_outlined,
              title: 'ไม่พบข้อมูลไม้เทรดนี้',
              subtitle: 'ไม้นี้อาจถูกลบไปแล้ว',
              actionLabel: 'กลับหน้าก่อน',
              onAction: () => Navigator.of(context).pop(),
            );
          }
          return _TradeDetailBody(data: data, trade: trade);
        },
      ),
    );
  }

  Future<void> _confirmDeleteTrade(BuildContext context, WidgetRef ref) async {
    final c = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.bgSurface,
        surfaceTintColor: Colors.transparent,
        title: const Text('ยืนยันลบไม้เทรด'),
        content: const Text(
          'ต้องการลบไม้นี้ใช่หรือไม่? ข้อมูลการปิดไม้และสถิติที่เกี่ยวข้องจะถูกซ่อนออกจากพอร์ต',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.statusHit,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ลบไม้นี้'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(journalDataProvider.notifier)
          .runMutation((repo) => repo.deleteTrade(tradeId));
      if (context.mounted) Navigator.of(context).pop();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ลบไม่สำเร็จ: $e')),
        );
      }
    }
  }
}

class _TradeDetailBody extends ConsumerWidget {
  const _TradeDetailBody({required this.data, required this.trade});

  final JournalData data;
  final TradeRecord trade;

  int get _priceDecimals {
    for (final a in data.assets) {
      if (a.symbol == trade.assetSymbol) return a.priceDecimals;
    }
    return 2;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final loc = ref.watch(displayLocationProvider);
    final decimals = _priceDecimals;

    String accountName = 'บัญชี';
    for (final a in data.accounts) {
      if (a.id == trade.accountId) {
        accountName = a.name;
        break;
      }
    }

    final riskUsd = TradeCalculator.riskUsd(trade);
    final rMultiple = TradeCalculator.rMultiple(trade);
    final plannedRR = TradeCalculator.plannedRR(trade);
    final balanceAtOpen = PortfolioCalculator.balanceAt(
      at: trade.openTime,
      cashFlows: data.cashFlows,
      trades: data.trades,
      accountId: trade.accountId,
      inclusiveCloses: false,
    );
    final riskPct = TradeCalculator.riskPct(
      trade,
      balanceAtOpenTime: balanceAtOpen,
    );

    final siblings = trade.groupId == null
        ? const <TradeRecord>[]
        : data.trades
            .where(
              (t) =>
                  !t.isDeleted &&
                  t.groupId == trade.groupId &&
                  t.id != trade.id,
            )
            .toList();

    final timeline = _buildTimeline(trade, siblings, decimals);

    final tagById = {for (final t in data.tags) t.id: t};
    final attachedTags = trade.tagIds
        .map((id) => tagById[id])
        .whereType<TagRecord>()
        .toList();

    final hasCloses = trade.activeCloses.isNotEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        // Summary Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(trade.assetSymbol, style: text.titleLarge),
                          DirectionBadge(direction: trade.direction),
                          _StatusPill(isOpen: trade.isOpen),
                          if (trade.limitBreach) const BreachBadge(),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '$accountName · เปิด ${AppFormatters.thaiDateTime(trade.openTime, loc)}',
                  style: text.bodySmall?.copyWith(color: c.textSecondary),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (trade.isClosed && trade.closeTime != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'ปิดครบ ${AppFormatters.thaiDateTime(trade.closeTime!, loc)}',
                    style: text.bodySmall?.copyWith(color: c.textSecondary),
                  ),
                ],

                if (trade.limitBreach &&
                    trade.limitBreachReason != null &&
                    trade.limitBreachReason!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.pnlLossBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: c.statusHit),
                    ),
                    child: Text(
                      'เหตุผลฝ่าฝืนกฎ: ${trade.limitBreachReason}',
                      style: text.bodySmall?.copyWith(color: c.textPrimary),
                    ),
                  ),
                ],

                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 14),

                // Net P&L + Lot
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasCloses
                                ? (trade.isOpen
                                    ? 'กำไรสุทธิที่รับรู้แล้ว'
                                    : 'กำไรสุทธิรวม (Net P&L)')
                                : 'ขนาดไม้ (Lot)',
                            style: text.bodySmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            hasCloses
                                ? AppFormatters.signedUsd(trade.netPnl)
                                : '${formatLot(trade.lot)} lot',
                            style: AppTheme.tabular(
                              text.headlineMedium!.copyWith(
                                color: hasCloses
                                    ? pnlColor(trade.netPnl, c)
                                    : c.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          trade.isOpen && trade.lotClosedTotal > Decimal.zero
                              ? 'เหลือ ${formatLot(trade.lotRemaining)} / ${formatLot(trade.lot)} lot'
                              : '${formatLot(trade.lot)} lot',
                          style: AppTheme.tabular(
                            text.bodyMedium!.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          trade.avgClosePrice != null
                              ? '${formatPrice(trade.entryPrice, decimals: decimals)} → ${formatPrice(trade.avgClosePrice, decimals: decimals)}'
                              : 'เข้า ${formatPrice(trade.entryPrice, decimals: decimals)}',
                          style: AppTheme.tabular(
                            text.bodySmall!.copyWith(color: c.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                if (hasCloses) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 16,
                    runSpacing: 4,
                    children: [
                      _MiniStat(
                        label: 'Profit',
                        value: AppFormatters.signedUsd(trade.profit),
                      ),
                      _MiniStat(
                        label: 'Swap',
                        value: AppFormatters.signedUsd(trade.swap),
                      ),
                      _MiniStat(
                        label: 'Comm',
                        value: AppFormatters.signedUsd(trade.commission),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 10),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    _MiniStat(
                      label: 'SL ปัจจุบัน',
                      value: trade.currentSl == null
                          ? '—'
                          : '${formatPrice(trade.currentSl, decimals: decimals)}${trade.currentSl == trade.entryPrice ? ' (BE)' : ''}',
                    ),
                    _MiniStat(
                      label: 'TP เป้าหมาย',
                      value: formatPrice(
                        trade.effectiveTpInitial,
                        decimals: decimals,
                      ),
                    ),
                  ],
                ),

                // Quick actions for open trade
                if (trade.isOpen) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: () => showMoveSlDialog(context, ref, trade),
                          child: const Text(
                            'ขยับ SL/BE',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: () => showOpenTradeSheet(
                            context,
                            ref,
                            scaleInFrom: trade,
                          ),
                          child: const Text(
                            'เปิดเพิ่ม',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: () =>
                              showCloseTradeSheet(context, ref, trade),
                          child: const Text(
                            'ปิดไม้',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Risk & R Metrics (2x2 Grid)
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                label: 'Risk (USD)',
                value: AppFormatters.usd(riskUsd),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricTile(
                label: 'R-Multiple',
                value: AppFormatters.ratio(rMultiple, signed: true, suffix: 'R'),
                valueColor: rMultiple == null
                    ? null
                    : (rMultiple > 0
                        ? c.pnlProfit
                        : (rMultiple < 0 ? c.pnlLoss : c.pnlBreakeven)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                label: 'Planned R:R',
                value: AppFormatters.ratio(plannedRR, suffix: 'R'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricTile(
                label: 'Risk %',
                value: AppFormatters.percent(riskPct),
              ),
            ),
          ],
        ),

        // Planned Targets (if any)
        if (trade.activeTargets.isNotEmpty) ...[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('แผนแบ่งปิด (Targets)', style: text.titleMedium),
                  const SizedBox(height: 10),
                  ...trade.activeTargets.map((t) {
                    final reached = CloseHelper.isTargetReached(trade, t.level);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Icon(
                            reached
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            size: 18,
                            color: reached ? c.brandPrimary : c.textMuted,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'TP${t.level}',
                            style: text.labelLarge?.copyWith(
                              color: c.brandPrimary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '@ ${formatPrice(t.price, decimals: decimals)} · ${formatLot(t.lotPlanned)} lot',
                              style: AppTheme.tabular(text.bodyMedium!),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            reached ? 'ปิดถึงแล้ว' : 'รอเป้า',
                            style: text.labelMedium?.copyWith(
                              color: reached ? c.brandPrimary : c.textMuted,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ],

        // Chronological Timeline
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ไทม์ไลน์เหตุการณ์', style: text.titleMedium),
                const SizedBox(height: 12),
                ...List.generate(timeline.length, (idx) {
                  final item = timeline[idx];
                  final isLast = idx == timeline.length - 1;
                  return _TimelineTile(
                    item: item,
                    isLast: isLast,
                    timeText: AppFormatters.thaiDateTime(item.timestamp, loc),
                    onTapSibling: item.siblingTradeId == null
                        ? null
                        : () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => TradeDetailScreen(
                                  tradeId: item.siblingTradeId!,
                                ),
                              ),
                            );
                          },
                    onDeleteClose: item.closeRecord == null
                        ? null
                        : () => _confirmDeleteClose(
                              context,
                              ref,
                              item.closeRecord!,
                            ),
                  );
                }),
              ],
            ),
          ),
        ),

        // BE manual toggle
        const SizedBox(height: 14),
        Card(
          child: SwitchListTile(
            value: trade.beMarked,
            title: Text('นับเป็นจุดคุ้มทุน (BE)', style: text.titleMedium),
            subtitle: Text(
              'บังคับจัดผลลัพธ์ไม้นี้เป็น Break-even ในสถิติ',
              style: text.bodySmall,
            ),
            onChanged: (v) async {
              try {
                await ref.read(journalDataProvider.notifier).runMutation(
                      (repo) => repo.updateTradeMeta(
                        tradeId: trade.id,
                        beMarked: v,
                      ),
                    );
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('อัปเดตไม่สำเร็จ: $e')),
                  );
                }
              }
            },
          ),
        ),

        // Tags Editor
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('แท็ก', style: text.titleMedium)),
                    TextButton.icon(
                      onPressed: () => _openTagsEditor(context, ref),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('แก้ไขแท็ก'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (attachedTags.isEmpty)
                  Text(
                    'ยังไม่ได้ติดแท็ก',
                    style: text.bodySmall?.copyWith(color: c.textMuted),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: attachedTags
                        .map((tag) => TagChipBadge(tag: tag))
                        .toList(),
                  ),
              ],
            ),
          ),
        ),

        // Reason & Notes
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('เหตุผล & บันทึก', style: text.titleMedium),
                    ),
                    TextButton.icon(
                      onPressed: () => _openNotesEditor(context, ref),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('แก้ไข'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'เหตุผลในการเข้าไม้',
                  style: text.labelMedium?.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: 2),
                Text(
                  (trade.reason == null || trade.reason!.trim().isEmpty)
                      ? '—'
                      : trade.reason!,
                  style: text.bodyMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  'บันทึกเพิ่มเติม',
                  style: text.labelMedium?.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: 2),
                Text(
                  (trade.notes == null || trade.notes!.trim().isEmpty)
                      ? '—'
                      : trade.notes!,
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<_TimelineEvent> _buildTimeline(
    TradeRecord trade,
    List<TradeRecord> siblings,
    int decimals,
  ) {
    final items = <_TimelineEvent>[];

    // 1. Open event
    final slTpInfo = [
      if (trade.slInitial != null)
        'SL ${formatPrice(trade.slInitial, decimals: decimals)}',
      if (trade.effectiveTpInitial != null)
        'TP ${formatPrice(trade.effectiveTpInitial, decimals: decimals)}',
    ].join(' · ');

    items.add(
      _TimelineEvent(
        timestamp: trade.openTime,
        kind: _TimelineKind.open,
        title:
            'เปิดไม้ ${formatLot(trade.lot)} lot @ ${formatPrice(trade.entryPrice, decimals: decimals)}',
        subtitle: slTpInfo.isEmpty ? null : slTpInfo,
      ),
    );

    // 2. Scale-in siblings in same groupId
    for (final s in siblings) {
      items.add(
        _TimelineEvent(
          timestamp: s.openTime,
          kind: _TimelineKind.scaleIn,
          title:
              'เปิดเพิ่ม (Scale-in) ${formatLot(s.lot)} lot @ ${formatPrice(s.entryPrice, decimals: decimals)}',
          subtitle: s.isClosed
              ? 'ปิดแล้ว · ${AppFormatters.signedUsd(s.netPnl)}'
              : 'ยังถืออยู่ (${formatLot(s.lotRemaining)} lot)',
          siblingTradeId: s.id,
        ),
      );
    }

    // 3. SL / BE / TP changes
    for (final ch in trade.activeChanges) {
      final isSl = ch.kind == TradeChangeKind.sl;
      final title = ch.isBreakeven
          ? 'ขยับ SL เป็น BE @ ${formatPrice(ch.newValue, decimals: decimals)}'
          : 'ขยับ ${isSl ? 'SL' : 'TP'}: ${formatPrice(ch.oldValue, decimals: decimals)} → ${formatPrice(ch.newValue, decimals: decimals)}';
      items.add(
        _TimelineEvent(
          timestamp: ch.changedAt,
          kind: ch.isBreakeven ? _TimelineKind.be : _TimelineKind.change,
          title: title,
          subtitle: ch.note,
        ),
      );
    }

    // 4. Partial & Final closes
    Decimal cumClosed = Decimal.zero;
    for (final cl in trade.activeCloses) {
      cumClosed += cl.lotClosed;
      final isFinal = cumClosed >= trade.lot;
      final prefix = isFinal ? 'ปิดครบไม้' : 'แบ่งปิด';
      items.add(
        _TimelineEvent(
          timestamp: cl.closedAt,
          kind: isFinal ? _TimelineKind.finalClose : _TimelineKind.partialClose,
          title:
              '$prefix (${closeLabelThai(cl.label)}) · ${formatLot(cl.lotClosed)} lot @ ${formatPrice(cl.closePrice, decimals: decimals)}',
          subtitle: cl.note,
          pnl: cl.netPnl,
          closeRecord: cl,
        ),
      );
    }

    items.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return items;
  }

  Future<void> _confirmDeleteClose(
    BuildContext context,
    WidgetRef ref,
    TradeCloseRecord closeRecord,
  ) async {
    final c = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.bgSurface,
        surfaceTintColor: Colors.transparent,
        title: const Text('ลบรายการปิดไม้นี้'),
        content: Text(
          'ต้องการลบรายการปิด ${formatLot(closeRecord.lotClosed)} lot (${AppFormatters.signedUsd(closeRecord.netPnl)}) ใช่หรือไม่?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.statusHit,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ลบรายการ'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(journalDataProvider.notifier)
          .runMutation((repo) => repo.deleteTradeClose(closeRecord.id));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('ลบไม่สำเร็จ: $e')),
        );
      }
    }
  }

  Future<void> _openTagsEditor(BuildContext context, WidgetRef ref) async {
    final c = context.colors;
    final selected = Set<String>.from(trade.tagIds);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: c.bgSurface,
          surfaceTintColor: Colors.transparent,
          title: const Text('แก้ไขแท็ก'),
          content: SizedBox(
            width: 340,
            child: data.tags.isEmpty
                ? const Text('ยังไม่มีแท็กในระบบ')
                : SingleChildScrollView(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: data.tags.map((tag) {
                        final isOn = selected.contains(tag.id);
                        return FilterChip(
                          selected: isOn,
                          avatar: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: parseHexColor(tag.color, c.textSecondary),
                              shape: BoxShape.circle,
                            ),
                          ),
                          label: Text(tag.name),
                          onSelected: (v) {
                            setLocal(() {
                              if (v) {
                                selected.add(tag.id);
                              } else {
                                selected.remove(tag.id);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('ยกเลิก'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('บันทึก'),
            ),
          ],
        ),
      ),
    );

    if (saved != true || !context.mounted) return;
    try {
      await ref.read(journalDataProvider.notifier).runMutation(
            (repo) => repo.updateTradeMeta(
              tradeId: trade.id,
              tagIds: selected.toList(),
            ),
          );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('บันทึกแท็กไม่สำเร็จ: $e')),
        );
      }
    }
  }

  Future<void> _openNotesEditor(BuildContext context, WidgetRef ref) async {
    final c = context.colors;
    final reasonCtrl = TextEditingController(text: trade.reason ?? '');
    final notesCtrl = TextEditingController(text: trade.notes ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.bgSurface,
        surfaceTintColor: Colors.transparent,
        title: const Text('แก้ไขเหตุผลและบันทึก'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: reasonCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'เหตุผลในการเข้าไม้',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'บันทึกเพิ่มเติม',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('บันทึก'),
          ),
        ],
      ),
    );

    final newReason = reasonCtrl.text.trim();
    final newNotes = notesCtrl.text.trim();
    reasonCtrl.dispose();
    notesCtrl.dispose();

    if (saved != true || !context.mounted) return;
    try {
      await ref.read(journalDataProvider.notifier).runMutation(
            (repo) => repo.updateTradeMeta(
              tradeId: trade.id,
              reason: newReason,
              notes: newNotes,
            ),
          );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('บันทึกไม่สำเร็จ: $e')),
        );
      }
    }
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.isOpen});

  final bool isOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isOpen ? c.brandSubtle : c.bgElevated,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isOpen ? c.brandPrimary.withAlpha(128) : c.borderSubtle,
        ),
      ),
      child: Text(
        isOpen ? 'ถืออยู่' : 'ปิดแล้ว',
        style: text.labelMedium?.copyWith(
          color: isOpen ? c.brandPrimary : c.textSecondary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label: ', style: text.bodySmall?.copyWith(color: c.textMuted)),
        Text(
          value,
          style: AppTheme.tabular(
            text.bodySmall!.copyWith(
              color: c.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: text.bodySmall?.copyWith(color: c.textSecondary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: AppTheme.tabular(
                text.titleMedium!.copyWith(
                  color: valueColor ?? c.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

enum _TimelineKind { open, scaleIn, change, be, partialClose, finalClose }

class _TimelineEvent {
  const _TimelineEvent({
    required this.timestamp,
    required this.kind,
    required this.title,
    this.subtitle,
    this.pnl,
    this.siblingTradeId,
    this.closeRecord,
  });

  final DateTime timestamp;
  final _TimelineKind kind;
  final String title;
  final String? subtitle;
  final Decimal? pnl;
  final String? siblingTradeId;
  final TradeCloseRecord? closeRecord;
}

class _TimelineTile extends StatelessWidget {
  const _TimelineTile({
    required this.item,
    required this.isLast,
    required this.timeText,
    this.onTapSibling,
    this.onDeleteClose,
  });

  final _TimelineEvent item;
  final bool isLast;
  final String timeText;
  final VoidCallback? onTapSibling;
  final VoidCallback? onDeleteClose;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    final Color dotColor = switch (item.kind) {
      _TimelineKind.open => c.brandPrimary,
      _TimelineKind.scaleIn => c.infoAccent,
      _TimelineKind.be => c.infoAccent,
      _TimelineKind.change => c.textSecondary,
      _TimelineKind.partialClose || _TimelineKind.finalClose =>
        item.pnl != null ? pnlColor(item.pnl!, c) : c.textSecondary,
    };

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 22,
            child: Column(
              children: [
                const SizedBox(height: 5),
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: c.borderSubtle,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
              child: InkWell(
                onTap: onTapSibling,
                borderRadius: BorderRadius.circular(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                timeText,
                                style: AppTheme.tabular(
                                  text.labelMedium!.copyWith(
                                    color: c.textMuted,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.title,
                                style: AppTheme.tabular(
                                  text.bodyMedium!.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (item.pnl != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            AppFormatters.signedUsd(item.pnl),
                            style: AppTheme.tabular(
                              text.bodyMedium!.copyWith(
                                color: pnlColor(item.pnl!, c),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                        if (onDeleteClose != null)
                          IconButton(
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            padding: const EdgeInsets.only(left: 4),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: c.textMuted,
                            ),
                            tooltip: 'ลบรายการปิดนี้',
                            onPressed: onDeleteClose,
                          ),
                        if (onTapSibling != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 4, top: 2),
                            child: Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: c.textMuted,
                            ),
                          ),
                      ],
                    ),
                    if (item.subtitle != null &&
                        item.subtitle!.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.subtitle!,
                        style: text.bodySmall?.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
