/// Shortwave receiver simulation: band limiting, QRN, QSB and AGC colour.
library;

import 'dart:math' as math;
import 'dart:typed_data';

/// Character of a simulated shortwave receiver.
///
/// Every value except [seed] is in `0..1` unless stated. The defaults describe
/// a listenable, lightly noisy receiver: enough character to feel like a radio
/// without making copy harder than the operator's real signal.
final class RadioConfig {
  /// Creates a receiver configuration.
  const RadioConfig({
    this.enabled = false,
    this.noise = 0.35,
    this.fading = 0.28,
    this.crackle = 0.22,
    this.bandwidthHz = 2600,
    this.drive = 0.18,
    this.hum = 0.015,
    this.seed = 20260408,
  }) : assert(noise >= 0 && noise <= 1),
       assert(fading >= 0 && fading <= 1),
       assert(crackle >= 0 && crackle <= 1),
       assert(bandwidthHz >= 800 && bandwidthHz <= 6000),
       assert(drive >= 0 && drive <= 1),
       assert(hum >= 0 && hum <= 0.2);

  /// Whether the receiver chain is active.
  final bool enabled;

  /// Amount of band-limited background static (QRN).
  final double noise;

  /// Depth of slow signal fading plus a little flutter (QSB).
  final double fading;

  /// Rate and loudness of atmospheric crackles.
  final double crackle;

  /// Receiver IF bandwidth in Hz. Narrow settings thin out the tone.
  final double bandwidthHz;

  /// Valve/receiver saturation. Higher values add harmonics and compression.
  final double drive;

  /// Mains hum level.
  final double hum;

  /// Deterministic random seed, so a rendered message is reproducible.
  final int seed;

  /// A completely clean, studio-like signal.
  static const RadioConfig clean = RadioConfig();

  /// Returns a copy with the given changes.
  RadioConfig copyWith({
    bool? enabled,
    double? noise,
    double? fading,
    double? crackle,
    double? bandwidthHz,
    double? drive,
    double? hum,
    int? seed,
  }) {
    return RadioConfig(
      enabled: enabled ?? this.enabled,
      noise: noise ?? this.noise,
      fading: fading ?? this.fading,
      crackle: crackle ?? this.crackle,
      bandwidthHz: bandwidthHz ?? this.bandwidthHz,
      drive: drive ?? this.drive,
      hum: hum ?? this.hum,
      seed: seed ?? this.seed,
    );
  }

  @override
  String toString() =>
      'RadioConfig(enabled: $enabled, noise: $noise, fading: $fading, '
      'crackle: $crackle, bandwidthHz: $bandwidthHz, drive: $drive)';
}

