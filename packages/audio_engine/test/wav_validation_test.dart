import 'dart:typed_data';

import 'package:audio_engine/audio_engine.dart';
import 'package:test/test.dart';

void main() {
  group('inspectWav16', () {
    test('reads the header of a rendered WAV', () {
      final wav = encodeWav16(Float32List(24000), sampleRate: 48000);
      final info = inspectWav16(wav);

      expect(info.sampleRate, 48000);
      expect(info.channels, 1);
      expect(info.bitsPerSample, 16);
      expect(info.frameCount, 24000);
      expect(info.duration, const Duration(milliseconds: 500));
      expect(info.isEmpty, isFalse);
    });

    test('reports a header-only WAV as empty', () {
      final wav = encodeWav16(Float32List(0));
      final info = inspectWav16(wav);

      expect(wav, hasLength(44));
      expect(info.dataSize, 0);
      expect(info.frameCount, 0);
      expect(info.isEmpty, isTrue);
    });

    test('rejects files that are too short', () {
      expect(
        () => inspectWav16(Uint8List(16)),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects non-RIFF files', () {
      final wav = encodeWav16(Float32List(32))..[0] = 0;
      expect(() => inspectWav16(wav), throwsA(isA<FormatException>()));
    });
  });

  group('validateWav16', () {
    test('accepts a WAV with samples', () {
      final wav = encodeWav16(Float32List(4800));
      expect(() => validateWav16(wav), returnsNormally);
    });

    test('rejects the 44-byte WAV produced by empty Morse text', () {
      final wav = encodeWav16(Float32List(0));
      expect(
        () => validateWav16(wav),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('0 frame'),
          ),
        ),
      );
    });

    test('includes the caller label in the message', () {
      final wav = encodeWav16(Float32List(0));
      expect(
        () => validateWav16(wav, label: 'sangmorse'),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            startsWith('sangmorse:'),
          ),
        ),
      );
    });
  });
}
