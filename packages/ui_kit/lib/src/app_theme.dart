import 'package:flutter/material.dart';

/// Sangmorse design tokens.
///
/// The light theme is the default: white surfaces, black text and a saturated
/// violet primary, so the training screen stays readable in bright classrooms
/// and on dim monitors alike.
abstract final class AppColors {
  /// Deep navy used for dark surfaces.
  static const navy = Color(0xFF081826);

  /// Raised dark surface.
  static const navySurface = Color(0xFF102A44);

  /// Even lighter dark surface for chips and inputs.
  static const navyRaised = Color(0xFF17395A);

  /// Primary action colour: violet.
  static const purple = Color(0xFF6D28D9);

  /// Brighter violet for highlights, the logo and dark surfaces.
  static const purpleBright = Color(0xFFA78BFA);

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

  /// Warning. Kept dark enough to stay legible on white surfaces.
  static const warning = Color(0xFFB45309);

  /// Light scaffold.
  static const lightBackground = Color(0xFFFFFFFF);

  /// Light surface.
  static const lightSurface = Color(0xFFFFFFFF);

  /// Default text colour on the light background.
  static const ink = Color(0xFF000000);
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
        primary: AppColors.purpleBright,
        onPrimary: Color(0xFF1E1B4B),
        primaryContainer: Color(0xFF3B0764),
        onPrimaryContainer: Color(0xFFE9D5FF),
        secondary: Color(0xFFC4B5FD),
        onSecondary: Color(0xFF2E1065),
        secondaryContainer: Color(0xFF4C1D95),
        onSecondaryContainer: Color(0xFFEDE9FE),
        tertiary: AppColors.amberBright,
        onTertiary: Color(0xFF221400),
        tertiaryContainer: Color(0xFF3A2A06),
        onTertiaryContainer: AppColors.amberBright,
        surface: AppColors.navy,
        onSurface: Color(0xFFF2F7FB),
        onSurfaceVariant: Color(0xFFC4C9D4),
        error: AppColors.redBright,
        onError: Color(0xFF2A0505),
        outline: Color(0xFF8A7FA8),
        outlineVariant: Color(0xFF3B3352),
      ),
      scaffoldBackgroundColor: AppColors.navy,
    );
    return _decorate(base).copyWith(
      cardColor: AppColors.navySurface,
      dividerColor: const Color(0xFF3B3352),
    );
  }

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: fontFamily,
      colorScheme: const ColorScheme.light(
        primary: AppColors.purple,
        onPrimary: Colors.white,
        primaryContainer: Color(0xFFEDE9FE),
        onPrimaryContainer: Color(0xFF2E1065),
        secondary: Color(0xFF7C3AED),
        onSecondary: Colors.white,
        secondaryContainer: Color(0xFFF3E8FF),
        onSecondaryContainer: Color(0xFF3B0764),
        tertiary: Color(0xFFB45309),
        onTertiary: Colors.white,
        tertiaryContainer: Color(0xFFFFF3E0),
        onTertiaryContainer: Color(0xFF451A03),
        surface: AppColors.lightSurface,
        onSurface: AppColors.ink,
        onSurfaceVariant: Color(0xFF52525B),
        error: AppColors.red,
        onError: Colors.white,
        outline: Color(0xFFA1A1AA),
        outlineVariant: Color(0xFFE4E4E7),
      ),
      scaffoldBackgroundColor: AppColors.lightBackground,
    );
    return _decorate(base).copyWith(
      cardColor: AppColors.lightSurface,
      dividerColor: const Color(0xFFE4E4E7),
    );
  }

  static ThemeData _decorate(ThemeData base) {
    final light = base.brightness == Brightness.light;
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
        color: light
            ? AppColors.lightSurface
            : base.colorScheme.surfaceContainerHigh,
        elevation: light ? 1 : 0,
        shadowColor: base.colorScheme.primary.withValues(alpha: 0.10),
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: BorderSide(
            color: base.colorScheme.outlineVariant.withValues(
              alpha: light ? 0.9 : 0.55,
            ),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(120, 56),
          elevation: 0,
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
        fillColor: light
            ? const Color(0xFFF4F4F5)
            : base.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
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
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? base.colorScheme.primary
                : base.colorScheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => textTheme.labelMedium?.copyWith(
            color: states.contains(WidgetState.selected)
                ? base.colorScheme.primary
                : base.colorScheme.onSurfaceVariant,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w600,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: base.colorScheme.surface,
        indicatorColor: base.colorScheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: base.colorScheme.primary),
        unselectedIconTheme: IconThemeData(
          color: base.colorScheme.onSurfaceVariant,
        ),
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
      dividerTheme: DividerThemeData(
        space: 1,
        thickness: 1,
        color: base.colorScheme.outlineVariant.withValues(alpha: 0.7),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: base.colorScheme.primary,
        linearTrackColor: base.colorScheme.primary.withValues(alpha: 0.12),
        linearMinHeight: 7,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.comfortable,
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.control),
            ),
          ),
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.selected)
                  ? base.colorScheme.primary
                  : base.colorScheme.outlineVariant,
            ),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: base.colorScheme.inverseSurface,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: textTheme.bodySmall?.copyWith(
          color: base.colorScheme.onInverseSurface,
        ),
        waitDuration: const Duration(milliseconds: 500),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
          TargetPlatform.windows: ZoomPageTransitionsBuilder(),
          TargetPlatform.linux: ZoomPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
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
