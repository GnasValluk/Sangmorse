import 'package:flutter/material.dart';

/// Sangmorse design tokens.
///
/// Colours are intentionally saturated: the training screen is used in bright
/// classrooms and on dim monitors, so low-contrast pastels are avoided.
abstract final class AppColors {
  /// Deep navy used for dark surfaces.
  static const navy = Color(0xFF081826);

  /// Raised dark surface.
  static const navySurface = Color(0xFF102A44);

  /// Even lighter dark surface for chips and inputs.
  static const navyRaised = Color(0xFF17395A);

  /// Primary action colour.
  static const teal = Color(0xFF00BFA6);

  /// Brighter teal for highlights and the logo.
  static const tealBright = Color(0xFF2BE6C8);

  /// Amber used for markers and speed accents.
  static const amber = Color(0xFFFFB020);

  /// Brighter amber for gradients.
  static const amberBright = Color(0xFFFFD15C);

  /// Success.
  static const green = Color(0xFF2E7D32);

  /// Bright success for dark surfaces.
  static const greenBright = Color(0xFF4ADE80);

  /// Error.
  static const red = Color(0xFFD32F2F);

  /// Bright error for dark surfaces.
  static const redBright = Color(0xFFFF6B6B);

  /// Warning.
  static const warning = Color(0xFFF9A825);

  /// Light scaffold.
  static const lightBackground = Color(0xFFF4F8FB);

  /// Light surface.
  static const lightSurface = Color(0xFFFFFFFF);
}

/// Spacing scale.
abstract final class AppSpacing {
  /// 4 logical pixels.
  static const double xs = 4;

  /// 8 logical pixels.
  static const double sm = 8;

  /// 12 logical pixels.
  static const double md = 12;

  /// 16 logical pixels.
  static const double lg = 16;

  /// 24 logical pixels.
  static const double xl = 24;

  /// 32 logical pixels.
  static const double xxl = 32;
}

/// Corner radii.
abstract final class AppRadii {
  /// Small chips and badges.
  static const double chip = 10;

  /// Inputs and buttons.
  static const double control = 14;

  /// Cards and panels.
  static const double card = 18;
}

/// Light and dark Material 3 themes.
abstract final class AppTheme {
  /// Font family used for Vietnamese UI text.
  static const String fontFamily = 'Be Vietnam Pro';

  /// Font family used for Morse patterns, counters and timers.
  static const String monoFamily = 'JetBrains Mono';

  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.tealBright,
        onPrimary: Color(0xFF04121F),
        primaryContainer: Color(0xFF073B36),
        onPrimaryContainer: AppColors.tealBright,
        secondary: AppColors.amberBright,
        onSecondary: Color(0xFF221400),
        secondaryContainer: Color(0xFF3A2A06),
        onSecondaryContainer: AppColors.amberBright,
        surface: AppColors.navy,
        onSurface: Color(0xFFF2F7FB),
        onSurfaceVariant: Color(0xFFB7C7D6),
        error: AppColors.redBright,
        onError: Color(0xFF2A0505),
        outline: Color(0xFF6B8299),
        outlineVariant: Color(0xFF294763),
      ),
      scaffoldBackgroundColor: AppColors.navy,
    );
    return _decorate(base).copyWith(
      cardColor: AppColors.navySurface,
      dividerColor: const Color(0xFF294763),
    );
  }

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: fontFamily,
      colorScheme: const ColorScheme.light(
        primary: Color(0xFF008C79),
        onPrimary: Colors.white,
        primaryContainer: Color(0xFFB8F2E8),
        onPrimaryContainer: Color(0xFF00251F),
        secondary: Color(0xFF8A5A00),
        onSecondary: Colors.white,
        secondaryContainer: Color(0xFFFFE7B8),
        onSecondaryContainer: Color(0xFF2B1B00),
        surface: AppColors.lightSurface,
        onSurface: AppColors.navy,
        onSurfaceVariant: Color(0xFF44586B),
        error: AppColors.red,
        onError: Colors.white,
        outline: Color(0xFF6B8299),
        outlineVariant: Color(0xFFC9D8E4),
      ),
      scaffoldBackgroundColor: AppColors.lightBackground,
    );
    return _decorate(base);
  }

  static ThemeData _decorate(ThemeData base) {
    final textTheme = base.textTheme
        .apply(
          bodyColor: base.colorScheme.onSurface,
          displayColor: base.colorScheme.onSurface,
        )
        .copyWith(
          displayLarge: _text(base, 40, FontWeight.w800, 1.1),
          displayMedium: _text(base, 34, FontWeight.w800, 1.12),
          displaySmall: _text(base, 30, FontWeight.w800, 1.15),
          headlineMedium: _text(base, 26, FontWeight.w700, 1.2),
          headlineSmall: _text(base, 22, FontWeight.w700, 1.25),
          titleLarge: _text(base, 20, FontWeight.w700, 1.3),
          titleMedium: _text(base, 17, FontWeight.w600, 1.35),
          titleSmall: _text(base, 15, FontWeight.w600, 1.35),
          bodyLarge: _text(base, 16, FontWeight.w400, 1.45),
          bodyMedium: _text(base, 15, FontWeight.w400, 1.5),
          bodySmall: _text(base, 13, FontWeight.w400, 1.45),
          labelLarge: _text(base, 14, FontWeight.w600, 1.2),
          labelMedium: _text(base, 12, FontWeight.w600, 1.2),
          labelSmall: _text(base, 11, FontWeight.w600, 1.2),
        );

    return base.copyWith(
      textTheme: textTheme,
      cardTheme: CardThemeData(
        color: base.colorScheme.surfaceContainerHigh,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: BorderSide(
            color: base.colorScheme.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(120, 56),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(120, 56),
          side: BorderSide(
            color: base.colorScheme.outline.withValues(alpha: 0.6),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: base.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.45,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide.none,
        ),
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: base.colorScheme.onSurfaceVariant,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: base.colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
        ),
      ),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: base.colorScheme.primary,
        thumbColor: base.colorScheme.secondary,
        inactiveTrackColor: base.colorScheme.outlineVariant,
        trackHeight: 5,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? base.colorScheme.onPrimary
              : base.colorScheme.onSurfaceVariant,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? base.colorScheme.primary
              : base.colorScheme.outlineVariant,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: base.scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: base.colorScheme.surfaceContainerHigh,
        side: BorderSide(
          color: base.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
        labelStyle: textTheme.labelLarge,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.chip),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: base.colorScheme.surface,
        indicatorColor: base.colorScheme.primaryContainer,
        labelTextStyle: WidgetStatePropertyAll(textTheme.labelMedium),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: base.colorScheme.surface,
        indicatorColor: base.colorScheme.primaryContainer,
        selectedLabelTextStyle: textTheme.labelMedium?.copyWith(
          color: base.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: textTheme.labelMedium?.copyWith(
          color: base.colorScheme.onSurfaceVariant,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: base.colorScheme.surfaceContainerHighest,
        contentTextStyle: textTheme.bodyMedium,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
      ),
    );
  }

  static TextStyle? _text(
    ThemeData base,
    double size,
    FontWeight weight,
    double height,
  ) {
    return TextStyle(
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: -0.1,
    );
  }
}
