import 'package:flutter/material.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import '../data/speed_profile.dart';
import '../l10n/app_language.dart';

/// Localized name of a calibration content family.
String speedContentLabel(BuildContext context, SpeedContentType type) {
  return switch (type) {
    SpeedContentType.letters => context.tr('chữ cái', 'letters'),
    SpeedContentType.fullDigits => context.tr('số đầy đủ', 'full digits'),
    SpeedContentType.abbreviatedDigits => context.tr(
      'số tắt',
      'abbreviated digits',
    ),
    SpeedContentType.mixed => context.tr('chữ và số', 'mixed text'),
    SpeedContentType.punctuation => context.tr('dấu câu', 'punctuation'),
    SpeedContentType.custom => context.tr(
      'ký hiệu tùy chỉnh',
      'custom symbols',
    ),
  };
}

/// Explains how the shown speed was calibrated for the current content.
///
/// The learner sees both the real characters-per-minute rate and the keying
/// WPM equivalent, so a calibrated speed never looks like a broken setting.
class SpeedCalibrationNote extends StatelessWidget {
  /// Creates a calibration note.
  const SpeedCalibrationNote({
    super.key,
    required this.wpm,
    required this.calibration,
    required this.unit,
    required this.contentType,
    this.slowSignalsActive = false,
    this.farnsworthWpm,
  });

  /// Character (keying) speed in WPM.
  final double wpm;

  /// Calibration for the current content.
  final SpeedCalibration calibration;

  /// Unit currently shown to the learner.
  final SpeedUnit unit;

  /// Content family used for calibration.
  final SpeedContentType contentType;

  /// Whether stretched framing/slow signals are included.
  final bool slowSignalsActive;

  /// Effective Farnsworth pace when spacing is active, otherwise `null`.
  final double? farnsworthWpm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final english = context.isEnglish;
    final label = speedContentLabel(context, contentType);
    final cpm = formatSpeed(
      wpm,
      unit: SpeedUnit.charactersPerMinute,
      english: english,
      cpmPerWpm: calibration.cpmPerWpm,
    );
    final wpmText = formatSpeed(
      wpm,
      unit: SpeedUnit.wordsPerMinute,
      english: english,
    );
    final slowSuffix = slowSignalsActive
        ? context.tr(' · đã tính tín hiệu làm chậm', ' · incl. slowed signals')
        : '';
    final farnsworth = farnsworthWpm;
    final farnsworthActive = farnsworth != null && farnsworth < wpm;
    String? farnsworthSentence;
    if (farnsworthActive) {
      final effective = calibrationForFarnsworth(
        calibration,
        wpm: wpm,
        farnsworthWpm: farnsworth,
      );
      final actualCpm = wpm * effective.cpmPerWpm;
      final actualCpmText = formatSpeed(
        actualCpm / 5,
        unit: SpeedUnit.charactersPerMinute,
        english: english,
      );
      final actualWpmText = formatSpeed(
        actualCpm / 5,
        unit: SpeedUnit.wordsPerMinute,
        english: english,
      );
      farnsworthSentence = context.tr(
        ' Với Farnsworth, tốc độ nghe thực tế là $actualCpmText '
            '(≈ $actualWpmText).',
        ' With Farnsworth, the actual listening rate is $actualCpmText '
            '(≈ $actualWpmText).',
      );
    }
    final text = farnsworthActive
        ? unit == SpeedUnit.charactersPerMinute
              ? context.tr(
                  'Tốc độ hiệu chỉnh theo $label: $cpm khi không giãn cách '
                      '(≈ $wpmText ký hiệu$slowSuffix).$farnsworthSentence',
                  'Calibrated for $label: $cpm without spacing '
                      '(≈ $wpmText keying speed$slowSuffix).'
                      '$farnsworthSentence',
                )
              : context.tr(
                  '$wpmText ký hiệu tương đương $cpm thực tế cho $label khi '
                      'không giãn cách$slowSuffix.$farnsworthSentence',
                  '$wpmText keying ≈ $cpm actual for $label without spacing'
                      '$slowSuffix.$farnsworthSentence',
                )
        : unit == SpeedUnit.charactersPerMinute
        ? context.tr(
            'Tốc độ đã hiệu chỉnh theo $label: $cpm là tốc độ thực tế '
                '(tương đương $wpmText ký hiệu$slowSuffix).',
            'Speed is calibrated for $label: $cpm is the actual rate '
                '(≈ $wpmText keying speed$slowSuffix).',
          )
        : context.tr(
            '$wpmText tương đương $cpm thực tế với $label$slowSuffix.',
            '$wpmText ≈ $cpm actual for $label$slowSuffix.',
          );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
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
