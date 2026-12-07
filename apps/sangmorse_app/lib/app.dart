import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

import 'audio/morse_player.dart';
import 'screens/root_shell.dart';

/// Root widget for Sangmorse.
class SangmorseApp extends StatelessWidget {
  /// Creates the app.
  ///
  /// [player] is injectable so widget tests can run without a native audio
  /// plugin.
  const SangmorseApp({super.key, this.player});

  /// Optional audio player override.
  final MorsePlayer? player;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sangmorse',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.dark,
      home: RootShell(player: player),
    );
  }
}
