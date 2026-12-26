import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trading_journal_app/core/config/app_env.dart';
import 'package:trading_journal_app/core/theme/app_colors.dart';
import 'package:trading_journal_app/core/theme/app_theme.dart';

void main() {
  test('Default theme mode is dark and toggles to light (Spec §9)', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(themeModeProvider), ThemeMode.dark);
    container.read(themeModeProvider.notifier).toggle();
    expect(container.read(themeModeProvider), ThemeMode.light);
  });

  test('Primary CTA brand color is NOT green or red (Spec §9)', () {
    expect(AppSemanticColors.dark.brandPrimary, isNot(AppSemanticColors.dark.pnlProfit));
    expect(AppSemanticColors.dark.brandPrimary, isNot(AppSemanticColors.dark.pnlLoss));
    expect(AppSemanticColors.light.brandPrimary, isNot(AppSemanticColors.light.pnlProfit));
    expect(AppSemanticColors.light.brandPrimary, isNot(AppSemanticColors.light.pnlLoss));
  });

  test('AppEnv never embeds anon key by default (Spec §0 & §10)', () {
    expect(AppEnv.supabaseAnonKey, isEmpty);
    expect(AppEnv.isSupabaseConfigured, isFalse);
  });
}
