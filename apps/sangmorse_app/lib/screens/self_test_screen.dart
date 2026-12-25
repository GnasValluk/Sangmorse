import 'dart:async';

import 'package:flutter/material.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/morse_player.dart';
import '../audio/playback_tracker.dart';
import '../data/custom_symbols.dart';
import '../data/progress_controller.dart';
import '../data/progress_models.dart';
import '../data/speed_profile.dart';
import '../l10n/app_language.dart';
import '../utils/app_log.dart';
import '../widgets/adaptive_slider.dart';
import '../widgets/live_adjust_control.dart';
import '../widgets/morse_playback_monitor.dart';
import '../widgets/speed_calibration_note.dart';
import 'message_library_screen.dart';

/// Timed self-test with 5–200 groups of letters, digits or both.
///
/// The learner hears the message once, may replay it a configurable number of
/// times while the clock runs, and submits before or when the timer expires.
/// Results show per-character differences and are stored in the local profile.
class SelfTestScreen extends StatefulWidget {
  /// Creates the self-test screen.
  const SelfTestScreen({
    super.key,
    required this.player,
    this.progress,
    this.seed,
    this.initialGroups = 50,
    this.initialTimeLimitMinutes = 8,
    this.initialWpm,
    this.initialTarget,
    this.initialConfig,
    this.onUsePractice,
  });

  /// Shared audio player.
  final MorsePlayer player;

  /// Optional local profile; when present, attempts and settings are saved.
  final ProgressController? progress;

  /// Optional generation seed for deterministic tests.
  final int? seed;

  /// Default number of groups in the setup form.
  final int initialGroups;

  /// Default time limit in minutes.
  final int initialTimeLimitMinutes;

  /// Optional starting speed, otherwise taken from the profile.
  final double? initialWpm;

  /// Optional saved target text loaded from the transmission library.
  final String? initialTarget;

  /// Optional saved self-test setup loaded from the transmission library.
  final SelfTestConfig? initialConfig;

  /// Called when a library item is chosen for free reception practice.
  ///
  /// The host loads the text and this screen closes, so a saved test can be
  /// practised without being forced into the timed-test flow.
  final ValueChanged<String>? onUsePractice;

  @override
  State<SelfTestScreen> createState() => _SelfTestScreenState();
}

enum _Phase { setup, running, finished }

class _SelfTestScreenState extends State<SelfTestScreen> {
  static const _groupSize = 5;

  final TextEditingController _answer = TextEditingController();
  late double _wpm;
  late double _tone;
  late int _groups;
  late int _timeLimitMinutes;
  MessageKind _kind = MessageKind.letters;
  NumeralStyle _numeralStyle = NumeralStyle.full;
  SpeedUnit _speedUnit = SpeedUnit.charactersPerMinute;
  LiveControlStyle _liveControlStyle = LiveControlStyle.stepper;
  Map<String, String> _customSymbols = const {};
  bool _slowSignalsEnabled = true;
  Set<String> _slowSignalSymbols = const {'=', '+'};
  double _slowSignalPercent = 50;
  int _replaysAllowed = 1;
  int _replaysUsed = 0;

  _Phase _phase = _Phase.setup;
  String? _target;
  int? _previousScore;
  ScoreReport? _report;
  List<DiffSegment> _diff = const [];
  String? _error;
  bool _playingAudio = false;
  int _remainingSeconds = 0;
  int _durationSeconds = 0;
  Timer? _ticker;
  Timer? _playTimer;
  int _playGeneration = 0;
  final PlaybackTracker _playback = PlaybackTracker();
  bool _settingsSynced = false;
  bool _revealDuring = false;
  bool _revealAfter = true;
  String? _loadedTarget;

  @override
  void initState() {
    super.initState();
    final saved = widget.initialConfig;
    final progress = widget.progress;
    final settings = progress?.data.settings;
    final persisted = progress?.isLoaded == true ? settings : null;
    _groups =
        (saved?.groups ?? persisted?.selfTestGroups ?? widget.initialGroups)
            .clamp(5, 200)
            .toInt();
    _timeLimitMinutes =
        (saved?.timeLimitMinutes ??
                persisted?.selfTestMinutes ??
                widget.initialTimeLimitMinutes)
            .clamp(1, 30)
            .toInt();
    _wpm = (saved?.wpm ?? widget.initialWpm ?? settings?.wpm ?? 20)
        .clamp(15.0, 50.0)
        .toDouble();
    _tone = (saved?.toneHz ?? settings?.toneHz ?? 650)
        .clamp(400.0, 1500.0)
        .toDouble();
    _numeralStyle =
        saved?.numeralStyle ?? settings?.numeralStyle ?? NumeralStyle.full;
    _speedUnit = settings?.speedUnit ?? SpeedUnit.charactersPerMinute;
    _liveControlStyle = settings?.liveControlStyle ?? LiveControlStyle.stepper;
    _customSymbols = settings?.customSymbols ?? const {};
    _slowSignalsEnabled = settings?.slowSignalsEnabled ?? true;
    _slowSignalSymbols = settings?.slowSignalSymbols ?? const {'=', '+'};
    _slowSignalPercent = settings?.slowSignalPercent ?? 50;
    _revealDuring = settings?.revealAnswersDuringTest ?? true;
    _revealAfter = settings?.revealAnswersAfterTest ?? true;
    _replaysAllowed = (saved?.replays ?? persisted?.selfTestReplays ?? 1)
        .clamp(0, 3)
        .toInt();
    _kind = saved?.kind ?? persisted?.selfTestKind ?? MessageKind.letters;
    final target = widget.initialTarget?.trim();
    _loadedTarget = target == null || target.isEmpty ? null : target;
    if (progress != null) {
      _settingsSynced = progress.isLoaded;
      progress.addListener(_onProgressChanged);
    }
  }

