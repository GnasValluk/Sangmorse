/// Tone settings and PCM synthesis.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:morse_core/morse_core.dart';

import 'radio.dart';

/// Sine tone settings.
final class ToneConfig {
  /// Creates a tone configuration.
  const ToneConfig({
    this.frequencyHz = 650,
    this.sampleRate = 48000,
    this.amplitude = 0.8,
    this.rampMs = 5,
  }) : assert(frequencyHz > 0),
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
  int get rampSamples =>
      rampMs <= 0 ? 0 : math.max(1, (rampMs * sampleRate / 1000).round());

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
/// When the receiver simulation is active, the marked elements are normalized
/// back to [ToneConfig.amplitude] so noise, fading and AGC colour do not make
/// one transmission noticeably louder or quieter than the next.
SynthesizedAudio synthesizeMorse(
  ScheduleResult schedule, {
  ToneConfig config = const ToneConfig(),
  RadioConfig radio = const RadioConfig(),
}) {
  final totalSamples = _samplesForDuration(
    schedule.totalDuration,
    config.sampleRate,
  );
  final output = Float32List(totalSamples);
  final marks = <(int, int)>[];
  var offset = 0;

  for (final segment in schedule.segments) {
    final count = _samplesForDuration(segment.duration, config.sampleRate);
    if (segment.on) {
      _writeTone(output, offset, count, config);
      marks.add((offset, count));
    }
    offset += count;
  }

  final samples = radio.enabled
      ? _normalizeMarkPeak(
          applyRadio(output, sampleRate: config.sampleRate, config: radio),
          marks,
          config.amplitude,
        )
      : output;

  return SynthesizedAudio(
    samples: samples,
    sampleRate: config.sampleRate,
    tone: config,
  );
}

/// Scales the marked elements of [samples] to a consistent [targetPeak].
Float32List _normalizeMarkPeak(
  Float32List samples,
  List<(int, int)> marks,
  double targetPeak,
) {
  var peak = 0.0;
  for (final (offset, count) in marks) {
    final end = math.min(samples.length, offset + count);
    for (var i = offset; i < end; i++) {
      final value = samples[i].abs();
      if (value > peak) peak = value;
    }
  }
  if (peak <= 0) return samples;

  final gain = (targetPeak / peak).clamp(0.5, 1.8);
  if ((gain - 1).abs() < 0.005) return samples;

  final normalized = Float32List(samples.length);
  for (var i = 0; i < samples.length; i++) {
    normalized[i] = (samples[i] * gain).clamp(-1.0, 1.0);
  }
  return normalized;
}

/// Renders a continuous sine tone of [duration] for calibration and testing.
///
/// The tone is windowed with the same raised-cosine ramps as Morse marks, so it
/// starts and ends at zero and never produces a key click. Playback length is
/// limited by the caller; the app caps test tones at a few seconds.
SynthesizedAudio synthesizeTone(
  Duration duration, {
  ToneConfig config = const ToneConfig(),
}) {
  if (duration.isNegative) {
    throw ArgumentError.value(duration, 'duration', 'must not be negative');
  }
  final totalSamples = _samplesForDuration(duration, config.sampleRate);
  final output = Float32List(totalSamples);
  _writeTone(output, 0, totalSamples, config);

  return SynthesizedAudio(
    samples: output,
    sampleRate: config.sampleRate,
    tone: config,
  );
}

/// Writes [count] samples of the configured sine tone at [offset].
void _writeTone(Float32List output, int offset, int count, ToneConfig config) {
  if (count <= 0) return;
  final ramp = math.min(config.rampSamples, count ~/ 2);
  final angularStep = 2 * math.pi * config.frequencyHz / config.sampleRate;

  for (var i = 0; i < count; i++) {
    var envelope = config.amplitude;
    if (ramp > 0) {
      if (i < ramp) {
        envelope *= 0.5 * (1 - math.cos(math.pi * i / ramp));
      } else if (i >= count - ramp) {
        envelope *= 0.5 * (1 - math.cos(math.pi * (count - 1 - i) / ramp));
      }
    }
    output[offset + i] = envelope * math.sin(angularStep * i);
  }
}

int _samplesForDuration(Duration duration, int sampleRate) {
  return (duration.inMicroseconds * sampleRate / 1000000).round();
}
