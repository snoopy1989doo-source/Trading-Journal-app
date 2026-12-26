import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trading_stats/trading_stats.dart';
import 'package:uuid/uuid.dart';

import '../../core/data/journal_models.dart';
import '../../core/data/journal_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../stop_trading/breach_confirm_dialog.dart';
import '../stop_trading/stop_trading_banner.dart';
import 'trade_ui_helpers.dart';

Future<TradeRecord?> showOpenTradeSheet(
  BuildContext context,
  WidgetRef ref, {
  TradeRecord? scaleInFrom,
}) {
  return showModalBottomSheet<TradeRecord?>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.colors.bgSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _OpenTradeSheet(scaleInFrom: scaleInFrom),
  );
}

class _TargetInputRow {
  _TargetInputRow({required this.level})
      : priceCtrl = TextEditingController(),
        lotCtrl = TextEditingController();

  int level;
  final TextEditingController priceCtrl;
  final TextEditingController lotCtrl;

  void dispose() {
    priceCtrl.dispose();
    lotCtrl.dispose();
  }
}

class _OpenTradeSheet extends ConsumerStatefulWidget {
  const _OpenTradeSheet({this.scaleInFrom});

  final TradeRecord? scaleInFrom;

  @override
  ConsumerState<_OpenTradeSheet> createState() => _OpenTradeSheetState();
}

class _OpenTradeSheetState extends ConsumerState<_OpenTradeSheet> {
  static const _uuid = Uuid();

  String? _accountId;
  String? _assetId;
  TradeDirection _direction = TradeDirection.buy;
  DateTime _openTime = DateTime.now();

  late final TextEditingController _lotCtrl;
  final TextEditingController _entryCtrl = TextEditingController();
  final TextEditingController _slCtrl = TextEditingController();
  final TextEditingController _tpCtrl = TextEditingController();
  final TextEditingController _reasonCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();

  final List<_TargetInputRow> _targets = [];
  final Set<String> _selectedTagIds = {};

  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final data = ref.read(journalDataProvider).valueOrNull;
    final defaults = ref.read(lastTradeDefaultsProvider);
    final selectedAcc = ref.read(selectedAccountIdProvider);
    final scaleIn = widget.scaleInFrom;

    final activeAccounts = data?.activeAccounts ?? const <AccountModel>[];
    final activeAssets =
        (data?.assets ?? const <AssetModel>[]).where((a) => a.isActive).toList();

    if (scaleIn != null) {
      _accountId = scaleIn.accountId;
      _direction = scaleIn.direction;
      final matchedAsset = activeAssets.where((a) => a.symbol == scaleIn.assetSymbol);
      _assetId = matchedAsset.isNotEmpty
          ? matchedAsset.first.id
          : (activeAssets.isNotEmpty ? activeAssets.first.id : null);
      _lotCtrl = TextEditingController(text: scaleIn.lot.toString());
    } else {
      if (selectedAcc != null && activeAccounts.any((a) => a.id == selectedAcc)) {
        _accountId = selectedAcc;
      } else if (defaults.accountId != null &&
          activeAccounts.any((a) => a.id == defaults.accountId)) {
        _accountId = defaults.accountId;
      } else if (activeAccounts.isNotEmpty) {
        _accountId = activeAccounts.first.id;
      }

      if (defaults.assetId != null &&
          activeAssets.any((a) => a.id == defaults.assetId)) {
        _assetId = defaults.assetId;
      } else if (activeAssets.isNotEmpty) {
        _assetId = activeAssets.first.id;
      }

      _lotCtrl = TextEditingController(text: defaults.lot ?? '0.01');
    }

