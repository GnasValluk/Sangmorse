import 'dart:async';

import 'package:flutter/material.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/morse_player.dart';
import '../data/custom_symbols.dart';
import '../data/progress_controller.dart';
import '../l10n/app_language.dart';

/// One SRS session: listen to a character, reveal it and grade recall.
class SrsScreen extends StatefulWidget {
  /// Creates the review screen.
  const SrsScreen({
    super.key,
    required this.player,
    required this.controller,
    this.now,
  });

  /// Shared audio player.
  final MorsePlayer player;

  /// Local profile that owns the SRS deck.
  final ProgressController controller;

  /// Clock override for tests.
  final DateTime? now;

  @override
  State<SrsScreen> createState() => _SrsScreenState();
}

class _SrsScreenState extends State<SrsScreen> {
  late final List<SrsCard> _session;
  late final DateTime _now;
  int _index = 0;
  int _reviewed = 0;
  bool _revealed = false;
  bool _playing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _now = widget.now ?? DateTime.now();
    _session = widget.controller.data.deck.due(_now).take(12).toList();
  }

  @override
  void dispose() {
    unawaited(widget.player.stop());
    super.dispose();
  }

  MorseAlphabet get _alphabet => alphabetFor(
    NumeralStyle.full,
    customSymbols: widget.controller.data.settings.customSymbols,
  );

  Future<void> _play(SrsCard card) async {
    setState(() {
      _playing = true;
      _error = null;
    });
    try {
      final pattern = _alphabet.codeFor(card.character);
      if (pattern == null) {
        throw StateError(
          context.tr(
            'Ký tự ${card.character} chưa có mã Morse.',
            'Character ${card.character} has no Morse code yet.',
          ),
        );
      }
      await widget.player.playPattern(
        pattern: pattern,
        label: card.character,
        wpm: 18,
        frequencyHz: widget.controller.data.settings.toneHz,
      );
    } on Object catch (error) {
      if (mounted) {
        setState(
          () => _error = context.tr(
            'Không phát được: $error',
            'Could not play: $error',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _playing = false);
    }
  }

  Future<void> _grade(int quality) async {
    final card = _session[_index];
    await widget.controller.reviewCharacter(card.character, quality);
    if (!mounted) return;
    setState(() {
      _reviewed++;
      _index++;
      _revealed = false;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final finished = _index >= _session.length;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Ôn tập ngắt quãng', 'Spaced review')),
        actions: const [ThemeToggleButton(), SizedBox(width: 8)],
      ),
      body: AmbientBackdrop(
        intensity: 0.6,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: _session.isEmpty
                    ? _EmptyState(controller: widget.controller, now: _now)
                    : finished
                    ? _FinishedState(
                        reviewed: _reviewed,
                        controller: widget.controller,
                        now: _now,
                      )
                    : _buildCard(context, theme),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCard(BuildContext context, ThemeData theme) {
    final card = _session[_index];
    final pattern = _alphabet.codeFor(card.character) ?? '?';
    final progress = '${_index + 1}/${_session.length}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              context.tr('Thẻ $progress', 'Card $progress'),
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            Text(
              context.tr('Đã ôn $_reviewed', 'Reviewed $_reviewed'),
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: _session.isEmpty ? 0 : _index / _session.length,
          minHeight: 6,
          borderRadius: BorderRadius.circular(999),
        ),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
            child: Column(
              children: [
                Text(
                  _revealed ? card.character : '?',
                  key: const Key('srsCharacter'),
                  style: theme.textTheme.displayLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: _revealed
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _revealed
                      ? pattern.replaceAll('.', '·').replaceAll('-', '−')
                      : context.tr(
                          'Nghe rồi nhớ lại ký tự',
                          'Listen, then recall the character',
                        ),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontFamily: 'monospace',
                    letterSpacing: 2,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.tonalIcon(
                  key: const Key('srsPlay'),
                  onPressed: _playing ? null : () => _play(card),
                  icon: const Icon(Icons.volume_up),
                  label: Text(
                    _playing
                        ? context.tr('Đang phát…', 'Playing…')
                        : context.tr('Nghe lại', 'Listen again'),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        if (!_revealed)
          FilledButton.icon(
            key: const Key('srsReveal'),
            onPressed: () => setState(() => _revealed = true),
            icon: const Icon(Icons.visibility_outlined),
            label: Text(context.tr('Hiện ký tự', 'Reveal character')),
          )
        else
          Column(
            children: [
              Text(
                context.tr(
                  'Bạn nhớ được không?',
                  'How well did you recall it?',
                ),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _GradeButton(
                      key: const Key('srsAgain'),
                      label: context.tr('Quên', 'Forgot'),
                      hint: context.tr('10 phút', '10 min'),
                      color: AppColors.red,
                      onPressed: () => _grade(1),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _GradeButton(
                      key: const Key('srsHard'),
                      label: context.tr('Khó', 'Hard'),
                      hint: context.tr('1 ngày', '1 day'),
                      color: theme.colorScheme.tertiary,
                      onPressed: () => _grade(3),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _GradeButton(
                      key: const Key('srsGood'),
                      label: context.tr('Được', 'Good'),
                      hint: context.tr('6 ngày', '6 days'),
                      color: AppColors.purple,
                      onPressed: () => _grade(4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _GradeButton(
                      key: const Key('srsEasy'),
                      label: context.tr('Dễ', 'Easy'),
                      hint: context.tr('lâu hơn', 'longer'),
                      color: AppColors.green,
                      onPressed: () => _grade(5),
                    ),
                  ),
                ],
              ),
            ],
          ),
      ],
    );
  }
}

class _GradeButton extends StatelessWidget {
  const _GradeButton({
    super.key,
    required this.label,
    required this.hint,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final String hint;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
        side: BorderSide(color: color.withValues(alpha: 0.7)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
          Text(
            hint,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.controller, required this.now});

  final ProgressController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final next = controller.data.deck.nextDueAt;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            Icon(Icons.check_circle_outline, size: 56, color: AppColors.green),
            const SizedBox(height: 16),
            Text(
              context.tr('Hôm nay đã hết thẻ', 'No cards left today'),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              next == null
                  ? context.tr('Chưa có thẻ ôn tập.', 'No review cards yet.')
                  : context.tr(
                      'Thẻ tiếp theo đến hạn lúc ${_dateTime(next)}.',
                      'Next card is due at ${_dateTime(next)}.',
                    ),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FinishedState extends StatelessWidget {
  const _FinishedState({
    required this.reviewed,
    required this.controller,
    required this.now,
  });

  final int reviewed;
  final ProgressController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final next = controller.data.deck.nextDueAt;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            Icon(Icons.celebration_outlined, size: 56, color: AppColors.amber),
            const SizedBox(height: 16),
            Text(
              context.tr('Đã ôn $reviewed thẻ', 'Reviewed $reviewed cards'),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              next == null
                  ? context.tr(
                      'Bạn đã hoàn thành bộ thẻ.',
                      'You have finished the deck.',
                    )
                  : context.tr(
                      'Thẻ tiếp theo: ${_dateTime(next)}.',
                      'Next card: ${_dateTime(next)}.',
                    ),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.tr('Xong', 'Done')),
            ),
          ],
        ),
      ),
    );
  }
}

String _dateTime(DateTime value) {
  final local = value.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.day.toString().padLeft(2, '0')}/'
      '${local.month.toString().padLeft(2, '0')} '
      '$hour:$minute';
}
