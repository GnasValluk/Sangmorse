/// Speed-ramp exercise scheduler.
library;

/// Configuration for a speed ramp (e.g. 45 -> 75 CPM over 50 groups).
final class SpeedRampConfig {
  /// Creates a speed ramp configuration.
  SpeedRampConfig({
    required this.startWpm,
    required this.endWpm,
    required this.groups,
    this.stepWpm,
  }) {
    if (startWpm <= 0) {
      throw ArgumentError.value(startWpm, 'startWpm', 'must be > 0');
    }
    if (endWpm < startWpm) {
      throw ArgumentError.value(endWpm, 'endWpm', 'must be >= startWpm');
    }
    if (groups <= 0) {
      throw ArgumentError.value(groups, 'groups', 'must be > 0');
    }
    if (stepWpm != null && stepWpm! <= 0) {
      throw ArgumentError.value(stepWpm, 'stepWpm', 'must be > 0');
    }
  }

  /// Starting speed in WPM.
  final double startWpm;

  /// Final speed in WPM.
  final double endWpm;

  /// Number of groups in the ramp.
  final int groups;

  /// Optional fixed increment; when null the ramp is linear.
  final double? stepWpm;

  /// Builds the WPM value for every group.
  List<double> build() {
    if (groups == 1) return [endWpm];

    if (stepWpm == null) {
      final span = endWpm - startWpm;
      return List<double>.generate(
        groups,
        (i) => startWpm + span * i / (groups - 1),
        growable: false,
      );
    }

    final values = <double>[];
    var current = startWpm;
    for (var i = 0; i < groups; i++) {
      values.add(current.clamp(startWpm, endWpm).toDouble());
      current += stepWpm!;
    }
    values[values.length - 1] = endWpm;
    return List.unmodifiable(values);
  }
}
