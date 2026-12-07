import 'dart:async';

import 'package:flutter/material.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/morse_player.dart';
import '../data/progress_controller.dart';
import '../data/progress_models.dart';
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
  bool _isPlaying = false;
  String? _error;
  String? _practiceTarget;
  ScoreReport? _report;
  Timer? _uiTimer;
  bool _settingsSynced = false;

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

  Future<void> _play(String text) async {
    _uiTimer?.cancel();
    setState(() {
      _error = null;
      _isPlaying = true;
    });
    try {
      await _player.play(
        text: text,
        wpm: _wpm,
        frequencyHz: _tone,
        farnsworthWpm: _farnsworth ? _effectiveWpm : null,
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _error = 'Không phát được: $error';
      });
      return;
    }
    if (!mounted) return;
    final duration = scheduleText(text, _timing).totalDuration;
    _uiTimer = Timer(duration + const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _isPlaying = false);
    });
  }

  Future<void> _stop() async {
    _uiTimer?.cancel();
    await _player.stop();
    if (mounted) setState(() => _isPlaying = false);
  }

  Future<void> _newPractice() async {
    final message = generateMessage(
      const MessageConfig(groups: 5, groupSize: 5),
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
    final report = score(target, _answerController.text);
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
        title: const _Title(),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Chip(
              avatar: const Icon(Icons.bolt, size: 18),
              label: Text('${_wpm.round()} WPM'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Nghe đúng. Hiểu nhanh. Tiến bộ có bằng chứng.',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Luyện thu Morse theo chuẩn ITU, ngay trên máy tính và máy tính bảng.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    _ErrorBanner(message: _error!),
                  ],
                  const SizedBox(height: 20),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 900;
                      if (wide) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: _buildListenCard(context)),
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
                          _buildListenCard(context),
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
    );
  }

  Widget _buildListenCard(BuildContext context) {
    final theme = Theme.of(context);
    final schedule = scheduleText(_messageController.text, _timing);
    final unit = _timing.unitMillis;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.graphic_eq, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Nghe thử',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  '${wpmToCpm(_wpm).round()} c/p',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('messageField'),
              controller: _messageController,
              maxLines: 2,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Bản điện',
                hintText: 'Ví dụ: PARIS PARIS',
                prefixIcon: Icon(Icons.edit_note),
              ),
            ),
            const SizedBox(height: 16),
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
              subtitle: const Text(
                'Giữ tốc độ ký tự, nới khoảng nghỉ để người mới kịp nhận.',
              ),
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
            const SizedBox(height: 8),
            _MorsePreview(text: _messageController.text),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _InfoChip(label: 'dot', value: '${unit.toStringAsFixed(0)} ms'),
                _InfoChip(
                  label: 'dash',
                  value: '${(unit * 3).toStringAsFixed(0)} ms',
                ),
                _InfoChip(
                  label: 'tổng',
                  value: formatDuration(schedule.totalDuration),
                ),
                if (_farnsworth)
                  _InfoChip(
                    label: 'hiệu dụng',
                    value: '${schedule.effectiveWpm.toStringAsFixed(1)} WPM',
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('playButton'),
                    onPressed: _isPlaying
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
          ],
        ),
      ),
    );
  }

  Widget _buildPracticeCard(BuildContext context) {
    final theme = Theme.of(context);
    final report = _report;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.headphones, color: theme.colorScheme.secondary),
                const SizedBox(width: 8),
                Text(
                  'Tự kiểm tra',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Tạo bản điện 5 nhóm, nghe một lần rồi nhập lại. Đáp án chỉ hiện sau khi chấm.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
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
                  tooltip: 'Phát lại',
                  onPressed: _practiceTarget == null
                      ? null
                      : () => _play(_practiceTarget!),
                  icon: const Icon(Icons.replay),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('answerField'),
              controller: _answerController,
              maxLines: 3,
              textCapitalization: TextCapitalization.characters,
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
            if (report != null) ...[
              const SizedBox(height: 20),
              _ScorePanel(report: report, target: _practiceTarget ?? ''),
            ],
            const Divider(height: 32),
            ListTile(
              key: const Key('openSelfTest'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.assignment_turned_in),
              title: const Text('Bài kiểm tra 50 nhóm'),
              subtitle: const Text(
                'Chữ, số hoặc hỗn hợp; hẹn giờ, tự nộp, xem lỗi từng ký tự.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SelfTestScreen(
                      player: _player,
                      progress: widget.progress,
                    ),
                  ),
                );
              },
            ),
            ListTile(
              key: const Key('homeOpenTeacherDashboard'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.school_outlined),
              title: const Text('Mở ca thi (giáo viên)'),
              subtitle: const Text(
                'Tạo mã QR, theo dõi vào thi/nộp bài, gửi lệnh và xuất CSV.',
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
}

class _Title extends StatelessWidget {
  const _Title();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.teal,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: const Text(
            '·−',
            style: TextStyle(
              color: Colors.black,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ),
        const SizedBox(width: 10),
        const Text('Sangmorse'),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: theme.colorScheme.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: theme.colorScheme.onErrorContainer),
            ),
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
          width: 72,
          child: Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: child),
        SizedBox(
          width: 64,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelLarge,
          ),
        ),
      ],
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label ',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.labelLarge?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _MorsePreview extends StatelessWidget {
  const _MorsePreview({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final characters = text
        .toUpperCase()
        .split('')
        .where((char) => char.trim().isNotEmpty)
        .toList();
    final visible = characters.take(24).toList();

    if (visible.isEmpty) {
      return Text(
        'Nhập ký tự để xem mã Morse.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final char in visible)
          _MorseCell(
            character: char,
            pattern: MorseAlphabet.itu.codeFor(char) ?? '?',
          ),
        if (characters.length > visible.length)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              '+${characters.length - visible.length}',
              style: theme.textTheme.labelLarge?.copyWith(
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
      width: 56,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.45,
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        children: [
          Text(
            character,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            pattern.replaceAll('.', '·').replaceAll('-', '−'),
            style: theme.textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
              color: theme.colorScheme.primary,
              letterSpacing: 1,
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
        borderRadius: BorderRadius.circular(14),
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
                  fontWeight: FontWeight.w800,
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
            'Đáp án',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(
            target,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFamily: 'monospace',
              letterSpacing: 1,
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
