# audio_engine

Pure Dart audio synthesis for [Sangmorse](https://github.com/GnasValluk/Sangmorse).
It turns a `morse_core` timing schedule into Float32 PCM, optionally through a
deterministic shortwave receiver model, and encodes 16-bit WAV files. No Flutter
or plugin dependencies.

## Highlights

- **Tone synthesis** — 48 kHz sine with a raised-cosine envelope to avoid key
  clicks, configurable pitch and amplitude.
- **Shortwave receiver model** — band-limited hiss with a resonant peak around
  the CW pitch, rumble, mains hum, QSB fading with flutter, a short multipath
  comb, clustered static crashes and an AGC detector. Everything is seeded, so
  the same input always produces the same audio.
- **WAV I/O** — 16-bit mono encoder, strict validation and decoding helpers.

## Usage

```dart
import 'package:audio_engine/audio_engine.dart';
import 'package:morse_core/morse_core.dart';

final schedule = scheduleText('CQ CQ', config: const TimingConfig(wpm: 20));
final audio = synthesizeMorse(schedule);
final realistic = applyRadio(
  audio.samples,
  sampleRate: 48000,
  config: const RadioConfig(seed: 7),
);
final wav = encodeWav16(realistic, sampleRate: 48000);
```

`dart run tool/render_demo.dart` writes a sample WAV for listening tests.

## Development

```powershell
dart test
dart analyze
```

Licensed under Apache-2.0; see the repository `LICENSE` and `NOTICE` files.
