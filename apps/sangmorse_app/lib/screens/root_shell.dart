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
    if (mounted) setState(() {});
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
      MorseTableScreen(player: _player, progress: _progress),
      CalibrationScreen(player: _player),
      ExamScreen(
        player: _player,
        speedUnit: _progress.isLoaded
            ? _progress.data.settings.speedUnit
            : SpeedUnit.charactersPerMinute,
        onSessionChanged: _onExamSessionChanged,
      ),
      ProgressScreen(
        player: _player,
        controller: _progress,
        onOpenSettings: () => _select(settingsIndex),
      ),
      SettingsScreen(controller: _progress, onUseMessage: _useMessage),
    ];
    final pageStack = _AnimatedPageStack(index: _index, children: pages);
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;
    final compact = width < 700;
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
        label: context.tr('Thi', 'Exam'),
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
              height: compact ? 64 : null,
              labelBehavior: compact
                  ? NavigationDestinationLabelBehavior.onlyShowSelected
                  : NavigationDestinationLabelBehavior.alwaysShow,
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

/// Keeps every tab alive while cross-fading between them.
///
/// `IndexedStack` switches instantly; this variant animates the change without
/// losing the scroll position or state of the inactive tabs, and keeps inactive
/// tabs offstage so finders and accessibility only see the current page.
class _AnimatedPageStack extends StatefulWidget {
  const _AnimatedPageStack({required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<_AnimatedPageStack> createState() => _AnimatedPageStackState();
}

class _AnimatedPageStackState extends State<_AnimatedPageStack> {
  static const _duration = Duration(milliseconds: 260);

  late int _previous = widget.index;
  bool _animating = false;
  Timer? _timer;

  @override
  void didUpdateWidget(_AnimatedPageStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _timer?.cancel();
      _previous = oldWidget.index;
      _animating = true;
      _timer = Timer(_duration + const Duration(milliseconds: 20), () {
        if (mounted) setState(() => _animating = false);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          Offstage(
            offstage: i != widget.index && !(_animating && i == _previous),
            child: IgnorePointer(
              ignoring: i != widget.index,
              child: ExcludeSemantics(
                excluding: i != widget.index,
                child: TickerMode(
                  enabled: i == widget.index,
                  child: AnimatedOpacity(
                    opacity: i == widget.index ? 1 : 0,
                    duration: _duration,
                    curve: Curves.easeOut,
                    child: AnimatedSlide(
                      offset: i == widget.index
                          ? Offset.zero
                          : const Offset(0.012, 0),
                      duration: _duration,
                      curve: Curves.easeOutCubic,
                      child: widget.children[i],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
