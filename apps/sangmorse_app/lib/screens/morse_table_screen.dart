import 'dart:async';

import 'package:flutter/material.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/morse_player.dart';
import '../l10n/app_language.dart';

/// Reference table for every ITU character and prosign; tap to listen.
class MorseTableScreen extends StatefulWidget {
  /// Creates the table screen.
  const MorseTableScreen({super.key, required this.player});

  /// Shared audio player.
  final MorsePlayer player;

  @override
  State<MorseTableScreen> createState() => _MorseTableScreenState();
}

class _MorseTableScreenState extends State<MorseTableScreen> {
  double _wpm = 18;
  double _tone = 650;
  String? _active;
  String? _error;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _play(String label, String pattern) async {
    // Ignore taps while a character is already playing. Starting a new render
    // for every rapid tap was the main cause of the UI freezing on this screen.
    if (_active != null) return;
    _timer?.cancel();
    setState(() {
      _active = label;
      _error = null;
    });
    try {
      await widget.player.playPattern(
        pattern: pattern,
        label: label,
        wpm: _wpm,
        frequencyHz: _tone,
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _active = null;
        _error = context.tr(
          'Không phát được: $error',
          'Could not play: $error',
        );
      });
      return;
    }
    if (!mounted) return;
    final total = schedule(
      encodePattern(pattern, character: label),
      TimingConfig(wpm: _wpm, includeTrailingWordGap: false),
    ).totalDuration;
    _timer = Timer(total + const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _active = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Bảng mã Morse', 'Morse code table')),
        actions: [
          const ThemeToggleButton(),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Chip(
              avatar: const Icon(Icons.speed, size: 18),
              label: Text('${_wpm.round()} WPM'),
            ),
          ),
        ],
      ),
      body: AmbientBackdrop(
        intensity: 0.6,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ITU-R M.1677',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.primary,
                        letterSpacing: 1.4,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      context.tr('Bảng mã Morse', 'Morse code table'),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.tr('Chạm để nghe.', 'Tap to listen.'),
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
                            Row(
                              children: [
                                Icon(
                                  Icons.tune,
                                  color: theme.colorScheme.secondary,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  context.tr('Thử nhanh', 'Quick test'),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Spacer(),
                                SignalBars(
                                  active: _active != null,
                                  height: 18,
                                  bars: 5,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _active == null
                                      ? context.tr(
                                          'Chạm một ký tự',
                                          'Tap a character',
                                        )
                                      : context.tr(
                                          'Đang phát: $_active',
                                          'Playing: $_active',
                                        ),
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _SliderRow(
                              label: context.tr('Tốc độ', 'Speed'),
                              value: '${_wpm.round()} WPM',
                              child: Slider(
                                value: _wpm,
                                min: 5,
                                max: 30,
                                divisions: 25,
                                label: '${_wpm.round()} WPM',
                                onChanged: (value) =>
                                    setState(() => _wpm = value),
                              ),
                            ),
                            _SliderRow(
                              label: context.tr('Âm sắc', 'Tone'),
                              value: '${_tone.round()} Hz',
                              child: Slider(
                                value: _tone,
                                min: 400,
                                max: 1000,
                                divisions: 12,
                                label: '${_tone.round()} Hz',
                                onChanged: (value) =>
                                    setState(() => _tone = value),
                              ),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.errorContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.error_outline,
                                      color: theme.colorScheme.onErrorContainer,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _error!,
                                        style: TextStyle(
                                          color: theme
                                              .colorScheme
                                              .onErrorContainer,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _Section(
                      title: context.tr('Chữ cái', 'Letters'),
                      entries: [
                        for (final char in MorseAlphabet.itu.letters)
                          _Entry(char, MorseAlphabet.itu.codeFor(char)!),
                      ],
                      active: _active,
                      onTap: _play,
                    ),
                    _Section(
                      title: context.tr('Chữ số', 'Digits'),
                      entries: [
                        for (final char in MorseAlphabet.itu.digits)
                          _Entry(char, MorseAlphabet.itu.codeFor(char)!),
                      ],
                      active: _active,
                      onTap: _play,
                    ),
                    _Section(
                      title: context.tr('Dấu câu', 'Punctuation'),
                      entries: [
                        for (final char in MorseAlphabet.itu.punctuation)
                          _Entry(char, MorseAlphabet.itu.codeFor(char)!),
                      ],
                      active: _active,
                      onTap: _play,
                    ),
                    _Section(
                      title: 'Prosign',
                      entries: [
                        for (final entry in ituProsigns.entries)
                          _Entry(entry.key, entry.value),
                      ],
                      active: _active,
                      onTap: _play,
                    ),
                    const SizedBox(height: 8),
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

final class _Entry {
  const _Entry(this.label, this.pattern);

  final String label;
  final String pattern;
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.entries,
    required this.active,
    required this.onTap,
  });

  final String title;
  final List<_Entry> entries;
  final String? active;
  final Future<void> Function(String label, String pattern) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final entry in entries)
                _MorseKey(
                  entry: entry,
                  active: active == entry.label,
                  onTap: () => onTap(entry.label, entry.pattern),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MorseKey extends StatelessWidget {
  const _MorseKey({
    required this.entry,
    required this.active,
    required this.onTap,
  });

  final _Entry entry;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final highlight = active ? theme.colorScheme.primary : null;
    return Semantics(
      button: true,
      label: '${entry.label} ${entry.pattern}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('morseKey_${entry.label}'),
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            scale: active ? 1.05 : 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 78,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color:
                    highlight ??
                    theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.45,
                    ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color:
                      highlight ??
                      theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                children: [
                  Text(
                    entry.label,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: active
                          ? theme.colorScheme.onPrimary
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    entry.pattern.replaceAll('.', '·').replaceAll('-', '−'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      letterSpacing: 1,
                      color: active
                          ? theme.colorScheme.onPrimary
                          : theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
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
          width: 72,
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
