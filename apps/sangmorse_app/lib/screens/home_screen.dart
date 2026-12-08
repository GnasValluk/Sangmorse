import 'dart:async';

import 'package:audio_engine/audio_engine.dart';
import 'package:flutter/material.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/morse_player.dart';
import '../data/progress_controller.dart';
import '../data/progress_models.dart';
import '../utils/app_log.dart';
import 'self_test_screen.dart';
import 'teacher_screen.dart';

/// Main training screen: listen, inspect timing, generate and score exercises.
class HomeScreen extends StatefulWidget {
  /// Creates the home screen.
  const HomeScreen({super.key, required this.player, this.progress});

  /// Shared audio player.
  final MorsePlayer player;

  /// Optional local profile; when present, attempts and settings are saved.
  final ProgressController? progress;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final MorsePlayer _player;
  final TextEditingController _messageController = TextEditingController(
    text: 'PARIS PARIS',
  );
  final TextEditingController _answerController = TextEditingController();

  double _wpm = 20;
  double _tone = 650;
  bool _farnsworth = false;
  double _farnsworthWpm = 12;
  NumeralStyle _numeralStyle = NumeralStyle.full;
  bool _isPlaying = false;
  String? _error;
  String? _practiceTarget;
  ScoreReport? _report;
  Timer? _uiTimer;
  bool _settingsSynced = false;

  bool _radioEnabled = false;
  double _radioNoise = 0.35;
  double _radioFading = 0.28;
  double _radioCrackle = 0.22;
  double _radioBandwidth = 2600;
  double _radioDrive = 0.18;

  @override
  void initState() {
    super.initState();
    _player = widget.player;
    _messageController.addListener(_onMessageChanged);
    final progress = widget.progress;
    if (progress != null) {
      _applySettings(progress.data.settings);
      _settingsSynced = progress.isLoaded;
      progress.addListener(_onProgressChanged);
    }
  }

  void _onMessageChanged() => setState(() {});

  void _onProgressChanged() {
    final progress = widget.progress;
    if (progress == null || _settingsSynced || !progress.isLoaded) return;
    _settingsSynced = true;
    setState(() => _applySettings(progress.data.settings));
  }

