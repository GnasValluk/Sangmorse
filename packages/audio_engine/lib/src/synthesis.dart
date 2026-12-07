/// Tone settings and PCM synthesis.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:morse_core/morse_core.dart';

/// Sine tone settings.
final class ToneConfig {
  /// Creates a tone configuration.
  const ToneConfig({
    this.frequencyHz = 650,
    this.sampleRate = 48000,
    this.amplitude = 0.8,
    this.rampMs = 5,
  })  : assert(frequencyHz > 0),
        assert(sampleRate > 0),
        assert(amplitude > 0 && amplitude <= 1),
        assert(rampMs >= 0);

  /// Tone frequency in Hz.
  final double frequencyHz;

  /// Sample rate in Hz.
  final int sampleRate;

  /// Peak amplitude in 0..1.
  final double amplitude;

  /// Raised-cosine attack/release in milliseconds.
  final double rampMs;

  /// Ramp length in samples (at least 1 when rampMs > 0).
  int get rampSamples => rampMs <= 0
      ? 0
      : math.max(1, (rampMs * sampleRate / 1000).round());

  @override
  String toString() =>
      'ToneConfig(frequencyHz: $frequencyHz, sampleRate: $sampleRate, '
      'amplitude: $amplitude, rampMs: $rampMs)';
}

/// Synthesized PCM plus metadata.
final class SynthesizedAudio {
  /// Creates a synthesized audio buffer.
  const SynthesizedAudio({
    required this.samples,
    required this.sampleRate,
    required this.tone,
  });

  /// Mono Float32 samples in -1..1.
  final Float32List samples;

  /// Sample rate in Hz.
  final int sampleRate;

  /// Tone settings used.
  final ToneConfig tone;

  /// Duration derived from the sample count.
  Duration get duration => sampleRate == 0
      ? Duration.zero
      : Duration(microseconds: (samples.length * 1000000 / sampleRate).round());

  /// Peak absolute sample value.
  double get peak {
    var value = 0.0;
    for (final sample in samples) {
      final abs = sample.abs();
      if (abs > value) value = abs;
    }
    return value;
  }

  /// Root-mean-square level.
  double get rms {
    if (samples.isEmpty) return 0;
    var sum = 0.0;
    for (final sample in samples) {
      sum += sample * sample;
    }
    return math.sqrt(sum / samples.length);
  }

  /// Number of samples that are not exactly zero.
  int get nonZeroSampleCount => samples.where((s) => s != 0).length;
}

/// Renders a scheduled Morse message to mono Float32 PCM.
///
/// Marks get a raised-cosine envelope to avoid key clicks; gaps are silence.
SynthesizedAudio synthesizeMorse(
  ScheduleResult schedule, {
  ToneConfig config = const ToneConfig(),
}) {
  final totalSamples = _samplesForDuration(
    schedule.totalDuration,
    config.sampleRate,
  );
  final output = Float32List(totalSamples);
  final ramp = config.rampSamples;
  final angularStep = 2 * math.pi * config.frequencyHz / config.sampleRate;
  var offset = 0;

  for (final segment in schedule.segments) {
    final count = _samplesForDuration(segment.duration, config.sampleRate);
    if (segment.on) {
      final localRamp = math.min(ramp, count ~/ 2);
      for (var i = 0; i < count; i++) {
        var envelope = config.amplitude;
        if (localRamp > 0) {
          if (i < localRamp) {
            envelope *= 0.5 * (1 - math.cos(math.pi * i / localRamp));
          } else if (i >= count - localRamp) {
            envelope *= 0.5 * (1 - math.cos(math.pi * (count - 1 - i) / localRamp));
          }
        }
        output[offset + i] = envelope * math.sin(angularStep * i);
      }
    }
    offset += count;
  }

  return SynthesizedAudio(
    samples: output,
    sampleRate: config.sampleRate,
    tone: config,
  );
}

int _samplesForDuration(Duration duration, int sampleRate) {
  return (duration.inMicroseconds * sampleRate / 1000000).round();
}
