import 'package:decimal/decimal.dart';

/// Helper utilities for exact Decimal math and display formatting.
/// Money values NEVER use `double` (Spec §2 & §11).
class DecimalUtils {
  const DecimalUtils._();

  static final Decimal zero = Decimal.zero;
  static final Decimal one = Decimal.one;
  static final Decimal hundred = Decimal.fromInt(100);
  static final Decimal lotStep = Decimal.parse('0.01');
  static final Decimal minHalfCloseLot = Decimal.parse('0.02');

  static Decimal d(String value) => Decimal.parse(value);

  static Decimal max(Decimal a, Decimal b) => a >= b ? a : b;

  static Decimal min(Decimal a, Decimal b) => a <= b ? a : b;

  /// Exact division returning a double (allowed ONLY for ratios & percentages per Spec §2).
  static double ratio(Decimal numerator, Decimal denominator) {
    if (denominator == Decimal.zero) {
      throw ArgumentError('Division by zero');
    }
    return (numerator / denominator).toDouble();
  }

  /// Exact division returning a Decimal rounded to [scale] decimal places.
  static Decimal divideDecimal(Decimal numerator, Decimal denominator, {int scale = 6}) {
    final rational = numerator / denominator;
    return rational.toDecimal(scaleOnInfinitePrecision: scale);
  }

  /// Floors a lot value down to nearest 0.01 step (Spec §14.8 half-close rule).
  static Decimal floorToLotStep(Decimal value) {
    final scaled = (value * hundred).floor();
    return (scaled / hundred).toDecimal();
  }

  /// Rounds a Decimal to 2 decimal places (half-up) for display/comparison.
  static String formatFixed2(Decimal value) => value.toStringAsFixed(2);
}
