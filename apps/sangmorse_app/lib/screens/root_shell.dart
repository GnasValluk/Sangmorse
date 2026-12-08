import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/audio_session_manager.dart';
import '../audio/managed_morse_player.dart';
import '../audio/morse_player.dart';
import '../data/progress_controller.dart';
import 'calibration_screen.dart';
import 'exam_screen.dart';
import 'home_screen.dart';
import 'morse_table_screen.dart';
import 'progress_screen.dart';

/// App shell with navigation between training, progress and the Morse table.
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
    unawaited(_player.dispose());
    if (widget.progress == null) _progress.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (_examLocked && index != 3) return;
    setState(() => _index = index);
  }

  void _onExamSessionChanged(bool active) {
    if (_examLocked == active) return;
    setState(() => _examLocked = active);
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      HomeScreen(player: _player, progress: _progress),
      MorseTableScreen(player: _player),
      CalibrationScreen(player: _player),
      ExamScreen(player: _player, onSessionChanged: _onExamSessionChanged),
      ProgressScreen(player: _player, controller: _progress),
    ];
    final pageStack = IndexedStack(
      index: _index,
      children: [
        for (var i = 0; i < pages.length; i++)
          TickerMode(enabled: i == _index, child: pages[i]),
      ],
    );
    final wide = MediaQuery.sizeOf(context).width >= 900;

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
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.headphones_outlined),
                    selectedIcon: Icon(Icons.headphones),
                    label: Text('Luyện tập'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.grid_view_outlined),
                    selectedIcon: Icon(Icons.grid_view),
                    label: Text('Bảng mã'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.tune_outlined),
                    selectedIcon: Icon(Icons.tune),
                    label: Text('Hiệu chỉnh'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.lan_outlined),
                    selectedIcon: Icon(Icons.lan),
                    label: Text('Thi LAN'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.insights_outlined),
                    selectedIcon: Icon(Icons.insights),
                    label: Text('Tiến độ'),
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
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.headphones_outlined),
                  selectedIcon: Icon(Icons.headphones),
                  label: 'Luyện tập',
                ),
                NavigationDestination(
                  icon: Icon(Icons.grid_view_outlined),
                  selectedIcon: Icon(Icons.grid_view),
                  label: 'Bảng mã',
                ),
                NavigationDestination(
                  icon: Icon(Icons.tune_outlined),
                  selectedIcon: Icon(Icons.tune),
                  label: 'Hiệu chỉnh',
                ),
                NavigationDestination(
                  icon: Icon(Icons.lan_outlined),
                  selectedIcon: Icon(Icons.lan),
                  label: 'Thi LAN',
                ),
                NavigationDestination(
                  icon: Icon(Icons.insights_outlined),
                  selectedIcon: Icon(Icons.insights),
                  label: 'Tiến độ',
                ),
              ],
            ),
    );
  }
}
