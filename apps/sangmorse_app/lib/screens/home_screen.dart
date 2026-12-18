import 'dart:async';

import 'package:audio_engine/audio_engine.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/morse_player.dart';
import '../audio/playback_tracker.dart';
import '../data/custom_symbols.dart';
import '../data/progress_controller.dart';
import '../data/progress_models.dart';
import '../data/random_message_mode.dart';
import '../data/speed_profile.dart';
import '../l10n/app_language.dart';
import '../utils/app_log.dart';
import '../widgets/adaptive_slider.dart';
import '../widgets/live_adjust_control.dart';
import '../widgets/morse_playback_field.dart';
import '../widgets/morse_playback_monitor.dart';
import '../widgets/speed_calibration_note.dart';
import 'message_library_screen.dart';
import 'self_test_screen.dart';
import 'teacher_screen.dart';

/// Main training screen: listen, inspect timing, generate and score exercises.
class HomeScreen extends StatefulWidget {
  /// Creates the home screen.
  const HomeScreen({
    super.key,
    required this.player,
    this.progress,
    this.draft,
    this.onOpenSettings,
  });

  /// Shared audio player.
  final MorsePlayer player;

  /// Optional local profile; when present, attempts and settings are saved.
  final ProgressController? progress;

  /// Shared composer draft, filled when a saved transmission is chosen.
  final ValueNotifier<String?>? draft;

  /// Opens the dedicated settings tab.
  final VoidCallback? onOpenSettings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final MorsePlayer _player;
  late final MorsePlaybackEditingController _messageController;
  final TextEditingController _answerController = TextEditingController();

  double _wpm = 20;
  double _tone = 650;
  bool _farnsworth = false;
  double _farnsworthWpm = 12;
  NumeralStyle _numeralStyle = NumeralStyle.full;
  SpeedUnit _speedUnit = SpeedUnit.charactersPerMinute;
  LiveControlStyle _liveControlStyle = LiveControlStyle.stepper;
  QuickSelfTestVisibility _quickSelfTest = QuickSelfTestVisibility.auto;
  Map<String, String> _customSymbols = const {};
  bool _slowSignalsEnabled = true;
  Set<String> _slowSignalSymbols = const {'=', '+'};
  double _slowSignalPercent = 50;
  bool _isPlaying = false;
  String? _error;
  String? _practiceTarget;
  ScoreReport? _report;
  Timer? _uiTimer;
  int _playGeneration = 0;
  final PlaybackTracker _playback = PlaybackTracker();

  /// Content calibration of the composer as it was last built.
  ///
  /// Used to keep the displayed characters-per-minute rate fixed when the
  /// learner edits the transmission, so setting `125 chữ/phút` really sends
  /// 125 characters per minute after the text changes.
  late SpeedCalibration _composerCalibration;
  late String _lastComposerText;

  /// The full transmission that is currently sounding, and its playable text.
  ///
  /// A live speed change replays only the remaining characters, but the
  /// calibration and the character offsets must still refer to the full
  /// transmission. Practice targets therefore no longer inherit the composer's
  /// speed calibration.
  BanDien? _activeDien;
  String? _activePlayable;

  bool _radioEnabled = false;
  double _radioNoise = 0.35;
  double _radioFading = 0.28;
  double _radioCrackle = 0.22;
  double _radioBandwidth = 2600;
  double _radioDrive = 0.18;
  double _composerHeight = 88;
  final RandomMessageMode _randomMode = RandomMessageMode.mixed;

  @override
  void initState() {
    super.initState();
    _player = widget.player;
    _messageController = MorsePlaybackEditingController(
      tracker: _playback,
      text: '= PARIS PARIS +',
    );
    _messageController.addListener(_onMessageChanged);
    widget.draft?.addListener(_onDraftChanged);
    final progress = widget.progress;
    if (progress != null) {
      _applySettings(progress.data.settings);
      progress.addListener(_onProgressChanged);
    }
    _lastComposerText = _messageController.text;
    _composerCalibration = _calibrationFor(_dien);
  }

  void _onMessageChanged() {
    final text = _messageController.text;
    if (text != _lastComposerText) {
      _lastComposerText = text;
      // Keep the chosen real rate while the learner types or changes the digit
      // style. Playback of a generated target and live transitions must not be
      // recalibrated by playback-tracker notifications.
      if (!_isPlaying && _practiceTarget == null) {
        final preserved = _displayedCpm;
        final calibration = _calibrationFor(_dien);
        if (preserved != null) {
          _setWpmForCpm(preserved, calibration);
        }
        _composerCalibration = calibration;
      }
    }
    setState(() {});
  }

  void _onDraftChanged() {
    final draft = widget.draft?.value;
    if (draft == null || draft.trim().isEmpty) return;
    final preserved = _displayedCpm;
    _messageController.value = TextEditingValue(
      text: draft,
      selection: TextSelection.collapsed(offset: draft.length),
    );
    widget.draft?.value = null;
    setState(() {
      _practiceTarget = null;
      _report = null;
      _error = null;
      if (preserved != null) {
        _setWpmForCpm(preserved, _calibrationFor(_dien));
      }
    });
  }

  void _onProgressChanged() {
    final progress = widget.progress;
    if (progress == null || !progress.isLoaded) return;
    setState(() => _applySettings(progress.data.settings));
  }

  void _applySettings(LearnerSettings settings) {
    _wpm = settings.wpm;
    _tone = settings.toneHz;
    _farnsworth = settings.farnsworth;
    _farnsworthWpm = settings.farnsworthWpm;
    _numeralStyle = settings.numeralStyle;
    _speedUnit = settings.speedUnit;
    _liveControlStyle = settings.liveControlStyle;
    _quickSelfTest = settings.quickSelfTest;
    _customSymbols = settings.customSymbols;
    _slowSignalsEnabled = settings.slowSignalsEnabled;
    _slowSignalSymbols = settings.slowSignalSymbols;
    _slowSignalPercent = settings.slowSignalPercent;
    _radioEnabled = settings.radioEnabled;
    _radioNoise = settings.radioNoise;
    _radioFading = settings.radioFading;
    _radioCrackle = settings.radioCrackle;
    _radioBandwidth = settings.radioBandwidth;
    _radioDrive = settings.radioDrive;
    _syncRadio();
  }

  RadioConfig get _radio => RadioConfig(
    enabled: _radioEnabled,
    noise: _radioNoise,
    fading: _radioFading,
    crackle: _radioCrackle,
    bandwidthHz: _radioBandwidth,
    drive: _radioDrive,
  );

  void _syncRadio() => _player.setRadioConfig(_radio);

  void _updateRadio({
    bool? enabled,
    double? noise,
    double? fading,
    double? crackle,
    double? bandwidth,
    double? drive,
  }) {
    setState(() {
      _radioEnabled = enabled ?? _radioEnabled;
      _radioNoise = noise ?? _radioNoise;
      _radioFading = fading ?? _radioFading;
      _radioCrackle = crackle ?? _radioCrackle;
      _radioBandwidth = bandwidth ?? _radioBandwidth;
      _radioDrive = drive ?? _radioDrive;
    });
    _syncRadio();
    _persistSettings();
  }

