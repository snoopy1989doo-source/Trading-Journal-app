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
import 'trade_detail_screen.dart';
import 'trade_ui_helpers.dart';

class TradesScreen extends ConsumerStatefulWidget {
  const TradesScreen({super.key});

  @override
  ConsumerState<TradesScreen> createState() => _TradesScreenState();
}

class _TradesScreenState extends ConsumerState<TradesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  String? _selectedAssetSymbol;
  String? _selectedTagId;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final asyncData = ref.watch(journalDataProvider);
    final selectedAccountId = ref.watch(selectedAccountIdProvider);

    final data = asyncData.valueOrNull;
    final filtered = data == null
        ? const <TradeRecord>[]
        : _applyFilters(data.trades, selectedAccountId);
    final openTrades = filtered.where((t) => t.isOpen).toList()
      ..sort((a, b) => b.openTime.compareTo(a.openTime));
    final closedTrades = filtered.where((t) => t.isClosed).toList()
      ..sort((a, b) {
        final ta = a.closeTime ?? a.openTime;
        final tb = b.closeTime ?? b.openTime;
        return tb.compareTo(ta);
      });

    return Column(
      children: [
        Material(
          color: c.bgSurface,
          child: TabBar(
            controller: _tabCtrl,
            indicatorColor: c.brandPrimary,
            labelColor: c.brandPrimary,
            unselectedLabelColor: c.textSecondary,
            dividerColor: c.borderSubtle,
            tabs: [
              Tab(text: 'ที่ถืออยู่ (${openTrades.length})'),
              Tab(text: 'ปิดแล้ว (${closedTrades.length})'),
            ],
          ),
        ),
        if (data != null) _buildFilterBar(context, data, selectedAccountId),
        Expanded(
          child: asyncData.when(
            loading: () => const AppLoadingSkeleton(itemCount: 4),
            error: (err, _) => AppErrorView(
              message: err.toString(),
              onRetry: () => ref.read(journalDataProvider.notifier).refresh(),
            ),
            data: (d) => TabBarView(
              controller: _tabCtrl,
              children: [
                _TradeListTab(
                  data: d,
                  trades: openTrades,
                  isOpenTab: true,
                  selectedAccountId: selectedAccountId,
                  onRefresh: () =>
                      ref.read(journalDataProvider.notifier).refresh(),
                  onOpenNew: () => showOpenTradeSheet(context, ref),
                ),
                _TradeListTab(
                  data: d,
                  trades: closedTrades,
                  isOpenTab: false,
                  selectedAccountId: selectedAccountId,
                  onRefresh: () =>
                      ref.read(journalDataProvider.notifier).refresh(),
                  onOpenNew: () => showOpenTradeSheet(context, ref),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<TradeRecord> _applyFilters(
    List<TradeRecord> trades,
    String? selectedAccountId,
  ) {
    return trades.where((t) {
      if (t.isDeleted) return false;
      if (selectedAccountId != null && t.accountId != selectedAccountId) {
        return false;
      }
      if (_selectedAssetSymbol != null &&
          t.assetSymbol != _selectedAssetSymbol) {
        return false;
      }
      if (_selectedTagId != null && !t.tagIds.contains(_selectedTagId)) {
        return false;
      }
      return true;
    }).toList();
  }

  Widget _buildFilterBar(
    BuildContext context,
    JournalData data,
    String? selectedAccountId,
  ) {
    final c = context.colors;
    final activeAccounts = data.activeAccounts;
    final assetSymbols = {
      ...data.assets.where((a) => a.isActive).map((a) => a.symbol),
      ...data.trades.map((t) => t.assetSymbol),
    }.toList()
      ..sort();

    final hasLocalFilter =
        _selectedAssetSymbol != null || _selectedTagId != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: c.bgCanvas,
        border: Border(bottom: BorderSide(color: c.borderSubtle)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            // Account filter (synced with selectedAccountIdProvider)
            _FilterDropdown<String?>(
              label: 'บัญชี',
              value: activeAccounts.any((a) => a.id == selectedAccountId)
                  ? selectedAccountId
                  : null,
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('ทุกบัญชี'),
                ),
                ...activeAccounts.map(
                  (a) => DropdownMenuItem<String?>(
                    value: a.id,
                    child: Text(
                      a.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged: (v) {
                ref.read(selectedAccountIdProvider.notifier).state = v;
              },
            ),
            const SizedBox(width: 8),

            // Asset filter
            _FilterDropdown<String?>(
              label: 'สินทรัพย์',
              value: assetSymbols.contains(_selectedAssetSymbol)
                  ? _selectedAssetSymbol
                  : null,
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('ทุกสินทรัพย์'),
                ),
                ...assetSymbols.map(
                  (sym) => DropdownMenuItem<String?>(
                    value: sym,
                    child: Text(sym),
                  ),
                ),
              ],
              onChanged: (v) => setState(() => _selectedAssetSymbol = v),
            ),
            const SizedBox(width: 8),

            // Tag filter
            _FilterDropdown<String?>(
              label: 'แท็ก',
              value: data.tags.any((t) => t.id == _selectedTagId)
                  ? _selectedTagId
                  : null,
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('ทุกแท็ก'),
                ),
                ...data.tags.map(
                  (tag) => DropdownMenuItem<String?>(
                    value: tag.id,
                    child: Text(
                      tag.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged: (v) => setState(() => _selectedTagId = v),
            ),

            if (hasLocalFilter) ...[
              const SizedBox(width: 8),
              ActionChip(
                backgroundColor: c.bgElevated,
                side: BorderSide(color: c.borderSubtle),
                avatar: Icon(Icons.close_rounded, size: 16, color: c.textSecondary),
                label: const Text('ล้างตัวกรอง'),
                onPressed: () {
                  setState(() {
                    _selectedAssetSymbol = null;
                    _selectedTagId = null;
                  });
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterDropdown<T> extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final isActive = value != null;

    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(
          color: isActive ? c.brandSubtle : c.bgSurface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive ? c.brandPrimary : c.borderSubtle,
          ),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            isDense: true,
            dropdownColor: c.bgElevated,
            style: text.bodySmall?.copyWith(
              color: isActive ? c.brandPrimary : c.textPrimary,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
            ),
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: isActive ? c.brandPrimary : c.textSecondary,
            ),
            items: items,
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

class _TradeListTab extends ConsumerWidget {
  const _TradeListTab({
    required this.data,
    required this.trades,
    required this.isOpenTab,
    required this.selectedAccountId,
    required this.onRefresh,
    required this.onOpenNew,
  });

  final JournalData data;
  final List<TradeRecord> trades;
  final bool isOpenTab;
  final String? selectedAccountId;
  final Future<void> Function() onRefresh;
  final VoidCallback onOpenNew;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (trades.isEmpty) {
      return AppEmptyView(
        icon: isOpenTab
            ? Icons.candlestick_chart_outlined
            : Icons.history_rounded,
        title: isOpenTab ? 'ไม่มีไม้ที่ถืออยู่' : 'ยังไม่มีไม้ที่ปิดแล้ว',
        subtitle: isOpenTab
            ? 'เริ่มบันทึกไม้ใหม่เมื่อเข้าเทรดตามแผนของคุณ'
            : 'ไม้ที่ปิดครบ Lot แล้วจะแสดงสรุปผลที่นี่',
        actionLabel: isOpenTab ? 'เปิดไม้ใหม่' : null,
        onAction: isOpenTab ? onOpenNew : null,
      );
    }

    final accById = {for (final a in data.accounts) a.id: a.name};
    final decimalsBySymbol = {
      for (final a in data.assets) a.symbol: a.priceDecimals,
    };
    final tagById = {for (final t in data.tags) t.id: t};

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        itemCount: trades.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final trade = trades[index];
          return _TradeCard(
            trade: trade,
            accountName: selectedAccountId == null
                ? accById[trade.accountId]
                : null,
            priceDecimals: decimalsBySymbol[trade.assetSymbol] ?? 2,
            tagById: tagById,
          );
        },
      ),
    );
  }
}

class _TradeCard extends ConsumerWidget {
  const _TradeCard({
    required this.trade,
    required this.accountName,
    required this.priceDecimals,
    required this.tagById,
  });

  final TradeRecord trade;
  final String? accountName;
  final int priceDecimals;
  final Map<String, TagRecord> tagById;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final loc = ref.watch(displayLocationProvider);

    final hasPartial = trade.isOpen && trade.lotClosedTotal > Decimal.zero;
    final showPnl = trade.isClosed || hasPartial;

    final tags = trade.tagIds
        .map((id) => tagById[id])
        .whereType<TagRecord>()
        .toList();

    final timestamp = trade.isClosed && trade.closeTime != null
        ? trade.closeTime!
        : trade.openTime;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => TradeDetailScreen(tradeId: trade.id),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: Asset + Direction + Breach Badge | Net P&L
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          trade.assetSymbol,
                          style: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        DirectionBadge(direction: trade.direction),
                        if (trade.limitBreach) const BreachBadge(),
                      ],
                    ),
                  ),
                  if (showPnl) ...[
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          AppFormatters.signedUsd(trade.netPnl),
                          style: AppTheme.tabular(
                            text.titleMedium!.copyWith(
                              color: pnlColor(trade.netPnl, c),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (hasPartial)
                          Text(
                            'รับรู้แล้ว',
                            style: text.labelMedium?.copyWith(
                              color: c.textMuted,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),

              // Row 2: Lot + Price info
              Row(
                children: [
                  Expanded(
                    child: Text(
                      hasPartial
                          ? 'เหลือ ${formatLot(trade.lotRemaining)} / ${formatLot(trade.lot)} lot'
                          : '${formatLot(trade.lot)} lot',
                      style: AppTheme.tabular(
                        text.bodyMedium!.copyWith(fontWeight: FontWeight.w600),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      trade.avgClosePrice != null
                          ? '${formatPrice(trade.entryPrice, decimals: priceDecimals)} → ${formatPrice(trade.avgClosePrice, decimals: priceDecimals)}'
                          : 'เข้า ${formatPrice(trade.entryPrice, decimals: priceDecimals)}${trade.currentSl != null ? ' · SL ${formatPrice(trade.currentSl, decimals: priceDecimals)}' : ''}',
                      style: AppTheme.tabular(
                        text.bodySmall!.copyWith(color: c.textSecondary),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),

              // Row 3: Account + Timestamp
              Row(
                children: [
                  if (accountName != null) ...[
                    Flexible(
                      child: Text(
                        accountName!,
                        style: text.bodySmall?.copyWith(color: c.textMuted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      ' · ',
                      style: text.bodySmall?.copyWith(color: c.textMuted),
                    ),
                  ],
                  Expanded(
                    child: Text(
                      AppFormatters.thaiDateTime(timestamp, loc),
                      style: AppTheme.tabular(
                        text.bodySmall!.copyWith(color: c.textMuted),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),

              // Tags
              if (tags.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: tags.map((t) => TagChipBadge(tag: t)).toList(),
                ),
              ],

              // Quick actions on Open trades
              if (trade.isOpen) ...[
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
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
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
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
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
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
    );
  }
}
