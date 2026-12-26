import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trading_stats/trading_stats.dart';

import '../../core/data/journal_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';

String limitKindThai(LimitKind kind) => switch (kind) {
      LimitKind.tradesOpened => 'จำนวนไม้ที่เปิด',
      LimitKind.losingTrades => 'จำนวนไม้แพ้',
      LimitKind.consecutiveLosses => 'แพ้ติดกัน',
      LimitKind.lossPct => 'ขาดทุน %',
      LimitKind.lossUsd => 'ขาดทุน USD',
    };

String limitPeriodThai(LimitPeriod p) => switch (p) {
      LimitPeriod.day => 'รายวัน',
      LimitPeriod.week => 'รายสัปดาห์',
      LimitPeriod.month => 'รายเดือน',
    };

/// Sticky Stop-Trading Banner (Spec §13.6):
/// - Red when HIT, Amber when WARN
/// - Shows all non-OK accounts when viewing "ทุกบัญชี"
class StopTradingBanner extends ConsumerWidget {
  const StopTradingBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(journalDataProvider).valueOrNull;
    if (data == null) return const SizedBox.shrink();

    final selectedAccId = ref.watch(selectedAccountIdProvider);
    final statuses = ref.watch(stopTradingStatusesProvider);
    final loc = ref.watch(displayLocationProvider);
    final accById = {for (final a in data.accounts) a.id: a.name};

    final alerts = statuses.values.where((s) {
      if (selectedAccId != null && s.accountId != selectedAccId) return false;
      return s.overallStatus != LimitStatus.ok || s.hasOpenTradeWithoutSl;
    }).toList();

    if (alerts.isEmpty) return const SizedBox.shrink();

    final c = context.colors;
    final text = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: alerts.map((status) {
        final isHit = status.overallStatus == LimitStatus.hit;
        final isWarn = status.overallStatus == LimitStatus.warn;
        final accName = accById[status.accountId] ?? '';

        RuleEvaluation? topEval;
        if (status.evaluations.isNotEmpty) {
          topEval = status.evaluations.firstWhere(
            (e) => e.status == (isHit ? LimitStatus.hit : LimitStatus.warn),
            orElse: () => status.evaluations.first,
          );
        }

        final bg = isHit ? c.statusHit : c.statusWarnBg;
        final fg = isHit ? Colors.white : c.textPrimary;
        final border = isHit ? c.statusHit : c.statusWarn;

        String detail;
        if ((!isHit && !isWarn && status.hasOpenTradeWithoutSl) || topEval == null) {
          detail = '$accName: มีไม้ที่ถืออยู่ไม่ได้ตั้ง SL';
        } else {
          final kindStr = limitKindThai(topEval.rule.kind);
          final periodStr = limitPeriodThai(topEval.rule.period);
          final resetStr = AppFormatters.thaiDateTime(topEval.window.resetAtLocal.toUtc(), loc);
          detail = isHit
              ? 'หยุดเทรด ($accName · $periodStr): ชนลิมิต $kindStr · ปลดล็อก $resetStr'
              : 'ใกล้ถึงลิมิต ($accName · $periodStr): $kindStr';
        }

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            border: Border(bottom: BorderSide(color: border)),
          ),
          child: Row(
            children: [
              Icon(
                isHit ? Icons.pan_tool_rounded : Icons.warning_amber_rounded,
                size: 18,
                color: isHit ? Colors.white : c.statusWarn,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  detail,
                  style: text.bodySmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