  void _persistSettings() {
    final progress = widget.progress;
    if (progress == null) return;
    unawaited(
      progress.updateSettings(
        progress.data.settings.copyWith(
          wpm: _wpm,
          toneHz: _tone,
          farnsworth: _farnsworth,
          farnsworthWpm: _farnsworthWpm,
          numeralStyle: _numeralStyle,
          slowSignalsEnabled: _slowSignalsEnabled,
          slowSignalSymbols: _slowSignalSymbols,
          slowSignalPercent: _slowSignalPercent,
          radioEnabled: _radioEnabled,
          radioNoise: _radioNoise,
          radioFading: _radioFading,
          radioCrackle: _radioCrackle,
          radioBandwidth: _radioBandwidth,
          radioDrive: _radioDrive,
          speedUnit: _speedUnit,
          liveControlStyle: _liveControlStyle,
          quickSelfTest: _quickSelfTest,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _uiTimer?.cancel();
    _playback.dispose();
    widget.draft?.removeListener(_onDraftChanged);
    widget.progress?.removeListener(_onProgressChanged);
    _messageController
      ..removeListener(_onMessageChanged)
      ..dispose();
    _answerController.dispose();
    super.dispose();
  }

  Set<String> get _activeSlowSignals =>
      _slowSignalsEnabled ? _slowSignalSymbols : const {};

  double get _activeSlowPercent => _slowSignalsEnabled ? _slowSignalPercent : 0;

  double get _effectiveWpm =>
      _farnsworth && _farnsworthWpm < _wpm ? _farnsworthWpm : _wpm;

  TimingConfig get _timing => TimingConfig(
    wpm: _wpm,
    farnsworthWpm: _farnsworth ? _effectiveWpm : null,
    slowSignals: _activeSlowSignals,
    slowSignalPercent: _activeSlowPercent,
  );

  MorseAlphabet get _alphabet =>
      alphabetFor(_numeralStyle, customSymbols: _customSymbols);

  BanDien get _dien => BanDien.fromInput(
    _messageController.text,
    numeralStyle: _numeralStyle,
    alphabet: _alphabet,
    preserveFraming: true,
  );

  SpeedCalibration _calibrationFor(BanDien dien) => calibrationForBanDien(
    dien,
    slowSignals: _activeSlowSignals,
    slowSignalPercent: _activeSlowPercent,
  );

  /// The generated five-by-five target as it is played (with framing markers).
  BanDien get _practiceDien {
    final target = _practiceTarget;
    if (target == null) return _dien;
    return BanDien.fromInput(
      target,
      numeralStyle: _numeralStyle,
      alphabet: _alphabet,
    );
  }

  /// The transmission whose speed is currently shown to the learner.
  ///
  /// While audio is playing this is the full transmission being sounded, not
  /// the composer or the remaining suffix of a live handover. Otherwise a
  /// generated practice target wins over the preview composer.
  BanDien get _displayDien {
    if (_isPlaying && _activeDien != null) return _activeDien!;
    if (_practiceTarget != null) return _practiceDien;
    return _dien;
  }

  /// Calibration source for the live speed controls while audio is sounding.
  BanDien get _liveDien =>
      _isPlaying && _activeDien != null ? _activeDien! : _dien;

  double? get _displayedCpm {
    if (_speedUnit != SpeedUnit.charactersPerMinute) return null;
    final calibration = !_isPlaying && _practiceTarget == null
        ? _composerCalibration
        : _calibrationFor(_displayDien);
    return calibration.cpmForWpm(_wpm);
  }

  void _setWpmForCpm(double cpm, SpeedCalibration calibration) {
    _wpm = (cpm / calibration.cpmPerWpm).clamp(10.0, 50.0).toDouble();
  }

  /// Formats the actual listening rate.
  ///
  /// With Farnsworth active, the schedule's measured effective pace is the
  /// real rate and is reported in PARIS-equivalent characters per minute.
  /// Otherwise the content calibration applies to the keying WPM.
  String _formatEffectiveSpeed(
    BanDien dien, {
    bool english = false,
    ScheduleResult? schedule,
  }) {
    if (_farnsworth && _farnsworthWpm < _wpm) {
      final measured =
          schedule ??
          scheduleText(dien.playable, _timing, alphabet: dien.alphabet);
      return formatCalibratedSpeed(
        measured.effectiveWpm,
        calibration: SpeedCalibration.paris,
        unit: _speedUnit,
        english: english,
      );
    }
    return formatCalibratedSpeed(
      _wpm,
      calibration: _calibrationFor(dien),
      unit: _speedUnit,
      english: english,
    );
  }

  bool get _canPlay => _dien.hasContent;

  Future<void> _play(
    String text, {
    bool preserveFraming = false,
    int characterOffset = 0,
    bool transition = false,
  }) async {
    final generation = ++_playGeneration;
    final dien = BanDien.fromInput(
      text,
      numeralStyle: _numeralStyle,
      alphabet: _alphabet,
      preserveFraming: preserveFraming,
    );
    if (!dien.hasContent) {
      // A live change near the very end can leave only a framing marker to
      // replay. Keep the current voice instead of flashing a validation error.
      if (transition) return;
      setState(
        () => _error = context.tr(
          'Nhập bản điện trước khi phát.',
          'Enter a transmission before playing.',
        ),
      );
      return;
    }

    if (!transition) {
      _uiTimer?.cancel();
      // Keep the tracker and the old timer running during a live change: the
      // highlighted character must stay visible until the new voice takes over.
      _playback.stop();
    }
    final schedule = scheduleText(
      dien.playable,
      _timing,
      alphabet: dien.alphabet,
    );
    setState(() {
      _error = null;
      _isPlaying = true;
      if (!transition) {
        _activeDien = dien;
        _activePlayable = dien.playable;
      }
    });
    try {
      final startedAt = await _player.play(
        text: preserveFraming ? dien.playable : dien.body,
        wpm: _wpm,
        frequencyHz: _tone,
        farnsworthWpm: _farnsworth ? _effectiveWpm : null,
        numeralStyle: _numeralStyle,
        alphabet: _alphabet,
        preserveFraming: preserveFraming,
        slowSignals: _slowSignalsEnabled ? _slowSignalSymbols : const {},
        slowSignalPercent: _slowSignalsEnabled ? _slowSignalPercent : 0,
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
          _uiTimer?.cancel();
          setState(() {
            _isPlaying = false;
            _activeDien = null;
            _activePlayable = null;
          });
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
      _uiTimer?.cancel();
      final startTime =
          characterStartTime(schedule, localStart) ?? Duration.zero;
      _uiTimer = Timer(
        schedule.totalDuration - startTime + const Duration(milliseconds: 250),
        () {
          if (!mounted) return;
          setState(() {
            _isPlaying = false;
            _activeDien = null;
            _activePlayable = null;
          });
        },
      );
      return;
    } on MorseAudioException catch (error) {
      if (generation != _playGeneration) return;
      logEvent('home.play_failed', error.cause ?? error);
      await _stopAfterTransitionFailure(transition);
      _playback.stop();
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _activeDien = null;
        _activePlayable = null;
        _error = error.userMessage;
      });
      return;
    } on Object catch (error) {
      if (generation != _playGeneration) return;
      logEvent('home.play_failed', error);
      await _stopAfterTransitionFailure(transition);
      _playback.stop();
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _activeDien = null;
        _activePlayable = null;
        _error = context.tr(
          'Không phát được. Hãy kiểm tra âm thanh rồi thử lại.',
          'Playback failed. Check the audio output and try again.',
        );
      });
      return;
    }
  }

  Future<void> _stop() async {
    ++_playGeneration;
    _uiTimer?.cancel();
    _playback.stop();
    await _player.stop();
    if (mounted) {
      setState(() {
        _isPlaying = false;
        _activeDien = null;
        _activePlayable = null;
      });
    }
  }

