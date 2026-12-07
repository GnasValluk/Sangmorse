import 'package:flutter/material.dart';

/// Sangmorse design tokens (plan section 6.2).
abstract final class AppColors {
  static const navy = Color(0xFF0B1F33);
  static const navySurface = Color(0xFF102A44);
  static const teal = Color(0xFF00A896);
  static const amber = Color(0xFFFFB020);
  static const green = Color(0xFF2E7D32);
  static const red = Color(0xFFC62828);
  static const warning = Color(0xFFF9A825);
}

/// Light and dark Material 3 themes.
abstract final class AppTheme {
  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.teal,
        onPrimary: Colors.black,
        secondary: AppColors.amber,
        onSecondary: Colors.black,
        surface: AppColors.navy,
        onSurface: Color(0xFFE6EDF3),
        error: AppColors.red,
        onError: Colors.white,
      ),
      scaffoldBackgroundColor: AppColors.navy,
    );
    return _decorate(base);
  }

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: const ColorScheme.light(
        primary: AppColors.teal,
        onPrimary: Colors.white,
        secondary: AppColors.amber,
        onSecondary: Colors.black,
        surface: Color(0xFFF7FAFC),
        onSurface: AppColors.navy,
        error: AppColors.red,
        onError: Colors.white,
      ),
      scaffoldBackgroundColor: const Color(0xFFF7FAFC),
    );
    return _decorate(base);
  }

  static ThemeData _decorate(ThemeData base) {
    return base.copyWith(
      cardTheme: CardThemeData(
        color: base.colorScheme.surfaceContainerHigh,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: base.colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(120, 56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(120, 56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: base.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: base.colorScheme.primary,
        thumbColor: base.colorScheme.secondary,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: base.colorScheme.onSurface,
        displayColor: base.colorScheme.onSurface,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: base.scaffoldBackgroundColor,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
