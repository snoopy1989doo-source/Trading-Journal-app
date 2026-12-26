import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../core/data/journal_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'trade_ui_helpers.dart';

Future<bool> showMoveSlDialog(
  BuildContext context,
  WidgetRef ref,
  TradeRecord trade,
) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _MoveSlDialog(trade: trade),
  );
  return result ?? false;
}

class _MoveSlDialog extends ConsumerStatefulWidget {
  const _MoveSlDialog({required this.trade});

  final TradeRecord trade;

  @override
  ConsumerState<_MoveSlDialog> createState() => _MoveSlDialogState();
}

class _MoveSlDialogState extends ConsumerState<_MoveSlDialog> {
  TradeChangeKind _kind = TradeChangeKind.sl;
  late final TextEditingController _valueCtrl;
  final TextEditingController _noteCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  Decimal? get _currentTp {
    final tpChanges = widget.trade.activeChanges
        .where((c) => c.kind == TradeChangeKind.tp)
        .toList();
    if (tpChanges.isNotEmpty) return tpChanges.last.newValue;
    return widget.trade.effectiveTpInitial;
  }

  @override
  void initState() {
    super.initState();
    _valueCtrl = TextEditingController(
      text: widget.trade.currentSl?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _valueCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  int _priceDecimals() {
    final data = ref.read(journalDataProvider).valueOrNull;
    if (data == null) return 2;
    for (final a in data.assets) {
      if (a.symbol == widget.trade.assetSymbol) return a.priceDecimals;
    }
    return 2;
  }

  Future<void> _moveToBe() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(journalDataProvider.notifier).runMutation((repo) {
        return repo.addTradeChange(
          tradeId: widget.trade.id,
          changedAt: DateTime.now().toUtc(),
          kind: TradeChangeKind.sl,
          oldValue: widget.trade.currentSl,
          newValue: widget.trade.entryPrice,
          isBreakeven: true,
          note: _noteCtrl.text.trim().isEmpty
              ? 'ขยับ SL เป็น BE (ราคาเข้า)'
              : _noteCtrl.text.trim(),
        );
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'บันทึกไม่สำเร็จ: $e';
        });
      }
    }
  }

  Future<void> _submitCustom() async {
    if (_saving) return;
    final parsed = Decimal.tryParse(_valueCtrl.text.trim());
    if (parsed == null || parsed <= Decimal.zero) {
      setState(() => _error = 'กรุณากรอกราคาที่มากกว่า 0');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final oldVal = _kind == TradeChangeKind.sl
        ? widget.trade.currentSl
        : _currentTp;
    final isBe =
        _kind == TradeChangeKind.sl && parsed == widget.trade.entryPrice;

    try {
      await ref.read(journalDataProvider.notifier).runMutation((repo) {
        return repo.addTradeChange(
          tradeId: widget.trade.id,
          changedAt: DateTime.now().toUtc(),
          kind: _kind,
          oldValue: oldVal,
          newValue: parsed,
          isBreakeven: isBe,
          note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        );
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'บันทึกไม่สำเร็จ: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final decimals = _priceDecimals();
    final trade = widget.trade;
    final alreadyAtBe = trade.currentSl != null &&
        trade.currentSl == trade.entryPrice;

    return AlertDialog(
      backgroundColor: c.bgSurface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: c.borderSubtle),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              'ขยับ SL / TP · ${trade.assetSymbol}',
              style: text.titleMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          DirectionBadge(direction: trade.direction),
        ],
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.bgElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.borderSubtle),
                ),
                child: Column(
                  children: [
                    _InfoRow(
                      label: 'ราคาเข้า',
                      value: formatPrice(trade.entryPrice, decimals: decimals),
                    ),
                    const SizedBox(height: 6),
                    _InfoRow(
                      label: 'SL ปัจจุบัน',
                      value: formatPrice(trade.currentSl, decimals: decimals),
                    ),
                    const SizedBox(height: 6),
                    _InfoRow(
                      label: 'TP ปัจจุบัน',
                      value: formatPrice(_currentTp, decimals: decimals),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _saving ? null : _moveToBe,
                icon: const Icon(Icons.shield_outlined, size: 18),
                label: Text(
                  alreadyAtBe
                      ? 'ขยับเป็น BE (อยู่ที่ราคาเข้าแล้ว)'
                      : 'ขยับเป็น BE (ราคาเข้า)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 14),
              Text('กำหนดราคาเอง', style: text.labelLarge),
              const SizedBox(height: 10),
              SegmentedButton<TradeChangeKind>(
                segments: const [
                  ButtonSegment(
                    value: TradeChangeKind.sl,
                    label: Text('Stop Loss'),
                  ),
                  ButtonSegment(
                    value: TradeChangeKind.tp,
                    label: Text('Take Profit'),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: _saving
                    ? null
                    : (s) {
                        final next = s.first;
                        setState(() {
                          _kind = next;
                          _error = null;
                          _valueCtrl.text = next == TradeChangeKind.sl
                              ? (trade.currentSl?.toString() ?? '')
                              : (_currentTp?.toString() ?? '');
                        });
                      },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _valueCtrl,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: AppTheme.tabular(text.bodyLarge!),
                decoration: InputDecoration(
                  labelText: _kind == TradeChangeKind.sl
                      ? 'ราคา SL ใหม่'
                      : 'ราคา TP ใหม่',
                  hintText: formatPrice(trade.entryPrice, decimals: decimals),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
                enabled: !_saving,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'หมายเหตุ (ไม่บังคับ)',
                  hintText: 'เช่น ล็อกกำไรหลังแตะ TP1',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: text.bodySmall?.copyWith(color: c.statusHit),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('ยกเลิก'),
        ),
        OutlinedButton(
          onPressed: _saving ? null : _submitCustom,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('บันทึกการขยับ'),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: text.bodySmall?.copyWith(color: c.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(
          value,
          style: AppTheme.tabular(
            text.bodyMedium!.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
