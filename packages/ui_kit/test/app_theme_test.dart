import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  test('light theme uses ink on paper with a green primary', () {
    final theme = AppTheme.light();
    expect(theme.brightness, Brightness.light);
    expect(theme.colorScheme.primary, AppColors.purple);
    expect(theme.colorScheme.onSurface, AppColors.ink);
    expect(theme.scaffoldBackgroundColor, AppColors.lightBackground);
    expect(theme.cardColor, AppColors.lightSurface);
  });

  test('dark theme keeps the bright brand palette on charcoal', () {
    final theme = AppTheme.dark();
    expect(theme.colorScheme.primary, AppColors.purpleBright);
    expect(theme.colorScheme.tertiary, AppColors.amberBright);
    expect(theme.scaffoldBackgroundColor, AppColors.navy);
    expect(theme.cardColor, AppColors.navySurface);
    expect(
      theme.filledButtonTheme.style?.minimumSize?.resolve({}),
      const Size(112, 48),
    );
  });

  test('light theme keeps the compact card and control radii', () {
    final theme = AppTheme.light();
    final shape = theme.cardTheme.shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(AppRadii.card));
    expect(AppRadii.card, 12);
    expect(AppRadii.control, 8);
  });

  test('theme mode names round-trip through persistence', () {
    for (final mode in ThemeMode.values) {
      expect(AppTheme.modeFromName(AppTheme.modeName(mode)), mode);
    }
    expect(AppTheme.modeFromName('nonsense'), ThemeMode.system);
  });
}
