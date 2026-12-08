import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  test('dark theme uses the bright brand palette on navy', () {
    final theme = AppTheme.dark();
    expect(theme.colorScheme.primary, AppColors.tealBright);
    expect(theme.colorScheme.secondary, AppColors.amberBright);
    expect(theme.scaffoldBackgroundColor, AppColors.navy);
    expect(theme.cardColor, AppColors.navySurface);
    expect(theme.filledButtonTheme.style?.minimumSize?.resolve({}), const Size(120, 56));
  });

  test('light theme keeps the documented card and control radii', () {
    final theme = AppTheme.light();
    final shape = theme.cardTheme.shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(AppRadii.card));
    expect(AppRadii.card, 18);
    expect(AppRadii.control, 14);
  });
}
