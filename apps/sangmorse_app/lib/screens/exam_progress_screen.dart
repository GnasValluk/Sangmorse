import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/morse_player.dart';
import '../data/progress_controller.dart';
import '../exam/exam_client.dart';
import '../exam/exam_command_channel.dart';
import '../exam/kiosk_mode.dart';
import '../l10n/app_language.dart';
import 'exam_screen.dart';
import 'progress_screen.dart';
import 'teacher_screen.dart';

/// Combined exam and progress tab.
///
/// The exam entry keeps its exclusive lock while a session is active; otherwise
/// the learner can switch between the exam and progress views with a compact
/// segmented control.
class ExamProgressScreen extends StatefulWidget {
  /// Creates the combined screen.
  const ExamProgressScreen({
    super.key,
    required this.player,
    required this.controller,
    this.speedUnit = SpeedUnit.charactersPerMinute,
    this.onOpenSettings,
    this.onSessionChanged,
    this.gateway,
    this.events,
    this.commands,
    this.kiosk,
  });

  /// Shared audio player.
  final MorsePlayer player;

  /// Local learner profile.
  final ProgressController controller;

  /// Unit used for the exam speed chip.
  final SpeedUnit speedUnit;

  /// Opens the dedicated settings tab from the progress view.
  final VoidCallback? onOpenSettings;

  /// Called when a candidate enters or leaves an active exam.
  final ValueChanged<bool>? onSessionChanged;

  /// Optional exam gateway override for tests.
  final ExamGateway? gateway;

  /// Optional anti-cheat event reporter.
  final ExamEventReporter? events;

  /// Optional teacher command channel override.
  final ExamCommandChannel? commands;

  /// Optional kiosk override for tests.
  final KioskMode? kiosk;

  @override
  State<ExamProgressScreen> createState() => _ExamProgressScreenState();
}

class _ExamProgressScreenState extends State<ExamProgressScreen> {
  static const int _examView = 0;
  static const int _progressView = 1;

  int _view = _examView;
  bool _examActive = false;

  void _onSessionChanged(bool active) {
    if (_examActive == active) return;
    setState(() {
      _examActive = active;
      if (active) _view = _examView;
    });
    widget.onSessionChanged?.call(active);
  }

  void _openTeacher() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const TeacherScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showExam = _view == _examView || _examActive;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _examActive
              ? context.tr('Bài thi', 'Exam')
              : context.tr('Thi & Tiến độ', 'Exam & Progress'),
        ),
        actions: [
          const ThemeToggleButton(),
          if (showExam)
            TextButton.icon(
              key: const Key('openTeacherDashboard'),
              onPressed: _openTeacher,
              icon: const Icon(Icons.school_outlined),
              label: Text(context.tr('Giáo viên', 'Teacher')),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          if (!_examActive)
            ColoredBox(
              color: theme.colorScheme.surface,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: SegmentedButton<int>(
                      key: const Key('examProgressSwitch'),
                      segments: [
                        ButtonSegment(
                          value: _examView,
                          icon: const Icon(Icons.lan_outlined),
                          label: Text(context.tr('Bài thi', 'Exam')),
                        ),
                        ButtonSegment(
                          value: _progressView,
                          icon: const Icon(Icons.insights_outlined),
                          label: Text(context.tr('Tiến độ', 'Progress')),
                        ),
                      ],
                      selected: {_view},
                      onSelectionChanged: (selection) {
                        setState(() => _view = selection.first);
                      },
                    ),
                  ),
                ),
              ),
            ),
          Expanded(
            child: IndexedStack(
              index: _view,
              children: [
                ExamScreen(
                  embedded: true,
                  player: widget.player,
                  speedUnit: widget.speedUnit,
                  onSessionChanged: _onSessionChanged,
                  gateway: widget.gateway,
                  events: widget.events,
                  commands: widget.commands,
                  kiosk: widget.kiosk,
                ),
                ProgressScreen(
                  embedded: true,
                  player: widget.player,
                  controller: widget.controller,
                  onOpenSettings: widget.onOpenSettings,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
