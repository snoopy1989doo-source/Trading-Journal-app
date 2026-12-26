import 'package:decimal/decimal.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:trading_stats/trading_stats.dart';

/// Spec §9 formatting helpers:
/// - `+$1,234.56` / `-$50.00` / `$0.00`
/// - Percentages 2 decimals, ratios 2 decimals
/// - `—` when null/incomputable, `∞` when infinite (Profit Factor)
/// - Thai dates with CE year (e.g. `6 พ.ย. 2026`)
class AppFormatters {
  const AppFormatters._();

  static const List<String> _thaiMonthsShort = [
    '',
    'ม.ค.',
    'ก.พ.',
    'มี.ค.',
    'เม.ย.',
    'พ.ค.',
    'มิ.ย.',
    'ก.ค.',
    'ส.ค.',
    'ก.ย.',
    'ต.ค.',
    'พ.ย.',
    'ธ.ค.',
  ];

  static const List<String> _thaiWeekdaysShort = [
    '',
    'จ.',
    'อ.',
    'พ.',
    'พฤ.',
    'ศ.',
    'ส.',
    'อา.',
  ];

  static String _addCommas(String fixed) {
    final neg = fixed.startsWith('-');
    final raw = neg ? fixed.substring(1) : fixed;
    final parts = raw.split('.');
    final intPart = parts[0];
    final decPart = parts.length > 1 ? '.${parts[1]}' : '';
    final buf = StringBuffer();
    for (int i = 0; i < intPart.length; i++) {
      final fromRight = intPart.length - i;
      if (i > 0 && fromRight % 3 == 0) buf.write(',');
      buf.write(intPart[i]);
    }
    return '${neg ? '-' : ''}${buf.toString()}$decPart';
  }

  /// Unsigned USD balance: `$1,234.56` or `-$50.00`
  static String usd(Decimal? value) {
    if (value == null) return '—';
    final absFormatted = _addCommas(value.abs().toStringAsFixed(2));
    if (value < Decimal.zero) return '-\$$absFormatted';
    return '\$$absFormatted';
  }

  /// Signed USD P&L: `+$1,234.56` / `-$50.00` / `$0.00`
  static String signedUsd(Decimal? value) {
    if (value == null) return '—';
    final absFormatted = _addCommas(value.abs().toStringAsFixed(2));
    if (value > Decimal.zero) return '+\$$absFormatted';
    if (value < Decimal.zero) return '-\$$absFormatted';
    return '\$0.00';
  }

  /// Compact calendar cell format (Spec §9: e.g. `+1.2k`, `-40`)
  static String compactPnl(Decimal value) {
    final absVal = value.abs();
    final sign = value > Decimal.zero
        ? '+'
        : (value < Decimal.zero ? '-' : '');
    if (absVal >= Decimal.fromInt(1000)) {
      final k = (absVal / Decimal.fromInt(1000)).toDouble();
      return '$sign${k.toStringAsFixed(1)}k';
    }
    if (absVal == absVal.floor()) {
      return '$sign${absVal.toBigInt()}';
    }
    return '$sign${absVal.toStringAsFixed(1)}';
  }

  static String percent(double? value, {bool signed = false}) {
    if (value == null || value.isNaN) return '—';
    if (value.isInfinite) return '∞';
    final fixed = value.abs().toStringAsFixed(2);
    if (value < 0) return '-$fixed%';
    if (signed && value > 0) return '+$fixed%';
    return '$fixed%';
  }

  static String ratio(double? value, {bool signed = false, String suffix = ''}) {
    if (value == null || value.isNaN) return '—';
    if (value.isInfinite) return '∞';
    final fixed = value.abs().toStringAsFixed(2);
    if (value < 0) return '-$fixed$suffix';
    if (signed && value > 0) return '+$fixed$suffix';
    return '$fixed$suffix';
  }

  static String thaiDate(LocalDate d) =>
      '${d.day} ${_thaiMonthsShort[d.month]} ${d.year}';

  static String thaiMonthYear(int year, int month) =>
      '${_thaiMonthsShort[month]} $year';

  static String thaiWeekdayShort(int weekday) => _thaiWeekdaysShort[weekday];

  static String thaiDateTime(DateTime utc, tz.Location loc) {
    final z = tz.TZDateTime.from(utc.toUtc(), loc);
    final hh = z.hour.toString().padLeft(2, '0');
    final mm = z.minute.toString().padLeft(2, '0');
    return '${z.day} ${_thaiMonthsShort[z.month]} ${z.year} $hh:$mm';
  }

  static String isoDate(LocalDate d) => DateFormat('yyyy-MM-dd')
      .format(DateTime.utc(d.year, d.month, d.day));
}
