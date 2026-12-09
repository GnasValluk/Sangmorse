import 'dart:async';

import 'package:flutter/material.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/morse_player.dart';
import '../data/custom_symbols.dart';
import '../data/progress_controller.dart';
import '../data/progress_models.dart';
import '../l10n/app_language.dart';
import '../widgets/custom_symbol_dialog.dart';

/// Reference table for every ITU character and prosign; tap to listen.
///
/// When a [progress] controller is supplied the table also doubles as the
/// custom-signal editor: long-press a key, or switch on edit mode, to override
/// the standard dot-dash pattern. Overridden keys get an amber border.
class MorseTableScreen extends StatefulWidget {
  /// Creates the table screen.
  const MorseTableScreen({super.key, required this.player, this.progress});

  /// Shared audio player.
  final MorsePlayer player;

  /// Optional local profile; enables custom-signal editing.
  final ProgressController? progress;

  @override
  State<MorseTableScreen> createState() => _MorseTableScreenState();
}

class _MorseTableScreenState extends State<MorseTableScreen> {
  double _wpm = 18;
  double _tone = 650;
  String? _active;
  String? _error;
  Timer? _timer;
  bool _editing = false;
  NumeralStyle _numeralStyle = NumeralStyle.full;
  Map<String, String> _customSymbols = const {};

  @override
  void initState() {
    super.initState();
    final progress = widget.progress;
    if (progress != null) {
      _applySettings(progress.data.settings);
      progress.addListener(_onProgressChanged);
    }
  }

  void _applySettings(LearnerSettings settings) {
    _numeralStyle = settings.numeralStyle;
    _customSymbols = settings.customSymbols;
  }

  void _onProgressChanged() {
    final progress = widget.progress;
    if (progress == null || !progress.isLoaded) return;
    setState(() => _applySettings(progress.data.settings));
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.progress?.removeListener(_onProgressChanged);
    super.dispose();
  }

  MorseAlphabet get _alphabet =>
      alphabetFor(_numeralStyle, customSymbols: _customSymbols);

  MorseAlphabet get _baseAlphabet => baseAlphabetFor(_numeralStyle);

  List<_Entry> _entriesFor(Iterable<String> characters) {
    return [
      for (final char in characters)
        if (_alphabet.codeFor(char) case final pattern?) _Entry(char, pattern),
    ];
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

  void _handleEntry(_Entry entry) {
    // Only single-character symbols can be overridden; prosigns are fixed.
    if (_editing && widget.progress != null && entry.label.length == 1) {
      unawaited(_editSymbol(entry.label));
      return;
    }
    unawaited(_play(entry.label, entry.pattern));
  }

  void _handleLongPress(_Entry entry) {
    if (widget.progress == null || entry.label.length != 1) return;
    unawaited(_editSymbol(entry.label));
  }

  Future<void> _editSymbol(String? label) async {
    final progress = widget.progress;
    if (progress == null) return;
    final settings = progress.data.settings;
    final saved = await showDialog<CustomSymbolResult>(
      context: context,
      builder: (_) => CustomSymbolDialog(
        symbol: label,
        pattern: label == null ? null : settings.customSymbols[label],
        numeralStyle: settings.numeralStyle,
        customSymbols: settings.customSymbols,
      ),
    );
    if (saved == null || !mounted) return;

    final next = <String, String>{...settings.customSymbols};
    if (label != null && saved.symbol != label) next.remove(label);
    final standard = baseAlphabetFor(
      settings.numeralStyle,
    ).codeFor(saved.symbol);
    if (standard != null && standard == saved.pattern) {
      // Keeping the ITU signal is the same as having no override at all.
      next.remove(saved.symbol);
    } else {
      next[saved.symbol] = saved.pattern;
    }
    await progress.updateSettings(
      settings.copyWith(customSymbols: Map.unmodifiable(next)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved.symbol != label && label != null
              ? context.tr(
                  'Đã đổi $label thành ${saved.symbol}.',
                  'Renamed $label to ${saved.symbol}.',
                )
              : context.tr(
                  'Đã cập nhật tín hiệu ${saved.symbol}.',
                  'Updated the ${saved.symbol} signal.',
                ),
        ),
      ),
    );
  }

