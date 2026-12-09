import 'package:flutter/material.dart';

/// Sangmorse design tokens.
///
/// The palette is deliberately quiet: paper and ink in the light theme,
/// charcoal and warm grey in the dark theme, with one green accent and one
/// amber signal colour. The goal is a radio-console feel that stays readable
/// in a bright classroom.
abstract final class AppColors {
  // ---------------------------------------------------------------------------
  // Brand accents. The old names are kept so existing call sites keep working.
  // ---------------------------------------------------------------------------

  /// Primary action colour: a deep, low-chroma green.
  static const purple = Color(0xFF2F7A66);

  /// Primary accent on dark surfaces.
  static const purpleBright = Color(0xFF8FCBB8);

  /// Signal marker / tuning accent.
  static const amber = Color(0xFFB8720F);

  /// Signal marker on dark surfaces.
  static const amberBright = Color(0xFFE8B86B);

  // ---------------------------------------------------------------------------
  // Semantic colours.
  // ---------------------------------------------------------------------------

  /// Success.
  static const green = Color(0xFF3E8F55);

  /// Bright success for dark surfaces.
  static const greenBright = Color(0xFF8AD3A0);

  /// Error.
  static const red = Color(0xFFC24A4F);

  /// Bright error for dark surfaces.
  static const redBright = Color(0xFFF2B8B5);

  /// Warning. Dark enough to stay legible on paper.
  static const warning = Color(0xFFA8680A);

  /// Bright warning for dark surfaces.
  static const warningBright = Color(0xFFE8B86B);

  // ---------------------------------------------------------------------------
  // Surfaces.
  // ---------------------------------------------------------------------------

  /// Light scaffold: warm paper, not pure white, so white cards stand out.
  static const lightBackground = Color(0xFFF6F6F3);

  /// Light card surface.
  static const lightSurface = Color(0xFFFFFFFF);

  /// Default text colour on the light background.
  static const ink = Color(0xFF1B1D1C);

  /// Dark scaffold: near-black charcoal.
  static const navy = Color(0xFF101312);

  /// Raised dark surface.
  static const navySurface = Color(0xFF171A18);

  /// Even lighter dark surface for chips and inputs.
  static const navyRaised = Color(0xFF202420);

  // ---------------------------------------------------------------------------
  // Convenience aliases used by new code.
  // ---------------------------------------------------------------------------

  /// Primary accent alias.
  static const accent = purple;

  /// Dark primary accent alias.
  static const accentBright = purpleBright;

  /// Secondary text on light surfaces.
  static const inkMuted = Color(0xFF5B615D);

  /// Secondary text on dark surfaces.
  static const inkMutedDark = Color(0xFFA9B1AA);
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

/// Corner radii. Small radii read as an instrument panel rather than a toy.
abstract final class AppRadii {
  /// Small chips and badges.
  static const double chip = 6;

  /// Inputs and buttons.
  static const double control = 8;

  /// Cards and panels.
  static const double card = 12;
}

/// Light and dark Material 3 themes.
abstract final class AppTheme {
  /// Font family used for Vietnamese UI text.
  static const String fontFamily = 'Be Vietnam Pro';

  /// Font family used for Morse patterns, counters and timers.
  static const String monoFamily = 'JetBrains Mono';

