import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

import 'audio/morse_player.dart';
import 'data/progress_controller.dart';
import 'screens/root_shell.dart';

/// Root widget for Sangmorse.
class SangmorseApp extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sangmorse',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.light,
      home: RootShell(player: player, progress: progress),
    );
  }
}