  void _normalize() {
    final normalized = BanDien.normalize(
      _messageController.text,
      numeralStyle: _numeralStyle,
      alphabet: _alphabet,
      preserveFraming: true,
    );
    final text = normalized.playable;
    _messageController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() => _error = null);
  }

  /// Plays the editable transmission, honouring the `=`/`+` the learner kept.
  Future<void> _playComposer() =>
      _play(_messageController.text, preserveFraming: true);

  /// Updates the live speed without persisting on every drag tick.
  void _setLiveWpm(double value) {
    setState(() {
      _wpm = value;
      if (_farnsworthWpm > value) _farnsworthWpm = value;
    });
  }

  /// Updates the live tone without persisting on every drag tick.
  void _setLiveTone(double value) {
    setState(() => _tone = value);
  }

  /// Changes speed or tone at the next character gap instead of restarting the
  /// character that is already sounding.
  ///
  /// Everything is prepared while the old voice keeps playing. The player asks
  /// [liveHandover] again after rendering, so a slow render skips ahead to the
  /// real gap and never repeats a character. The highlight therefore stays on
  /// the current character until the new voice takes over.
  Future<void> _resumeFromCurrent() async {
    if (!_isPlaying) return;
    final next = _playback.nextCharacterIndex;
    if (next == null) return;
    final playable = _activePlayable ?? _dien.playable;
    final position = _characterRuneOffset(playable, next);
    if (position == null) return;
    final remaining = playable.substring(position);
    if (remaining.trim().isEmpty) return;
    await _play(
      remaining,
      preserveFraming: true,
      characterOffset: next,
      transition: true,
    );
  }

  /// Persists the committed speed/tone and resumes if still playing.
  Future<void> _commitLiveSettings() async {
    _persistSettings();
    await _resumeFromCurrent();
  }

  /// Stops the still-sounding voice if a live replacement could not start.
  Future<void> _stopAfterTransitionFailure(bool transition) async {
    if (!transition) return;
    try {
      await _player.stop();
    } on Object {
      // Best effort; the UI is already handling the playback error.
    }
  }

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

  /// Loads a saved transmission into the composer for free practice.
  void _loadPracticeText(String text) {
    final preserved = _displayedCpm;
    _messageController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {
      _error = null;
      if (preserved != null) {
        _setWpmForCpm(preserved, _calibrationFor(_dien));
      }
    });
  }

  /// Opens the timed self-test, optionally with a saved target and setup.
  Future<void> _openSelfTest({
    String? initialTarget,
    SelfTestConfig? initialConfig,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SelfTestScreen(
          player: _player,
          progress: widget.progress,
          initialWpm: _wpm,
          initialTarget: initialTarget,
          initialConfig: initialConfig,
          // Let the test library send an item back to free practice instead.
          onUsePractice: _loadPracticeText,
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
          initialText: _messageController.text,
          onUse: _loadPracticeText,
          onUseMessage: (message) {
            // The same saved item can be practised or used as a timed test;
            // never force one mode on the learner.
            _openSelfTest(
              initialTarget: message.text,
              initialConfig: message.selfTest,
            );
          },
        ),
      ),
    );
  }

  Future<void> _newPractice() async {
    if (_isPlaying) return;
    final message = _randomMode.generate(customSymbols: _customSymbols);
    final preserved = _displayedCpm;
    setState(() {
      _numeralStyle = _randomMode.numeralStyle;
      _practiceTarget = message.text;
      _report = null;
      _answerController.clear();
      // The generated target has its own Morse timing; convert the chosen
      // real characters-per-minute rate so the audio matches the readout.
      if (preserved != null) {
        _setWpmForCpm(preserved, _calibrationFor(_practiceDien));
      }
    });
    await _play(message.text);
  }

  void _scorePractice() {
    final target = _practiceTarget;
    if (target == null) return;
    final input = BanDien.fromInput(
      _answerController.text,
      numeralStyle: _numeralStyle,
      alphabet: _alphabet,
    ).scoringTarget;
    final report = score(target, input);
    setState(() => _report = report);
    final progress = widget.progress;
    if (progress != null) {
      unawaited(
        progress.recordAttempt(
          PracticeAttempt(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            at: DateTime.now(),
            target: target,
            input: report.input,
            score: report.score,
            wpm: _wpm,
            toneHz: _tone,
            farnsworth: _farnsworth,
            farnsworthWpm: _farnsworth ? _effectiveWpm : null,
            confusion: report.confusion,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    return Scaffold(
      appBar: AppBar(
        title: const BrandLogo(dense: true, showMorse: false),
        actions: [
          const ThemeToggleButton(),
          if (widget.onOpenSettings != null && !compact)
            IconButton(
              key: const Key('openSettingsTab'),
              tooltip: context.tr('Tab cài đặt', 'Settings tab'),
              onPressed: widget.onOpenSettings,
              icon: const Icon(Icons.settings_outlined),
            ),
          IconButton(
            tooltip: context.tr('Máy thu sóng ngắn', 'Shortwave receiver'),
            onPressed: _openRadioSheet,
            icon: Icon(_radioEnabled ? Icons.radio : Icons.radio_outlined),
          ),
          IconButton(
            tooltip: context.tr('Cài đặt nhanh', 'Quick settings'),
            onPressed: _openSettingsSheet,
            icon: const Icon(Icons.tune),
          ),
          SizedBox(width: compact ? 4 : 8),
        ],
      ),
      body: AmbientBackdrop(
        intensity: 0.6,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              compact ? 12 : 20,
              8,
              compact ? 12 : 20,
              32,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildPageHeader(theme),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      StatusBanner(
                        message: _error!,
                        tone: StatusTone.error,
                        actionLabel: _canPlay
                            ? context.tr('Thử lại', 'Retry')
                            : null,
                        onAction: _canPlay ? _playComposer : null,
                        onClose: () => setState(() => _error = null),
                      ),
                    ],
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final wide = constraints.maxWidth >= 860;
                        if (wide) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 6,
                                child: _buildComposerCard(context),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 5,
                                child: _buildPracticeCard(context),
                              ),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            _buildComposerCard(context),
                            const SizedBox(height: 16),
                            _buildPracticeCard(context),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPageHeader(ThemeData theme) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr('Luyện nghe', 'Reception practice'),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _radioEnabled
                  ? context.tr(
                      'Máy thu sóng ngắn đang bật',
                      'Shortwave receiver is on',
                    )
                  : context.tr(
                      'Tín hiệu sạch · chưa bật mô phỏng máy thu',
                      'Clean signal · receiver simulation is off',
                    ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        _AudioStatus(
          playing: _isPlaying,
          label:
              '${_formatEffectiveSpeed(_displayDien, english: context.isEnglish)}'
              ' · ${_tone.round()} Hz',
        ),
      ],
    );
  }

  Widget _buildComposerCard(BuildContext context) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final dien = _dien;
    final calibration = _calibrationFor(dien);
    _composerCalibration = calibration;
    final schedule = scheduleText(
      dien.playable,
      _timing,
      alphabet: dien.alphabet,
    );
    final unit = _timing.unitMillis;

    return Card(
      child: Padding(
        padding: EdgeInsets.all(compact ? 14 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('Nghe thử', 'Preview'),
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.tr(
                          'Dán bản điện để nghe trước khi luyện.',
                          'Paste a transmission to preview it before practice.',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                _RadioPill(enabled: _radioEnabled, onTap: _openRadioSheet),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: _composerHeight,
              child: TextField(
                key: const Key('messageField'),
                controller: _messageController,
                maxLines: null,
                minLines: null,
                expands: true,
                maxLength: 2000,
                textAlignVertical: TextAlignVertical.top,
                textCapitalization: TextCapitalization.characters,
                style: TextStyle(
                  fontFamily: AppTheme.monoFamily,
                  fontSize: 17,
                  letterSpacing: 1.4,
                ),
                decoration: InputDecoration(
                  labelText: context.tr('Bản điện', 'Transmission'),
                  hintText: context.tr(
                    'Ví dụ: PARIS PARIS',
                    'Example: PARIS PARIS',
                  ),
                  counterText: '',
                  prefixIcon: const Icon(Icons.edit_note),
                  alignLabelWithHint: true,
                ),
              ),
            ),
            _ComposerResizeHandle(
              height: _composerHeight,
              onChanged: (value) => setState(() => _composerHeight = value),
            ),
            if (_isPlaying) ...[
              const SizedBox(height: 4),
              _buildLiveControls(theme),
            ],
            const SizedBox(height: 6),
            _GroupMeta(dien: dien),
            const SizedBox(height: 6),
            if (!compact) ...[
              _GroupRibbon(key: const Key('groupRibbon'), dien: dien),
              const SizedBox(height: 14),
            ],
            Row(
              children: [
                SignalBars(active: _isPlaying, height: 22, bars: 7),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isPlaying
                            ? context.tr(
                                'Đang phát bản điện',
                                'Playing transmission',
                              )
                            : context.tr('Sẵn sàng phát', 'Ready to play'),
                        style: theme.textTheme.labelLarge,
                      ),
                      Text(
                        context.tr(
                          '${_formatEffectiveSpeed(dien)}'
                              ' · ${_tone.round()} Hz'
                              ' · đơn vị ${unit.toStringAsFixed(0)} ms'
                              ' · tổng ${formatDuration(schedule.totalDuration)}',
                          '${_formatEffectiveSpeed(dien, english: true)}'
                              ' · ${_tone.round()} Hz'
                              ' · unit ${unit.toStringAsFixed(0)} ms'
                              ' · total ${formatDuration(schedule.totalDuration)}',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (dien.hasContent) ...[
              const SizedBox(height: 8),
              SpeedCalibrationNote(
                key: const Key('homeSpeedCalibrationNote'),
                wpm: _wpm,
                calibration: calibration,
                unit: _speedUnit,
                contentType: classifyTextContent(
                  dien.body,
                  numeralStyle: _numeralStyle,
                ),
                slowSignalsActive:
                    _slowSignalsEnabled &&
                    _slowSignalSymbols.isNotEmpty &&
                    _slowSignalPercent > 0,
                farnsworthWpm: _farnsworth && _farnsworthWpm < _wpm
                    ? _farnsworthWpm
                    : null,
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    key: const Key('playButton'),
                    onPressed: _isPlaying || !_canPlay ? null : _playComposer,
                    icon: Icon(
                      _isPlaying ? Icons.graphic_eq : Icons.play_arrow,
                    ),
                    label: Text(
                      _isPlaying
                          ? context.tr('Đang phát…', 'Playing…')
                          : context.tr('Phát', 'Play'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isPlaying ? _stop : null,
                    icon: const Icon(Icons.stop),
                    label: Text(context.tr('Dừng', 'Stop')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!compact) ...[
              Row(
                children: [
                  TextButton.icon(
                    key: const Key('openSettings'),
                    onPressed: _openSettingsSheet,
                    icon: const Icon(Icons.tune, size: 18),
                    label: Text(context.tr('Tùy chỉnh', 'Customize')),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _openRadioSheet,
                    child: Text(
                      _radioEnabled
                          ? context.tr('Máy thu: bật', 'Receiver: on')
                          : context.tr('Máy thu: tắt', 'Receiver: off'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ] else ...[
              const SizedBox(height: 2),
            ],
            MorsePlaybackMonitor(tracker: _playback, compact: true),
            if (!compact) ...[
              const SizedBox(height: 8),
              _MorsePreview(
                key: const Key('morsePreview'),
                text: dien.body,
                alphabet: dien.alphabet,
                customSymbols: _customSymbols,
                tracker: _playback,
                startIndex: dien.hasStartMarker ? 1 : 0,
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  key: const Key('normalizeButton'),
                  onPressed: dien.hasContent ? _normalize : null,
                  icon: const Icon(Icons.auto_fix_high, size: 18),
                  label: Text(context.tr('Chuẩn hóa', 'Normalize')),
                ),
                OutlinedButton.icon(
                  key: const Key('openMessageLibrary'),
                  onPressed: widget.progress == null ? null : _openLibrary,
                  icon: const Icon(Icons.library_music_outlined, size: 18),
                  label: Text(context.tr('Thư viện', 'Library')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveControls(ThemeData theme) {
    final calibration = _calibrationFor(_liveDien);
    final scale = _speedUnit == SpeedUnit.charactersPerMinute
        ? calibration.cpmPerWpm
        : 1.0;
    return Container(
      key: const Key('livePlaybackControls'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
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
              key: const Key('liveWpmControl'),
              label: context.tr('Tốc độ', 'Speed'),
              value: _wpm,
              min: 10,
              max: 50,
              step: 1 / scale,
              style: _liveControlStyle,
              unit: speedUnitSuffix(_speedUnit, english: context.isEnglish),
              displayScale: scale,
              valueFormatter: (value) => formatCalibratedSpeed(
                value,
                calibration: calibration,
                unit: _speedUnit,
                english: context.isEnglish,
              ),
              divisions: ((50 - 10) * scale).round(),
              sliderKey: const Key('liveWpmSlider'),
              sliderValueKey: const Key('liveWpmValue'),
              decreaseKey: const Key('liveWpmDecrease'),
              increaseKey: const Key('liveWpmIncrease'),
              valueKey: const Key('liveWpmValueText'),
              onChanged: _setLiveWpm,
              onChangeEnd: (_) => _commitLiveSettings(),
            ),
            second: LiveAdjustControl(
              key: const Key('liveToneControl'),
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
              sliderKey: const Key('liveToneSlider'),
              sliderValueKey: const Key('liveToneValue'),
              decreaseKey: const Key('liveToneDecrease'),
              increaseKey: const Key('liveToneIncrease'),
              valueKey: const Key('liveToneValueText'),
              onChanged: _setLiveTone,
              onChangeEnd: (_) => _commitLiveSettings(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPracticeCard(BuildContext context) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final report = _report;
    final hasTarget = _practiceTarget != null;
    final showQuickSelfTest = switch (_quickSelfTest) {
      QuickSelfTestVisibility.auto => !compact,
      QuickSelfTestVisibility.show => true,
      QuickSelfTestVisibility.hide => false,
    };

    return Card(
      child: Padding(
        padding: EdgeInsets.all(compact ? 14 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('Tự kiểm tra', 'Self-test'),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 2),
            Text(
              context.tr(
                'Nghe đề, nhập lại, chấm điểm ngay.',
                'Listen, type it back, score instantly.',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (showQuickSelfTest) ...[
              if (!compact) ...[
                const SizedBox(height: 14),
                Wrap(
                  key: const Key('practiceMetrics'),
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    MetricChip(
                      label: context.tr('Cấu hình', 'Format'),
                      value: '5 × 5',
                    ),
                    MetricChip(
                      label: context.tr('Tốc độ', 'Speed'),
                      value: _formatEffectiveSpeed(
                        _displayDien,
                        english: context.isEnglish,
                      ),
                      accent: true,
                    ),
                    MetricChip(
                      label: context.tr('Kiểu số', 'Digits'),
                      value: _numeralStyle == NumeralStyle.full
                          ? context.tr('đầy đủ', 'full')
                          : context.tr('số tắt', 'abbrev.'),
                    ),
                  ],
                ),
              ],
              SizedBox(height: compact ? 12 : 18),
              _StepLabel(
                number: 1,
                text: context.tr('Nghe đề', 'Listen to the prompt'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('practiceButton'),
                      onPressed: _newPractice,
                      icon: const Icon(Icons.play_arrow),
                      label: Text(
                        context.tr('Tạo bản điện', 'Generate transmission'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.filledTonal(
                    key: const Key('practiceReplay'),
                    tooltip: context.tr('Nghe lại', 'Replay'),
                    onPressed: hasTarget && !_isPlaying
                        ? () => _play(_practiceTarget!)
                        : null,
                    icon: const Icon(Icons.replay),
                  ),
                ],
              ),
              if (hasTarget) ...[
                const SizedBox(height: 10),
                _TargetSummary(text: _practiceTarget!),
              ],
              const SizedBox(height: 18),
              _StepLabel(
                number: 2,
                text: context.tr(
                  'Nhập bản điện thu được',
                  'Type what you copied',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('answerField'),
                controller: _answerController,
                enabled: hasTarget,
                maxLines: 3,
                maxLength: 2000,
                textCapitalization: TextCapitalization.characters,
                style: TextStyle(
                  fontFamily: AppTheme.monoFamily,
                  fontSize: 16,
                  letterSpacing: 1.2,
                ),
                decoration: InputDecoration(
                  hintText: hasTarget
                      ? context.tr(
                          'Nhập những gì bạn nghe được…',
                          'Type what you heard…',
                        )
                      : context.tr(
                          'Bấm “Tạo bản điện” để bắt đầu.',
                          'Tap “Generate transmission” to start.',
                        ),
                  counterText: '',
                  prefixIcon: const Icon(Icons.keyboard_outlined),
                ),
              ),
              const SizedBox(height: 18),
              _StepLabel(number: 3, text: context.tr('Chấm điểm', 'Score')),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const Key('scoreButton'),
                  onPressed: hasTarget ? _scorePractice : null,
                  icon: const Icon(Icons.fact_check_outlined),
                  label: Text(context.tr('Chấm điểm', 'Score')),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: report == null
                    ? const SizedBox.shrink(key: ValueKey('empty-score'))
                    : Padding(
                        key: ValueKey('score-${report.score}'),
                        padding: const EdgeInsets.only(top: 14),
                        child: _ScorePanel(
                          report: report,
                          target: _practiceTarget ?? '',
                        ),
                      ),
              ),
              const Divider(height: 28),
            ],
            ListTile(
              key: const Key('openSelfTest'),
              visualDensity: VisualDensity.compact,
              leading: const Icon(Icons.assignment_turned_in_outlined),
              title: Text(
                context.tr('Bài kiểm tra hẹn giờ', 'Timed self-test'),
              ),
              subtitle: Text(
                context.tr(
                  'Hẹn giờ · tự nộp · xem lỗi',
                  'Timer · auto-submit · error review',
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                _openSelfTest();
              },
            ),
            ListTile(
              key: const Key('homeOpenTeacherDashboard'),
              visualDensity: VisualDensity.compact,
              leading: const Icon(Icons.school_outlined),
              title: Text(context.tr('Ca thi', 'Exam')),
              subtitle: Text(
                context.tr(
                  'Mã QR · theo dõi · xuất kết quả',
                  'QR · monitoring · result export',
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const TeacherScreen(),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openSettingsSheet() async {
    final progress = widget.progress;
    final themeController = ThemeModeScope.maybeOf(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void apply(VoidCallback update, {bool preserveCpm = false}) {
              final preserved = preserveCpm ? _displayedCpm : null;
              setSheetState(() {
                update();
                if (preserved != null) {
                  _setWpmForCpm(preserved, _calibrationFor(_displayDien));
                }
              });
              if (mounted) setState(() {});
              _persistSettings();
            }

            final dien = _displayDien;
            final calibration = _calibrationFor(dien);
            final schedule = scheduleText(
              dien.playable,
              _timing,
              alphabet: dien.alphabet,
            );
            return _SettingsSheet(
              wpm: _wpm,
              tone: _tone,
              farnsworth: _farnsworth,
              farnsworthWpm: _farnsworthWpm,
              numeralStyle: _numeralStyle,
              speedUnit: _speedUnit,
              calibration: calibration,
              contentType: classifyTextContent(
                dien.body,
                numeralStyle: _numeralStyle,
              ),
              slowSignalsActive:
                  _slowSignalsEnabled &&
                  _slowSignalSymbols.isNotEmpty &&
                  _slowSignalPercent > 0,
              liveControlStyle: _liveControlStyle,
              radioEnabled: _radioEnabled,
              radioNoise: _radioNoise,
              radioFading: _radioFading,
              themeMode: themeController?.mode,
              unitMillis: _timing.unitMillis,
              totalDuration: schedule.totalDuration,
              displayName: progress?.data.settings.displayName ?? '',
              onWpm: (value) => apply(() {
                _wpm = value;
                if (_farnsworthWpm > value) _farnsworthWpm = value;
              }),
              onTone: (value) => apply(() => _tone = value),
              onFarnsworth: (value) => apply(() => _farnsworth = value),
              onFarnsworthWpm: (value) => apply(() => _farnsworthWpm = value),
              onNumeralStyle: (value) =>
                  apply(() => _numeralStyle = value, preserveCpm: true),
              onSpeedUnit: (value) => apply(() => _speedUnit = value),
              onLiveControlStyle: (value) =>
                  apply(() => _liveControlStyle = value),
              onThemeMode: themeController == null
                  ? null
                  : (mode) {
                      setSheetState(() => themeController.mode = mode);
                    },
              onOpenRadio: () {
                Navigator.of(sheetContext).pop();
                _openRadioSheet();
              },
              onReset: () {
                const defaults = LearnerSettings();
                apply(() {
                  _wpm = defaults.wpm;
                  _tone = defaults.toneHz;
                  _farnsworth = defaults.farnsworth;
                  _farnsworthWpm = defaults.farnsworthWpm;
                  _numeralStyle = defaults.numeralStyle;
                  _speedUnit = defaults.speedUnit;
                  _liveControlStyle = defaults.liveControlStyle;
                  _quickSelfTest = defaults.quickSelfTest;
                  _radioEnabled = defaults.radioEnabled;
                  _radioNoise = defaults.radioNoise;
                  _radioFading = defaults.radioFading;
                  _radioCrackle = defaults.radioCrackle;
                  _radioBandwidth = defaults.radioBandwidth;
                  _radioDrive = defaults.radioDrive;
                });
                _syncRadio();
              },
              onDone: () => Navigator.of(sheetContext).pop(),
            );
          },
        );
      },
    );
  }

  Future<void> _openRadioSheet() async {
    var value = _radio;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void apply(RadioConfig next) {
              setSheetState(() => value = next);
              _updateRadio(
                enabled: next.enabled,
                noise: next.noise,
                fading: next.fading,
                crackle: next.crackle,
                bandwidth: next.bandwidthHz,
                drive: next.drive,
              );
            }

            return _RadioSheet(
              value: value,
              onChanged: apply,
              onPreview: () => unawaited(_play('PARIS')),
              onDone: () => Navigator.of(sheetContext).pop(),
            );
          },
        );
      },
    );
  }
}

class _AudioStatus extends StatelessWidget {
  const _AudioStatus({required this.playing, required this.label});

  final bool playing;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SignalBars(active: playing, bars: 6, height: 18),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                playing
                    ? context.tr('ĐANG PHÁT', 'PLAYING')
                    : context.tr('SẴN SÀNG', 'READY'),
                style: theme.textTheme.labelSmall?.copyWith(
                  letterSpacing: 0.8,
                  color: playing
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepLabel extends StatelessWidget {
  const _StepLabel({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            '$number',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

class _TargetSummary extends StatelessWidget {
  const _TargetSummary({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(
            Icons.graphic_eq,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.tr(
                'Đề hiện tại đã sẵn sàng · ${text.split(' ').length} nhóm',
                'Current prompt ready · ${text.split(' ').length} groups',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RadioPill extends StatelessWidget {
  const _RadioPill({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = enabled
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.chip),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: enabled
                ? theme.colorScheme.primaryContainer
                : theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppRadii.chip),
            border: Border.all(
              color: enabled
                  ? theme.colorScheme.primary.withValues(alpha: 0.45)
                  : theme.colorScheme.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SignalBars(
                active: enabled,
                bars: 4,
                height: 12,
                animate: enabled,
                color: color,
              ),
              const SizedBox(width: 6),
              Text(
                enabled
                    ? context.tr('SÓNG NGẮN', 'SHORTWAVE')
                    : context.tr('SẠCH', 'CLEAN'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet({
    required this.wpm,
    required this.tone,
    required this.farnsworth,
    required this.farnsworthWpm,
    required this.numeralStyle,
    required this.speedUnit,
    required this.calibration,
    required this.contentType,
    required this.slowSignalsActive,
    required this.liveControlStyle,
    required this.radioEnabled,
    required this.radioNoise,
    required this.radioFading,
    required this.themeMode,
    required this.unitMillis,
    required this.totalDuration,
    required this.displayName,
    required this.onWpm,
    required this.onTone,
    required this.onFarnsworth,
    required this.onFarnsworthWpm,
    required this.onNumeralStyle,
    required this.onSpeedUnit,
    required this.onLiveControlStyle,
    required this.onThemeMode,
    required this.onOpenRadio,
    required this.onReset,
    required this.onDone,
  });

  final double wpm;
  final double tone;
  final bool farnsworth;
  final double farnsworthWpm;
  final NumeralStyle numeralStyle;
  final SpeedUnit speedUnit;
  final SpeedCalibration calibration;
  final SpeedContentType contentType;
  final bool slowSignalsActive;
  final LiveControlStyle liveControlStyle;
  final bool radioEnabled;
  final double radioNoise;
  final double radioFading;
  final ThemeMode? themeMode;
  final double unitMillis;
  final Duration totalDuration;
  final String displayName;
  final ValueChanged<double> onWpm;
  final ValueChanged<double> onTone;
  final ValueChanged<bool> onFarnsworth;
  final ValueChanged<double> onFarnsworthWpm;
  final ValueChanged<NumeralStyle> onNumeralStyle;
  final ValueChanged<SpeedUnit> onSpeedUnit;
  final ValueChanged<LiveControlStyle> onLiveControlStyle;
  final ValueChanged<ThemeMode>? onThemeMode;
  final VoidCallback onOpenRadio;
  final VoidCallback onReset;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = speedUnit == SpeedUnit.charactersPerMinute
        ? calibration.cpmPerWpm
        : 1.0;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Cài đặt luyện nghe', 'Training settings'),
                      style: theme.textTheme.titleLarge,
                    ),
                    if (displayName.trim().isNotEmpty)
                      Text(
                        context.tr(
                          'Hồ sơ: ${displayName.trim()}',
                          'Profile: ${displayName.trim()}',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.tr('Đóng', 'Close'),
                onPressed: onDone,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _SheetSection(
            title: context.tr('Tốc độ & âm sắc', 'Speed & tone'),
            child: Column(
              children: [
                AdaptiveSlider(
                  label: context.tr('Tốc độ', 'Speed'),
                  value: wpm,
                  min: 10,
                  max: 50,
                  divisions: ((50 - 10) * scale).round(),
                  unit: speedUnitSuffix(speedUnit, english: context.isEnglish),
                  displayScale: scale,
                  valueKey: const Key('wpmValueButton'),
                  onChanged: onWpm,
                ),
                const SizedBox(height: 8),
                SpeedCalibrationNote(
                  key: const Key('sheetSpeedCalibrationNote'),
                  wpm: wpm,
                  calibration: calibration,
                  unit: speedUnit,
                  contentType: contentType,
                  slowSignalsActive: slowSignalsActive,
                  farnsworthWpm: farnsworth && farnsworthWpm < wpm
                      ? farnsworthWpm
                      : null,
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SegmentedButton<SpeedUnit>(
                    key: const Key('sheetSpeedUnit'),
                    segments: [
                      ButtonSegment(
                        value: SpeedUnit.charactersPerMinute,
                        label: Text(context.tr('Chữ/phút', 'Chars/min')),
                      ),
                      ButtonSegment(
                        value: SpeedUnit.wordsPerMinute,
                        label: const Text('WPM'),
                      ),
                    ],
                    selected: {speedUnit},
                    onSelectionChanged: (selection) =>
                        onSpeedUnit(selection.first),
                  ),
                ),
                AdaptiveSlider(
                  label: context.tr('Âm sắc', 'Tone'),
                  value: tone,
                  min: 400,
                  max: 1500,
                  divisions: 22,
                  unit: ' Hz',
                  valueKey: const Key('toneValueButton'),
                  onChanged: onTone,
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    context.tr('Kiểu chỉnh khi phát', 'Live controls'),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SegmentedButton<LiveControlStyle>(
                    key: const Key('sheetLiveControlStyle'),
                    segments: [
                      ButtonSegment(
                        value: LiveControlStyle.stepper,
                        icon: const Icon(Icons.exposure_outlined),
                        label: Text(context.tr('Nút +/−', 'Buttons')),
                      ),
                      ButtonSegment(
                        value: LiveControlStyle.slider,
                        icon: const Icon(Icons.tune),
                        label: Text(context.tr('Thanh trượt', 'Slider')),
                      ),
                    ],
                    selected: {liveControlStyle},
                    onSelectionChanged: (selection) =>
                        onLiveControlStyle(selection.first),
                  ),
                ),
              ],
            ),
          ),
          _SheetSection(
            title: context.tr('Khoảng nghỉ', 'Spacing'),
            child: Column(
              children: [
                SwitchListTile.adaptive(
                  key: const Key('farnsworthSwitch'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    context.tr('Giãn cách Farnsworth', 'Farnsworth spacing'),
                  ),
                  subtitle: Text(
                    context.tr(
                      'Giữ tốc độ ký tự, nới khoảng nghỉ.',
                      'Keep character speed, widen spaces.',
                    ),
                  ),
                  value: farnsworth,
                  onChanged: onFarnsworth,
                ),
                if (farnsworth)
                  AdaptiveSlider(
                    label: context.tr('Hiệu dụng', 'Effective'),
                    value: farnsworthWpm,
                    min: 5,
                    max: wpm,
                    divisions: wpm > 5
                        ? ((wpm - 5) * speedUnitScale(speedUnit)).round()
                        : 1,
                    unit: speedUnitSuffix(
                      speedUnit,
                      english: context.isEnglish,
                    ),
                    displayScale: speedUnitScale(speedUnit),
                    sliderKey: const Key('farnsworthSlider'),
                    onChanged: onFarnsworthWpm,
                  ),
              ],
            ),
          ),
          _SheetSection(
            title: context.tr('Kiểu chữ số', 'Digit style'),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<NumeralStyle>(
                key: const Key('numeralStyleControl'),
                segments: [
                  ButtonSegment(
                    value: NumeralStyle.full,
                    label: Text(context.tr('Số đầy đủ', 'Full digits')),
                  ),
                  ButtonSegment(
                    value: NumeralStyle.abbreviated,
                    label: Text(context.tr('Số tắt', 'Abbreviated')),
                  ),
                ],
                selected: {numeralStyle},
                onSelectionChanged: (selection) =>
                    onNumeralStyle(selection.first),
              ),
            ),
          ),
          if (onThemeMode != null && themeMode != null)
            _SheetSection(
              title: context.tr('Giao diện', 'Appearance'),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<ThemeMode>(
                  segments: [
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: const Icon(Icons.brightness_auto_outlined),
                      label: Text(context.tr('Tự động', 'Auto')),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: const Icon(Icons.light_mode_outlined),
                      label: Text(context.tr('Sáng', 'Light')),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: const Icon(Icons.dark_mode_outlined),
                      label: Text(context.tr('Tối', 'Dark')),
                    ),
                  ],
                  selected: {themeMode!},
                  onSelectionChanged: (selection) =>
                      onThemeMode!(selection.first),
                ),
              ),
            ),
          _SheetSection(
            title: context.tr('Máy thu', 'Receiver'),
            child: ListTile(
              key: const Key('openRadioSettings'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                radioEnabled ? Icons.radio : Icons.radio_outlined,
                color: radioEnabled
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              title: Text(
                context.tr('Máy thu sóng ngắn', 'Shortwave receiver'),
              ),
              subtitle: Text(
                radioEnabled
                    ? context.tr(
                        'Nhiễu ${(radioNoise * 100).round()}% · '
                            'pha-đinh ${(radioFading * 100).round()}%',
                        'Noise ${(radioNoise * 100).round()}% · '
                            'fading ${(radioFading * 100).round()}%',
                      )
                    : context.tr('Đang tắt', 'Off'),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenRadio,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              MetricChip(
                label: context.tr('đơn vị', 'unit'),
                value: '${unitMillis.toStringAsFixed(0)} ms',
              ),
              MetricChip(
                label: 'dash',
                value: '${(unitMillis * 3).toStringAsFixed(0)} ms',
              ),
              MetricChip(
                label: context.tr('tổng', 'total'),
                value: formatDuration(totalDuration),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton(
                onPressed: onReset,
                child: Text(context.tr('Mặc định', 'Defaults')),
              ),
              const Spacer(),
              FilledButton(
                onPressed: onDone,
                child: Text(context.tr('Xong', 'Done')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SheetSection extends StatelessWidget {
  const _SheetSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

class _RadioSheet extends StatelessWidget {
  const _RadioSheet({
    required this.value,
    required this.onChanged,
    required this.onPreview,
    required this.onDone,
  });

  final RadioConfig value;
  final ValueChanged<RadioConfig> onChanged;
  final VoidCallback onPreview;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = value.enabled;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadii.control),
                ),
                child: Icon(
                  Icons.radio,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Máy thu sóng ngắn', 'Shortwave receiver'),
                      style: theme.textTheme.titleLarge,
                    ),
                    Text(
                      context.tr(
                        'Nhiễu nền · pha-đinh · lẹt xẹt · băng tần',
                        'Noise · fading · crackle · bandwidth',
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                key: const Key('radioEnabledSwitch'),
                value: enabled,
                onChanged: (on) => onChanged(value.copyWith(enabled: on)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                key: const Key('radioPresetClean'),
                label: Text(context.tr('Sạch', 'Clean')),
                selected: !enabled,
                onSelected: (_) => onChanged(value.copyWith(enabled: false)),
              ),
              ChoiceChip(
                key: const Key('radioPresetClear'),
                label: Text(context.tr('Rõ', 'Clear')),
                selected: enabled && value.noise < 0.3 && value.fading < 0.3,
                onSelected: (_) => onChanged(
                  value.copyWith(
                    enabled: true,
                    noise: 0.16,
                    fading: 0.14,
                    crackle: 0.08,
                    bandwidthHz: 3000,
                    drive: 0.10,
                  ),
                ),
              ),
              ChoiceChip(
                key: const Key('radioPresetNoisy'),
                label: Text(context.tr('Nhiễu', 'Noisy')),
                selected: enabled && value.noise >= 0.5 && value.fading >= 0.4,
                onSelected: (_) => onChanged(
                  value.copyWith(
                    enabled: true,
                    noise: 0.62,
                    fading: 0.52,
                    crackle: 0.50,
                    bandwidthHz: 1900,
                    drive: 0.38,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 160),
            opacity: enabled ? 1 : 0.45,
            child: IgnorePointer(
              ignoring: !enabled,
              child: Column(
                children: [
                  AdaptiveSlider(
                    label: context.tr('Nhiễu nền', 'Noise'),
                    value: value.noise,
                    min: 0,
                    max: 1,
                    displayScale: 100,
                    unit: '%',
                    sliderKey: const Key('radioNoiseSlider'),
                    onChanged: (v) => onChanged(value.copyWith(noise: v)),
                  ),
                  AdaptiveSlider(
                    label: context.tr('Pha-đinh', 'Fading'),
                    value: value.fading,
                    min: 0,
                    max: 1,
                    displayScale: 100,
                    unit: '%',
                    sliderKey: const Key('radioFadingSlider'),
                    onChanged: (v) => onChanged(value.copyWith(fading: v)),
                  ),
                  AdaptiveSlider(
                    label: context.tr('Lẹt xẹt', 'Crackle'),
                    value: value.crackle,
                    min: 0,
                    max: 1,
                    displayScale: 100,
                    unit: '%',
                    sliderKey: const Key('radioCrackleSlider'),
                    onChanged: (v) => onChanged(value.copyWith(crackle: v)),
                  ),
                  AdaptiveSlider(
                    label: context.tr('Băng tần', 'Bandwidth'),
                    value: value.bandwidthHz,
                    min: 1200,
                    max: 4200,
                    divisions: 15,
                    unit: ' Hz',
                    valueText:
                        '${(value.bandwidthHz / 1000).toStringAsFixed(1)}k',
                    sliderKey: const Key('radioBandwidthSlider'),
                    onChanged: (v) => onChanged(value.copyWith(bandwidthHz: v)),
                  ),
                  AdaptiveSlider(
                    label: context.tr('Méo tiếng', 'Saturation'),
                    value: value.drive,
                    min: 0,
                    max: 1,
                    displayScale: 100,
                    unit: '%',
                    sliderKey: const Key('radioDriveSlider'),
                    onChanged: (v) => onChanged(value.copyWith(drive: v)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('radioPreviewButton'),
                  onPressed: onPreview,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(context.tr('Nghe thử', 'Preview')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: onDone,
                  child: Text(context.tr('Xong', 'Done')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GroupMeta extends StatelessWidget {
  const _GroupMeta({required this.dien});

  final BanDien dien;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final invalid = dien.hasContent && !dien.allGroupsValid;
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          dien.hasContent
              ? dien.summary
              : context.tr('Chưa có nội dung', 'No content yet'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (invalid)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: theme.colorScheme.tertiaryContainer,
              borderRadius: BorderRadius.circular(AppRadii.chip),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 15,
                  color: theme.colorScheme.onTertiaryContainer,
                ),
                const SizedBox(width: 4),
                Text(
                  context.tr(
                    'Nhóm chưa đủ ${dien.groupSize} từ',
                    'A group needs ${dien.groupSize} characters',
                  ),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _GroupRibbon extends StatefulWidget {
  const _GroupRibbon({super.key, required this.dien});

  final BanDien dien;

  @override
  State<_GroupRibbon> createState() => _GroupRibbonState();
}

class _GroupRibbonState extends State<_GroupRibbon> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dien = widget.dien;
    if (!dien.hasContent) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppRadii.control),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Text(
          context.tr(
            'Mỗi nhóm đúng 5 từ. Ví dụ: = PARIS PARIS +',
            'Each group has 5 characters. Example: = PARIS PARIS +',
          ),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return SizedBox(
      height: 86,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {
            PointerDeviceKind.touch,
            PointerDeviceKind.mouse,
            PointerDeviceKind.stylus,
            PointerDeviceKind.trackpad,
            PointerDeviceKind.invertedStylus,
          },
        ),
        child: Scrollbar(
          controller: _scroll,
          thumbVisibility: true,
          scrollbarOrientation: ScrollbarOrientation.bottom,
          child: ListView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 10),
            children: [
              if (dien.hasStartMarker) ...[
                const _MarkerToken(symbol: banDienStart),
                const SizedBox(width: 6),
              ],
              for (final group in dien.groups) ...[
                _GroupCell(group: group, expected: dien.groupSize),
                const SizedBox(width: 6),
              ],
              if (dien.hasEndMarker) const _MarkerToken(symbol: banDienEnd),
            ],
          ),
        ),
      ),
    );
  }
}

class _MarkerToken extends StatelessWidget {
  const _MarkerToken({required this.symbol});

  final String symbol;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 34,
      margin: const EdgeInsets.symmetric(vertical: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(AppRadii.chip),
        border: Border.all(
          color: theme.colorScheme.tertiary.withValues(alpha: 0.55),
        ),
      ),
      child: Text(
        symbol,
        style: TextStyle(
          fontFamily: AppTheme.monoFamily,
          fontWeight: FontWeight.w700,
          fontSize: 18,
          color: theme.colorScheme.onTertiaryContainer,
        ),
      ),
    );
  }
}

class _GroupCell extends StatelessWidget {
  const _GroupCell({required this.group, required this.expected});

  final String group;
  final int expected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final valid = group.length == expected;
    final color = valid
        ? (theme.brightness == Brightness.dark
              ? AppColors.greenBright
              : AppColors.green)
        : theme.colorScheme.tertiary;
    return Container(
      constraints: const BoxConstraints(minWidth: 76),
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadii.chip),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            group,
            style: TextStyle(
              fontFamily: AppTheme.monoFamily,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${group.length}/$expected',
            style: theme.textTheme.labelSmall?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

class _ComposerResizeHandle extends StatelessWidget {
  const _ComposerResizeHandle({required this.height, required this.onChanged});

  final double height;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.resizeUpDown,
      child: GestureDetector(
        key: const Key('messageResizeHandle'),
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (details) {
          onChanged((height + details.delta.dy).clamp(72.0, 340.0));
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.drag_handle,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                context.tr('Kéo để mở rộng', 'Drag to resize'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MorsePreview extends StatefulWidget {
  const _MorsePreview({
    super.key,
    required this.text,
    required this.alphabet,
    this.customSymbols = const {},
    this.tracker,
    this.startIndex = 0,
  });

  final String text;
  final MorseAlphabet alphabet;
  final Map<String, String> customSymbols;
  final PlaybackTracker? tracker;

  /// Tracker index of the first visible character.
  final int startIndex;

  @override
  State<_MorsePreview> createState() => _MorsePreviewState();
}

class _MorsePreviewState extends State<_MorsePreview> {
  int? _currentIndex;
  bool _keyDown = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.tracker?.characterIndex;
    _keyDown = widget.tracker?.keyDown ?? false;
    widget.tracker?.addListener(_onTrackerChanged);
  }

  @override
  void didUpdateWidget(_MorsePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tracker != widget.tracker) {
      oldWidget.tracker?.removeListener(_onTrackerChanged);
      _currentIndex = widget.tracker?.characterIndex;
      _keyDown = widget.tracker?.keyDown ?? false;
      widget.tracker?.addListener(_onTrackerChanged);
    }
  }

  void _onTrackerChanged() {
    final index = widget.tracker?.characterIndex;
    final keyDown = widget.tracker?.keyDown ?? false;
    if (index == _currentIndex && keyDown == _keyDown) return;
    if (!mounted) return;
    setState(() {
      _currentIndex = index;
      _keyDown = keyDown;
    });
  }

  @override
  void dispose() {
    widget.tracker?.removeListener(_onTrackerChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final characters = widget.text.runes
        .map(String.fromCharCode)
        .where((char) => char.trim().isNotEmpty)
        .toList();
    final visible = characters.take(24).toList();

    if (visible.isEmpty) {
      return Text(
        context.tr(
          'Nhập ký tự để xem mã Morse.',
          'Enter characters to see their Morse code.',
        ),
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var i = 0; i < visible.length; i++)
          _MorseCell(
            character: visible[i],
            pattern: widget.alphabet.codeFor(visible[i]) ?? '?',
            custom: widget.customSymbols.containsKey(visible[i]),
            current: _currentIndex == widget.startIndex + i,
            keyDown: _keyDown,
          ),
        if (characters.length > visible.length)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              '+${characters.length - visible.length}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class _MorseCell extends StatelessWidget {
  const _MorseCell({
    required this.character,
    required this.pattern,
    this.custom = false,
    this.current = false,
    this.keyDown = false,
  });

  final String character;
  final String pattern;
  final bool custom;
  final bool current;
  final bool keyDown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final customColor = theme.brightness == Brightness.dark
        ? AppColors.amberBright
        : AppColors.amber;
    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: current
            ? (keyDown
                  ? theme.colorScheme.primary
                  : theme.colorScheme.primaryContainer)
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadii.chip),
        border: Border.all(
          color: current
              ? theme.colorScheme.primary
              : (custom ? customColor : theme.colorScheme.outlineVariant),
          width: current ? 1.6 : (custom ? 1.6 : 1),
        ),
      ),
      child: Column(
        children: [
          Text(
            character,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: current ? FontWeight.w800 : null,
              color: current && keyDown ? theme.colorScheme.onPrimary : null,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            pattern.replaceAll('.', '·').replaceAll('-', '−'),
            style: TextStyle(
              fontFamily: AppTheme.monoFamily,
              fontSize: 11,
              color: current && keyDown
                  ? theme.colorScheme.onPrimary
                  : (custom ? customColor : theme.colorScheme.primary),
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScorePanel extends StatelessWidget {
  const _ScorePanel({required this.report, required this.target});

  final ScoreReport report;
  final String target;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final passed = report.passed;
    final color = passed
        ? (theme.brightness == Brightness.dark
              ? AppColors.greenBright
              : AppColors.green)
        : (theme.brightness == Brightness.dark
              ? AppColors.redBright
              : AppColors.red);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${report.score}',
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 3, left: 4),
                child: Text(
                  '/100 · ${passed ? context.tr('Đạt', 'Pass') : context.tr('Chưa đạt', 'Not yet')}',
                  style: theme.textTheme.titleSmall?.copyWith(color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            context.tr(
              'Đúng ${report.correctCharacters} · Sai ${report.substitutions} · '
                  'Thiếu ${report.missing} · Thừa ${report.extra}',
              'Correct ${report.correctCharacters} · Wrong ${report.substitutions} · '
                  'Missing ${report.missing} · Extra ${report.extra}',
            ),
            style: theme.textTheme.bodyMedium,
          ),
          if (report.confusion.isNotEmpty) ...[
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
          const SizedBox(height: 10),
          Text(
            context.tr(
              'Đáp án (không tính mốc =, +)',
              'Answer (markers = and + are not scored)',
            ),
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(
            target,
            style: TextStyle(
              fontFamily: AppTheme.monoFamily,
              fontSize: 15,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  String _topConfusions(Map<String, int> confusion) {
    final entries = confusion.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries
        .take(3)
        .map((entry) => '${entry.key} ×${entry.value}')
        .join(', ');
  }
}
