import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../core/data/journal_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import 'trade_ui_helpers.dart';

Future<bool> showCloseTradeSheet(
  BuildContext context,
  WidgetRef ref,
  TradeRecord trade,
) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.colors.bgSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _CloseTradeSheet(trade: trade),
  );
  return result ?? false;
}

class _CloseTradeSheet extends ConsumerStatefulWidget {
  const _CloseTradeSheet({required this.trade});

  final TradeRecord trade;

  @override
  ConsumerState<_CloseTradeSheet> createState() => _CloseTradeSheetState();
}

class _CloseTradeSheetState extends ConsumerState<_CloseTradeSheet> {
  late final TextEditingController _lotCtrl;
  final TextEditingController _closePriceCtrl = TextEditingController();
  final TextEditingController _profitCtrl = TextEditingController();
  final TextEditingController _swapCtrl = TextEditingController(text: '0');
  final TextEditingController _commCtrl = TextEditingController(text: '0');
  final TextEditingController _noteCtrl = TextEditingController();

  TradeCloseLabel _label = TradeCloseLabel.manual;
  DateTime _closedAt = DateTime.now();
  bool _moveSlToBe = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _lotCtrl = TextEditingController(
      text: widget.trade.lotRemaining.toString(),
    );
    _lotCtrl.addListener(_onFormChanged);
    _closePriceCtrl.addListener(_onFormChanged);
    _profitCtrl.addListener(_onFormChanged);
    _swapCtrl.addListener(_onFormChanged);
    _commCtrl.addListener(_onFormChanged);
  }

  void _onFormChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _lotCtrl.dispose();
    _closePriceCtrl.dispose();
    _profitCtrl.dispose();
    _swapCtrl.dispose();
    _commCtrl.dispose();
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

  Future<void> _pickCloseDateTime() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _closedAt,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (pickedDate == null || !mounted) return;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_closedAt),
    );
    if (pickedTime == null || !mounted) return;
    setState(() {
      _closedAt = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  Future<void> _submit() async {
    if (_saving) return;
    final trade = widget.trade;

    final lotClosed = Decimal.tryParse(_lotCtrl.text.trim());
    if (lotClosed == null || lotClosed <= Decimal.zero) {
      setState(() => _error = 'กรุณากรอก Lot ที่ปิดให้มากกว่า 0');
      return;
    }
    if (lotClosed > trade.lotRemaining) {
      setState(
        () => _error =
            'Lot ที่ปิดเกินจำนวนที่เหลือ (${formatLot(trade.lotRemaining)} lot)',
      );
      return;
    }

    final closePrice = Decimal.tryParse(_closePriceCtrl.text.trim());
    if (closePrice == null || closePrice <= Decimal.zero) {
      setState(() => _error = 'กรุณากรอกราคาปิดให้มากกว่า 0');
      return;
    }

    final profit = Decimal.tryParse(_profitCtrl.text.trim());
    if (profit == null) {
      setState(() => _error = 'กรุณากรอกกำไร/ขาดทุน (Profit USD) จาก MT5');
      return;
    }

    final swap = _swapCtrl.text.trim().isEmpty
        ? Decimal.zero
        : Decimal.tryParse(_swapCtrl.text.trim());
    if (swap == null) {
      setState(() => _error = 'ค่า Swap ไม่ถูกต้อง');
      return;
    }

    final commission = _commCtrl.text.trim().isEmpty
        ? Decimal.zero
        : Decimal.tryParse(_commCtrl.text.trim());
    if (commission == null) {
      setState(() => _error = 'ค่า Commission ไม่ถูกต้อง');
      return;
    }

    final closedAtUtc = _closedAt.toUtc();
    if (closedAtUtc.isBefore(trade.openTime.toUtc())) {
      setState(() => _error = 'เวลาปิดไม้ต้องไม่ก่อนเวลาเปิดไม้');
      return;
    }

    final showMoveBe = CloseHelper.shouldShowMoveSlToBeOption(
      trade: trade,
      lotToClose: lotClosed,
    );

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref.read(journalDataProvider.notifier).runMutation((repo) {
        return repo.recordTradeClose(
          tradeId: trade.id,
          closedAt: closedAtUtc,
          lotClosed: lotClosed,
          closePrice: closePrice,
          profit: profit,
          swap: swap,
          commission: commission,
          label: _label,
          note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
          moveSlToBe: showMoveBe && _moveSlToBe,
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
    final loc = ref.watch(displayLocationProvider);
    final trade = widget.trade;
    final decimals = _priceDecimals();

    final targetChips = CloseHelper.availableTargetChips(trade);
    final halfLot = CloseHelper.halfCloseLot(trade.lotRemaining);

    final lotParsed = Decimal.tryParse(_lotCtrl.text.trim());
    final priceParsed = Decimal.tryParse(_closePriceCtrl.text.trim());
    final profitParsed = Decimal.tryParse(_profitCtrl.text.trim());
    final swapParsed = _swapCtrl.text.trim().isEmpty
        ? Decimal.zero
        : Decimal.tryParse(_swapCtrl.text.trim());
    final commParsed = _commCtrl.text.trim().isEmpty
        ? Decimal.zero
        : Decimal.tryParse(_commCtrl.text.trim());

    Decimal? expectedGross;
    if (lotParsed != null &&
        lotParsed > Decimal.zero &&
        priceParsed != null &&
        priceParsed > Decimal.zero) {
      expectedGross = TradeCalculator.expectedGross(
        direction: trade.direction,
        entryPrice: trade.entryPrice,
        closePrice: priceParsed,
        lotClosed: lotParsed,
        contractSize: trade.contractSize,
      );
    }

    final hasMismatch = expectedGross != null &&
        profitParsed != null &&
        TradeCalculator.hasProfitMismatchWarning(
          direction: trade.direction,
          entryPrice: trade.entryPrice,
          closePrice: priceParsed!,
          lotClosed: lotParsed!,
          contractSize: trade.contractSize,
          actualProfit: profitParsed,
        );

    final Decimal? netPreview =
        (profitParsed != null && swapParsed != null && commParsed != null)
            ? profitParsed + swapParsed + commParsed
            : null;

    final showMoveBe = lotParsed != null &&
        lotParsed > Decimal.zero &&
        CloseHelper.shouldShowMoveSlToBeOption(
          trade: trade,
          lotToClose: lotParsed,
        );

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scrollCtrl) {
          return ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.borderSubtle,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'ปิดไม้ · ${trade.assetSymbol}',
                      style: text.titleLarge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  DirectionBadge(direction: trade.direction),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'คงเหลือ ${formatLot(trade.lotRemaining)} / ${formatLot(trade.lot)} lot · ราคาเข้า ${formatPrice(trade.entryPrice, decimals: decimals)}',
                style: AppTheme.tabular(
                  text.bodySmall!.copyWith(color: c.textSecondary),
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 16),

              // Quick chips (Spec §14.8)
              Text(
                targetChips.isNotEmpty ? 'เป้าที่วางแผนไว้' : 'ทางลัดปิดไม้',
                style: text.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (targetChips.isNotEmpty) ...[
                    ...targetChips.map(
                      (chip) => ActionChip(
                        backgroundColor: c.bgElevated,
                        side: BorderSide(color: c.borderSubtle),
                        label: Text(
                          'TP${chip.level} · ${formatLot(chip.lotClosed)} @ ${formatPrice(chip.closePrice, decimals: decimals)}',
                          style: AppTheme.tabular(text.labelMedium!),
                        ),
                        onPressed: _saving
                            ? null
                            : () {
                                // Never auto-fill profit (Spec §6.6 & §14.8)
                                setState(() {
                                  _lotCtrl.text = chip.lotClosed.toString();
                                  _closePriceCtrl.text =
                                      chip.closePrice.toString();
                                  _label = chip.label;
                                  _error = null;
                                });
                              },
                      ),
                    ),
                  ] else ...[
                    if (halfLot != null)
                      ActionChip(
                        backgroundColor: c.bgElevated,
                        side: BorderSide(color: c.borderSubtle),
                        label: Text(
                          'ปิดครึ่งหนึ่ง (${formatLot(halfLot)} lot)',
                          style: AppTheme.tabular(text.labelMedium!),
                        ),
                        onPressed: _saving
                            ? null
                            : () {
                                setState(() {
                                  _lotCtrl.text = halfLot.toString();
                                  _label = TradeCloseLabel.manual;
                                  _error = null;
                                });
                              },
                      ),
                  ],
                  ActionChip(
                    backgroundColor: c.brandSubtle,
                    side: BorderSide(color: c.brandPrimary),
                    label: Text(
                      'ปิดทั้งหมด (${formatLot(trade.lotRemaining)} lot)',
                      style: AppTheme.tabular(
                        text.labelMedium!.copyWith(
                          color: c.brandPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    onPressed: _saving
                        ? null
                        : () {
                            setState(() {
                              _lotCtrl.text = trade.lotRemaining.toString();
                              _error = null;
                            });
                          },
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Lot & Close Price
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _lotCtrl,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: AppTheme.tabular(text.bodyLarge!),
                      decoration: const InputDecoration(
                        labelText: 'Lot ที่ปิด *',
                        hintText: '0.01',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _closePriceCtrl,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: AppTheme.tabular(text.bodyLarge!),
                      decoration: InputDecoration(
                        labelText: 'ราคาปิด *',
                        hintText: formatPrice(
                          trade.entryPrice,
                          decimals: decimals,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Profit USD (NEVER auto-filled)
              TextField(
                controller: _profitCtrl,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                style: AppTheme.tabular(text.bodyLarge!),
                decoration: const InputDecoration(
                  labelText: 'กำไร/ขาดทุนจริงจาก MT5 (Profit USD) *',
                  hintText: 'เช่น 45.20 หรือ -20.00',
                  prefixText: '\$ ',
                ),
              ),
              if (expectedGross != null) ...[
                const SizedBox(height: 6),
                Text(
                  'คาดว่า ประมาณ ${AppFormatters.signedUsd(expectedGross)}',
                  style: AppTheme.tabular(
                    text.bodySmall!.copyWith(color: c.textSecondary),
                  ),
                ),
              ],
              if (hasMismatch) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: c.statusWarnBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.statusWarn),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: c.statusWarn,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'ตัวเลข Profit ต่างจากค่าประมาณ (${AppFormatters.signedUsd(expectedGross)}) มากกว่า \$1.00 — กรุณาตรวจสอบว่ากรอกตรงกับ MT5',
                          style: text.bodySmall?.copyWith(color: c.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),

              // Swap & Commission
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _swapCtrl,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      style: AppTheme.tabular(text.bodyLarge!),
                      decoration: const InputDecoration(
                        labelText: 'Swap (USD)',
                        hintText: '0',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _commCtrl,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      style: AppTheme.tabular(text.bodyLarge!),
                      decoration: const InputDecoration(
                        labelText: 'Commission (USD)',
                        hintText: '0',
                      ),
                    ),
                  ),
                ],
              ),

              if (netPreview != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: c.bgElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: c.borderSubtle),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'กำไรสุทธิรอบนี้ (Net P&L)',
                          style: text.bodyMedium?.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                      ),
                      Text(
                        AppFormatters.signedUsd(netPreview),
                        style: AppTheme.tabular(
                          text.titleMedium!.copyWith(
                            color: pnlColor(netPreview, c),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // Label selector
              Text('ประเภทการปิด', style: text.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: TradeCloseLabel.values.map((lbl) {
                  final selected = _label == lbl;
                  return ChoiceChip(
                    label: Text(closeLabelThai(lbl)),
                    selected: selected,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() => _label = lbl),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),

              // Close time picker
              InkWell(
                onTap: _saving ? null : _pickCloseDateTime,
                borderRadius: BorderRadius.circular(10),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'เวลาปิดไม้',
                    suffixIcon: Icon(Icons.schedule_rounded, size: 20),
                  ),
                  child: Text(
                    AppFormatters.thaiDateTime(_closedAt.toUtc(), loc),
                    style: AppTheme.tabular(text.bodyMedium!),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Note
              TextField(
                controller: _noteCtrl,
                enabled: !_saving,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'หมายเหตุ (ไม่บังคับ)',
                  hintText: 'เช่น แบ่งปิดตามแผนที่แนวต้าน',
                ),
              ),

              // Move SL to BE option (Spec §14.8 — ONLY shown when condition holds, default unchecked)
              if (showMoveBe) ...[
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: c.bgElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: c.borderSubtle),
                  ),
                  child: CheckboxListTile(
                    value: _moveSlToBe,
                    onChanged: _saving
                        ? null
                        : (v) => setState(() => _moveSlToBe = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    title: Text(
                      'ขยับ SL ที่เหลือมาที่ราคาเข้า (BE)',
                      style: text.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'ราคาเข้า ${formatPrice(trade.entryPrice, decimals: decimals)}',
                      style: AppTheme.tabular(text.bodySmall!),
                    ),
                  ),
                ),
              ],

              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: text.bodySmall?.copyWith(color: c.statusHit),
                ),
              ],
              const SizedBox(height: 20),

              FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('บันทึกการปิดไม้'),
              ),
            ],
          );
        },
      ),
    );
  }
}