/// Applies a shortwave receiver chain to mono Float32 [samples].
///
/// The chain is intentionally simple but physical enough to read as radio:
/// a 220 Hz high-pass and [RadioConfig.bandwidthHz] low-pass keep the signal
/// inside the receiver's passband, slow QSB fading and mains hum sit on top,
/// band-limited static fills the gaps, atmospheric crackles punctuate the
/// background, and a soft saturator models the receiver's audio stage.
Float32List applyRadio(
  Float32List samples, {
  required int sampleRate,
  required RadioConfig config,
}) {
  if (!config.enabled || samples.isEmpty || sampleRate <= 0) {
    return samples;
  }

  final random = math.Random(config.seed);
  final output = Float32List(samples.length);

  final highPass = _Biquad.highPass(220, sampleRate);
  final lowPass = _Biquad.lowPass(
    config.bandwidthHz.clamp(800, math.min(6000, sampleRate / 2.2)).toDouble(),
    sampleRate,
  );
  final staticColour = _Biquad.lowPass(
    math.min(3400, sampleRate / 2.5).toDouble(),
    sampleRate,
  );

  final noiseAmp = 0.105 * config.noise;
  final fadeDepth = 0.86 * config.fading;
  final humAmp = 0.02 * config.hum;
  final crackleRate =
      (1.5 + 16 * config.crackle) * (0.55 + 0.45 * config.noise);
  final crackleDecay = math.exp(-1 / (0.018 * sampleRate));
  final lfoPhase = random.nextDouble() * math.pi * 2;
  final flutterPhase = random.nextDouble() * math.pi * 2;
  final lfoHz = 0.045 + random.nextDouble() * 0.075;
  final driveGain = 1 + config.drive * 7;
  final driveNorm = _tanh(driveGain * 0.7);

  var crackle = 0.0;
  var nextCrackle = _nextCrackleSample(random, crackleRate, sampleRate);
  final twoPi = math.pi * 2;

  for (var i = 0; i < samples.length; i++) {
    final t = i / sampleRate;

    if (i >= nextCrackle) {
      final polarity = random.nextBool() ? 1.0 : -1.0;
      crackle +=
          polarity *
          (0.08 + random.nextDouble() * 0.32) *
          (0.35 + 0.65 * config.noise);
      nextCrackle = i + _nextCrackleSample(random, crackleRate, sampleRate);
    }
    crackle *= crackleDecay;

    var signal = lowPass.process(highPass.process(samples[i]));

    // Slow selective fading with a small amount of flutter. The average gain
    // stays close to one so a noisy preset never becomes inaudible.
    final slow = 0.5 + 0.5 * math.sin(twoPi * lfoHz * t + lfoPhase);
    final flutter =
        0.5 + 0.5 * math.sin(twoPi * 4.7 * t + flutterPhase + lfoPhase);
    final fadeGain = 1 - fadeDepth * (0.72 * (1 - slow) + 0.16 * (1 - flutter));
    signal *= fadeGain;

    final white = (random.nextDouble() * 2 - 1) * noiseAmp;
    final static = staticColour.process(white);
    final hum =
        humAmp * (math.sin(twoPi * 50 * t) + 0.55 * math.sin(twoPi * 100 * t));

    var mixed = signal + static + hum + crackle * 0.55;
    // Soft saturation keeps the level controlled and adds receiver colour.
    mixed = _tanh(driveGain * mixed) / driveNorm * 0.7;
    output[i] = mixed.clamp(-1.0, 1.0);
  }

  return output;
}

double _tanh(double value) {
  if (value > 20) return 1;
  if (value < -20) return -1;
  final exp = math.exp(2 * value);
  return (exp - 1) / (exp + 1);
}

int _nextCrackleSample(math.Random random, double rate, int sampleRate) {
  final mean = sampleRate / math.max(rate, 0.25);
  // Exponential gaps cluster like real atmospheric noise instead of a metronome.
  final gap = -math.log(1 - random.nextDouble() + 1e-9) * mean;
  return math.max(1, gap.round());
}

/// Transposed direct-form II biquad with RBJ cookbook coefficients.
final class _Biquad {
  _Biquad._(this._b0, this._b1, this._b2, this._a1, this._a2);

  factory _Biquad.lowPass(double frequencyHz, int sampleRate) {
    final (b0, b1, b2, a1, a2) = _design(
      frequencyHz,
      sampleRate,
      lowPass: true,
    );
    return _Biquad._(b0, b1, b2, a1, a2);
  }

  factory _Biquad.highPass(double frequencyHz, int sampleRate) {
    final (b0, b1, b2, a1, a2) = _design(
      frequencyHz,
      sampleRate,
      lowPass: false,
    );
    return _Biquad._(b0, b1, b2, a1, a2);
  }

  final double _b0;
  final double _b1;
  final double _b2;
  final double _a1;
  final double _a2;

  double _z1 = 0;
  double _z2 = 0;

  double process(double input) {
    final output = _b0 * input + _z1;
    _z1 = _b1 * input - _a1 * output + _z2;
    _z2 = _b2 * input - _a2 * output;
    return output;
  }
}

(double, double, double, double, double) _design(
  double frequencyHz,
  int sampleRate, {
  required bool lowPass,
}) {
  final w0 = 2 * math.pi * frequencyHz / sampleRate;
  final cosW0 = math.cos(w0);
  final alpha = math.sin(w0) / (2 * 0.7071067811865476);
  final a0 = 1 + alpha;
  final b0 = lowPass ? (1 - cosW0) / 2 : (1 + cosW0) / 2;
  final b1 = lowPass ? 1 - cosW0 : -(1 + cosW0);
  final b2 = b0;
  final a1 = -2 * cosW0;
  final a2 = 1 - alpha;
  return (b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0);
}