  Future<void> _clearCustomSymbols() async {
    final progress = widget.progress;
    if (progress == null || _customSymbols.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('Về bảng chuẩn?', 'Reset to standard?')),
        content: Text(
          context.tr(
            'Mọi tín hiệu riêng sẽ trở về bảng ITU chuẩn.',
            'Every custom signal will return to the standard ITU table.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.tr('Hủy', 'Cancel')),
          ),
          FilledButton(
            key: const Key('morseTableResetCustomConfirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.tr('Đặt lại', 'Reset')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await progress.updateSettings(
      progress.data.settings.copyWith(customSymbols: const {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = _baseAlphabet;
    final customOnly =
        _customSymbols.keys
            .where((symbol) => base.codeFor(symbol) == null)
            .toList()
          ..sort();
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Bảng mã Morse', 'Morse code table')),
        actions: [
          const ThemeToggleButton(),
          if (widget.progress != null)
            IconButton(
              key: const Key('morseTableEditToggle'),
              tooltip: _editing
                  ? context.tr('Xong chỉnh sửa', 'Finish editing')
                  : context.tr('Sửa tín hiệu', 'Edit signals'),
              onPressed: () => setState(() => _editing = !_editing),
              icon: Icon(_editing ? Icons.check : Icons.edit_outlined),
            ),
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
                      _editing
                          ? context.tr(
                              'Chạm một ký hiệu để đổi tín hiệu. Viền vàng là '
                                  'tín hiệu riêng của bạn.',
                              'Tap a key to change its signal. An amber border '
                                  'marks your own signal.',
                            )
                          : context.tr(
                              'Chạm để nghe · giữ để sửa tín hiệu.',
                              'Tap to listen · long-press to edit a signal.',
                            ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (widget.progress != null) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Chip(
                            key: const Key('morseTableCustomCount'),
                            avatar: Icon(
                              _customSymbols.isEmpty
                                  ? Icons.verified_outlined
                                  : Icons.edit_note,
                              size: 18,
                            ),
                            label: Text(
                              _customSymbols.isEmpty
                                  ? context.tr(
                                      'Đang dùng bảng chuẩn',
                                      'Standard table',
                                    )
                                  : context.tr(
                                      '${_customSymbols.length} tín hiệu riêng',
                                      '${_customSymbols.length} custom signals',
                                    ),
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const Key('morseTableAddCustom'),
                            onPressed: () => unawaited(_editSymbol(null)),
                            icon: const Icon(Icons.add, size: 18),
                            label: Text(
                              context.tr('Thêm tín hiệu', 'Add signal'),
                            ),
                          ),
                          if (_customSymbols.isNotEmpty)
                            TextButton.icon(
                              key: const Key('morseTableResetCustom'),
                              onPressed: _clearCustomSymbols,
                              icon: const Icon(Icons.restart_alt, size: 18),
                              label: Text(
                                context.tr(
                                  'Về bảng chuẩn',
                                  'Reset to standard',
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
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
                                max: 1500,
                                divisions: 22,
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
                      entries: _entriesFor(base.letters),
                      active: _active,
                      customLabels: _customSymbols.keys.toSet(),
                      onTap: _handleEntry,
                      onLongPress: _handleLongPress,
                    ),
                    _Section(
                      title: context.tr('Chữ số', 'Digits'),
                      entries: _entriesFor(base.digits),
                      active: _active,
                      customLabels: _customSymbols.keys.toSet(),
                      onTap: _handleEntry,
                      onLongPress: _handleLongPress,
                    ),
                    _Section(
                      title: context.tr('Dấu câu', 'Punctuation'),
                      entries: _entriesFor(base.punctuation),
                      active: _active,
                      customLabels: _customSymbols.keys.toSet(),
                      onTap: _handleEntry,
                      onLongPress: _handleLongPress,
                    ),
                    _Section(
                      title: 'Prosign',
                      entries: [
                        for (final entry in ituProsigns.entries)
                          _Entry(entry.key, entry.value),
                      ],
                      active: _active,
                      customLabels: const {},
                      onTap: _handleEntry,
                      onLongPress: _handleLongPress,
                    ),
                    if (customOnly.isNotEmpty)
                      _Section(
                        title: context.tr('Tín hiệu riêng', 'Custom signals'),
                        entries: _entriesFor(customOnly),
                        active: _active,
                        customLabels: _customSymbols.keys.toSet(),
                        onTap: _handleEntry,
                        onLongPress: _handleLongPress,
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
    required this.customLabels,
    required this.onTap,
    required this.onLongPress,
  });

  final String title;
  final List<_Entry> entries;
  final String? active;
  final Set<String> customLabels;
  final ValueChanged<_Entry> onTap;
  final ValueChanged<_Entry> onLongPress;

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
                  custom: customLabels.contains(entry.label),
                  onTap: () => onTap(entry),
                  onLongPress: () => onLongPress(entry),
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
    required this.custom,
    required this.onTap,
    required this.onLongPress,
  });

  final _Entry entry;
  final bool active;
  final bool custom;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final highlight = active ? theme.colorScheme.primary : null;
    final customColor = theme.brightness == Brightness.dark
        ? AppColors.amberBright
        : AppColors.amber;
    return Semantics(
      button: true,
      label: '${entry.label} ${entry.pattern}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('morseKey_${entry.label}'),
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          onLongPress: onLongPress,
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
                      (custom
                          ? customColor
                          : theme.colorScheme.outlineVariant.withValues(
                              alpha: 0.4,
                            )),
                  width: custom && !active ? 1.8 : 1,
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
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
                      if (custom) ...[
                        const SizedBox(width: 3),
                        Icon(
                          Icons.edit,
                          size: 11,
                          color: active
                              ? theme.colorScheme.onPrimary
                              : customColor,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    entry.pattern.replaceAll('.', '·').replaceAll('-', '−'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      letterSpacing: 1,
                      color: active
                          ? theme.colorScheme.onPrimary
                          : (custom ? customColor : theme.colorScheme.primary),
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
