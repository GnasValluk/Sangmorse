import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/audio_session_manager.dart';
import '../audio/managed_morse_player.dart';
import '../audio/morse_player.dart';
import '../data/progress_controller.dart';
import '../l10n/app_language.dart';
import 'calibration_screen.dart';
import 'exam_screen.dart';
import 'home_screen.dart';
import 'morse_table_screen.dart';
import 'progress_screen.dart';
import 'settings_screen.dart';

/// App shell with navigation between training, progress, settings and the
/// Morse table.
class RootShell extends StatefulWidget {
  /// Creates the shell.
  ///
  /// [player] and [progress] are injectable so widget tests run without native
  /// plugins or a real profile file.
  const RootShell({super.key, this.player, this.progress});

  /// Optional audio player override.
  final MorsePlayer? player;

  /// Optional local profile override.
  final ProgressController? progress;

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  late final MorsePlayer _player =
      widget.player ??
      ManagedMorsePlayer(
        inner: SoLoudMorsePlayer(),
        session: PlatformAudioSessionManager(),
      );
  late final ProgressController _progress =
      widget.progress ?? ProgressController();
  final ValueNotifier<String?> _draft = ValueNotifier<String?>(null);
  int _index = 0;
  bool _examLocked = false;

  @override
  void initState() {
    super.initState();
    _progress.addListener(_syncRadio);
    unawaited(_progress.load());
  }

  void _syncRadio() {
    if (!_progress.isLoaded) return;
    _player.setRadioConfig(_progress.data.settings.radioConfig);
  }

  @override
  void dispose() {
    _progress.removeListener(_syncRadio);
    _draft.dispose();
    unawaited(_player.dispose());
    if (widget.progress == null) _progress.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (_examLocked && index != 3) return;
    setState(() => _index = index);
  }

  void _useMessage(String text) {
    _draft.value = text;
    _select(0);
  }

  void _onExamSessionChanged(bool active) {
    if (_examLocked == active) return;
    setState(() => _examLocked = active);
  }

  @override
  Widget build(BuildContext context) {
    final settingsIndex = 5;
    final pages = <Widget>[
      HomeScreen(
        player: _player,
        progress: _progress,
        draft: _draft,
        onOpenSettings: () => _select(settingsIndex),
      ),
      MorseTableScreen(player: _player),
      CalibrationScreen(player: _player),
      ExamScreen(player: _player, onSessionChanged: _onExamSessionChanged),
      ProgressScreen(
        player: _player,
        controller: _progress,
        onOpenSettings: () => _select(settingsIndex),
      ),
      SettingsScreen(controller: _progress, onUseMessage: _useMessage),
    ];
    final pageStack = IndexedStack(
      index: _index,
      children: [
        for (var i = 0; i < pages.length; i++)
          TickerMode(enabled: i == _index, child: pages[i]),
      ],
    );
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final destinations = [
      (
        icon: Icons.headphones_outlined,
        selected: Icons.headphones,
        label: context.tr('Luyện tập', 'Train'),
      ),
      (
        icon: Icons.grid_view_outlined,
        selected: Icons.grid_view,
        label: context.tr('Bảng mã', 'Alphabet'),
      ),
      (
        icon: Icons.tune_outlined,
        selected: Icons.tune,
        label: context.tr('Hiệu chỉnh', 'Calibrate'),
      ),
      (
        icon: Icons.lan_outlined,
        selected: Icons.lan,
        label: context.tr('Thi LAN', 'LAN exam'),
      ),
      (
        icon: Icons.insights_outlined,
        selected: Icons.insights,
        label: context.tr('Tiến độ', 'Progress'),
      ),
      (
        icon: Icons.settings_outlined,
        selected: Icons.settings,
        label: context.tr('Cài đặt', 'Settings'),
      ),
    ];

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            if (!_examLocked) ...[
              NavigationRail(
                selectedIndex: _index,
                onDestinationSelected: _select,
                labelType: NavigationRailLabelType.all,
                minWidth: 92,
                leading: const Padding(
                  padding: EdgeInsets.only(top: 8, bottom: 18),
                  child: BrandLogo(compact: true),
                ),
                destinations: [
                  for (final destination in destinations)
                    NavigationRailDestination(
                      icon: Icon(destination.icon),
                      selectedIcon: Icon(destination.selected),
                      label: Text(destination.label),
                    ),
                ],
              ),
              const VerticalDivider(width: 1),
            ],
            Expanded(child: pageStack),
          ],
        ),
      );
    }

    return Scaffold(
      body: pageStack,
      bottomNavigationBar: _examLocked
          ? null
          : NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: _select,
              destinations: [
                for (final destination in destinations)
                  NavigationDestination(
                    icon: Icon(destination.icon),
                    selectedIcon: Icon(destination.selected),
                    label: destination.label,
                  ),
              ],
            ),
    );
  }
}
