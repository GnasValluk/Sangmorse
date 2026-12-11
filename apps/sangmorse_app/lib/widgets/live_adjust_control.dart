import 'package:flutter/material.dart';

import '../data/progress_models.dart';
import '../l10n/app_language.dart';
import 'adaptive_slider.dart';

/// Speed or tone adjustment shown while a transmission is playing.
///
/// The learner can choose between the original slider and a compact
/// minus/value/plus control. Both send the same raw values to the player, so
/// changing the preference never changes how a live edit is rendered.
class LiveAdjustControl extends StatelessWidget {
  /// Creates a live adjustment control.
  const LiveAdjustControl({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.style,
    required this.unit,
    required this.displayScale,
    required this.valueFormatter,
    required this.onChanged,
    this.onChangeEnd,
    this.divisions,
    this.sliderKey,
    this.sliderValueKey,
    this.decreaseKey,
    this.increaseKey,
    this.valueKey,
    this.labelWidth = 88,
  });

  /// Short control label, for example `Tốc độ`.
  final String label;

  /// Current raw value.
  final double value;

  /// Lowest accepted raw value.
  final double min;

  /// Highest accepted raw value.
  final double max;

  /// Amount added or removed by one stepper tap.
  final double step;

  /// Which control layout to show.
  final LiveControlStyle style;

  /// Slider suffix, for example ` WPM` or ` Hz`.
  final String unit;

  /// Multiplier between the raw value and the slider display.
  final double displayScale;

  /// Formats the centred stepper value.
  final String Function(double value) valueFormatter;

  /// Called with a new raw value.
  final ValueChanged<double>? onChanged;

  /// Called once the change should be committed to the player.
  final ValueChanged<double>? onChangeEnd;

  /// Optional slider divisions.
  final int? divisions;

  /// Key for the inner slider, kept for widget tests.
  final Key? sliderKey;

  /// Key for the slider value button.
  final Key? sliderValueKey;

  /// Key for the minus button.
  final Key? decreaseKey;

  /// Key for the plus button.
  final Key? increaseKey;

  /// Key for the centred value.
  final Key? valueKey;

  /// Width reserved for the slider label on wide layouts.
  final double labelWidth;

  bool get _enabled => onChanged != null;

  void _nudge(double delta) {
    final change = onChanged;
    if (change == null) return;
    final next = (value + delta).clamp(min, max).toDouble();
    if (next == value) return;
    change(next);
    onChangeEnd?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    if (style == LiveControlStyle.slider) {
      return AdaptiveSlider(
        key: key,
        label: label,
        value: value,
        min: min,
        max: max,
        divisions: divisions,
        unit: unit,
        displayScale: displayScale,
        sliderKey: sliderKey,
        valueKey: sliderValueKey,
        labelWidth: labelWidth,
        onChanged: onChanged,
        onChangeEnd: onChangeEnd,
      );
    }

    final theme = Theme.of(context);
    final canDecrease = _enabled && value > min;
    final canIncrease = _enabled && value < max;
    return Row(
      children: [
        IconButton.filledTonal(
          key: decreaseKey,
          tooltip: context.tr('Giảm', 'Decrease'),
          onPressed: canDecrease ? () => _nudge(-step) : null,
          icon: const Icon(Icons.remove),
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                valueFormatter(value),
                key: valueKey,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        IconButton.filledTonal(
          key: increaseKey,
          tooltip: context.tr('Tăng', 'Increase'),
          onPressed: canIncrease ? () => _nudge(step) : null,
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}
