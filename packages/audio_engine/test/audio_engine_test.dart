import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audio_engine/audio_engine.dart';
import 'package:morse_core/morse_core.dart';
import 'package:test/test.dart';

double estimateFrequency(List<double> samples, int sampleRate) {
  var crossings = 0;
  for (var i = 1; i < samples.length; i++) {
    if (samples[i - 1] <= 0 && samples[i] > 0) crossings++;
  }
  final seconds = samples.length / sampleRate;
  return seconds == 0 ? 0 : crossings / seconds;
}

void main() {
  group('synthesizeMorse', () {
    test('sample count matches the schedule duration', () {
      final schedule = scheduleText('PARIS', TimingConfig(wpm: 20));
      final audio = synthesizeMorse(schedule);
      expect(schedule.totalDuration, const Duration(seconds: 3));
      expect(audio.samples, hasLength(144000));
      expect(audio.duration, schedule.totalDuration);
      expect(audio.sampleRate, 48000);
    });

    test('gaps are pure silence', () {
      final audio = synthesizeMorse(scheduleText('E', TimingConfig(wpm: 20)));
      // Dot = 2880 samples at 48 kHz; the intra/trailing gap follows.
      for (var i = 2880; i < audio.samples.length; i++) {
        expect(audio.samples[i], 0, reason: 'sample $i should be silent');
      }
    });

    test('marks start and end at zero (raised-cosine envelope)', () {
      final audio = synthesizeMorse(scheduleText('E', TimingConfig(wpm: 20)));
      expect(audio.samples.first, 0);
      expect(audio.samples[2879].abs(), lessThan(1e-9));
      expect(audio.samples.sublist(0, 2880).reduce(math.max), greaterThan(0.7));
    });

    test('generates the requested tone frequency', () {
      final audio = synthesizeMorse(
        scheduleText('E', TimingConfig(wpm: 10)),
        config: const ToneConfig(frequencyHz: 700),
      );
      final dotLength = (audio.sampleRate * 0.12).round();
      final frequency = estimateFrequency(
        audio.samples.sublist(0, dotLength),
        audio.sampleRate,
      );
      expect(frequency, closeTo(700, 700 * 0.02));
    });

    test('peak stays at the configured amplitude without clipping', () {
      final audio = synthesizeMorse(
        scheduleText('PARIS', TimingConfig(wpm: 20)),
        config: const ToneConfig(amplitude: 0.75),
      );
      expect(audio.peak, closeTo(0.75, 0.01));
      expect(audio.peak, lessThanOrEqualTo(1));
      expect(audio.nonZeroSampleCount, greaterThan(0));
    });

    test('receiver colour keeps a consistent marked-element peak', () {
      final schedule = scheduleText('PARIS PARIS', TimingConfig(wpm: 20));
      final clean = synthesizeMorse(
        schedule,
        config: const ToneConfig(amplitude: 0.8),
      );
      final radio = synthesizeMorse(
        schedule,
        config: const ToneConfig(amplitude: 0.8),
        radio: const RadioConfig(
          enabled: true,
          noise: 0.6,
          fading: 0.8,
          crackle: 0.5,
          seed: 99,
        ),
      );

      expect(clean.peak, closeTo(0.8, 0.02));
      expect(radio.peak, closeTo(0.8, 0.12));
      expect(radio.peak, lessThanOrEqualTo(1));
    });

    test('Farnsworth audio is longer with the same mark durations', () {
      const text = 'PARIS PARIS';
      final plain = synthesizeMorse(scheduleText(text, TimingConfig(wpm: 25)));
      final farnsworth = synthesizeMorse(
        scheduleText(text, TimingConfig(wpm: 25, farnsworthWpm: 10)),
      );
      expect(farnsworth.samples.length, greaterThan(plain.samples.length));
      // The first mark (P's dot) is unchanged at 25 WPM: 48 ms.
      final firstMark = (plain.sampleRate * 0.048).round();
      expect(
        farnsworth.samples.sublist(0, firstMark),
        plain.samples.sublist(0, firstMark),
      );
    });

    test('rounds segments without writing past the buffer', () {
      // 22 WPM used to round the segments to one sample more than the total
      // duration, so the last tone element threw a RangeError.
      final schedule = scheduleText('AA', TimingConfig(wpm: 22));
      expect(
        () => synthesizeMorse(schedule),
        returnsNormally,
        reason: 'segment rounding must not overflow the output buffer',
      );
    });

    test('empty schedule produces an empty buffer', () {
      final audio = synthesizeMorse(scheduleText('', TimingConfig(wpm: 20)));
      expect(audio.samples, isEmpty);
      expect(audio.duration, Duration.zero);
    });
  });

  group('synthesizeTone', () {
    test('sample count matches the requested duration', () {
      final audio = synthesizeTone(const Duration(seconds: 2));
      expect(audio.samples, hasLength(96000));
      expect(audio.duration, const Duration(seconds: 2));
      expect(audio.sampleRate, 48000);
    });

    test('starts and ends at zero with the configured peak', () {
      final audio = synthesizeTone(
        const Duration(milliseconds: 500),
        config: const ToneConfig(amplitude: 0.4),
      );
      expect(audio.samples.first, 0);
      expect(audio.samples.last.abs(), lessThan(1e-9));
      expect(audio.peak, closeTo(0.4, 0.01));
      expect(audio.peak, lessThanOrEqualTo(1));
    });

    test('generates the requested frequency', () {
      final audio = synthesizeTone(
        const Duration(seconds: 1),
        config: const ToneConfig(frequencyHz: 550),
      );
      final frequency = estimateFrequency(audio.samples, audio.sampleRate);
      expect(frequency, closeTo(550, 550 * 0.02));
    });

    test('zero duration is empty and negative duration is rejected', () {
      expect(synthesizeTone(Duration.zero).samples, isEmpty);
      expect(
        () => synthesizeTone(const Duration(milliseconds: -1)),
        throwsArgumentError,
      );
    });
  });

  group('WAV encoding', () {
    test('writes a valid RIFF/WAVE header and data chunk', () {
      final samples = Float32List.fromList([0, 0.5, -0.5, 1, -1]);
      final wav = encodeWav16(samples, sampleRate: 48000);
      final bytes = ByteData.sublistView(wav);

      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(String.fromCharCodes(wav.sublist(12, 16)), 'fmt ');
      expect(bytes.getUint16(20, Endian.little), 1);
      expect(bytes.getUint16(22, Endian.little), 1);
      expect(bytes.getUint32(24, Endian.little), 48000);
      expect(bytes.getUint16(34, Endian.little), 16);
      expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');
      expect(bytes.getUint32(40, Endian.little), samples.length * 2);
      expect(wav.length, 44 + samples.length * 2);
      expect(bytes.getUint32(4, Endian.little), wav.length - 8);
    });

    test('clamps out-of-range samples', () {
      final wav = encodeWav16(Float32List.fromList([2, -2]));
      final samples = decodeWav16(wav);
      expect(samples[0], closeTo(1, 1e-6));
      expect(samples[1], closeTo(-1, 1e-6));
    });

    test('decode(encode(x)) round-trips within 16-bit precision', () {
      final sine = Float32List.fromList(
        List.generate(
          1000,
          (i) => 0.5 * math.sin(2 * math.pi * 440 * i / 48000),
        ),
      );
      final decoded = decodeWav16(encodeWav16(sine, sampleRate: 48000));
      expect(decoded, hasLength(sine.length));
      for (var i = 0; i < sine.length; i++) {
        expect(decoded[i], closeTo(sine[i], 1 / 32000));
      }
    });

    test('rejects invalid input', () {
      expect(
        () => encodeWav16(Float32List(0), sampleRate: 0),
        throwsArgumentError,
      );
      expect(
        () => decodeWav16(Uint8List.fromList([1, 2, 3])),
        throwsFormatException,
      );
    });

    test('wavDuration matches the number of encoded samples', () {
      expect(
        wavDuration(encodeWav16(Float32List(48000), sampleRate: 48000)),
        const Duration(seconds: 1),
      );
      expect(
        wavDuration(encodeWav16(Float32List(12000), sampleRate: 48000)),
        const Duration(milliseconds: 250),
      );
      expect(
        () => wavDuration(Uint8List.fromList([1, 2, 3])),
        throwsFormatException,
      );
    });
  });
}