  void _onProgressChanged() {
    final progress = widget.progress;
    if (progress == null ||
        _settingsSynced ||
        !progress.isLoaded ||
        _phase != _Phase.setup) {
      return;
    }
    _settingsSynced = true;
    final settings = progress.data.settings;
    setState(() {
      _wpm = settings.wpm.clamp(15.0, 50.0).toDouble();
      _tone = settings.toneHz;
      _numeralStyle = settings.numeralStyle;
      _speedUnit = settings.speedUnit;
      _liveControlStyle = settings.liveControlStyle;
      _customSymbols = settings.customSymbols;
      _slowSignalsEnabled = settings.slowSignalsEnabled;
      _slowSignalSymbols = settings.slowSignalSymbols;
      _slowSignalPercent = settings.slowSignalPercent;
      _revealDuring = settings.revealAnswersDuringTest;
      _revealAfter = settings.revealAnswersAfterTest;
      _groups = settings.selfTestGroups.clamp(5, 200).toInt();
      _timeLimitMinutes = settings.selfTestMinutes.clamp(1, 30).toInt();
      _replaysAllowed = settings.selfTestReplays.clamp(0, 3).toInt();
      _kind = settings.selfTestKind;
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _playTimer?.cancel();
    _playback.dispose();
    widget.progress?.removeListener(_onProgressChanged);
    _answer.dispose();
    unawaited(widget.player.stop());
    super.dispose();
  }

  int get _secondsLeft => _remainingSeconds.clamp(0, 1 << 30);

  MorseAlphabet get _alphabet =>
      alphabetFor(_numeralStyle, customSymbols: _customSymbols);

  Set<String> get _activeSlowSignals =>
      _slowSignalsEnabled ? _slowSignalSymbols : const {};

  double get _activeSlowPercent => _slowSignalsEnabled ? _slowSignalPercent : 0;

  TimingConfig get _timing => TimingConfig(
    wpm: _wpm,
    slowSignals: _activeSlowSignals,
    slowSignalPercent: _activeSlowPercent,
  );

  SpeedCalibration get _currentCalibration {
    final target = _phase == _Phase.setup ? _loadedTarget : _target;
    if (target != null) {
      return calibrationForBanDien(
        _dienFor(target),
        slowSignals: _activeSlowSignals,
        slowSignalPercent: _activeSlowPercent,
      );
    }
    return calibrationForContent(
      kind: _kind,
      numeralStyle: _numeralStyle,
      customSymbols: _customSymbols,
      groups: _groups,
      groupSize: _groupSize,
      slowSignals: _activeSlowSignals,
      slowSignalPercent: _activeSlowPercent,
    );
  }

  SpeedContentType get _currentContentType {
    final target = _phase == _Phase.setup ? _loadedTarget : _target;
    if (target != null) {
      return classifyTextContent(
        BanDien.cleanBody(target, alphabet: _alphabet),
        numeralStyle: _numeralStyle,
      );
    }
    return contentTypeFor(_kind, _numeralStyle);
  }

  /// Updates setup fields while keeping the displayed characters/min target
  /// fixed across content or group-count changes.
  void _updateSetup(VoidCallback update) {
    final preserveCpm = _speedUnit == SpeedUnit.charactersPerMinute
        ? _currentCalibration.cpmForWpm(_wpm)
        : null;
    setState(() {
      update();
      if (preserveCpm != null) {
        _wpm = _currentCalibration
            .wpmForCpm(preserveCpm)
            .clamp(15.0, 50.0)
            .toDouble();
      }
    });
  }

  void _persistSetup() {
    final progress = widget.progress;
    if (progress == null || !progress.isLoaded) return;
    unawaited(
      progress.updateSettings(
        progress.data.settings.copyWith(
          wpm: _wpm,
          toneHz: _tone,
          numeralStyle: _numeralStyle,
          selfTestGroups: _groups,
          selfTestMinutes: _timeLimitMinutes,
          selfTestReplays: _replaysAllowed,
          selfTestKind: _kind,
        ),
      ),
    );
  }

  void _start() {
    _ticker?.cancel();
    _playTimer?.cancel();
    ++_playGeneration;
    _playback.stop();
    final settings = widget.progress?.data.settings;
    if (settings != null) {
      _revealDuring = settings.revealAnswersDuringTest;
      _revealAfter = settings.revealAnswersAfterTest;
      _customSymbols = settings.customSymbols;
    }
    final loadedTarget = _loadedTarget;
    final generated = loadedTarget == null
        ? generateMessage(
            MessageConfig(groups: _groups, groupSize: _groupSize, kind: _kind),
            alphabet: _alphabet,
            seed: widget.seed,
          )
        : null;
    PracticeAttempt? previous;
    for (final attempt in widget.progress?.data.attempts ?? const []) {
      if (attempt.mode == 'self_test') {
        previous = attempt;
        break;
      }
    }

    setState(() {
      _target = loadedTarget ?? generated!.text;
      _report = null;
      _diff = const [];
      _error = null;
      _phase = _Phase.running;
      _remainingSeconds = _timeLimitMinutes * 60;
      _durationSeconds = 0;
      _replaysUsed = 0;
      _previousScore = previous?.score;
      _answer.clear();
    });
    _persistSetup();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    unawaited(_playTarget(consumeReplay: false));
  }

  void _tick() {
    if (_phase != _Phase.running) return;
    if (_remainingSeconds <= 1) {
      setState(() => _remainingSeconds = 0);
      unawaited(_submit(auto: true));
      return;
    }
    setState(() => _remainingSeconds--);
  }

  Future<void> _playTarget({bool consumeReplay = true}) async {
    final target = _target;
    if (target == null) return;
    if (_phase == _Phase.running &&
        consumeReplay &&
        _replaysUsed >= _replaysAllowed) {
      return;
    }
    if (_phase == _Phase.running && consumeReplay) {
      _replaysUsed++;
    }

    final dien = _dienFor(target);
    await _startPlayback(
      text: target,
      playable: dien.playable,
      preserveFraming: false,
    );
  }

  /// Changes speed or tone at the next character gap instead of replaying the
  /// character that is already sounding.
  ///
  /// The player asks [liveHandover] again after rendering, so a slow render
  /// skips ahead to the real gap. The highlighted character stays visible until
  /// the replacement takes over.
  Future<void> _resumeFromCurrent() async {
    final target = _target;
    if (!_playingAudio || target == null) return;
    final next = _playback.nextCharacterIndex;
    if (next == null) return;
    final playable = _dienFor(target).playable;
    final position = _characterRuneOffset(playable, next);
    if (position == null) return;
    final remaining = playable.substring(position);
    if (remaining.trim().isEmpty) return;
    await _startPlayback(
      text: remaining,
      playable: remaining,
      preserveFraming: true,
      characterOffset: next,
      transition: true,
    );
  }

  Future<void> _startPlayback({
    required String text,
    required String playable,
    required bool preserveFraming,
    int characterOffset = 0,
    bool transition = false,
  }) async {
    final generation = ++_playGeneration;
    if (!transition) {
      _playTimer?.cancel();
      // Keep the tracker and the old timer running during a live change so the
      // highlighted character does not blink out while the new voice renders.
      _playback.stop();
    }
    final schedule = scheduleText(playable, _timing, alphabet: _alphabet);
    setState(() {
      _playingAudio = true;
      _error = null;
    });
    try {
      final startedAt = await widget.player.play(
        text: text,
        wpm: _wpm,
        frequencyHz: _tone,
        numeralStyle: _numeralStyle,
        alphabet: _alphabet,
        preserveFraming: preserveFraming,
        slowSignals: _activeSlowSignals,
        slowSignalPercent: _activeSlowPercent,
        transition: transition,
        startCharacter: characterOffset,
        liveHandover: transition
            ? () {
                final next = _playback.nextCharacterIndex;
                final wait = _playback.timeUntilNextCharacterStarts;
                if (next == null || wait == null) return null;
                final local = next - characterOffset;
                if (local < 0) {
                  return LiveHandover(startCharacter: next, delay: wait);
                }
                final offset = characterStartTime(schedule, local);
                if (offset == null) return null;
                return LiveHandover(
                  startCharacter: next,
                  delay: wait,
                  offset: offset,
                );
              }
            : null,
      );
      if (!mounted || generation != _playGeneration) return;
      if (startedAt == null) {
        // A live replacement can discover that the old voice already reached
        // the last character. Never leave the UI stuck in the playing state.
        if (transition && !_playback.isTracking) {
          _playTimer?.cancel();
          setState(() => _playingAudio = false);
        }
        return;
      }
      final localStart = (startedAt - characterOffset).clamp(
        0,
        schedule.characterCount,
      );
      _playback.start(
        schedule,
        characterOffset: characterOffset,
        startCharacter: localStart,
      );
      _playTimer?.cancel();
      final startTime =
          characterStartTime(schedule, localStart) ?? Duration.zero;
      _playTimer = Timer(
        schedule.totalDuration - startTime + const Duration(milliseconds: 200),
        () {
          if (mounted) setState(() => _playingAudio = false);
        },
      );
      return;
    } on MorseAudioException catch (error) {
      if (generation != _playGeneration) return;
      logEvent('self_test.play_failed', error.cause ?? error);
      await _stopAfterTransitionFailure(transition);
      _playback.stop();
      if (!mounted) return;
      setState(() {
        _playingAudio = false;
        _error = error.userMessage;
      });
      return;
    } on Object catch (error) {
      if (generation != _playGeneration) return;
      logEvent('self_test.play_failed', error);
      await _stopAfterTransitionFailure(transition);
      _playback.stop();
      if (!mounted) return;
      final message = context.tr(
        'Không phát được đề. Hãy thử lại.',
        'Unable to play the test. Please try again.',
      );
      setState(() {
        _playingAudio = false;
        _error = message;
      });
      return;
    }
  }

  /// Stops the still-sounding voice if a live replacement could not start.
  Future<void> _stopAfterTransitionFailure(bool transition) async {
    if (!transition) return;
    try {
      await widget.player.stop();
    } on Object {
      // Best effort; the UI is already handling the playback error.
    }
  }

  BanDien _dienFor(String target) => BanDien.fromGenerated(
    target,
    numeralStyle: _numeralStyle,
    alphabet: _alphabet,
  );

  /// Rune offset of the [index]-th non-whitespace character in [text].
  static int? _characterRuneOffset(String text, int index) {
    var seen = 0;
    var offset = 0;
    for (final rune in text.runes) {
      final character = String.fromCharCode(rune);
      if (character.trim().isNotEmpty) {
        if (seen == index) return offset;
        seen++;
      }
      offset++;
    }
    return null;
  }

  void _setLiveWpm(double value) => setState(() => _wpm = value);

  void _setLiveTone(double value) => setState(() => _tone = value);

  Future<void> _submit({bool auto = false}) async {
    if (_phase != _Phase.running) return;
    final target = _target;
    if (target == null) return;

    _ticker?.cancel();
    ++_playGeneration;
    _playback.stop();
    final input = BanDien.fromInput(
      _answer.text,
      numeralStyle: _numeralStyle,
      alphabet: _alphabet,
    ).scoringTarget;
    final report = score(target, input);
    final diff = diffCharacters(target, input);
    final durationSeconds = _timeLimitMinutes * 60 - _remainingSeconds;

    setState(() {
      _phase = _Phase.finished;
      _report = report;
      _diff = diff;
      _durationSeconds = durationSeconds;
      _error = auto
          ? context.tr(
              'Hết giờ, bài được nộp tự động.',
              'Time is up; the test was submitted automatically.',
            )
          : null;
    });

    final progress = widget.progress;
    if (progress == null) return;
    await progress.recordAttempt(
      PracticeAttempt(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        at: DateTime.now(),
        target: target,
        input: report.input,
        score: report.score,
        wpm: _wpm,
        toneHz: _tone,
        confusion: report.confusion,
        mode: 'self_test',
      ),
    );
    await progress.updateSettings(
      progress.data.settings.copyWith(
        wpm: _wpm,
        toneHz: _tone,
        numeralStyle: _numeralStyle,
        selfTestGroups: _groups,
        selfTestMinutes: _timeLimitMinutes,
        selfTestReplays: _replaysAllowed,
        selfTestKind: _kind,
      ),
    );
  }

  void _reset() {
    _ticker?.cancel();
    _playTimer?.cancel();
    ++_playGeneration;
    _playback.stop();
    unawaited(widget.player.stop());
    setState(() {
      _phase = _Phase.setup;
      _target = null;
      _report = null;
      _diff = const [];
      _error = null;
      _playingAudio = false;
      _remainingSeconds = 0;
      _replaysUsed = 0;
      _previousScore = null;
      _durationSeconds = 0;
      _answer.clear();
    });
  }

  String _defaultPresetName() {
    final now = DateTime.now();
    final date =
        '${now.day.toString().padLeft(2, '0')}/'
        '${now.month.toString().padLeft(2, '0')}';
    final time =
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}';
    return '${context.tr('Tự kiểm tra', 'Self-test')} $date $time';
  }

  Future<void> _saveToLibrary() async {
    final target = _target;
    final progress = widget.progress;
    if (target == null || progress == null) return;
    final name = await showDialog<String>(
      context: context,
      builder: (context) =>
          _SavePresetDialog(initialName: _defaultPresetName()),
    );
    if (!mounted || name == null) return;
    final trimmed = name.trim();
    final stamp = DateTime.now();
    final saved = SavedMessage(
      id: 'msg-${stamp.microsecondsSinceEpoch}',
      name: trimmed.isEmpty ? _defaultPresetName() : trimmed,
      text: target,
      createdAt: stamp,
      selfTest: SelfTestConfig(
        groups: _groups,
        timeLimitMinutes: _timeLimitMinutes,
        replays: _replaysAllowed,
        kind: _kind,
        numeralStyle: _numeralStyle,
        wpm: _wpm,
        toneHz: _tone,
      ),
    );
    await progress.saveMessage(saved);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Đã lưu bài vào thư viện.',
              'Saved the test to library.',
            ),
          ),
        ),
      );
  }

  Future<void> _openLibrary() async {
    final progress = widget.progress;
    if (progress == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MessageLibraryScreen(
          controller: progress,
          onUse: widget.onUsePractice == null ? null : _useTextForPractice,
          onUseMessage: _applySavedMessage,
        ),
      ),
    );
  }

  /// Hands a saved item back to free practice and closes the self-test.
  void _useTextForPractice(String text) {
    final onUsePractice = widget.onUsePractice;
    if (onUsePractice == null) return;
    onUsePractice(text);
    Navigator.of(context).pop();
  }

  void _applySavedMessage(SavedMessage message) {
    if (!mounted) return;
    final preset = message.selfTest;
    setState(() {
      _loadedTarget = message.text.trim();
      if (preset != null) {
        _groups = preset.groups.clamp(5, 200).toInt();
        _timeLimitMinutes = preset.timeLimitMinutes.clamp(1, 30).toInt();
        _replaysAllowed = preset.replays.clamp(0, 3).toInt();
        _kind = preset.kind;
        _numeralStyle = preset.numeralStyle;
        _wpm = preset.wpm.clamp(15.0, 50.0).toDouble();
        _tone = preset.toneHz.clamp(400.0, 1500.0).toDouble();
      }
    });
    _persistSetup();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              'Đã nạp đề từ thư viện.',
              'Loaded the test from the library.',
            ),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Tự kiểm tra', 'Self-test')),
        actions: [
          const ThemeToggleButton(),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Chip(
              avatar: const Icon(Icons.timer_outlined, size: 18),
              label: Text(
                _phase == _Phase.running
                    ? _formatClock(_secondsLeft)
                    : context.tr(
                        '$_timeLimitMinutes phút',
                        '$_timeLimitMinutes min',
                      ),
              ),
            ),
          ),
        ],
      ),
      body: AmbientBackdrop(
        intensity: 0.65,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              MediaQuery.sizeOf(context).width < 700 ? 10 : 20,
              8,
              MediaQuery.sizeOf(context).width < 700 ? 10 : 20,
              32,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      context.tr(
                        'Nghe một lần. Chấm từng ký tự.',
                        'Listen once. Scored per character.',
                      ),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      _Notice(
                        message: _error!,
                        isError: _phase != _Phase.finished,
                      ),
                    ],
                    const SizedBox(height: 14),
                    switch (_phase) {
                      _Phase.setup => _buildSetup(context),
                      _Phase.running => _buildRunning(context),
                      _Phase.finished => _buildResult(context),
                    },
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSetup(BuildContext context) {
    final theme = Theme.of(context);
    final calibration = _currentCalibration;
    final speedScale = _speedUnit == SpeedUnit.charactersPerMinute
        ? calibration.cpmPerWpm
        : 1.0;
    return Card(
      child: Padding(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 700 ? 12 : 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr('Cấu hình bài kiểm tra', 'Test settings'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            SegmentedButton<MessageKind>(
              key: const Key('selfTestKind'),
              segments: [
                ButtonSegment(
                  value: MessageKind.letters,
                  label: Text(context.tr('Chữ', 'Letters')),
                ),
                ButtonSegment(
                  value: MessageKind.digits,
                  label: Text(context.tr('Số', 'Digits')),
                ),
                ButtonSegment(
                  value: MessageKind.mixed,
                  label: Text(context.tr('Hỗn hợp', 'Mixed')),
                ),
              ],
              selected: {_kind},
              onSelectionChanged: (selection) {
                _updateSetup(() => _kind = selection.first);
                _persistSetup();
              },
            ),
            const SizedBox(height: 12),
            if (_kind != MessageKind.letters) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<NumeralStyle>(
                  key: const Key('selfTestNumeralStyle'),
                  segments: [
                    ButtonSegment(
                      value: NumeralStyle.full,
                      label: Text(context.tr('Số đầy đủ', 'Full numerals')),
                    ),
                    ButtonSegment(
                      value: NumeralStyle.abbreviated,
                      label: Text(context.tr('Số tắt', 'Abbreviated numerals')),
                    ),
                  ],
                  selected: {_numeralStyle},
                  onSelectionChanged: (selection) {
                    _updateSetup(() => _numeralStyle = selection.first);
                    _persistSetup();
                  },
                ),
              ),
              const SizedBox(height: 16),
            ],
            AdaptiveSlider(
              label: context.tr('Số nhóm', 'Groups'),
              value: _groups.toDouble(),
              min: 5,
              max: 200,
              divisions: 195,
              unit: context.tr(' nhóm', ' groups'),
              sliderKey: const Key('selfTestGroups'),
              valueKey: const Key('selfTestGroupsValue'),
              onChanged: (value) => _updateSetup(() => _groups = value.round()),
              onChangeEnd: (_) => _persistSetup(),
            ),
            AdaptiveSlider(
              label: context.tr('Tốc độ', 'Speed'),
              value: _wpm,
              min: 15,
              max: 50,
              divisions: ((50 - 15) * speedScale).round(),
              unit: speedUnitSuffix(_speedUnit, english: context.isEnglish),
              displayScale: speedScale,
              sliderKey: const Key('selfTestWpm'),
              valueKey: const Key('selfTestWpmValue'),
              onChanged: (value) => setState(() => _wpm = value),
              onChangeEnd: (_) => _persistSetup(),
            ),
            const SizedBox(height: 8),
            SpeedCalibrationNote(
              key: const Key('selfTestSpeedCalibrationNote'),
              wpm: _wpm,
              calibration: calibration,
              unit: _speedUnit,
              contentType: _currentContentType,
              slowSignalsActive:
                  _slowSignalsEnabled &&
                  _slowSignalSymbols.isNotEmpty &&
                  _slowSignalPercent > 0,
            ),
            AdaptiveSlider(
              label: context.tr('Âm sắc', 'Tone'),
              value: _tone,
              min: 400,
              max: 1500,
              divisions: 22,
              unit: ' Hz',
              valueKey: const Key('selfTestToneValue'),
              onChanged: (value) => setState(() => _tone = value),
              onChangeEnd: (_) => _persistSetup(),
            ),
            AdaptiveSlider(
              label: context.tr('Thời gian', 'Duration'),
              value: _timeLimitMinutes.toDouble(),
              min: 1,
              max: 30,
              divisions: 29,
              unit: context.tr(' phút', ' min'),
              sliderKey: const Key('selfTestMinutes'),
              valueKey: const Key('selfTestMinutesValue'),
              onChanged: (value) =>
                  setState(() => _timeLimitMinutes = value.round()),
              onChangeEnd: (_) => _persistSetup(),
            ),
            AdaptiveSlider(
              label: context.tr('Nghe lại', 'Replays'),
              value: _replaysAllowed.toDouble(),
              min: 0,
              max: 3,
              divisions: 3,
              unit: context.tr(' lần', ' times'),
              sliderKey: const Key('selfTestReplays'),
              valueKey: const Key('selfTestReplaysValue'),
              onChanged: (value) =>
                  setState(() => _replaysAllowed = value.round()),
              onChangeEnd: (_) => _persistSetup(),
            ),
            const SizedBox(height: 8),
            if (_loadedTarget != null) ...[
              Container(
                key: const Key('selfTestLoadedTarget'),
                padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer.withValues(
                    alpha: 0.55,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: theme.colorScheme.secondary.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.bookmark_added_outlined,
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr(
                              'Đề đã nạp từ thư viện',
                              'Test loaded from the library',
                            ),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.onSecondaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _loadedTarget!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AppTheme.monoFamily,
                              fontSize: 13,
                              letterSpacing: 0.8,
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('selfTestClearLoadedTarget'),
                      tooltip: context.tr('Bỏ đề đã lưu', 'Clear saved test'),
                      onPressed: () => setState(() => _loadedTarget = null),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('selfTestStart'),
                    onPressed: _start,
                    icon: const Icon(Icons.play_circle_outline),
                    label: Text(context.tr('Bắt đầu kiểm tra', 'Start test')),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  key: const Key('selfTestLibrary'),
                  onPressed: widget.progress == null ? null : _openLibrary,
                  icon: const Icon(Icons.library_music_outlined),
                  label: Text(context.tr('Thư viện', 'Library')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _numeralLabel(BuildContext context) =>
      _numeralStyle == NumeralStyle.full
      ? context.tr('Số đầy đủ', 'Full numerals')
      : context.tr('Số tắt', 'Abbreviated numerals');

  Widget _buildRunning(BuildContext context) {
    final theme = Theme.of(context);
    final lowTime = _remainingSeconds <= 60;
    final calibration = _currentCalibration;
    final speedScale = _speedUnit == SpeedUnit.charactersPerMinute
        ? calibration.cpmPerWpm
        : 1.0;
    final playable = BanDien.fromGenerated(
      _target ?? '',
      numeralStyle: _numeralStyle,
      alphabet: _alphabet,
    ).playable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width < 700 ? 12 : 20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      _playingAudio ? Icons.graphic_eq : Icons.headphones,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _playingAudio
                            ? context.tr('Đang phát đề…', 'Playing the test…')
                            : context.tr(
                                'Đề đã phát xong',
                                'Test finished playing',
                              ),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      key: const Key('selfTestClock'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: (lowTime ? AppColors.red : AppColors.purple)
                            .withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _formatClock(_secondsLeft),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: lowTime ? AppColors.red : AppColors.purple,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr(
                    '$_groups nhóm · 5 từ/nhóm · '
                        '${formatCalibratedSpeed(_wpm, calibration: calibration, unit: _speedUnit)} · '
                        '${_numeralLabel(context)} · '
                        'còn ${_replaysAllowed - _replaysUsed} lần nghe lại',
                    '$_groups groups · 5 characters/group · '
                        '${formatCalibratedSpeed(_wpm, calibration: calibration, unit: _speedUnit, english: true)} · '
                        '${_numeralLabel(context)} · '
                        '${_replaysAllowed - _replaysUsed} replays left',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                SpeedCalibrationNote(
                  key: const Key('selfTestRunningSpeedCalibrationNote'),
                  wpm: _wpm,
                  calibration: calibration,
                  unit: _speedUnit,
                  contentType: _currentContentType,
                  slowSignalsActive:
                      _slowSignalsEnabled &&
                      _slowSignalSymbols.isNotEmpty &&
                      _slowSignalPercent > 0,
                ),
                const SizedBox(height: 12),
                Container(
                  key: const Key('selfTestLiveControls'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.graphic_eq,
                            size: 16,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            context.tr(
                              'Chỉnh trực tiếp khi đang phát',
                              'Adjust while playing',
                            ),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      LiveAdjustPair(
                        style: _liveControlStyle,
                        first: LiveAdjustControl(
                          key: const Key('selfTestLiveWpm'),
                          label: context.tr('Tốc độ', 'Speed'),
                          value: _wpm,
                          min: 15,
                          max: 50,
                          step: 1 / speedScale,
                          style: _liveControlStyle,
                          unit: speedUnitSuffix(
                            _speedUnit,
                            english: context.isEnglish,
                          ),
                          displayScale: speedScale,
                          valueFormatter: (value) => formatCalibratedSpeed(
                            value,
                            calibration: calibration,
                            unit: _speedUnit,
                            english: context.isEnglish,
                          ),
                          divisions: ((50 - 15) * speedScale).round(),
                          sliderKey: const Key('selfTestLiveWpmSlider'),
                          sliderValueKey: const Key('selfTestLiveWpmValue'),
                          decreaseKey: const Key('selfTestLiveWpmDecrease'),
                          increaseKey: const Key('selfTestLiveWpmIncrease'),
                          valueKey: const Key('selfTestLiveWpmValueText'),
                          onChanged: _setLiveWpm,
                          onChangeEnd: (_) => _resumeFromCurrent(),
                        ),
                        second: LiveAdjustControl(
                          key: const Key('selfTestLiveTone'),
                          label: context.tr('Âm sắc', 'Tone'),
                          value: _tone,
                          min: 400,
                          max: 1500,
                          step: 10,
                          style: _liveControlStyle,
                          unit: ' Hz',
                          displayScale: 1,
                          valueFormatter: (value) => '${value.round()} Hz',
                          divisions: 110,
                          sliderKey: const Key('selfTestLiveToneSlider'),
                          sliderValueKey: const Key('selfTestLiveToneValue'),
                          decreaseKey: const Key('selfTestLiveToneDecrease'),
                          increaseKey: const Key('selfTestLiveToneIncrease'),
                          valueKey: const Key('selfTestLiveToneValueText'),
                          onChanged: _setLiveTone,
                          onChangeEnd: (_) => _resumeFromCurrent(),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_revealDuring) ...[
                  const SizedBox(height: 12),
                  Container(
                    key: const Key('selfTestRevealDuring'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.visibility_outlined,
                              size: 18,
                              color: theme.colorScheme.onTertiaryContainer,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              context.tr(
                                'Đáp án hiển thị trong lúc thi (tùy chọn cá nhân)',
                                'Answer shown while testing (personal option)',
                              ),
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: theme.colorScheme.onTertiaryContainer,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        MorsePlaybackText(
                          key: const Key('selfTestRevealText'),
                          tracker: _playback,
                          text: playable,
                          selectable: true,
                          style: TextStyle(
                            fontFamily: AppTheme.monoFamily,
                            fontSize: 15,
                            letterSpacing: 1.2,
                            color: theme.colorScheme.onTertiaryContainer,
                          ),
                        ),
                        const SizedBox(height: 8),
                        MorsePlaybackMonitor(tracker: _playback, compact: true),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  key: const Key('selfTestAnswer'),
                  controller: _answer,
                  maxLines: 5,
                  minLines: 2,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: context.tr(
                      'Bản điện thu được',
                      'Received message',
                    ),
                    hintText: context.tr(
                      'Nhập những gì bạn nghe được…',
                      'Type what you heard…',
                    ),
                    counterText: '',
                    prefixIcon: const Icon(Icons.keyboard),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('selfTestReplay'),
                      onPressed:
                          _replaysUsed >= _replaysAllowed || _playingAudio
                          ? null
                          : () => _playTarget(),
                      icon: const Icon(Icons.replay),
                      label: Text(
                        context.tr(
                          'Nghe lại (${_replaysAllowed - _replaysUsed})',
                          'Replay (${_replaysAllowed - _replaysUsed})',
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      key: const Key('selfTestSubmit'),
                      onPressed: () => _submit(),
                      icon: const Icon(Icons.send),
                      label: Text(context.tr('Nộp bài', 'Submit')),
                    ),
                    if (widget.progress != null)
                      OutlinedButton.icon(
                        key: const Key('selfTestSave'),
                        onPressed: _saveToLibrary,
                        icon: const Icon(Icons.bookmark_add_outlined),
                        label: Text(context.tr('Lưu đề', 'Save test')),
                      ),
                    TextButton.icon(
                      onPressed: _reset,
                      icon: const Icon(Icons.close),
                      label: Text(context.tr('Hủy', 'Cancel')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          context.tr(
            'Bài tự nộp khi hết giờ. Nghe lại chỉ tính từ lần thứ hai.',
            'The test submits automatically when time runs out. '
                'Only replays from the second listen count.',
          ),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildResult(BuildContext context) {
    final theme = Theme.of(context);
    final report = _report;
    if (report == null) return const SizedBox.shrink();
    final passed = report.passed;
    final color = passed ? AppColors.green : AppColors.red;
    final previous = _previousScore;
    final delta = previous == null ? null : report.score - previous;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width < 700 ? 12 : 20,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${report.score}',
                      key: const Key('selfTestScore'),
                      style: theme.textTheme.displayMedium?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10, left: 6),
                      child: Text(
                        context.tr(
                          '/100 · ${passed ? 'Đạt' : 'Chưa đạt'}',
                          '/100 · ${passed ? 'Passed' : 'Not passed'}',
                        ),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: color,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Chip(
                      avatar: const Icon(Icons.schedule, size: 18),
                      label: Text(_formatClock(_durationSeconds)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr(
                    'Đúng ${report.correctCharacters} · '
                        'Sai ${report.substitutions} · '
                        'Thiếu ${report.missing} · '
                        'Thừa ${report.extra}',
                    'Correct ${report.correctCharacters} · '
                        'Wrong ${report.substitutions} · '
                        'Missing ${report.missing} · '
                        'Extra ${report.extra}',
                  ),
                  style: theme.textTheme.bodyMedium,
                ),
                if (delta != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    delta == 0
                        ? context.tr(
                            'Bằng lần kiểm tra trước ($previous điểm).',
                            'Same as the previous test ($previous points).',
                          )
                        : delta > 0
                        ? context.tr(
                            'Tăng $delta điểm so với lần trước ($previous).',
                            'Up $delta points from last time ($previous).',
                          )
                        : context.tr(
                            'Giảm ${-delta} điểm so với lần trước ($previous).',
                            'Down ${-delta} points from last time ($previous).',
                          ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (_revealAfter && report.confusion.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    context.tr(
                      'Nhầm lẫn: ${_topConfusions(report.confusion)}',
                      'Confusions: ${_topConfusions(report.confusion)}',
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (_revealAfter) ...[
                  Text(
                    context.tr(
                      'Đối chiếu từng ký tự',
                      'Character-by-character comparison',
                    ),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _DiffView(diff: _diff),
                  const SizedBox(height: 16),
                  Text(
                    context.tr(
                      'Đáp án (mốc “=” và “+” không tính điểm)',
                      'Answer (“=” and “+” markers are not scored)',
                    ),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  SelectableText(
                    BanDien.fromGenerated(
                      _target ?? '',
                      numeralStyle: _numeralStyle,
                      alphabet: _alphabet,
                    ).playable,
                    style: TextStyle(
                      fontFamily: AppTheme.monoFamily,
                      fontSize: 15,
                      letterSpacing: 1.2,
                    ),
                  ),
                ] else
                  Container(
                    key: const Key('selfTestAnswerHidden'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.visibility_off_outlined,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.tr(
                              'Đáp án và đối chiếu ký tự đang tắt. Bật '
                                  '“Hiện đáp án sau khi thi” trong Cài đặt để xem.',
                              'Answers and the character diff are hidden. Enable '
                                  '“Show answers after a test” in Settings to view them.',
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    if (_revealAfter)
                      OutlinedButton.icon(
                        key: const Key('selfTestReplayAnswer'),
                        onPressed: _playingAudio ? null : () => _playTarget(),
                        icon: const Icon(Icons.volume_up),
                        label: Text(
                          context.tr('Nghe lại đáp án', 'Replay answer'),
                        ),
                      ),
                    if (widget.progress != null)
                      OutlinedButton.icon(
                        key: const Key('selfTestSaveResult'),
                        onPressed: _saveToLibrary,
                        icon: const Icon(Icons.bookmark_add_outlined),
                        label: Text(context.tr('Lưu đề', 'Save test')),
                      ),
                    FilledButton.icon(
                      key: const Key('selfTestAgain'),
                      onPressed: _start,
                      icon: const Icon(Icons.replay),
                      label: Text(context.tr('Thi lại', 'Retake')),
                    ),
                    TextButton.icon(
                      onPressed: _reset,
                      icon: const Icon(Icons.tune),
                      label: Text(
                        context.tr('Đổi cấu hình', 'Change settings'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _suggestion(context, report),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _suggestion(BuildContext context, ScoreReport report) {
    final english = context.isEnglish;
    final cpmPerWpm = _currentCalibration.cpmPerWpm;
    final step = formatSpeedAmount(
      2,
      2,
      unit: _speedUnit,
      english: english,
      cpmPerWpm: cpmPerWpm,
    );
    final smallStep = formatSpeedAmount(
      2,
      3,
      unit: _speedUnit,
      english: english,
      cpmPerWpm: cpmPerWpm,
    );
    final bigStep = formatSpeedAmount(
      3,
      5,
      unit: _speedUnit,
      english: english,
      cpmPerWpm: cpmPerWpm,
    );
    if (report.score >= 95) {
      return context.tr(
        'Rất tốt. Thử tăng tốc độ thêm $step ở lần sau.',
        'Great job. Try increasing the speed by $step next time.',
      );
    }
    if (report.score >= 90) {
      return context.tr(
        'Đạt. Giữ tốc độ này thêm một phiên rồi tăng $step.',
        'Passed. Keep this speed for one more session, then add $step.',
      );
    }
    if (report.score >= 70) {
      return context.tr(
        'Gần đạt. Ôn các ký tự nhầm ở tốc độ thấp hơn $smallStep.',
        'Almost there. Review the confused characters at $smallStep slower.',
      );
    }
    return context.tr(
      'Nên giảm tốc độ $bigStep và luyện lại nhóm ký tự hay nhầm.',
      'Reduce the speed by $bigStep and practise the characters you confuse.',
    );
  }

  static String _formatClock(int seconds) {
    final minutes = seconds ~/ 60;
    final rest = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$rest';
  }

  static String _topConfusions(Map<String, int> confusion) {
    final entries = confusion.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries
        .take(3)
        .map((entry) => '${entry.key} ×${entry.value}')
        .join(', ');
  }
}

class _SavePresetDialog extends StatefulWidget {
  const _SavePresetDialog({required this.initialName});

  final String initialName;

  @override
  State<_SavePresetDialog> createState() => _SavePresetDialogState();
}

class _SavePresetDialogState extends State<_SavePresetDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        context.tr('Lưu bài tự kiểm tra', 'Save self-test to library'),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('selfTestSaveName'),
            controller: _name,
            autofocus: true,
            decoration: InputDecoration(
              labelText: context.tr('Tên bài', 'Test name'),
            ),
            onSubmitted: (value) => Navigator.pop(context, value),
          ),
          const SizedBox(height: 12),
          Text(
            context.tr(
              'Đề và thông số hiện tại sẽ được lưu vào thư viện để làm lại sau.',
              'The target and current setup will be saved to the library for '
                  'later.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.tr('Hủy', 'Cancel')),
        ),
        FilledButton(
          key: const Key('selfTestSaveConfirm'),
          onPressed: () => Navigator.pop(context, _name.text),
          child: Text(context.tr('Lưu', 'Save')),
        ),
      ],
    );
  }
}

class _DiffView extends StatelessWidget {
  const _DiffView({required this.diff});

  final List<DiffSegment> diff;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: context.tr(
        'Đối chiếu từng ký tự giữa đáp án và bài làm',
        'Character-by-character comparison between the answer and your input',
      ),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.35,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Wrap(
          spacing: 3,
          runSpacing: 4,
          children: [for (final segment in diff) _DiffChip(segment: segment)],
        ),
      ),
    );
  }
}

class _DiffChip extends StatelessWidget {
  const _DiffChip({required this.segment});

  final DiffSegment segment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (segment.kind == DiffKind.match && segment.expected.trim().isEmpty) {
      return const SizedBox(width: 10);
    }

    final (label, color, description) = switch (segment.kind) {
      DiffKind.match => (
        segment.expected,
        AppColors.green,
        context.tr('đúng ${segment.expected}', 'correct ${segment.expected}'),
      ),
      DiffKind.substitution => (
        '${segment.expected}→${segment.input}',
        AppColors.red,
        context.tr(
          'sai ${segment.expected}, đã nhập ${segment.input}',
          'wrong ${segment.expected}, entered ${segment.input}',
        ),
      ),
      DiffKind.missing => (
        '${segment.expected}·',
        AppColors.warning,
        context.tr('thiếu ${segment.expected}', 'missing ${segment.expected}'),
      ),
      DiffKind.extra => (
        '+${segment.input}',
        theme.colorScheme.tertiary,
        context.tr('thừa ${segment.input}', 'extra ${segment.input}'),
      ),
      DiffKind.transposition => (
        '${segment.expected}↔${segment.input}',
        theme.colorScheme.tertiary,
        context.tr(
          'đảo ${segment.expected} thành ${segment.input}',
          'swapped ${segment.expected} for ${segment.input}',
        ),
      ),
    };

    return Tooltip(
      message: description,
      child: Semantics(
        label: description,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: color.withValues(alpha: 0.55)),
          ),
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              fontFamily: 'monospace',
              color: segment.kind == DiffKind.match
                  ? theme.colorScheme.onSurface
                  : color,
              fontWeight: segment.kind == DiffKind.match
                  ? FontWeight.w500
                  : FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isError ? theme.colorScheme.error : AppColors.warning;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.timer_off_outlined,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: theme.colorScheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}
