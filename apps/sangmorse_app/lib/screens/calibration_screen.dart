import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/morse_player.dart';

/// Audio calibration: safety warning, continuous test tone and a tap-based
/// latency estimate.
class CalibrationScreen extends StatefulWidget {
  /// Creates the calibration screen.
  const CalibrationScreen({super.key, required this.player});

  /// Shared audio player.
  final MorsePlayer player;

  @override
  State<CalibrationScreen> createState() => _CalibrationScreenState();
}

class _CalibrationScreenState extends State<CalibrationScreen> {
  /// Test tones are deliberately short: long, loud tones fatigue the ears.
  static const Duration _toneDuration = Duration(seconds: 6);
  static const int _maxTrials = 5;

  final List<int> _latencySamples = [];

  double _frequency = 650;
  double _volume = 0.3;
  bool _tonePlaying = false;
  String? _error;

  Timer? _toneTimer;
  Timer? _tapTimer;
  Stopwatch? _watch;
  bool _waitingForTap = false;
  String? _tapHint;

  @override
  void dispose() {
    _toneTimer?.cancel();
    _tapTimer?.cancel();
    unawaited(widget.player.stop());
    super.dispose();
  }

  Future<void> _toggleTone() async {
    if (_tonePlaying) {
      await _stopTone();
      return;
    }
    setState(() {
      _error = null;
      _tonePlaying = true;
    });
    try {
      await widget.player.playTone(
        frequencyHz: _frequency,
        amplitude: _volume,
        duration: _toneDuration,
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _tonePlaying = false;
        _error = 'Không phát được âm thử: $error';
      });
      return;
    }
    if (!mounted) return;
    _toneTimer?.cancel();
    _toneTimer = Timer(_toneDuration, _stopTone);
  }

  Future<void> _stopTone() async {
    _toneTimer?.cancel();
    _toneTimer = null;
    if (mounted) setState(() => _tonePlaying = false);
    try {
      await widget.player.stop();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Không dừng được âm thanh: $error');
    }
  }

  Future<void> _handleTrial() async {
    if (_waitingForTap) {
      _recordTap();
      return;
    }
    if (_latencySamples.length >= _maxTrials) {
      setState(() {
        _latencySamples.clear();
        _tapHint = null;
      });
    }

    setState(() {
      _error = null;
      _tapHint = null;
      _waitingForTap = true;
      _watch = Stopwatch()..start();
    });
    _tapTimer?.cancel();
    _tapTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted || !_waitingForTap) return;
      setState(() {
        _waitingForTap = false;
        _watch = null;
        _tapHint = 'Không nhận được lần bấm. Thử lại.';
      });
    });

    try {
      await widget.player.playTone(
        frequencyHz: _frequency,
        amplitude: _volume,
        duration: const Duration(milliseconds: 80),
      );
    } on Object catch (error) {
      if (!mounted) return;
      _tapTimer?.cancel();
      setState(() {
        _waitingForTap = false;
        _watch = null;
        _error = 'Không phát được tiếng bíp: $error';
      });
      return;
    }
  }

  void _recordTap() {
    final watch = _watch;
    if (watch == null) return;
    final elapsed = watch.elapsedMilliseconds;
    if (elapsed < 50) {
      // Almost certainly a double tap or a tap before the tone started.
      setState(
        () => _tapHint = 'Chờ nghe tiếng bíp rồi bấm lại — lần bấm này bị bỏ.',
      );
      return;
    }

    watch.stop();
    _tapTimer?.cancel();
    setState(() {
      _latencySamples.add(elapsed);
      _watch = null;
      _waitingForTap = false;
      _tapHint = null;
    });
  }

  int? get _medianLatency {
    if (_latencySamples.isEmpty) return null;
    final sorted = [..._latencySamples]..sort();
    final middle = sorted.length ~/ 2;
    if (sorted.length.isOdd) return sorted[middle];
    return ((sorted[middle - 1] + sorted[middle]) / 2).round();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final median = _medianLatency;
    final complete = _latencySamples.length >= _maxTrials;

    return Scaffold(
      appBar: AppBar(title: const Text('Hiệu chỉnh âm thanh')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Kiểm tra tai nghe và độ trễ trước khi luyện.',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Máy phát âm thanh khác nhau có thể lệch vài chục đến vài '
                    'trăm mili giây. Hiệu chỉnh giúp bạn không học sai nhịp.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _SafetyCard(),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    _ErrorBanner(message: _error!),
                  ],
                  const SizedBox(height: 16),
                  _buildToneCard(context),
                  const SizedBox(height: 16),
                  _buildLatencyCard(
                    context,
                    median: median,
                    complete: complete,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToneCard(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.hearing, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Âm thử',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Chip(
                  avatar: const Icon(Icons.timer_outlined, size: 18),
                  label: Text('Tự dừng sau ${_toneDuration.inSeconds} giây'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Bắt đầu ở mức nhỏ, đeo tai nghe rồi tăng dần đến mức nghe rõ '
              'nhưng không chói.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            _CalibrationSlider(
              label: 'Tần số',
              value: '${_frequency.round()} Hz',
              child: Slider(
                key: const Key('calibrationFrequency'),
                value: _frequency,
                min: 300,
                max: 1000,
                divisions: 14,
                label: '${_frequency.round()} Hz',
                onChanged: _tonePlaying
                    ? null
                    : (value) => setState(() => _frequency = value),
              ),
            ),
            _CalibrationSlider(
              label: 'Âm lượng',
              value: '${(_volume * 100).round()}%',
              child: Slider(
                key: const Key('calibrationVolume'),
                value: _volume,
                min: 0.05,
                max: 0.8,
                divisions: 15,
                label: '${(_volume * 100).round()}%',
                onChanged: _tonePlaying
                    ? null
                    : (value) => setState(() => _volume = value),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('testToneButton'),
                onPressed: _toggleTone,
                icon: Icon(_tonePlaying ? Icons.stop : Icons.volume_up),
                label: Text(_tonePlaying ? 'Dừng âm thử' : 'Phát âm thử'),
              ),
            ),
            if (_tonePlaying) ...[
              const SizedBox(height: 8),
              Text(
                'Đang phát âm thử. Nếu thấy chói hoặc ù tai, bấm dừng ngay.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.amber,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLatencyCard(
    BuildContext context, {
    required int? median,
    required bool complete,
  }) {
    final theme = Theme.of(context);
    final count = _latencySamples.length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.speed, color: theme.colorScheme.secondary),
                const SizedBox(width: 8),
                Text(
                  'Đo độ trễ',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Chip(label: Text('$count/$_maxTrials lần')),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Bấm “Phát tiếng bíp”, rồi bấm lại ngay khi nghe thấy. Lặp lại '
              '$_maxTrials lần. Số đo gồm cả phản xạ tay (khoảng 200 ms), nên '
              'dùng để so sánh giữa các thiết bị và tai nghe.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_tapHint != null) ...[
              const SizedBox(height: 10),
              Text(
                _tapHint!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.secondary,
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                key: const Key('latencyButton'),
                onPressed: _handleTrial,
                icon: Icon(_waitingForTap ? Icons.touch_app : Icons.play_arrow),
                label: Text(
                  _waitingForTap
                      ? 'Bấm ngay khi nghe thấy'
                      : complete
                      ? 'Đo lại'
                      : 'Phát tiếng bíp',
                ),
              ),
            ),
            if (median != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.5,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      complete
                          ? 'Trung vị: $median ms'
                          : 'Tạm tính: $median ms · cần thêm '
                                '${_maxTrials - count} lần',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      complete
                          ? _latencyAdvice(median)
                          : 'Càng nhiều lần đo, trung vị càng ổn định.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _latencyAdvice(int median) {
    if (median <= 300) {
      return 'Trong khoảng thường gặp. Tiếp tục luyện với cấu hình này.';
    }
    if (median <= 450) {
      return 'Hơi cao. Thử tai nghe có dây hoặc kiểm tra chế độ âm thanh '
          'của hệ điều hành.';
    }
    return 'Khá cao. Kiểm tra tai nghe không dây, chế độ giảm trễ và tắt '
        'hiệu ứng âm thanh trước khi luyện.';
  }
}

class _SafetyCard extends StatelessWidget {
  const _SafetyCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.amber.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppColors.amber),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'An toàn tai nghe',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: AppColors.amber,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Âm thử là tín hiệu sine liên tục. Bắt đầu ở mức nhỏ, không '
                  'tăng quá mức thoải mái và không nghe liên tục lâu. Nếu ù '
                  'tai, dừng ngay và nghỉ.',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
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

class _CalibrationSlider extends StatelessWidget {
  const _CalibrationSlider({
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