    _lotCtrl.addListener(_refreshLive);
    _entryCtrl.addListener(_refreshLive);
    _slCtrl.addListener(_refreshLive);
    _tpCtrl.addListener(_refreshLive);
  }

  void _refreshLive() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _lotCtrl.dispose();
    _entryCtrl.dispose();
    _slCtrl.dispose();
    _tpCtrl.dispose();
    _reasonCtrl.dispose();
    _notesCtrl.dispose();
    for (final t in _targets) {
      t.dispose();
    }
    super.dispose();
  }

  void _stepLot(Decimal delta) {
    final current = Decimal.tryParse(_lotCtrl.text.trim()) ?? Decimal.zero;
    final next = current + delta;
    if (next <= Decimal.zero) {
      _lotCtrl.text = DecimalUtils.lotStep.toString();
    } else {
      _lotCtrl.text = next.toStringAsFixed(2);
    }
  }

  void _addTargetRow() {
    if (_targets.length >= 3) return;
    final row = _TargetInputRow(level: _targets.length + 1);
    row.priceCtrl.addListener(_refreshLive);
    row.lotCtrl.addListener(_refreshLive);
    setState(() {
      _targets.add(row);
      _tpCtrl.clear();
    });
  }

  void _removeTargetRow(int index) {
    setState(() {
      final removed = _targets.removeAt(index);
      removed.dispose();
      for (int i = 0; i < _targets.length; i++) {
        _targets[i].level = i + 1;
      }
    });
  }

  Future<void> _pickOpenDateTime() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _openTime,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (pickedDate == null || !mounted) return;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_openTime),
    );
    if (pickedTime == null || !mounted) return;
    setState(() {
      _openTime = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  List<TradeTargetRecord>? _parseTargets() {
    if (_targets.isEmpty) return const [];
    final list = <TradeTargetRecord>[];
    for (final row in _targets) {
      final price = Decimal.tryParse(row.priceCtrl.text.trim());
      final lotPlanned = Decimal.tryParse(row.lotCtrl.text.trim());
      if (price == null || lotPlanned == null) return null;
      list.add(
        TradeTargetRecord(
          id: '',
          tradeId: '',
          level: row.level,
          price: price,
          lotPlanned: lotPlanned,
        ),
      );
    }
    return list;
  }

  Future<void> _submit(JournalData data) async {
    if (_saving) return;

    final accountId = _accountId;
    if (accountId == null) {
      setState(() => _error = 'กรุณาเลือกบัญชี');
      return;
    }
    final account = data.accounts.firstWhere(
      (a) => a.id == accountId,
      orElse: () => AccountModel(id: accountId, name: 'บัญชี'),
    );

    final assetId = _assetId;
    if (assetId == null) {
      setState(() => _error = 'กรุณาเลือกสินทรัพย์');
      return;
    }
    final asset = data.assets.firstWhere((a) => a.id == assetId);

    final lot = Decimal.tryParse(_lotCtrl.text.trim());
    if (lot == null || lot <= Decimal.zero) {
      setState(() => _error = 'กรุณากรอก Lot ให้มากกว่า 0');
      return;
    }

    final entryPrice = Decimal.tryParse(_entryCtrl.text.trim());
    if (entryPrice == null || entryPrice <= Decimal.zero) {
      setState(() => _error = 'กรุณากรอกราคาเข้าให้มากกว่า 0');
      return;
    }

    // Optional SL validation
    Decimal? slInitial;
    if (_slCtrl.text.trim().isNotEmpty) {
      slInitial = Decimal.tryParse(_slCtrl.text.trim());
      if (slInitial == null || slInitial <= Decimal.zero) {
        setState(() => _error = 'ราคา SL ไม่ถูกต้อง');
        return;
      }
      if (_direction == TradeDirection.buy && slInitial >= entryPrice) {
        setState(() => _error = 'ไม้ BUY ต้องตั้ง SL ต่ำกว่าราคาเข้า');
        return;
      }
      if (_direction == TradeDirection.sell && slInitial <= entryPrice) {
        setState(() => _error = 'ไม้ SELL ต้องตั้ง SL สูงกว่าราคาเข้า');
        return;
      }
    }

    // Optional TP or Planned Targets validation
    Decimal? tpInitial;
    List<TradeTargetRecord> targets = const [];
    if (_targets.isNotEmpty) {
      final parsed = _parseTargets();
      if (parsed == null) {
        setState(() => _error = 'กรุณากรอกราคาและ Lot ของเป้า TP ให้ครบถ้วน');
        return;
      }
      final validation = TradeCalculator.validateTargets(
        direction: _direction,
        entryPrice: entryPrice,
        totalLot: lot,
        targets: parsed,
      );
      if (!validation.isValid) {
        setState(() => _error = validation.error ?? 'แผนเป้า TP ไม่ถูกต้อง');
        return;
      }
      targets = parsed;
    } else if (_tpCtrl.text.trim().isNotEmpty) {
      tpInitial = Decimal.tryParse(_tpCtrl.text.trim());
      if (tpInitial == null || tpInitial <= Decimal.zero) {
        setState(() => _error = 'ราคา TP ไม่ถูกต้อง');
        return;
      }
      if (_direction == TradeDirection.buy && tpInitial <= entryPrice) {
        setState(() => _error = 'ไม้ BUY ต้องตั้ง TP สูงกว่าราคาเข้า');
        return;
      }
      if (_direction == TradeDirection.sell && tpInitial >= entryPrice) {
        setState(() => _error = 'ไม้ SELL ต้องตั้ง TP ต่ำกว่าราคาเข้า');
        return;
      }
    }

    // Stop-Trading evaluation strictly before openTime (Spec §13.6)
    final loc = ref.read(displayLocationProvider);
    final openTimeUtc = _openTime.toUtc();
    final stopStatus = StopTradingCalculator.evaluateAccount(
      accountId: accountId,
      evalAt: openTimeUtc,
      allRules: data.rules,
      trades: data.trades,
      cashFlows: data.cashFlows,
      beThresholdUsd: data.profile.beThresholdUsd,
      location: loc,
      strictBeforeEvalAt: true,
    );

    bool limitBreach = false;
    List<LimitKind> limitBreachKinds = const [];
    String? limitBreachReason;
    final tagIdsToSave = <String>[..._selectedTagIds];

    if (stopStatus.overallStatus == LimitStatus.hit) {
      final isLive = StopTradingCalculator.isLiveEntry(
        openTime: openTimeUtc,
        now: DateTime.now().toUtc(),
      );
      if (isLive) {
        final hitEvals = stopStatus.evaluations
            .where((e) => e.status == LimitStatus.hit)
            .toList();
        final confirm = await Navigator.of(context).push<BreachConfirmationResult>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => BreachConfirmDialog(
              accountName: account.name,
              hitEvaluations: hitEvals,
            ),
          ),
        );
        if (confirm == null) {
          // User cancelled — abort saving
          return;
        }
        limitBreach = true;
        limitBreachKinds = stopStatus.hitKinds;
        limitBreachReason = confirm.reason;

        if (confirm.autoTagName != null) {
          final targetName = confirm.autoTagName!.toLowerCase();
          final matchedMistake = data.tags.where(
            (t) =>
                t.kind == TagKind.mistake &&
                t.name.toLowerCase() == targetName,
          );
          final matchedAny = matchedMistake.isNotEmpty
              ? matchedMistake
              : data.tags.where((t) => t.name.toLowerCase() == targetName);
          if (matchedAny.isNotEmpty &&
              !tagIdsToSave.contains(matchedAny.first.id)) {
            tagIdsToSave.add(matchedAny.first.id);
          }
        }
      } else {
        // Backfill (>15 min): flag as limitBreach silently without dialog
        limitBreach = true;
        limitBreachKinds = stopStatus.hitKinds;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      TradeRecord? created;
      final scaleIn = widget.scaleInFrom;
      final String? groupId = scaleIn != null
          ? (scaleIn.groupId ?? _uuid.v4())
          : null;

      await ref.read(journalDataProvider.notifier).runMutation((repo) async {
        if (scaleIn != null && scaleIn.groupId == null && groupId != null) {
          await repo.updateTradeMeta(tradeId: scaleIn.id, groupId: groupId);
        }
        created = await repo.createTrade(
          accountId: accountId,
          assetId: asset.id,
          assetSymbol: asset.symbol,
          direction: _direction,
          lot: lot,
          contractSize: asset.contractSize,
          openTime: openTimeUtc,
          entryPrice: entryPrice,
          slInitial: slInitial,
          tpInitial: targets.isEmpty ? tpInitial : null,
          groupId: groupId,
          reason: _reasonCtrl.text.trim().isEmpty ? null : _reasonCtrl.text.trim(),
          notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          limitBreach: limitBreach,
          limitBreachKinds: limitBreachKinds,
          limitBreachReason: limitBreachReason,
          targets: targets,
          tagIds: tagIdsToSave,
        );
      });

      // Remember last defaults for fast entry
      ref.read(lastTradeDefaultsProvider.notifier).state = LastTradeDefaults(
        accountId: accountId,
        assetId: asset.id,
        lot: lot.toString(),
      );

      if (mounted) Navigator.of(context).pop(created);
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
    final data = ref.watch(journalDataProvider).valueOrNull;
    final loc = ref.watch(displayLocationProvider);

    if (data == null) {
      return const SizedBox(
        height: 200,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final activeAccounts = data.activeAccounts;
    final activeAssets = data.assets.where((a) => a.isActive).toList();
    final isScaleIn = widget.scaleInFrom != null;

    AssetModel? selectedAsset;
    for (final a in activeAssets) {
      if (a.id == _assetId) {
        selectedAsset = a;
        break;
      }
    }
    final lotParsed = Decimal.tryParse(_lotCtrl.text.trim());
    final entryParsed = Decimal.tryParse(_entryCtrl.text.trim());
    final slParsed = Decimal.tryParse(_slCtrl.text.trim());

    // Non-blocking Over Lot warning
    final maxLot = data.profile.maxLot;
    final bool isOverLot = maxLot != null &&
        lotParsed != null &&
        lotParsed > maxLot;

    // Live Risk USD & Projected Risk warnings
    Decimal? liveRiskUsd;
    List<ProjectedRiskWarning> projectedWarnings = const [];
    if (_accountId != null &&
        selectedAsset != null &&
        lotParsed != null &&
        lotParsed > Decimal.zero &&
        entryParsed != null &&
        entryParsed > Decimal.zero &&
        slParsed != null &&
        slParsed > Decimal.zero) {
      final slValid = _direction == TradeDirection.buy
          ? slParsed < entryParsed
          : slParsed > entryParsed;
      if (slValid) {
        liveRiskUsd =
            (entryParsed - slParsed).abs() * lotParsed * selectedAsset.contractSize;
        final currentStatus = StopTradingCalculator.evaluateAccount(
          accountId: _accountId!,
          evalAt: _openTime.toUtc(),
          allRules: data.rules,
          trades: data.trades,
          cashFlows: data.cashFlows,
          beThresholdUsd: data.profile.beThresholdUsd,
          location: loc,
          strictBeforeEvalAt: true,
        );
        projectedWarnings = StopTradingCalculator.evaluateProjectedRisk(
          currentStatus: currentStatus,
          newTradeRiskUsd: liveRiskUsd,
        );
      }
    }

    // Live Planned Targets validation feedback
    TargetValidationResult? targetValidation;
    if (_targets.isNotEmpty &&
        lotParsed != null &&
        lotParsed > Decimal.zero &&
        entryParsed != null &&
        entryParsed > Decimal.zero) {
      final parsedTargets = _parseTargets();
      if (parsedTargets != null) {
        targetValidation = TradeCalculator.validateTargets(
          direction: _direction,
          entryPrice: entryParsed,
          totalLot: lotParsed,
          targets: parsedTargets,
        );
      }
    }

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        minChildSize: 0.55,
        maxChildSize: 0.96,
        builder: (context, scrollCtrl) {
          return ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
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
              Text(
                isScaleIn ? 'เปิดเพิ่ม (Scale-in)' : 'เปิดไม้ใหม่',
                style: text.titleLarge,
              ),
              if (isScaleIn) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: c.brandSubtle,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: c.brandPrimary.withAlpha(128),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.layers_rounded, size: 18, color: c.brandPrimary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'เปิดเพิ่มในกลุ่มเดียวกับ ${widget.scaleInFrom!.assetSymbol} ${widget.scaleInFrom!.direction == TradeDirection.buy ? 'BUY' : 'SELL'}',
                          style: text.bodySmall?.copyWith(
                            color: c.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // Account & Asset
              DropdownButtonFormField<String>(
                initialValue: activeAccounts.any((a) => a.id == _accountId)
                    ? _accountId
                    : null,
                decoration: const InputDecoration(labelText: 'บัญชี *'),
                items: activeAccounts
                    .map(
                      (a) => DropdownMenuItem(
                        value: a.id,
                        child: Text(
                          a.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (_saving || isScaleIn)
                    ? null
                    : (v) => setState(() => _accountId = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: activeAssets.any((a) => a.id == _assetId)
                    ? _assetId
                    : null,
                decoration: const InputDecoration(labelText: 'สินทรัพย์ *'),
                items: activeAssets
                    .map(
                      (a) => DropdownMenuItem(
                        value: a.id,
                        child: Text(
                          '${a.symbol} · ${a.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (_saving || isScaleIn)
                    ? null
                    : (v) => setState(() => _assetId = v),
              ),
              const SizedBox(height: 12),

              // Direction Buy / Sell
              SegmentedButton<TradeDirection>(
                segments: const [
                  ButtonSegment(
                    value: TradeDirection.buy,
                    label: Text('BUY'),
                    icon: Icon(Icons.trending_up_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: TradeDirection.sell,
                    label: Text('SELL'),
                    icon: Icon(Icons.trending_down_rounded, size: 18),
                  ),
                ],
                selected: {_direction},
                onSelectionChanged: (_saving || isScaleIn)
                    ? null
                    : (s) => setState(() => _direction = s.first),
              ),
              const SizedBox(height: 14),

              // Lot with 0.01 steppers + Entry Price
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _lotCtrl,
                          enabled: !_saving,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: AppTheme.tabular(text.bodyLarge!),
                          decoration: const InputDecoration(
                            labelText: 'Lot *',
                            hintText: '0.01',
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(36, 36),
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: _saving
                                    ? null
                                    : () => _stepLot(-DecimalUtils.lotStep),
                                child: const Text('-0.01'),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(36, 36),
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: _saving
                                    ? null
                                    : () => _stepLot(DecimalUtils.lotStep),
                                child: const Text('+0.01'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _entryCtrl,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: AppTheme.tabular(text.bodyLarge!),
                      decoration: const InputDecoration(
                        labelText: 'ราคาเข้า *',
                        hintText: '0.00',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Open Time
              InkWell(
                onTap: _saving ? null : _pickOpenDateTime,
                borderRadius: BorderRadius.circular(10),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'เวลาเปิดไม้',
                    suffixIcon: Icon(Icons.schedule_rounded, size: 20),
                  ),
                  child: Text(
                    AppFormatters.thaiDateTime(_openTime.toUtc(), loc),
                    style: AppTheme.tabular(text.bodyMedium!),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Live non-blocking warnings: Over Lot + Projected Risk
              if (isOverLot) ...[
                _WarningBanner(
                  message:
                      'Over Lot: กำลังเปิด ${formatLot(lotParsed)} lot เกินขีดจำกัดที่ตั้งไว้ (Max Lot: ${formatLot(maxLot)})',
                ),
                const SizedBox(height: 10),
              ],
              if (projectedWarnings.isNotEmpty) ...[
                ...projectedWarnings.map(
                  (w) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _WarningBanner(
                      message:
                          'ความเสี่ยงคาดการณ์ (${limitPeriodThai(w.rule.period)} · ${limitKindThai(w.rule.kind)}): ${AppFormatters.usd(w.projectedExposure)} / ${AppFormatters.usd(w.limitUsd)} (${w.projectedPctOfLimit.toStringAsFixed(0)}%)',
                    ),
                  ),
                ),
              ],

              // Optional SL & Single TP (single TP hidden when Planned Targets exist)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _slCtrl,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: AppTheme.tabular(text.bodyLarge!),
                      decoration: const InputDecoration(
                        labelText: 'Stop Loss (ไม่บังคับ)',
                        hintText: 'SL เริ่มต้น',
                      ),
                    ),
                  ),
                  if (_targets.isEmpty) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _tpCtrl,
                        enabled: !_saving,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        style: AppTheme.tabular(text.bodyLarge!),
                        decoration: const InputDecoration(
                          labelText: 'Take Profit (ไม่บังคับ)',
                          hintText: 'TP เดี่ยว',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (liveRiskUsd != null) ...[
                const SizedBox(height: 6),
                Text(
                  'ความเสี่ยงไม้เริ่มต้น (Risk): ${AppFormatters.usd(liveRiskUsd)}',
                  style: AppTheme.tabular(
                    text.bodySmall!.copyWith(color: c.textSecondary),
                  ),
                ),
              ],
              const SizedBox(height: 14),

              // Planned Targets (TP1 - TP3)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'แผนแบ่งปิด (TP1–TP3)',
                      style: text.labelLarge,
                    ),
                  ),
                  if (_targets.length < 3)
                    TextButton.icon(
                      onPressed: _saving ? null : _addTargetRow,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('เพิ่มเป้า TP'),
                    ),
                ],
              ),
              if (_targets.isNotEmpty) ...[
                const SizedBox(height: 6),
                ...List.generate(_targets.length, (idx) {
                  final row = _targets[idx];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            color: c.bgElevated,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: c.borderSubtle),
                          ),
                          child: Text(
                            'TP${row.level}',
                            style: text.labelMedium?.copyWith(
                              color: c.brandPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: row.priceCtrl,
                            enabled: !_saving,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: AppTheme.tabular(text.bodyMedium!),
                            decoration: const InputDecoration(
                              labelText: 'ราคา',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: row.lotCtrl,
                            enabled: !_saving,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: AppTheme.tabular(text.bodyMedium!),
                            decoration: const InputDecoration(
                              labelText: 'Lot',
                              isDense: true,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed:
                              _saving ? null : () => _removeTargetRow(idx),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: c.textSecondary,
                          ),
                          tooltip: 'ลบเป้านี้',
                        ),
                      ],
                    ),
                  );
                }),
                if (targetValidation != null) ...[
                  if (!targetValidation.isValid &&
                      targetValidation.error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        targetValidation.error!,
                        style: text.bodySmall?.copyWith(color: c.statusHit),
                      ),
                    ),
                  if (targetValidation.warning != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _WarningBanner(message: targetValidation.warning!),
                    ),
                  if (targetValidation.isValid &&
                      targetValidation.unplannedLot > Decimal.zero)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        'เหลือ Lot ที่ยังไม่ได้กำหนดเป้า: ${formatLot(targetValidation.unplannedLot)} lot',
                        style: AppTheme.tabular(
                          text.bodySmall!.copyWith(color: c.textSecondary),
                        ),
                      ),
                    ),
                ],
              ],
              const SizedBox(height: 12),

              // Tags
              if (data.tags.isNotEmpty) ...[
                Text('แท็ก (Setup / ข้อผิดพลาด)', style: text.labelLarge),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: data.tags.map((tag) {
                    final selected = _selectedTagIds.contains(tag.id);
                    final dotColor = parseHexColor(tag.color, c.textSecondary);
                    return FilterChip(
                      selected: selected,
                      avatar: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: dotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      label: Text(
                        tag.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onSelected: _saving
                          ? null
                          : (v) {
                              setState(() {
                                if (v) {
                                  _selectedTagIds.add(tag.id);
                                } else {
                                  _selectedTagIds.remove(tag.id);
                                }
                              });
                            },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
              ],

              // Reason & Notes
              TextField(
                controller: _reasonCtrl,
                enabled: !_saving,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'เหตุผลในการเข้าไม้ (ไม่บังคับ)',
                  hintText: 'เช่น Breakout แนวต้าน H1 พร้อม Volume',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _notesCtrl,
                enabled: !_saving,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'บันทึกเพิ่มเติม (ไม่บังคับ)',
                  hintText: 'สภาพตลาด หรือแผนการจัดการไม้',
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: text.bodySmall?.copyWith(color: c.statusHit),
                ),
              ],
              const SizedBox(height: 20),

              FilledButton(
                onPressed: _saving ? null : () => _submit(data),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(isScaleIn ? 'บันทึกการเปิดเพิ่ม' : 'บันทึกการเปิดไม้'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _WarningBanner extends StatelessWidget {
  const _WarningBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.statusWarnBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.statusWarn),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, size: 18, color: c.statusWarn),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: text.bodySmall?.copyWith(color: c.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
