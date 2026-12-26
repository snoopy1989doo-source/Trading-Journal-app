import 'dart:async';

import 'package:flutter/material.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../core/theme/app_colors.dart';
import 'stop_trading_banner.dart';

class BreachConfirmationResult {
  const BreachConfirmationResult({
    required this.reason,
    this.autoTagName,
  });

  final String reason;
  final String? autoTagName;
}

/// Full-screen 10-second cooldown confirmation when recording a live trade during HIT (Spec §13.6).
/// - "ยกเลิก" is visually more prominent than "ยืนยันบันทึก"
/// - "ยืนยันบันทึก" is disabled for 10 seconds AND until a reason is selected
class BreachConfirmDialog extends StatefulWidget {
  const BreachConfirmDialog({
    super.key,
    required this.accountName,
    required this.hitEvaluations,
  });

  final String accountName;
  final List<RuleEvaluation> hitEvaluations;

  @override
  State<BreachConfirmDialog> createState() => _BreachConfirmDialogState();
}

class _BreachConfirmDialogState extends State<BreachConfirmDialog> {
  static const List<String> _reasons = [
    'Revenge Trading',
    'FOMO',
    'Over Trade',
    'กรอกย้อนหลัง/ไม่ใช่การเทรดจริง',
    'อื่นๆ',
  ];

  static const Set<String> _autoTagReasons = {
    'Revenge Trading',
    'FOMO',
    'Over Trade',
  };

  int _secondsLeft = StopTradingCalculator.confirmDelaySeconds;
  Timer? _timer;
  String? _selectedReason;
  final _otherCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        setState(() => _secondsLeft = 0);
        t.cancel();
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otherCtrl.dispose();
    super.dispose();
  }

  bool get _canConfirm {
    if (_secondsLeft > 0) return false;
    if (_selectedReason == null) return false;
    if (_selectedReason == 'อื่นๆ' && _otherCtrl.text.trim().isEmpty) return false;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: c.bgCanvas,
      appBar: AppBar(
        backgroundColor: c.statusHit,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: false,
        title: const Text('เตือน: บัญชีอยู่ในสถานะหยุดเทรด'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: c.pnlLossBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.statusHit),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'บัญชี ${widget.accountName} ชนกฎหยุดเทรดแล้ว',
                    style: text.titleMedium?.copyWith(color: c.textPrimary),
                  ),
                  const SizedBox(height: 8),
                  ...widget.hitEvaluations.map(
                    (e) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• ${limitPeriodThai(e.rule.period)}: ${limitKindThai(e.rule.kind)} (เกณฑ์ ${e.rule.value})',
                        style: text.bodyMedium,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'หากยังยืนยันจะบันทึกไม้นี้ ระบบจะติดป้าย "ฝ่าฝืนกฎ" กรุณาเลือกเหตุผล:',
              style: text.titleMedium,
            ),
            const SizedBox(height: 8),
            ..._reasons.map((r) {
              final selected = _selectedReason == r;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: selected ? c.brandPrimary : c.textSecondary,
                ),
                title: Text(r),
                onTap: () => setState(() => _selectedReason = r),
              );
            }),
            if (_selectedReason == 'อื่นๆ') ...[
              const SizedBox(height: 8),
              TextField(
                controller: _otherCtrl,
                decoration: const InputDecoration(labelText: 'ระบุเหตุผลเพิ่มเติม'),
                onChanged: (_) => setState(() {}),
              ),
            ],
            const SizedBox(height: 24),
            // Cancel button is deliberately MORE prominent than Confirm (Spec §13.6)
            FilledButton(
              onPressed: () => Navigator.pop(context, null),
              child: const Text('ยกเลิกและหยุดเทรดตามแผน'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _canConfirm
                  ? () {
                      final reasonText = _selectedReason == 'อื่นๆ'
                          ? _otherCtrl.text.trim()
                          : _selectedReason!;
                      Navigator.pop(
                        context,
                        BreachConfirmationResult(
                          reason: reasonText,
                          autoTagName: _autoTagReasons.contains(_selectedReason)
                              ? _selectedReason
                              : null,
                        ),
                      );
                    }
                  : null,
              child: Text(
                _secondsLeft > 0
                    ? 'ยืนยันบันทึกไม้ฝ่าฝืน (${_secondsLeft}s)'
                    : 'ยืนยันบันทึกไม้ฝ่าฝืน',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
