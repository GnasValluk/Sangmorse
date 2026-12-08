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
/// This is not a single low-pass over white noise. The chain models the parts
/// an operator actually hears:
///
/// * a 2-pole IF filter that narrows the CW passband;
/// * band-limited atmospheric hiss with a resonant peak around the CW pitch;
/// * low-frequency receiver rumble and mains hum;
/// * slow QSB fading with flutter and a short multipath comb;
/// * clustered static crashes, each with a resonant tail;
/// * an AGC detector that pumps briefly on the first element of a signal.
///
/// The result is deterministic for a given [RadioConfig.seed].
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
  final nyquist = sampleRate / 2;

  final inputHighPass = _Biquad.highPass(200, sampleRate);
  final toneLowPassA = _Biquad.lowPass(
    config.bandwidthHz.clamp(800, math.min(6000, nyquist * 0.9)).toDouble(),
    sampleRate,
  );
  final toneLowPassB = _Biquad.lowPass(
    config.bandwidthHz.clamp(800, math.min(6000, nyquist * 0.9)).toDouble(),
    sampleRate,
  );

  final staticHighPass = _Biquad.highPass(240, sampleRate);
  final staticLowPass = _Biquad.lowPass(
    math.min(3300, nyquist * 0.9).toDouble(),
    sampleRate,
  );
  final staticPeak = _Biquad.bandPass(1500, sampleRate, q: 1.1);

  final rumbleLowPass = _Biquad.lowPass(160, sampleRate);
  final rumbleHighPass = _Biquad.highPass(45, sampleRate);

  // A short delay line gives selective fading a hollow, multipath colour
  // instead of a pure volume change.
  final delayLength = math.max(1, (sampleRate * 0.0016).round());
  final delayLine = Float32List(delayLength);
  var delayIndex = 0;

  final noiseAmp = 0.095 * config.noise;
  final rumbleAmp = 0.05 * config.noise;
  final fadeDepth = 0.68 * config.fading;
  final humAmp = 0.045 * config.hum;
  final crackleRate = (1.2 + 14 * config.crackle) * (0.5 + 0.5 * config.noise);

  final lfoHz = 0.04 + random.nextDouble() * 0.09;
  final flutterHz = 2.4 + random.nextDouble() * 3.8;
  final lfoPhase = random.nextDouble() * math.pi * 2;
  final flutterPhase = random.nextDouble() * math.pi * 2;

  final attackCoef = 1 - math.exp(-1 / (sampleRate * 0.006));
  final releaseCoef = 1 - math.exp(-1 / (sampleRate * 0.35));
  var agcEnvelope = 0.0;
  var agcGain = 1.0;

  final driveGain = 1 + config.drive * 6;
  final driveNorm = _tanh(driveGain * 0.7);

  var crackleEnvelope = 0.0;
  var crackleDecay = math.exp(-1 / (sampleRate * 0.012));
  var cracklePhase = 0.0;
  var crackleFrequency = 1400.0;
  var nextCrackle = _nextCrackleSample(random, crackleRate, sampleRate);

  final twoPi = math.pi * 2;

  for (var i = 0; i < samples.length; i++) {
    final t = i / sampleRate;

    var signal = toneLowPassB.process(
      toneLowPassA.process(inputHighPass.process(samples[i])),
    );

    // Slow selective fading plus a faster flutter component.
    final slow = 0.5 + 0.5 * math.sin(twoPi * lfoHz * t + lfoPhase);
    final flutter = 0.5 + 0.5 * math.sin(twoPi * flutterHz * t + flutterPhase);
    final fadeGain = 1 - fadeDepth * (0.70 * (1 - slow) + 0.18 * (1 - flutter));

    // Multipath: mix in a delayed copy as the signal fades.
    final delayed = delayLine[delayIndex];
    delayLine[delayIndex] = signal;
    delayIndex++;
    if (delayIndex >= delayLength) delayIndex = 0;
    final combAmount = 0.22 * config.fading * (0.35 + 0.65 * slow);
    signal = signal * (1 - combAmount) + delayed * combAmount;
    signal *= fadeGain;

    // Band-limited atmospheric static with a slight resonant peak.
    final white = random.nextDouble() * 2 - 1;
    final shapedStatic = staticLowPass.process(staticHighPass.process(white));
    final peak = staticPeak.process(white);
    final staticNoise = (shapedStatic * 0.85 + peak * 0.35) * noiseAmp;

    // Low receiver rumble.
    final rumble =
        rumbleHighPass.process(rumbleLowPass.process(white)) * rumbleAmp;

    // Atmospheric crashes: a decaying resonant tail plus a noise burst.
    if (i >= nextCrackle) {
      final loudness = 0.16 + random.nextDouble() * 0.84;
      crackleEnvelope += loudness * (0.35 + 0.65 * config.crackle);
      crackleDecay = math.exp(
        -1 / (sampleRate * (0.004 + random.nextDouble() * 0.022)),
      );
      crackleFrequency = 700 + random.nextDouble() * 1900;
      cracklePhase = 0;
      nextCrackle = i + _nextCrackleSample(random, crackleRate, sampleRate);
    }
    crackleEnvelope *= crackleDecay;
    cracklePhase += twoPi * crackleFrequency / sampleRate;
    if (cracklePhase > twoPi) cracklePhase -= twoPi;
    final crackle =
        crackleEnvelope *
        (math.sin(cracklePhase) * 0.45 + (random.nextDouble() * 2 - 1) * 0.55) *
        0.42;

    final hum =
        humAmp *
        (math.sin(twoPi * 50 * t) +
            0.45 * math.sin(twoPi * 100 * t) +
            0.18 * math.sin(twoPi * 150 * t));

    // A simple AGC: attack on the first element, slow release in the gaps.
    // It acts on the signal only, so the noise floor keeps its own level.
    final detector = signal.abs();
    agcEnvelope +=
        (detector - agcEnvelope) *
        (detector > agcEnvelope ? attackCoef : releaseCoef);
    final targetGain = (0.48 / (agcEnvelope + 0.035)).clamp(0.78, 1.25);
    agcGain +=
        (targetGain - agcGain) *
        (targetGain < agcGain ? attackCoef : releaseCoef);

    var mixed = signal * agcGain + staticNoise + rumble + crackle + hum;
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

  factory _Biquad.bandPass(
    double frequencyHz,
    int sampleRate, {
    double q = 1.0,
  }) {
    final safeFrequency = frequencyHz.clamp(
      20.0,
      math.min(6000.0, sampleRate / 2.2),
    );
    final w0 = 2 * math.pi * safeFrequency / sampleRate;
    final cosW0 = math.cos(w0);
    final alpha = math.sin(w0) / (2 * q);
    final a0 = 1 + alpha;
    return _Biquad._(
      alpha / a0,
      0,
      -alpha / a0,
      -2 * cosW0 / a0,
      (1 - alpha) / a0,
    );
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
  final safeFrequency = frequencyHz.clamp(20.0, sampleRate / 2.2);
  final w0 = 2 * math.pi * safeFrequency / sampleRate;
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
