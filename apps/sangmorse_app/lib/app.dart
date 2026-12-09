import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:ui_kit/ui_kit.dart';

import 'audio/morse_player.dart';
import 'data/progress_controller.dart';
import 'l10n/app_language.dart';
import 'screens/root_shell.dart';
import 'widgets/splash_gate.dart';

/// Root widget for Sangmorse.
class SangmorseApp extends StatefulWidget {
  /// Creates the app.
  ///
  /// [player] and [progress] are injectable so widget tests can run without a
  /// native audio plugin or a real profile file.
  const SangmorseApp({super.key, this.player, this.progress, this.showSplash});

  /// Optional audio player override.
  final MorsePlayer? player;

  /// Optional local profile override.
  final ProgressController? progress;

  /// Whether to play the logo intro.
  ///
  /// Defaults to `true` in the real app and `false` whenever a [player] is
  /// injected, so widget tests start on the first screen.
  final bool? showSplash;

  @override
  State<SangmorseApp> createState() => _SangmorseAppState();
}

class _SangmorseAppState extends State<SangmorseApp> {
  late final ProgressController _progress =
      widget.progress ?? ProgressController();
  late final ThemeModeController _theme = ThemeModeController(ThemeMode.light);
  late final AppLanguageController _language = AppLanguageController();
  late final bool _ownsProgress = widget.progress == null;
  bool _themeLoaded = false;
  bool _languageLoaded = false;

  @override
  void initState() {
    super.initState();
    _progress.addListener(_syncFromProgress);
    _theme.addListener(_persistTheme);
    _language.addListener(_persistLanguage);
    unawaited(_progress.load());
  }

  void _syncFromProgress() {
    if (!_progress.isLoaded) return;
    final settings = _progress.data.settings;
    if (!_themeLoaded) {
      _themeLoaded = true;
      final mode = AppTheme.modeFromName(settings.themeMode);
      if (_theme.mode != mode) _theme.mode = mode;
    }
    if (!_languageLoaded) {
      _languageLoaded = true;
      final language = AppLanguage.fromName(settings.language);
      if (_language.language != language) _language.language = language;
    }
  }

  void _persistTheme() {
    if (!_themeLoaded || !_progress.isLoaded) return;
    final name = AppTheme.modeName(_theme.mode);
    final settings = _progress.data.settings;
    if (settings.themeMode == name) return;
    unawaited(_progress.updateSettings(settings.copyWith(themeMode: name)));
  }

  void _persistLanguage() {
    if (!_languageLoaded || !_progress.isLoaded) return;
    final name = _language.language.name;
    final settings = _progress.data.settings;
    if (settings.language == name) return;
    unawaited(_progress.updateSettings(settings.copyWith(language: name)));
  }

  @override
  void dispose() {
    _progress.removeListener(_syncFromProgress);
    _theme.removeListener(_persistTheme);
    _language.removeListener(_persistLanguage);
    _theme.dispose();
    _language.dispose();
    if (_ownsProgress) _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThemeModeScope(
      controller: _theme,
      child: AppLanguageScope(
        controller: _language,
        child: AnimatedBuilder(
          animation: Listenable.merge([_theme, _language]),
          builder: (context, _) => MaterialApp(
            onGenerateTitle: (context) => context.tr(
              'Sangmorse — Luyện thu Morse',
              'Sangmorse — Morse trainer',
            ),
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: _theme.mode,
            locale: _language.language.locale,
            supportedLocales: const [Locale('vi'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: SplashGate(
              enabled: widget.showSplash ?? widget.player == null,
              child: RootShell(player: widget.player, progress: _progress),
            ),
          ),
        ),
      ),
    );
  }
}