  void _applySettings(LearnerSettings settings) {
    _wpm = settings.wpm;
    _tone = settings.toneHz;
    _farnsworth = settings.farnsworth;
    _farnsworthWpm = settings.farnsworthWpm;
    _numeralStyle = settings.numeralStyle;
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
        LearnerSettings(
          displayName: progress.data.settings.displayName,
          wpm: _wpm,
          toneHz: _tone,
          farnsworth: _farnsworth,
          farnsworthWpm: _farnsworthWpm,
          numeralStyle: _numeralStyle,
          radioEnabled: _radioEnabled,
          radioNoise: _radioNoise,
          radioFading: _radioFading,
          radioCrackle: _radioCrackle,
          radioBandwidth: _radioBandwidth,
          radioDrive: _radioDrive,
          themeMode: progress.data.settings.themeMode,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _uiTimer?.cancel();
    widget.progress?.removeListener(_onProgressChanged);
    _messageController
      ..removeListener(_onMessageChanged)
      ..dispose();
    _answerController.dispose();
    super.dispose();
  }

  double get _effectiveWpm =>
      _farnsworth && _farnsworthWpm < _wpm ? _farnsworthWpm : _wpm;

  TimingConfig get _timing => TimingConfig(
    wpm: _wpm,
    farnsworthWpm: _farnsworth ? _effectiveWpm : null,
  );

  BanDien get _dien =>
      BanDien.fromInput(_messageController.text, numeralStyle: _numeralStyle);

  bool get _canPlay => _dien.hasContent;

  Future<void> _play(String text) async {
    final dien = BanDien.fromInput(text, numeralStyle: _numeralStyle);
    if (!dien.hasContent) {
      setState(() => _error = 'Nhập bản điện trước khi phát.');
      return;
    }

    _uiTimer?.cancel();
    setState(() {
      _error = null;
      _isPlaying = true;
    });
    try {
      await _player.play(
        text: dien.body,
        wpm: _wpm,
        frequencyHz: _tone,
        farnsworthWpm: _farnsworth ? _effectiveWpm : null,
        numeralStyle: _numeralStyle,
      );
    } on MorseAudioException catch (error) {
      logEvent('home.play_failed', error.cause ?? error);
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _error = error.userMessage;
      });
      return;
    } on Object catch (error) {
      logEvent('home.play_failed', error);
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _error = 'Không phát được. Hãy kiểm tra âm thanh rồi thử lại.';
      });
      return;
    }
    if (!mounted) return;
    final duration = scheduleText(
      dien.playable,
      _timing,
      alphabet: dien.alphabet,
    ).totalDuration;
    _uiTimer = Timer(duration + const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _isPlaying = false);
    });
  }

  Future<void> _stop() async {
    _uiTimer?.cancel();
    await _player.stop();
    if (mounted) setState(() => _isPlaying = false);
  }

  void _normalize() {
    final normalized = BanDien.normalize(
      _messageController.text,
      numeralStyle: _numeralStyle,
    );
    _messageController.value = TextEditingValue(
      text: normalized.body,
      selection: TextSelection.collapsed(offset: normalized.body.length),
    );
    setState(() => _error = null);
  }

  Future<void> _newPractice() async {
    final message = generateMessage(
      const MessageConfig(groups: 5, groupSize: 5),
      alphabet: _dien.alphabet,
    );
    setState(() {
      _practiceTarget = message.text;
      _report = null;
      _answerController.clear();
    });
    await _play(message.text);
  }

  void _scorePractice() {
    final target = _practiceTarget;
    if (target == null) return;
    final input = BanDien.fromInput(
      _answerController.text,
      numeralStyle: _numeralStyle,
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
    return Scaffold(
      appBar: AppBar(
        title: const BrandLogo(dense: true, showMorse: false),
        actions: [
          const ThemeToggleButton(),
          IconButton(
            tooltip: 'Máy thu sóng ngắn',
            onPressed: _openRadioSheet,
            icon: Icon(_radioEnabled ? Icons.radio : Icons.radio_outlined),
          ),
          IconButton(
            tooltip: 'Cài đặt',
            onPressed: _openSettingsSheet,
            icon: const Icon(Icons.tune),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: AmbientBackdrop(
        intensity: 0.6,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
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
                        actionLabel: _canPlay ? 'Thử lại' : null,
                        onAction: _canPlay
                            ? () => _play(_messageController.text)
                            : null,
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
              'Luyện nghe',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _radioEnabled
                  ? 'Máy thu sóng ngắn đang bật'
                  : 'Tín hiệu sạch · chưa bật mô phỏng máy thu',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        _AudioStatus(
          playing: _isPlaying,
          label: '${_effectiveWpm.round()} WPM · ${_tone.round()} Hz',
        ),
      ],
    );
  }

  Widget _buildComposerCard(BuildContext context) {
    final theme = Theme.of(context);
    final dien = _dien;
    final schedule = scheduleText(
      dien.playable,
      _timing,
      alphabet: dien.alphabet,
    );
    final unit = _timing.unitMillis;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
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
                      Text('Nghe thử', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 2),
                      Text(
                        'Dán bản điện để nghe trước khi luyện.',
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
            TextField(
              key: const Key('messageField'),
              controller: _messageController,
              maxLines: 2,
              textCapitalization: TextCapitalization.characters,
              style: TextStyle(
                fontFamily: AppTheme.monoFamily,
                fontSize: 17,
                letterSpacing: 1.4,
              ),
              decoration: const InputDecoration(
                labelText: 'Bản điện',
                hintText: 'Ví dụ: PARIS PARIS',
                prefixIcon: Icon(Icons.edit_note),
              ),
            ),
            const SizedBox(height: 8),
            _GroupMeta(dien: dien, onNormalize: _normalize),
            const SizedBox(height: 6),
            _GroupRibbon(dien: dien),
            const SizedBox(height: 14),
            Row(
              children: [
                SignalBars(active: _isPlaying, height: 22, bars: 7),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isPlaying ? 'Đang phát bản điện' : 'Sẵn sàng phát',
                        style: theme.textTheme.labelLarge,
                      ),
                      Text(
                        '${_effectiveWpm.round()} WPM · ${_tone.round()} Hz'
                        ' · đơn vị ${unit.toStringAsFixed(0)} ms'
                        ' · tổng ${formatDuration(schedule.totalDuration)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    key: const Key('playButton'),
                    onPressed: _isPlaying || !_canPlay
                        ? null
                        : () => _play(_messageController.text),
                    icon: Icon(
                      _isPlaying ? Icons.graphic_eq : Icons.play_arrow,
                    ),
                    label: Text(_isPlaying ? 'Đang phát…' : 'Phát'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isPlaying ? _stop : null,
                    icon: const Icon(Icons.stop),
                    label: const Text('Dừng'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton.icon(
                  key: const Key('openSettings'),
                  onPressed: _openSettingsSheet,
                  icon: const Icon(Icons.tune, size: 18),
                  label: const Text('Tùy chỉnh'),
                ),
                const Spacer(),
                TextButton(
                  onPressed: _openRadioSheet,
                  child: Text(_radioEnabled ? 'Máy thu: bật' : 'Máy thu: tắt'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            _MorsePreview(text: dien.body, alphabet: dien.alphabet),
          ],
        ),
      ),
    );
  }

  Widget _buildPracticeCard(BuildContext context) {
    final theme = Theme.of(context);
    final report = _report;
    final hasTarget = _practiceTarget != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tự kiểm tra', style: theme.textTheme.titleLarge),
            const SizedBox(height: 2),
            Text(
              'Nghe đề, nhập lại, chấm điểm ngay.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                const MetricChip(label: 'Cấu hình', value: '5 × 5'),
                MetricChip(
                  label: 'Tốc độ',
                  value: '${_effectiveWpm.round()} WPM',
                  accent: true,
                ),
                MetricChip(
                  label: 'Kiểu số',
                  value: _numeralStyle == NumeralStyle.full
                      ? 'đầy đủ'
                      : 'số tắt',
                ),
              ],
            ),
            const SizedBox(height: 18),
            const _StepLabel(number: 1, text: 'Nghe đề'),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('practiceButton'),
                    onPressed: _newPractice,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Tạo bản điện'),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filledTonal(
                  key: const Key('practiceReplay'),
                  tooltip: 'Nghe lại',
                  onPressed: hasTarget ? () => _play(_practiceTarget!) : null,
                  icon: const Icon(Icons.replay),
                ),
              ],
            ),
            if (hasTarget) ...[
              const SizedBox(height: 10),
              _TargetSummary(text: _practiceTarget!),
            ],
            const SizedBox(height: 18),
            const _StepLabel(number: 2, text: 'Nhập bản điện thu được'),
            const SizedBox(height: 8),
            TextField(
              key: const Key('answerField'),
              controller: _answerController,
              enabled: hasTarget,
              maxLines: 3,
              textCapitalization: TextCapitalization.characters,
              style: TextStyle(
                fontFamily: AppTheme.monoFamily,
                fontSize: 16,
                letterSpacing: 1.2,
              ),
              decoration: InputDecoration(
                hintText: hasTarget
                    ? 'Nhập những gì bạn nghe được…'
                    : 'Bấm “Tạo bản điện” để bắt đầu.',
                prefixIcon: const Icon(Icons.keyboard_outlined),
              ),
            ),
            const SizedBox(height: 18),
            const _StepLabel(number: 3, text: 'Chấm điểm'),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('scoreButton'),
                onPressed: hasTarget ? _scorePractice : null,
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Chấm điểm'),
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
            ListTile(
              key: const Key('openSelfTest'),
              visualDensity: VisualDensity.compact,
              leading: const Icon(Icons.assignment_turned_in_outlined),
              title: const Text('Bài kiểm tra 50 nhóm'),
              subtitle: const Text('Hẹn giờ · tự nộp · xem lỗi'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SelfTestScreen(
                      player: _player,
                      progress: widget.progress,
                      initialWpm: _wpm,
                    ),
                  ),
                );
              },
            ),
            ListTile(
              key: const Key('homeOpenTeacherDashboard'),
              visualDensity: VisualDensity.compact,
              leading: const Icon(Icons.school_outlined),
              title: const Text('Ca thi LAN'),
              subtitle: const Text('Mã QR · theo dõi · xuất kết quả'),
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
            void apply(VoidCallback update) {
              setSheetState(update);
              if (mounted) setState(() {});
              _persistSettings();
            }

            final dien = _dien;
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
              effectiveWpm: _effectiveWpm,
              numeralStyle: _numeralStyle,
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
              onNumeralStyle: (value) => apply(() => _numeralStyle = value),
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
                playing ? 'ĐANG PHÁT' : 'SẴN SÀNG',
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
        Text(
          text,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurface,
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
              'Đề hiện tại đã sẵn sàng · ${text.split(' ').length} nhóm',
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
                enabled ? 'SÓNG NGẮN' : 'SẠCH',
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
    required this.effectiveWpm,
    required this.numeralStyle,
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
    required this.onThemeMode,
    required this.onOpenRadio,
    required this.onReset,
    required this.onDone,
  });

  final double wpm;
  final double tone;
  final bool farnsworth;
  final double farnsworthWpm;
  final double effectiveWpm;
  final NumeralStyle numeralStyle;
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
  final ValueChanged<ThemeMode>? onThemeMode;
  final VoidCallback onOpenRadio;
  final VoidCallback onReset;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
                      'Cài đặt luyện nghe',
                      style: theme.textTheme.titleLarge,
                    ),
                    if (displayName.trim().isNotEmpty)
                      Text(
                        'Hồ sơ: ${displayName.trim()}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Đóng',
                onPressed: onDone,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _SheetSection(
            title: 'Tốc độ & âm sắc',
            child: Column(
              children: [
                _SliderRow(
                  label: 'Tốc độ',
                  value: '${wpm.round()} WPM',
                  child: Slider(
                    value: wpm,
                    min: 10,
                    max: 30,
                    divisions: 40,
                    label: '${wpm.round()} WPM',
                    onChanged: onWpm,
                  ),
                ),
                Text(
                  formatCharactersPerMinute(wpm),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                _SliderRow(
                  label: 'Âm sắc',
                  value: '${tone.round()} Hz',
                  child: Slider(
                    value: tone,
                    min: 400,
                    max: 1000,
                    divisions: 12,
                    label: '${tone.round()} Hz',
                    onChanged: onTone,
                  ),
                ),
              ],
            ),
          ),
          _SheetSection(
            title: 'Khoảng nghỉ',
            child: Column(
              children: [
                SwitchListTile.adaptive(
                  key: const Key('farnsworthSwitch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Giãn cách Farnsworth'),
                  subtitle: const Text('Giữ tốc độ ký tự, nới khoảng nghỉ.'),
                  value: farnsworth,
                  onChanged: onFarnsworth,
                ),
                if (farnsworth)
                  _SliderRow(
                    label: 'Hiệu dụng',
                    value: '${effectiveWpm.round()} WPM',
                    child: Slider(
                      key: const Key('farnsworthSlider'),
                      value: farnsworthWpm,
                      min: 5,
                      max: wpm,
                      divisions: 25,
                      label: '${effectiveWpm.round()} WPM',
                      onChanged: onFarnsworthWpm,
                    ),
                  ),
              ],
            ),
          ),
          _SheetSection(
            title: 'Kiểu chữ số',
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<NumeralStyle>(
                key: const Key('numeralStyleControl'),
                segments: const [
                  ButtonSegment(
                    value: NumeralStyle.full,
                    label: Text('Số đầy đủ'),
                  ),
                  ButtonSegment(
                    value: NumeralStyle.abbreviated,
                    label: Text('Số tắt'),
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
              title: 'Giao diện',
              child: Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: Icon(Icons.brightness_auto_outlined),
                      label: Text('Tự động'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode_outlined),
                      label: Text('Sáng'),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode_outlined),
                      label: Text('Tối'),
                    ),
                  ],
                  selected: {themeMode!},
                  onSelectionChanged: (selection) =>
                      onThemeMode!(selection.first),
                ),
              ),
            ),
          _SheetSection(
            title: 'Máy thu',
            child: ListTile(
              key: const Key('openRadioSettings'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                radioEnabled ? Icons.radio : Icons.radio_outlined,
                color: radioEnabled
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              title: const Text('Máy thu sóng ngắn'),
              subtitle: Text(
                radioEnabled
                    ? 'Nhiễu ${(radioNoise * 100).round()}% · '
                          'pha-đinh ${(radioFading * 100).round()}%'
                    : 'Đang tắt',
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
                label: 'đơn vị',
                value: '${unitMillis.toStringAsFixed(0)} ms',
              ),
              MetricChip(
                label: 'dash',
                value: '${(unitMillis * 3).toStringAsFixed(0)} ms',
              ),
              MetricChip(label: 'tổng', value: formatDuration(totalDuration)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton(onPressed: onReset, child: const Text('Mặc định')),
              const Spacer(),
              FilledButton(onPressed: onDone, child: const Text('Xong')),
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
                      'Máy thu sóng ngắn',
                      style: theme.textTheme.titleLarge,
                    ),
                    Text(
                      'Nhiễu nền · pha-đinh · lẹt xẹt · băng tần',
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
                label: const Text('Sạch'),
                selected: !enabled,
                onSelected: (_) => onChanged(value.copyWith(enabled: false)),
              ),
              ChoiceChip(
                key: const Key('radioPresetClear'),
                label: const Text('Rõ'),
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
                label: const Text('Nhiễu'),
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
                  _RadioSlider(
                    label: 'Nhiễu nền',
                    value: '${(value.noise * 100).round()}%',
                    child: Slider(
                      key: const Key('radioNoiseSlider'),
                      value: value.noise,
                      onChanged: (v) => onChanged(value.copyWith(noise: v)),
                    ),
                  ),
                  _RadioSlider(
                    label: 'Pha-đinh',
                    value: '${(value.fading * 100).round()}%',
                    child: Slider(
                      key: const Key('radioFadingSlider'),
                      value: value.fading,
                      onChanged: (v) => onChanged(value.copyWith(fading: v)),
                    ),
                  ),
                  _RadioSlider(
                    label: 'Lẹt xẹt',
                    value: '${(value.crackle * 100).round()}%',
                    child: Slider(
                      key: const Key('radioCrackleSlider'),
                      value: value.crackle,
                      onChanged: (v) => onChanged(value.copyWith(crackle: v)),
                    ),
                  ),
                  _RadioSlider(
                    label: 'Băng tần',
                    value: '${(value.bandwidthHz / 1000).toStringAsFixed(1)}k',
                    child: Slider(
                      key: const Key('radioBandwidthSlider'),
                      value: value.bandwidthHz,
                      min: 1200,
                      max: 4200,
                      divisions: 15,
                      onChanged: (v) =>
                          onChanged(value.copyWith(bandwidthHz: v)),
                    ),
                  ),
                  _RadioSlider(
                    label: 'Méo tiếng',
                    value: '${(value.drive * 100).round()}%',
                    child: Slider(
                      key: const Key('radioDriveSlider'),
                      value: value.drive,
                      onChanged: (v) => onChanged(value.copyWith(drive: v)),
                    ),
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
                  label: const Text('Nghe thử'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: onDone,
                  child: const Text('Xong'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RadioSlider extends StatelessWidget {
  const _RadioSlider({
    required this.label,
    required this.value,
    required this.child,
  });

  final String label;
  final String value;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 82,
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: child),
        SizedBox(
          width: 48,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelLarge?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _GroupMeta extends StatelessWidget {
  const _GroupMeta({required this.dien, required this.onNormalize});

  final BanDien dien;
  final VoidCallback onNormalize;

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
          dien.hasContent ? dien.summary : 'Chưa có nội dung',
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
                  'Nhóm chưa đủ ${dien.groupSize} từ',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                ),
              ],
            ),
          ),
        TextButton.icon(
          key: const Key('normalizeButton'),
          onPressed: dien.hasContent ? onNormalize : null,
          icon: const Icon(Icons.auto_fix_high, size: 18),
          label: const Text('Chuẩn hóa'),
        ),
      ],
    );
  }
}

class _GroupRibbon extends StatelessWidget {
  const _GroupRibbon({required this.dien});

  final BanDien dien;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          'Mỗi nhóm đúng 5 từ. Ví dụ: = PARIS PARIS +',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return SizedBox(
      height: 72,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          const _MarkerToken(symbol: banDienStart),
          for (final group in dien.groups) ...[
            const SizedBox(width: 6),
            _GroupCell(group: group, expected: dien.groupSize),
          ],
          const SizedBox(width: 6),
          const _MarkerToken(symbol: banDienEnd),
        ],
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

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.child,
  });

  final String label;
  final String value;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 84,
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: child),
        SizedBox(
          width: 70,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelLarge?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _MorsePreview extends StatelessWidget {
  const _MorsePreview({required this.text, required this.alphabet});

  final String text;
  final MorseAlphabet alphabet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final characters = text
        .split('')
        .where((char) => char.trim().isNotEmpty)
        .toList();
    final visible = characters.take(24).toList();

    if (visible.isEmpty) {
      return Text(
        'Nhập ký tự để xem mã Morse.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final char in visible)
          _MorseCell(character: char, pattern: alphabet.codeFor(char) ?? '?'),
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
  const _MorseCell({required this.character, required this.pattern});

  final String character;
  final String pattern;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadii.chip),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          Text(character, style: theme.textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(
            pattern.replaceAll('.', '·').replaceAll('-', '−'),
            style: TextStyle(
              fontFamily: AppTheme.monoFamily,
              fontSize: 11,
              color: theme.colorScheme.primary,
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
                  '/100 · ${passed ? 'Đạt' : 'Chưa đạt'}',
                  style: theme.textTheme.titleSmall?.copyWith(color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Đúng ${report.correctCharacters} · Sai ${report.substitutions} · '
            'Thiếu ${report.missing} · Thừa ${report.extra}',
            style: theme.textTheme.bodyMedium,
          ),
          if (report.confusion.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Nhầm lẫn: ${_topConfusions(report.confusion)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'Đáp án (không tính mốc =, +)',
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
