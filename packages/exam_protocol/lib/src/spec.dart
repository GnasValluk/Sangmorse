/// Exam settings shared by the LAN server and its clients.
library;

import 'package:morse_core/morse_core.dart';

/// Immutable description of one exam.
final class ExamSpec {
  /// Creates an exam specification.
  const ExamSpec({
    required this.title,
    this.groups = 10,
    this.groupSize = 5,
    this.wpm = 18,
    this.farnsworthWpm,
    this.durationMinutes = 15,
    this.frequencyHz = 650,
    this.numeralStyle = NumeralStyle.full,
  });

  /// Human-readable exam title.
  final String title;

  /// Number of groups in the message.
  final int groups;

  /// Characters per group.
  final int groupSize;

  /// Character speed in WPM.
  final double wpm;

  /// Effective Farnsworth speed, or `null` to disable extra gaps.
  final double? farnsworthWpm;

  /// Time limit in minutes.
  final int durationMinutes;

  /// Playback tone in Hz.
  final double frequencyHz;

  /// Digit style used when rendering the exam audio.
  final NumeralStyle numeralStyle;

  /// Alphabet used to encode the exam message.
  MorseAlphabet get alphabet => numeralStyle == NumeralStyle.abbreviated
      ? MorseAlphabet.abbreviatedNumerals
      : MorseAlphabet.itu;

  /// Message generator settings (seed is supplied separately).
  MessageConfig get messageConfig =>
      MessageConfig(groups: groups, groupSize: groupSize);

  /// Playback timing for the generated message.
  TimingConfig get timing =>
      TimingConfig(wpm: wpm, farnsworthWpm: farnsworthWpm);

  /// Serializes the spec for the wire.
  Map<String, Object?> toJson() => {
    'title': title,
    'groups': groups,
    'groupSize': groupSize,
    'wpm': wpm,
    'farnsworthWpm': farnsworthWpm,
    'durationMinutes': durationMinutes,
    'frequencyHz': frequencyHz,
    'numeralStyle': numeralStyle.name,
  };

  /// Parses and validates a spec received from a teacher client.
  factory ExamSpec.fromJson(Map<String, Object?> json) {
    final title = json['title'];
    if (title is! String || title.trim().isEmpty) {
      throw const FormatException('title must be a non-empty string');
    }
    final groups = _int(json['groups'], 'groups', fallback: 10);
    final groupSize = _int(json['groupSize'], 'groupSize', fallback: 5);
    final wpm = _double(json['wpm'], 'wpm', fallback: 18);
    final farnsworth = _optionalDouble(json['farnsworthWpm'], 'farnsworthWpm');
    final duration = _int(
      json['durationMinutes'],
      'durationMinutes',
      fallback: 15,
    );
    final frequency = _double(
      json['frequencyHz'],
      'frequencyHz',
      fallback: 650,
    );
    final numeralStyle = switch (json['numeralStyle']) {
      null => NumeralStyle.full,
      'full' => NumeralStyle.full,
      'abbreviated' => NumeralStyle.abbreviated,
      _ => throw const FormatException(
        'numeralStyle must be "full" or "abbreviated"',
      ),
    };

    if (groups < 1 || groups > 200) {
      throw const FormatException('groups must be in 1..200');
    }
    if (groupSize < 1 || groupSize > 20) {
      throw const FormatException('groupSize must be in 1..20');
    }
    if (wpm < 5 || wpm > 40) {
      throw const FormatException('wpm must be in 5..40');
    }
    if (farnsworth != null && (farnsworth < 5 || farnsworth > wpm)) {
      throw const FormatException('farnsworthWpm must be in 5..wpm');
    }
    if (duration < 1 || duration > 180) {
      throw const FormatException('durationMinutes must be in 1..180');
    }
    if (frequency < 300 || frequency > 1500) {
      throw const FormatException('frequencyHz must be in 300..1500');
    }

    return ExamSpec(
      title: title.trim(),
      groups: groups,
      groupSize: groupSize,
      wpm: wpm,
      farnsworthWpm: farnsworth,
      durationMinutes: duration,
      frequencyHz: frequency,
      numeralStyle: numeralStyle,
    );
  }

  /// A copy with selected fields replaced.
  ExamSpec copyWith({String? title, NumeralStyle? numeralStyle}) => ExamSpec(
    title: title ?? this.title,
    groups: groups,
    groupSize: groupSize,
    wpm: wpm,
    farnsworthWpm: farnsworthWpm,
    durationMinutes: durationMinutes,
    frequencyHz: frequencyHz,
    numeralStyle: numeralStyle ?? this.numeralStyle,
  );
}

int _int(Object? value, String name, {required int fallback}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is double && value == value.roundToDouble()) return value.toInt();
  throw FormatException('$name must be an integer');
}

double _double(Object? value, String name, {required double fallback}) {
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  throw FormatException('$name must be a number');
}

double? _optionalDouble(Object? value, String name) {
  if (value == null) return null;
  final parsed = _double(value, name, fallback: 0);
  return parsed <= 0 ? null : parsed;
}
