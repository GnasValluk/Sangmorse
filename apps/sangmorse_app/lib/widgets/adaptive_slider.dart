import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_language.dart';

/// A labelled slider that stays comfortable to use on narrow phones.
///
/// On wide layouts the label, track and value sit on one row. On narrow
/// layouts the label and the editable value move above a full-width track, so
/// the slider is not squeezed between fixed-width labels.
///
/// Tapping the value opens a small number field, which is much easier than
/// dragging a short slider with a finger. The slider itself is always kept.
class AdaptiveSlider extends StatelessWidget {
  /// Creates an adaptive slider.
  const AdaptiveSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.onChangeEnd,
    this.divisions,
    this.unit = '',
    this.decimals = 0,
    this.displayScale = 1,
    this.valueText,
    this.sliderKey,
    this.valueKey,
    this.valueWidth = 94,
    this.labelWidth = 88,
  });

  /// Short control label, for example "Speed".
  final String label;

  /// Current raw value in [min]..[max].
  final double value;

  /// Lowest accepted value.
  final double min;

  /// Highest accepted value.
  final double max;

  /// Called with a new raw value. When `null` the control is disabled.
  final ValueChanged<double>? onChanged;

  /// Called once when the learner releases the slider.
  final ValueChanged<double>? onChangeEnd;

  /// Optional slider divisions, matching [Slider.divisions].
  final int? divisions;

  /// Suffix appended to the displayed number, for example `' WPM'` or `'%'`.
  final String unit;

  /// Decimal places used when displaying and editing the value.
  final int decimals;

  /// Multiplier between the raw value and the number shown to the learner.
  ///
  /// Use `100` for sliders stored as `0`..`1` but displayed as percentages.
  final double displayScale;

  /// Overrides the displayed value, for example `'2.6k'`.
  ///
  /// The number field still edits the raw value in [min]..[max].
  final String? valueText;

  /// Optional key for the inner [Slider], kept for existing widget tests.
  final Key? sliderKey;

  /// Optional key for the tappable value button.
  final Key? valueKey;

  /// Width reserved for the value button on wide layouts.
  final double valueWidth;

  /// Width reserved for the label on wide layouts.
  final double labelWidth;

  bool get _enabled => onChanged != null;

  String _formatDisplay(double raw) {
    final scaled = raw * displayScale;
    final text = decimals == 0
        ? scaled.round().toString()
        : scaled.toStringAsFixed(decimals);
    return '$text$unit';
  }

  String _editableText() {
    final scaled = value * displayScale;
    if (decimals == 0) return scaled.round().toString();
    return scaled.toStringAsFixed(decimals);
  }

  double? _parse(String input) {
    final normalized = input.trim().replaceAll(',', '.');
    final parsed = double.tryParse(normalized);
    if (parsed == null || !parsed.isFinite) return null;
    final raw = parsed / displayScale;
    return raw.clamp(min, max).toDouble();
  }

  Future<void> _promptForValue(BuildContext context) async {
    final change = onChanged;
    if (change == null) return;
    final result = await showDialog<double>(
      context: context,
      builder: (_) => _ValueInputDialog(
        label: label,
        initialValue: _editableText(),
        helperText: '${_formatDisplay(min)} – ${_formatDisplay(max)}',
        allowDecimal: decimals > 0,
        parse: _parse,
      ),
    );
    if (result != null) {
      change(result);
      onChangeEnd?.call(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final display = valueText ?? _formatDisplay(value);
    final slider = Slider(
      key: sliderKey,
      value: value.clamp(min, max).toDouble(),
      min: min,
      max: max,
      divisions: divisions,
      label: display,
      onChanged: onChanged,
      onChangeEnd: onChangeEnd,
    );
    final valueButton = _ValueButton(
      key: valueKey,
      text: display,
      enabled: _enabled,
      onTap: () => _promptForValue(context),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 460;
        final labelStyle = theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        );
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text(label, style: labelStyle)),
                  const SizedBox(width: 8),
                  valueButton,
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 10,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 20,
                  ),
                ),
                child: slider,
              ),
            ],
          );
        }
        return Row(
          children: [
            SizedBox(
              width: labelWidth,
              child: Text(label, style: labelStyle),
            ),
            Expanded(child: slider),
            SizedBox(
              width: valueWidth,
              child: Align(
                alignment: Alignment.centerRight,
                child: valueButton,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ValueInputDialog extends StatefulWidget {
  const _ValueInputDialog({
    required this.label,
    required this.initialValue,
    required this.helperText,
    required this.allowDecimal,
    required this.parse,
  });

  final String label;
  final String initialValue;
  final String helperText;
  final bool allowDecimal;
  final double? Function(String input) parse;

  @override
  State<_ValueInputDialog> createState() => _ValueInputDialogState();
}

class _ValueInputDialogState extends State<_ValueInputDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = widget.parse(_controller.text);
    if (parsed != null) Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.label),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.numberWithOptions(
          decimal: widget.allowDecimal,
        ),
        inputFormatters: [
          FilteringTextInputFormatter.allow(
            RegExp(widget.allowDecimal ? r'[0-9.,]' : r'[0-9]'),
          ),
        ],
        decoration: InputDecoration(
          labelText: context.tr('Giá trị', 'Value'),
          helperText: widget.helperText,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Hủy', 'Cancel')),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(context.tr('Áp dụng', 'Apply')),
        ),
      ],
    );
  }
}

class _ValueButton extends StatelessWidget {
  const _ValueButton({
    super.key,
    required this.text,
    required this.enabled,
    required this.onTap,
  });

  final String text;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = enabled
        ? theme.colorScheme.onSurface
        : theme.colorScheme.onSurface.withValues(alpha: 0.45);
    return Tooltip(
      message: context.tr('Nhập giá trị', 'Enter a value'),
      child: Material(
        color: enabled
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.7)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    text,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 3),
                Icon(Icons.edit_outlined, size: 13, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
