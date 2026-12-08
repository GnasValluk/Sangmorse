import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

import 'audio/morse_player.dart';
import 'data/progress_controller.dart';
import 'screens/root_shell.dart';

/// Root widget for Sangmorse.
class SangmorseApp extends StatefulWidget {
  /// Creates the app.
  ///
  /// [player] and [progress] are injectable so widget tests can run without a
  /// native audio plugin or a real profile file.
  const SangmorseApp({super.key, this.player, this.progress});

  /// Optional audio player override.
  final MorsePlayer? player;

  /// Optional local profile override.
  final ProgressController? progress;

  @override
  State<SangmorseApp> createState() => _SangmorseAppState();
}

class _SangmorseAppState extends State<SangmorseApp> {
  late final ProgressController _progress =
      widget.progress ?? ProgressController();
  late final ThemeModeController _theme = ThemeModeController(ThemeMode.light);
  late final bool _ownsProgress = widget.progress == null;
  bool _themeLoaded = false;

  @override
  void initState() {
    super.initState();
    _progress.addListener(_syncThemeFromProgress);
    _theme.addListener(_persistTheme);
    unawaited(_progress.load());
  }

  void _syncThemeFromProgress() {
    if (_themeLoaded || !_progress.isLoaded) return;
    _themeLoaded = true;
    final mode = AppTheme.modeFromName(_progress.data.settings.themeMode);
    if (_theme.mode != mode) _theme.mode = mode;
  }

  void _persistTheme() {
    if (!_themeLoaded || !_progress.isLoaded) return;
    final name = AppTheme.modeName(_theme.mode);
    final settings = _progress.data.settings;
    if (settings.themeMode == name) return;
    unawaited(_progress.updateSettings(settings.copyWith(themeMode: name)));
  }

  @override
  void dispose() {
    _progress.removeListener(_syncThemeFromProgress);
    _theme.removeListener(_persistTheme);
    _theme.dispose();
    if (_ownsProgress) _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThemeModeScope(
      controller: _theme,
      child: AnimatedBuilder(
        animation: _theme,
        builder: (context, _) => MaterialApp(
          title: 'Sangmorse',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: _theme.mode,
          home: RootShell(player: widget.player, progress: _progress),
        ),
      ),
    );
  }
}
