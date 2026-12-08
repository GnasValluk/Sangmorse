import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  test('light theme uses black text on white with a violet primary', () {
    final theme = AppTheme.light();
    expect(theme.brightness, Brightness.light);
    expect(theme.colorScheme.primary, AppColors.purple);
    expect(theme.colorScheme.onSurface, AppColors.ink);
    expect(theme.scaffoldBackgroundColor, Colors.white);
    expect(theme.cardColor, Colors.white);
  });

  test('dark theme keeps the bright brand palette on navy', () {
    final theme = AppTheme.dark();
    expect(theme.colorScheme.primary, AppColors.purpleBright);
    expect(theme.colorScheme.tertiary, AppColors.amberBright);
    expect(theme.scaffoldBackgroundColor, AppColors.navy);
    expect(theme.cardColor, AppColors.navySurface);
    expect(
      theme.filledButtonTheme.style?.minimumSize?.resolve({}),
      const Size(120, 56),
    );
  });

  test('light theme keeps the documented card and control radii', () {
    final theme = AppTheme.light();
    final shape = theme.cardTheme.shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(AppRadii.card));
    expect(AppRadii.card, 18);
    expect(AppRadii.control, 14);
  });
}
