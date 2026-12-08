import 'dart:async';

import 'package:flutter/material.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/morse_player.dart';
import '../data/progress_controller.dart';
import '../data/progress_models.dart';

/// Koch progression session: generate groups from unlocked characters, play
/// them, score the reply and apply the unlock/speed rules.
class KochScreen extends StatefulWidget {
  /// Creates the Koch screen.
  const KochScreen({
    super.key,
    required this.player,
    required this.controller,
    this.seed,
  });

  /// Shared audio player.
  final MorsePlayer player;

  /// Local profile that owns the Koch state.
  final ProgressController controller;

  /// Optional generation seed for deterministic tests.
  final int? seed;

  @override
  State<KochScreen> createState() => _KochScreenState();
}

class _KochScreenState extends State<KochScreen> {
  static const _groups = 10;
  static const _groupSize = 3;

  final TextEditingController _answer = TextEditingController();
  String? _target;
  ScoreReport? _report;
  KochAdvance? _advance;
  bool _playing = false;
  String? _error;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _answer.dispose();
    unawaited(widget.player.stop());
    super.dispose();
  }

  KochState get _state => widget.controller.data.koch;

  Future<void> _start() async {
    _timer?.cancel();
    final generated = generateMessage(
      MessageConfig(
        groups: _groups,
        groupSize: _groupSize,
        kind: MessageKind.custom,
        customAlphabet: _state.characters.join(),
      ),
      seed: widget.seed,
    );
    setState(() {
      _target = generated.text;
      _report = null;
      _advance = null;
      _error = null;
      _playing = true;
      _answer.clear();
    });
    try {
      await widget.player.play(
        text: generated.text,
        wpm: _state.wpm,
        frequencyHz: widget.controller.data.settings.toneHz,
      );
    } on MorseAudioException catch (error) {
      if (!mounted) return;
      setState(() {
        _playing = false;
        _error = error.userMessage;
      });
      return;
    } on Object {
      if (!mounted) return;
      setState(() {
        _playing = false;
        _error = 'Không phát được. Hãy kiểm tra âm thanh rồi thử lại.';
      });
      return;
    }
    if (!mounted) return;
    final dien = BanDien.fromGenerated(generated.text);
    final duration = scheduleText(
      dien.playable,
      TimingConfig(wpm: _state.wpm),
      alphabet: dien.alphabet,
    ).totalDuration;
    _timer = Timer(duration + const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _playing = false);
    });
  }

  Future<void> _score() async {
    final target = _target;
    if (target == null) return;
    final report = score(target, _answer.text);
    final newest = _state.newestCharacter;
    final expected = target.split('').where((char) => char == newest).join();
    final actual = _answer.text
        .toUpperCase()
        .split('')
        .where((char) => char == newest)
        .join();
    final newestAccuracy = expected.isEmpty
        ? 1.0
        : score(expected, actual).accuracy;
    final advance = advanceKoch(
      _state,
      KochSessionResult(
        overallAccuracy: report.accuracy,
        newestCharacterAccuracy: newestAccuracy,
        groups: _groups,
      ),
    );
    setState(() {
      _report = report;
      _advance = advance;
    });
    await widget.controller.updateKoch(advance.state);
    await widget.controller.recordAttempt(
      PracticeAttempt(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        at: DateTime.now(),
        target: target,
        input: report.input,
        score: report.score,
        wpm: _state.wpm,
        toneHz: widget.controller.data.settings.toneHz,
        confusion: report.confusion,
        mode: 'koch',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = _state;
    final report = _report;
    final advance = _advance;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Luyện Koch'),
        actions: [
          const ThemeToggleButton(),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Chip(
              avatar: const Icon(Icons.account_tree_outlined, size: 18),
              label: Text('${state.unlockedCount}/${kochOrder.length}'),
            ),
          ),
        ],
      ),
      body: AmbientBackdrop(
        intensity: 0.6,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '10 nhóm × 3 ký tự · đạt 90% để mở ký tự mới.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                Chip(
                                  avatar: const Icon(Icons.speed, size: 18),
                                  label: Text('${state.wpm.round()} WPM'),
                                ),
                                Chip(
                                  avatar: const Icon(Icons.stacked_line_chart),
                                  label: Text(
                                    'Mới nhất: ${state.newestCharacter}',
                                  ),
                                ),
                                Chip(
                                  avatar: const Icon(Icons.lock_open_outlined),
                                  label: Text(
                                    state.nextCharacter == null
                                        ? 'Đã mở đủ bộ'
                                        : 'Sắp mở: ${state.nextCharacter}',
                                  ),
                                ),
                                if (state.highAccuracyStreak > 0)
                                  Chip(
                                    avatar: const Icon(Icons.trending_up),
                                    label: Text(
                                      'Chuỗi ≥95%: '
                                      '${state.highAccuracyStreak}/3',
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final character in state.characters)
                                  Chip(
                                    label: Text(character),
                                    backgroundColor: Theme.of(
                                      context,
                                    ).colorScheme.primaryContainer,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    key: const Key('kochStart'),
                                    onPressed: _playing ? null : _start,
                                    icon: Icon(
                                      _playing
                                          ? Icons.graphic_eq
                                          : Icons.play_arrow,
                                    ),
                                    label: Text(
                                      _playing
                                          ? 'Đang phát…'
                                          : _target == null
                                          ? 'Bắt đầu phiên'
                                          : 'Phát lại',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                OutlinedButton.icon(
                                  onPressed: _playing
                                      ? () {
                                          _timer?.cancel();
                                          widget.player.stop();
                                          setState(() => _playing = false);
                                        }
                                      : null,
                                  icon: const Icon(Icons.stop),
                                  label: const Text('Dừng'),
                                ),
                              ],
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _error!,
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Bài làm',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Nhập những gì bạn nghe được.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              key: const Key('kochAnswer'),
                              controller: _answer,
                              minLines: 3,
                              maxLines: 5,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(
                                labelText: 'Bản điện thu được',
                                hintText: 'Ví dụ: KMR SUK …',
                                alignLabelWithHint: true,
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                key: const Key('kochScore'),
                                onPressed: _target == null ? null : _score,
                                icon: const Icon(Icons.fact_check),
                                label: const Text('Chấm phiên'),
                              ),
                            ),
                            if (report != null) ...[
                              const SizedBox(height: 18),
                              _KochResult(
                                report: report,
                                advance: advance,
                                nextCharacter: state.nextCharacter,
                              ),
                            ],
                          ],
                        ),
                      ),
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
}

class _KochResult extends StatelessWidget {
  const _KochResult({
    required this.report,
    required this.advance,
    required this.nextCharacter,
  });

  final ScoreReport report;
  final KochAdvance? advance;
  final String? nextCharacter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = report.passed ? AppColors.green : AppColors.red;
    final step = advance;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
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
                style: theme.textTheme.displaySmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  '/100 · ${report.passed ? 'Đạt' : 'Chưa đạt'}',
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
          if (step != null) ...[
            const SizedBox(height: 8),
            Text(
              step.reason,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (step.unlockedCharacter != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Đã mở ${step.unlockedCharacter}!',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.tertiary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            if (nextCharacter != null)
              Text(
                'Ký tự tiếp theo: $nextCharacter',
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
          SelectableText(
            report.answer,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFamily: 'monospace',
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    );
  }
}
