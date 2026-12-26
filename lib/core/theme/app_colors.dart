import 'package:flutter/material.dart';

/// Semantic color tokens from `design-system/MASTER.md`.
///
/// Spec §9 rule: Green ([pnlProfit]) and Red ([pnlLoss]) are STRICTLY reserved
/// for P&L figures and Stop-Trading HIT banners — never for generic CTA buttons.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.bgCanvas,
    required this.bgSurface,
    required this.bgElevated,
    required this.borderSubtle,
    required this.borderFocus,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.brandPrimary,
    required this.brandOnPrimary,
    required this.brandSubtle,
    required this.infoAccent,
    required this.pnlProfit,
    required this.pnlProfitBg,
    required this.pnlLoss,
    required this.pnlLossBg,
    required this.pnlBreakeven,
    required this.pnlBreakevenBg,
    required this.statusWarn,
    required this.statusWarnBg,
    required this.statusHit,
  });

  final Color bgCanvas;
  final Color bgSurface;
  final Color bgElevated;
  final Color borderSubtle;
  final Color borderFocus;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color brandPrimary;
  final Color brandOnPrimary;
  final Color brandSubtle;
  final Color infoAccent;
  final Color pnlProfit;
  final Color pnlProfitBg;
  final Color pnlLoss;
  final Color pnlLossBg;
  final Color pnlBreakeven;
  final Color pnlBreakevenBg;
  final Color statusWarn;
  final Color statusWarnBg;
  final Color statusHit;

  static const dark = AppSemanticColors(
    bgCanvas: Color(0xFF090B10),
    bgSurface: Color(0xFF11151E),
    bgElevated: Color(0xFF181E2B),
    borderSubtle: Color(0xFF252D3F),
    borderFocus: Color(0xFFE5A93C),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFF94A3B8),
    textMuted: Color(0xFF64748B),
    brandPrimary: Color(0xFFE5A93C),
    brandOnPrimary: Color(0xFF0B0D12),
    brandSubtle: Color(0xFF2B2212),
    infoAccent: Color(0xFF3B82F6),
    pnlProfit: Color(0xFF22C55E),
    pnlProfitBg: Color(0xFF11291D),
    pnlLoss: Color(0xFFEF4444),
    pnlLossBg: Color(0xFF2D1418),
    pnlBreakeven: Color(0xFF94A3B8),
    pnlBreakevenBg: Color(0xFF1E2534),
    statusWarn: Color(0xFFF59E0B),
    statusWarnBg: Color(0xFF2B200E),
    statusHit: Color(0xFFDC2626),
  );

  static const light = AppSemanticColors(
    bgCanvas: Color(0xFFF4F6F9),
    bgSurface: Color(0xFFFFFFFF),
    bgElevated: Color(0xFFEBEEF4),
    borderSubtle: Color(0xFFD5DCE6),
    borderFocus: Color(0xFFB87D14),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF475569),
    textMuted: Color(0xFF64748B),
    brandPrimary: Color(0xFFB87D14),
    brandOnPrimary: Color(0xFFFFFFFF),
    brandSubtle: Color(0xFFFEF6E6),
    infoAccent: Color(0xFF2563EB),
    pnlProfit: Color(0xFF15803D),
    pnlProfitBg: Color(0xFFDCFCE7),
    pnlLoss: Color(0xFFDC2626),
    pnlLossBg: Color(0xFFFEE2E2),
    pnlBreakeven: Color(0xFF64748B),
    pnlBreakevenBg: Color(0xFFE2E8F0),
    statusWarn: Color(0xFFD97706),
    statusWarnBg: Color(0xFFFEF3C7),
    statusHit: Color(0xFFB91C1C),
  );

  @override
  AppSemanticColors copyWith({
    Color? bgCanvas,
    Color? bgSurface,
    Color? bgElevated,
    Color? borderSubtle,
    Color? borderFocus,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? brandPrimary,
    Color? brandOnPrimary,
    Color? brandSubtle,
    Color? infoAccent,
    Color? pnlProfit,
    Color? pnlProfitBg,
    Color? pnlLoss,
    Color? pnlLossBg,
    Color? pnlBreakeven,
    Color? pnlBreakevenBg,
    Color? statusWarn,
    Color? statusWarnBg,
    Color? statusHit,
  }) {
    return AppSemanticColors(
      bgCanvas: bgCanvas ?? this.bgCanvas,
      bgSurface: bgSurface ?? this.bgSurface,
      bgElevated: bgElevated ?? this.bgElevated,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      borderFocus: borderFocus ?? this.borderFocus,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      brandPrimary: brandPrimary ?? this.brandPrimary,
      brandOnPrimary: brandOnPrimary ?? this.brandOnPrimary,
      brandSubtle: brandSubtle ?? this.brandSubtle,
      infoAccent: infoAccent ?? this.infoAccent,
      pnlProfit: pnlProfit ?? this.pnlProfit,
      pnlProfitBg: pnlProfitBg ?? this.pnlProfitBg,
      pnlLoss: pnlLoss ?? this.pnlLoss,
      pnlLossBg: pnlLossBg ?? this.pnlLossBg,
      pnlBreakeven: pnlBreakeven ?? this.pnlBreakeven,
      pnlBreakevenBg: pnlBreakevenBg ?? this.pnlBreakevenBg,
      statusWarn: statusWarn ?? this.statusWarn,
      statusWarnBg: statusWarnBg ?? this.statusWarnBg,
      statusHit: statusHit ?? this.statusHit,
    );
  }

  @override
  AppSemanticColors lerp(ThemeExtension<AppSemanticColors>? other, double t) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      bgCanvas: Color.lerp(bgCanvas, other.bgCanvas, t)!,
      bgSurface: Color.lerp(bgSurface, other.bgSurface, t)!,
      bgElevated: Color.lerp(bgElevated, other.bgElevated, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      borderFocus: Color.lerp(borderFocus, other.borderFocus, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      brandPrimary: Color.lerp(brandPrimary, other.brandPrimary, t)!,
      brandOnPrimary: Color.lerp(brandOnPrimary, other.brandOnPrimary, t)!,
      brandSubtle: Color.lerp(brandSubtle, other.brandSubtle, t)!,
      infoAccent: Color.lerp(infoAccent, other.infoAccent, t)!,
      pnlProfit: Color.lerp(pnlProfit, other.pnlProfit, t)!,
      pnlProfitBg: Color.lerp(pnlProfitBg, other.pnlProfitBg, t)!,
      pnlLoss: Color.lerp(pnlLoss, other.pnlLoss, t)!,
      pnlLossBg: Color.lerp(pnlLossBg, other.pnlLossBg, t)!,
      pnlBreakeven: Color.lerp(pnlBreakeven, other.pnlBreakeven, t)!,
      pnlBreakevenBg: Color.lerp(pnlBreakevenBg, other.pnlBreakevenBg, t)!,
      statusWarn: Color.lerp(statusWarn, other.statusWarn, t)!,
      statusWarnBg: Color.lerp(statusWarnBg, other.statusWarnBg, t)!,
      statusHit: Color.lerp(statusHit, other.statusHit, t)!,
    );
  }
}

extension AppSemanticColorsX on BuildContext {
  AppSemanticColors get colors =>
      Theme.of(this).extension<AppSemanticColors>() ?? AppSemanticColors.dark;
}