  /// Parses a persisted theme mode name.
  static ThemeMode modeFromName(String? name) {
    return switch (name) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  /// Persisted name for [mode].
  static String modeName(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
  }

  /// Dark theme used by the app.
  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: AppColors.purpleBright,
      onPrimary: Color(0xFF062019),
      primaryContainer: Color(0xFF1D3C33),
      onPrimaryContainer: Color(0xFFD5F0E5),
      secondary: Color(0xFFC9D3CC),
      onSecondary: Color(0xFF1A211D),
      secondaryContainer: Color(0xFF28332C),
      onSecondaryContainer: Color(0xFFE1E8E2),
      tertiary: AppColors.amberBright,
      onTertiary: Color(0xFF2A1B00),
      tertiaryContainer: Color(0xFF3C2C0D),
      onTertiaryContainer: Color(0xFFFFE0B0),
      surface: AppColors.navy,
      onSurface: Color(0xFFECEEE9),
      onSurfaceVariant: AppColors.inkMutedDark,
      error: AppColors.redBright,
      onError: Color(0xFF3B0909),
      outline: Color(0xFF8B938D),
      outlineVariant: Color(0xFF353B36),
      surfaceContainerLowest: Color(0xFF0B0E0D),
      surfaceContainerLow: AppColors.navySurface,
      surfaceContainer: Color(0xFF1C201D),
      surfaceContainerHigh: Color(0xFF232824),
      surfaceContainerHighest: Color(0xFF2C322D),
      inverseSurface: Color(0xFFECEEE9),
      onInverseSurface: Color(0xFF1B1D1C),
    );
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.navy,
    );
    return _decorate(base).copyWith(
      cardColor: AppColors.navySurface,
      dividerColor: scheme.outlineVariant,
    );
  }

  /// Light theme used by the app.
  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: AppColors.purple,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFE3F0EA),
      onPrimaryContainer: Color(0xFF10352B),
      secondary: Color(0xFF4F5651),
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFE9EDE9),
      onSecondaryContainer: Color(0xFF242A26),
      tertiary: AppColors.amber,
      onTertiary: Colors.white,
      tertiaryContainer: Color(0xFFFFF1DA),
      onTertiaryContainer: Color(0xFF3F2700),
      surface: AppColors.lightSurface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.inkMuted,
      error: AppColors.red,
      onError: Colors.white,
      outline: Color(0xFF8C918D),
      outlineVariant: Color(0xFFDADDD9),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Color(0xFFFBFBF9),
      surfaceContainer: Color(0xFFF3F4F1),
      surfaceContainerHigh: Color(0xFFECEEE9),
      surfaceContainerHighest: Color(0xFFE5E8E2),
      inverseSurface: AppColors.ink,
      onInverseSurface: Color(0xFFF3F4F1),
    );
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.lightBackground,
    );
    return _decorate(base).copyWith(
      cardColor: AppColors.lightSurface,
      dividerColor: scheme.outlineVariant,
    );
  }

  static ThemeData _decorate(ThemeData base) {
    final scheme = base.colorScheme;
    final light = base.brightness == Brightness.light;
    final ink = scheme.onSurface;
    final textTheme = base.textTheme.copyWith(
      displayLarge: _text(34, FontWeight.w700, 1.15, ink),
      displayMedium: _text(30, FontWeight.w700, 1.15, ink),
      displaySmall: _text(26, FontWeight.w700, 1.18, ink),
      headlineMedium: _text(24, FontWeight.w700, 1.2, ink),
      headlineSmall: _text(21, FontWeight.w700, 1.25, ink),
      titleLarge: _text(18, FontWeight.w600, 1.3, ink),
      titleMedium: _text(16, FontWeight.w600, 1.35, ink),
      titleSmall: _text(14, FontWeight.w600, 1.35, ink),
      bodyLarge: _text(16, FontWeight.w400, 1.5, ink),
      bodyMedium: _text(15, FontWeight.w400, 1.5, ink),
      bodySmall: _text(13, FontWeight.w400, 1.45, ink),
      labelLarge: _text(14, FontWeight.w600, 1.2, ink),
      labelMedium: _text(12, FontWeight.w600, 1.2, ink),
      labelSmall: _text(11, FontWeight.w600, 1.2, ink),
    );

    return base.copyWith(
      textTheme: textTheme,
      splashFactory: InkSparkle.splashFactory,
      cardTheme: CardThemeData(
        color: light ? AppColors.lightSurface : AppColors.navySurface,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(112, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(112, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          side: BorderSide(color: scheme.outline.withValues(alpha: 0.7)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: false,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
        ),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
      ),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: scheme.primary,
        thumbColor: scheme.primary,
        inactiveTrackColor: scheme.surfaceContainerHighest,
        overlayColor: scheme.primary.withValues(alpha: 0.10),
        trackHeight: 3,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.onSurfaceVariant,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.surfaceContainerHighest,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: base.scaffoldBackgroundColor,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleSpacing: 20,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        actionsIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: scheme.surfaceContainerLow,
        side: BorderSide(color: scheme.outlineVariant),
        labelStyle: textTheme.labelMedium?.copyWith(color: scheme.onSurface),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.chip),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 66,
        elevation: 0,
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => textTheme.labelMedium?.copyWith(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: scheme.primary, size: 22),
        unselectedIconTheme: IconThemeData(
          color: scheme.onSurfaceVariant,
          size: 22,
        ),
        selectedLabelTextStyle: textTheme.labelMedium?.copyWith(
          color: scheme.primary,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
        insetPadding: const EdgeInsets.all(16),
      ),
      dividerTheme: DividerThemeData(
        space: 1,
        thickness: 1,
        color: scheme.outlineVariant,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
        linearMinHeight: 4,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontFamily: fontFamily,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.control),
            ),
          ),
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.selected)
                  ? scheme.primary
                  : scheme.outlineVariant,
            ),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.primaryContainer
                : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(40, 40),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.control),
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        iconColor: scheme.onSurfaceVariant,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: textTheme.bodySmall?.copyWith(
          color: scheme.onInverseSurface,
        ),
        waitDuration: const Duration(milliseconds: 450),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: scheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }

  static TextStyle _text(
    double size,
    FontWeight weight,
    double height,
    Color color,
  ) {
    return TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: -0.1,
      color: color,
    );
  }
}
