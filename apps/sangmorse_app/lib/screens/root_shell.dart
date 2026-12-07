import 'dart:async';

import 'package:flutter/material.dart';

import '../audio/audio_session_manager.dart';
import '../audio/managed_morse_player.dart';
import '../audio/morse_player.dart';
import 'calibration_screen.dart';
import 'exam_screen.dart';
import 'home_screen.dart';
import 'morse_table_screen.dart';

/// App shell with navigation between training and the Morse table.
class RootShell extends StatefulWidget {
  /// Creates the shell.
  ///
  /// [player] is injectable so widget tests run without the native plugin.
  const RootShell({super.key, this.player});

  /// Optional audio player override.
  final MorsePlayer? player;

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
  int _index = 0;

  @override
  void dispose() {
    unawaited(_player.dispose());
    super.dispose();
  }

  void _select(int index) => setState(() => _index = index);

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      HomeScreen(player: _player),
      MorseTableScreen(player: _player),
      CalibrationScreen(player: _player),
      ExamScreen(player: _player),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 900;

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: _select,
              labelType: NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _BrandMark(compact: true),
              ),
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.headphones),
                  selectedIcon: Icon(Icons.headphones, color: Colors.black),
                  label: Text('Luyện tập'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.grid_view),
                  selectedIcon: Icon(Icons.grid_view, color: Colors.black),
                  label: Text('Bảng mã'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.tune),
                  selectedIcon: Icon(Icons.tune, color: Colors.black),
                  label: Text('Hiệu chỉnh'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.lan),
                  selectedIcon: Icon(Icons.lan, color: Colors.black),
                  label: Text('Thi LAN'),
                ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: IndexedStack(index: _index, children: pages),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _select,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.headphones),
            label: 'Luyện tập',
          ),
          NavigationDestination(icon: Icon(Icons.grid_view), label: 'Bảng mã'),
          NavigationDestination(icon: Icon(Icons.tune), label: 'Hiệu chỉnh'),
          NavigationDestination(icon: Icon(Icons.lan), label: 'Thi LAN'),
        ],
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: compact ? 40 : 34,
      height: compact ? 40 : 34,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Text(
        '·−',
        style: TextStyle(
          color: Theme.of(context).colorScheme.onPrimary,
          fontWeight: FontWeight.w800,
          fontSize: compact ? 18 : 16,
        ),
      ),
    );
  }
}
