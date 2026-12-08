# exam_protocol

Pure Dart protocol layer for Sangmorse LAN exams: exam specs, Crockford join
codes, deterministic per-candidate seeds, commands and Ed25519-signed results.
It is shared by the Flutter client, the LAN server and tests.

## Highlights

- **Join codes** — Crockford base32 without ambiguous characters (`I`, `L`,
  `O`, `U`), plus random candidate tokens scoped to one exam.
- **Seeds** — derived from the master seed and candidate identity, so each
  candidate receives a different message while the teacher can reproduce it.
- **Signed results** — canonical JSON signed with Ed25519; the public key is
  served by the exam server so old signatures stay verifiable.
- **Specs and commands** — typed exam configuration, live commands and roster
  CSV parsing.

## Usage

```dart
import 'package:exam_protocol/exam_protocol.dart';

final spec = ExamSpec(title: 'Ca thi 01', wpm: 18, groups: 10);
final seed = deriveSeed(masterSeed, candidateId);
final signer = await ResultSigner.generate();
final signed = signer.sign(result);
```

## Development

```powershell
dart test
dart analyze
```

Licensed under Apache-2.0; see the repository `LICENSE` and `NOTICE` files.
