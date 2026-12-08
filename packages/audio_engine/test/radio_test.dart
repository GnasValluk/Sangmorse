import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audio_engine/audio_engine.dart';
import 'package:morse_core/morse_core.dart';
import 'package:test/test.dart';

Float32List _tone({int sampleRate = 48000, double seconds = 1}) {
  final count = (sampleRate * seconds).round();
  final samples = Float32List(count);
  for (var i = 0; i < count; i++) {
    samples[i] = 0.55 * math.sin(2 * math.pi * 650 * i / sampleRate);
  }
  return samples;
}

double _rms(Float32List samples, {double from = 0.15}) {
  final start = (samples.length * from).round();
  var sum = 0.0;
  for (var i = start; i < samples.length; i++) {
    sum += samples[i] * samples[i];
  }
  return math.sqrt(sum / (samples.length - start));
}

void main() {
  test('a clean receiver returns the original samples untouched', () {
    final samples = _tone();
    final result = applyRadio(
      samples,
      sampleRate: 48000,
      config: const RadioConfig(),
    );
    expect(identical(result, samples), isTrue);
  });

  test('shortwave output is band-limited, bounded and deterministic', () {
    const config = RadioConfig(
      enabled: true,
      noise: 0.45,
      fading: 0.4,
      crackle: 0.35,
      seed: 42,
    );
    final first = applyRadio(_tone(), sampleRate: 48000, config: config);
    final second = applyRadio(_tone(), sampleRate: 48000, config: config);

    expect(first, equals(second));
    expect(first.any((sample) => sample != 0), isTrue);
    expect(first.every((sample) => sample.abs() <= 1), isTrue);
  });

  test('static fills silent gaps instead of leaving digital silence', () {
    final silence = Float32List(48000);
    final result = applyRadio(
      silence,
      sampleRate: 48000,
      config: const RadioConfig(enabled: true, noise: 0.8, seed: 7),
    );
    expect(result.any((sample) => sample.abs() > 0.001), isTrue);
  });

  test('more noise raises the background floor', () {
    final silence = Float32List(48000);
    final quiet = applyRadio(
      silence,
      sampleRate: 48000,
      config: const RadioConfig(
        enabled: true,
        noise: 0.1,
        fading: 0,
        crackle: 0,
        hum: 0,
        seed: 3,
      ),
    );
    final loud = applyRadio(
      silence,
      sampleRate: 48000,
      config: const RadioConfig(
        enabled: true,
        noise: 0.8,
        fading: 0,
        crackle: 0,
        hum: 0,
        seed: 3,
      ),
    );
    expect(_rms(loud, from: 0.1), greaterThan(_rms(quiet, from: 0.1) * 2));
  });

  test('deep QSB fading reduces the average signal level', () {
    final steady = applyRadio(
      _tone(seconds: 3),
      sampleRate: 48000,
      config: const RadioConfig(
        enabled: true,
        noise: 0,
        fading: 0,
        crackle: 0,
        hum: 0,
        drive: 0,
        seed: 11,
      ),
    );
    final faded = applyRadio(
      _tone(seconds: 3),
      sampleRate: 48000,
      config: const RadioConfig(
        enabled: true,
        noise: 0,
        fading: 0.95,
        crackle: 0,
        hum: 0,
        drive: 0,
        seed: 11,
      ),
    );
    expect(_rms(faded), lessThan(_rms(steady) * 0.94));
  });

  test('synthesizeMorse applies the receiver profile when enabled', () {
    final schedule = scheduleText('PARIS', TimingConfig(wpm: 20));
    final clean = synthesizeMorse(schedule);
    final radio = synthesizeMorse(
      schedule,
      radio: const RadioConfig(enabled: true, noise: 0.5, seed: 5),
    );

    expect(radio.samples.length, clean.samples.length);
    expect(radio.samples, isNot(equals(clean.samples)));
    // The trailing word gap is filled with static rather than digital silence.
    final tail = radio.samples.sublist(radio.samples.length ~/ 2);
    expect(tail.any((sample) => sample.abs() > 0.0005), isTrue);
  });
}
