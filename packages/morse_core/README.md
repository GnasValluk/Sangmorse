# morse_core

Pure Dart core of [Sangmorse](https://github.com/GnasValluk/Sangmorse): the
Morse alphabet, ITU/PARIS timing, reproducible message generation, per-character
scoring, Koch progression, SM-2 spaced repetition and Vietnamese bản điện
framing. No Flutter or plugin dependencies, so it runs in the app, the LAN exam
server and command-line tools.

## Highlights

- **Alphabet** — ITU-R M.1677 table, Vietnamese diacritic stripping and a
  recognized-character set.
- **Timing** — PARIS-derived unit length, WPM ↔ CPM conversion, Farnsworth
  spacing and fractional-millisecond schedules.
- **Generation** — seeded, reproducible messages and bản điện with configurable
  group size, alphabet pool and numeral style.
- **Scoring** — normalized comparison, Damerau-Levenshtein distance, per-group
  scores and a character-level diff for review.
- **Practice aids** — Koch session progression, speed ramp configuration and an
  SM-2 deck for spaced repetition.

## Usage

```dart
import 'package:morse_core/morse_core.dart';

final schedule = scheduleText(
  'CQ CQ DE SANGMORSE',
  config: const TimingConfig(wpm: 20),
);
final random = generateMessage(
  const MessageConfig(groups: 5, groupSize: 5),
  seed: 42,
);
final report = score(random.text, '...');
```

## Development

```powershell
dart test
dart analyze
```

Licensed under Apache-2.0; see the repository `LICENSE` and `NOTICE` files.
