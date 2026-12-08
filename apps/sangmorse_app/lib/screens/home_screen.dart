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
        title: const BrandLogo(dense: true),
        actions: [
          IconButton.filledTonal(
            tooltip: 'Máy thu sóng ngắn',
            onPressed: _openRadioSheet,
            icon: Icon(_radioEnabled ? Icons.radio : Icons.radio_outlined),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 8, right: 16),
            child: Chip(
              avatar: const Icon(Icons.bolt, size: 18),
              label: Text('${_wpm.round()} WPM'),
            ),
          ),
        ],
      ),
      body: AmbientBackdrop(
        intensity: 0.85,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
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
                    const SizedBox(height: 18),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final wide = constraints.maxWidth >= 900;
                        if (wide) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 3,
                                child: _buildListenCard(context, wide: true),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                flex: 2,
                                child: _buildPracticeCard(context),
                              ),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            _buildListenCard(context, wide: false),
                            const SizedBox(height: 20),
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
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Luyện nghe',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.7,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _radioEnabled
                    ? 'Máy thu sóng ngắn đang hoạt động'
                    : 'Tín hiệu sạch, sẵn sàng thu',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface.withValues(alpha: 0.75),
            borderRadius: BorderRadius.circular(AppRadii.control),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.65),
            ),
          ),
          child: Row(
            children: [
              SignalBars(
                active: _isPlaying,
                bars: 7,
                height: 24,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _isPlaying ? 'ĐANG PHÁT' : 'SẴN SÀNG',
                    style: theme.textTheme.labelSmall?.copyWith(
                      letterSpacing: 1.1,
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${_wpm.round()} WPM · ${_tone.round()} Hz',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildListenCard(BuildContext context, {required bool wide}) {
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
            SectionHeader(
              icon: Icons.graphic_eq,
              title: 'Nghe thử',
              trailing: _RadioPill(
                enabled: _radioEnabled,
                onTap: _openRadioSheet,
              ),
            ),
            const SizedBox(height: 14),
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    theme.colorScheme.primary.withValues(alpha: 0.10),
                    theme.colorScheme.secondary.withValues(alpha: 0.035),
                  ],
                ),
                borderRadius: BorderRadius.circular(AppRadii.control),
                border: Border.all(
                  color: theme.colorScheme.primary.withValues(alpha: 0.18),
                ),
              ),
              child: Row(
                children: [
                  SignalBars(active: _isPlaying, height: 25, bars: 7),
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
                          '$_effectiveWpmLabel WPM · ${_tone.round()} Hz'
                          '${_radioEnabled ? ' · Sóng ngắn' : ''}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _radioEnabled ? Icons.radio : Icons.graphic_eq,
                    color: theme.colorScheme.primary,
                  ),
                ],
              ),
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
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isPlaying ? _stop : null,
                    icon: const Icon(Icons.stop),
                    label: const Text('Dừng'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ExpansionTile(
              key: const Key('settingsPanel'),
              initiallyExpanded: wide,
              maintainState: true,
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              shape: const Border(),
              collapsedShape: const Border(),
              leading: Icon(
                Icons.tune,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              title: Text('Cấu hình', style: theme.textTheme.titleMedium),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Kiểu chữ số',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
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
                    selected: {_numeralStyle},
                    onSelectionChanged: (selection) {
                      setState(() => _numeralStyle = selection.first);
                      _persistSettings();
                    },
                  ),
                ),
                _SliderRow(
                  label: 'Tốc độ',
                  value: '${_wpm.round()} WPM',
                  child: Slider(
                    value: _wpm,
                    min: 10,
                    max: 30,
                    divisions: 40,
                    label: '${_wpm.round()} WPM',
                    onChanged: (value) => setState(() {
                      _wpm = value;
                      if (_farnsworthWpm > value) _farnsworthWpm = value;
                      _persistSettings();
                    }),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatCharactersPerMinute(_wpm),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                _SliderRow(
                  label: 'Âm sắc',
                  value: '${_tone.round()} Hz',
                  child: Slider(
                    value: _tone,
                    min: 400,
                    max: 1000,
                    divisions: 12,
                    label: '${_tone.round()} Hz',
                    onChanged: (value) => setState(() {
                      _tone = value;
                      _persistSettings();
                    }),
                  ),
                ),
                SwitchListTile.adaptive(
                  key: const Key('farnsworthSwitch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Giãn cách Farnsworth'),
                  subtitle: const Text('Giữ tốc độ ký tự, nới khoảng nghỉ.'),
                  value: _farnsworth,
                  onChanged: (value) => setState(() {
                    _farnsworth = value;
                    _persistSettings();
                  }),
                ),
                if (_farnsworth)
                  _SliderRow(
                    label: 'Hiệu dụng',
                    value: '${_effectiveWpm.round()} WPM',
                    child: Slider(
                      key: const Key('farnsworthSlider'),
                      value: _effectiveWpm,
                      min: 5,
                      max: _wpm,
                      divisions: 25,
                      label: '${_effectiveWpm.round()} WPM',
                      onChanged: (value) => setState(() {
                        _farnsworthWpm = value;
                        _persistSettings();
                      }),
                    ),
                  ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    MetricChip(
                      label: 'đơn vị',
                      value: '${unit.toStringAsFixed(0)} ms',
                    ),
                    MetricChip(
                      label: 'dash',
                      value: '${(unit * 3).toStringAsFixed(0)} ms',
                    ),
                    MetricChip(
                      label: 'tổng',
                      value: formatDuration(schedule.totalDuration),
                    ),
                    if (_farnsworth)
                      MetricChip(
                        label: 'hiệu dụng',
                        value:
                            '${schedule.effectiveWpm.toStringAsFixed(1)} WPM',
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                ListTile(
                  key: const Key('openRadioSettings'),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    _radioEnabled ? Icons.radio : Icons.radio_outlined,
                    color: _radioEnabled
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  title: const Text('Máy thu sóng ngắn'),
                  subtitle: Text(
                    _radioEnabled
                        ? 'Nhiễu ${(_radioNoise * 100).round()}% · '
                              'pha-đinh ${(_radioFading * 100).round()}%'
                        : 'Đang tắt',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _openRadioSheet,
                ),
                const SizedBox(height: 4),
                _MorsePreview(text: dien.body, alphabet: dien.alphabet),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String get _effectiveWpmLabel => _effectiveWpm.round().toString();

  Widget _buildPracticeCard(BuildContext context) {
    final report = _report;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(icon: Icons.headphones, title: 'Tự kiểm tra'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                const MetricChip(label: 'Cấu hình', value: '5 × 5'),
                MetricChip(
                  label: 'Tốc độ',
                  value: '${_wpm.round()} WPM',
                  accent: true,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('practiceButton'),
                    onPressed: _newPractice,
                    icon: const Icon(Icons.casino),
                    label: const Text('Tạo bản điện'),
                  ),
                ),
                const SizedBox(width: 12),
                IconButton.filledTonal(
                  key: const Key('practiceReplay'),
                  tooltip: 'Phát lại',
                  onPressed: _practiceTarget == null
                      ? null
                      : () => _play(_practiceTarget!),
                  icon: const Icon(Icons.replay),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('answerField'),
              controller: _answerController,
              maxLines: 3,
              textCapitalization: TextCapitalization.characters,
              style: TextStyle(
                fontFamily: AppTheme.monoFamily,
                fontSize: 16,
                letterSpacing: 1.2,
              ),
              decoration: const InputDecoration(
                labelText: 'Bản điện thu được',
                hintText: 'Nhập những gì bạn nghe được…',
                prefixIcon: Icon(Icons.keyboard),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const Key('scoreButton'),
                onPressed: _practiceTarget == null ? null : _scorePractice,
                icon: const Icon(Icons.fact_check),
                label: const Text('Chấm điểm'),
              ),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => SizeTransition(
                sizeFactor: animation,
                axisAlignment: -1,
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: report == null
                  ? const SizedBox.shrink(key: ValueKey('empty-score'))
                  : Padding(
                      key: ValueKey('score-${report.score}'),
                      padding: const EdgeInsets.only(top: 16),
                      child: _ScorePanel(
                        report: report,
                        target: _practiceTarget ?? '',
                      ),
                    ),
            ),
            const Divider(height: 28),
            ListTile(
              key: const Key('openSelfTest'),
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              leading: const Icon(Icons.assignment_turned_in),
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
              contentPadding: EdgeInsets.zero,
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

  Future<void> _openRadioSheet() async {
    var value = _radio;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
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
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          decoration: BoxDecoration(
            color: enabled
                ? color.withValues(alpha: 0.10)
                : theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.35,
                  ),
            borderRadius: BorderRadius.circular(AppRadii.chip),
            border: Border.all(color: color.withValues(alpha: 0.28)),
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
              const SizedBox(width: 7),
              Text(
                enabled ? 'SÓNG NGẮN' : 'SẠCH',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
        ),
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
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 30,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: SingleChildScrollView(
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
                width: 42,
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
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.radio, color: theme.colorScheme.primary),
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
                        'QRN · QSB · méo tiếng máy thu',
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
                      noise: 0.18,
                      fading: 0.16,
                      crackle: 0.10,
                      bandwidthHz: 3000,
                      drive: 0.12,
                    ),
                  ),
                ),
                ChoiceChip(
                  key: const Key('radioPresetNoisy'),
                  label: const Text('Nhiễu'),
                  selected:
                      enabled && value.noise >= 0.5 && value.fading >= 0.4,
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
              duration: const Duration(milliseconds: 220),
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
                      value:
                          '${(value.bandwidthHz / 1000).toStringAsFixed(1)}k',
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
          width: 78,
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
              color: AppColors.warning.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(AppRadii.chip),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 15,
                  color: AppColors.warning,
                ),
                const SizedBox(width: 4),
                Text(
                  'Nhóm chưa đủ ${dien.groupSize} từ',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: AppColors.warning,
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
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.35,
          ),
          borderRadius: BorderRadius.circular(AppRadii.control),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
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
      height: 66,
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
        color: AppColors.amber.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(AppRadii.chip),
        border: Border.all(color: AppColors.amber.withValues(alpha: 0.7)),
      ),
      child: Text(
        symbol,
        style: TextStyle(
          fontFamily: AppTheme.monoFamily,
          fontWeight: FontWeight.w700,
          fontSize: 18,
          color: theme.colorScheme.tertiary,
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
    final color = valid ? AppColors.green : AppColors.warning;
    return Container(
      constraints: const BoxConstraints(minWidth: 78),
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadii.chip),
        border: Border.all(color: color.withValues(alpha: 0.55)),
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
          width: 80,
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: child),
        SizedBox(
          width: 68,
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
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.45,
        ),
        borderRadius: BorderRadius.circular(AppRadii.chip),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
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
    final color = passed ? AppColors.green : AppColors.red;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${report.score}',
                style: theme.textTheme.displaySmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8, left: 4),
                child: Text(
                  '/100 · ${passed ? 'Đạt' : 'Chưa đạt'}',
                  style: theme.textTheme.titleSmall?.copyWith(color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Đúng ${report.correctCharacters} · Sai ${report.substitutions} · '
            'Thiếu ${report.missing} · Thừa ${report.extra}',
            style: theme.textTheme.bodyMedium,
          ),
          if (report.confusion.isNotEmpty) ...[
            const SizedBox(height: 6),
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
