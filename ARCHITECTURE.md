# Architecture

Sangmorse is a Dart/Flutter workspace with four reusable packages and two
applications. The design goal is simple: keep timing, encoding and scoring pure
and deterministic, keep audio isolated behind a small interface, and keep exam
answers off candidate devices.

## Package map

| Package | Depends on | Responsibility |
| --- | --- | --- |
| `morse_core` | Dart only | ITU alphabet, timing, generation, scoring, diff, Koch, SRS, bản điện |
| `audio_engine` | Dart only | Sine synthesis, envelopes, WAV encoding, shortwave receiver model |
| `exam_protocol` | Dart only | Exam specs, join codes, deterministic seeds, signed results, roster CSV, commands |
| `ui_kit` | Flutter | Design tokens, light/dark themes, logo, shared widgets |
| `sangmorse_app` | all packages | Flutter client for Android, Windows, iOS and macOS |
| `exam_server` | `morse_core`, `audio_engine`, `exam_protocol` | shelf HTTP + WebSocket server with SQLite persistence |

The three pure packages must never import Flutter or plugin code. That rule keeps
them testable on the Dart VM, reusable in CLI tools and safe to run on the server.

## Runtime flow

```mermaid
flowchart LR
    UI[Flutter screens] --> CORE[morse_core]
    CORE -->|schedule| ENGINE[audio_engine]
    ENGINE -->|PCM / WAV| PLAYER[flutter_soloud]
    CORE -->|score, diff, SRS| UI
    UI -->|progress.json| STORE[Local application support]
    UI <-->|HTTP + WebSocket| SERVER[exam_server]
    SERVER --> PROTO[exam_protocol]
    SERVER --> DB[(SQLite)]
```

### Training

1. The screen asks `morse_core` for a generated message or bản điện.
2. `morse_core` produces a timing schedule using PARIS units at the selected WPM
   and optional Farnsworth spacing.
3. `audio_engine` renders the schedule to PCM, optionally through the shortwave
   receiver model, then to a 16-bit WAV or the live player.
4. The learner types what they heard. `score` and `diffCharacters` compare the
   normalized answer with the target and return per-character results.
5. `ProgressController` appends an attempt and persists `progress.json`
   atomically.

All generation and receiver effects are seeded, so a test can reproduce the
exact same audio and the same score.

### LAN exam

```mermaid
sequenceDiagram
    participant T as Teacher app
    participant S as exam_server
    participant C as Candidate app
    T->>S: POST /api/exams (spec, roster)
    S-->>T: joinCode, teacherToken, joinUri
    C->>S: POST /api/exams/{code}/join
    S-->>C: candidate token, audio URL
    C->>S: GET /api/audio/{token}.wav
    S-->>C: rendered WAV only (no answer text)
    C->>S: POST /api/exams/{code}/submit
    S-->>C: signed result (Ed25519)
    T->>S: GET /api/exams/{code} (status, candidates)
    T->>S: POST /api/exams/{code}/command
    S-->>C: WebSocket command (start, pause, extend, announce, finish)
```

The server owns the answer text, the master seed and the signing key. Candidates
receive only rendered audio and, after submitting, a signed score. The teacher
token authorizes the dashboard, CSV export and candidate review.

## Exam protocol

- **Join codes** use Crockford base32 without ambiguous characters (`I`, `L`,
  `O`, `U`). Candidate tokens are random and scoped to one exam.
- **Seeds** are derived deterministically from the master seed and candidate
  identity, so each candidate receives a different message while the teacher can
  reproduce it.
- **Signed results** canonicalize the result JSON and sign it with Ed25519. The
  public key is available at `GET /api/public-key`; the seed is persisted so old
  signatures remain verifiable after a restart.
- **Audit chain** appends join, submit, review, focus-loss/resume and command
  acknowledgements. It is append-only in the SQLite store.
- **Roster rules** are enforced when a roster is supplied: unknown candidate
  numbers are rejected and names come from the CSV.

### HTTP surface

| Method | Path | Auth |
| --- | --- | --- |
| `GET` | `/api/health` | none |
| `GET` | `/api/public-key` | none |
| `POST` | `/api/exams` | teacher creates |
| `GET` | `/api/exams/{code}` | teacher token |
| `POST` | `/api/exams/{code}/join` | exam code |
| `GET` | `/api/audio/{token}.wav` | candidate token |
| `POST` | `/api/exams/{code}/submit` | candidate token |
| `POST` | `/api/exams/{code}/events` | candidate token |
| `POST` | `/api/exams/{code}/command` | teacher token |
| `GET` | `/api/exams/{code}/results.csv` | teacher token |
| `GET` | `/api/exams/{code}/candidates/{id}` | teacher token |
| `GET` | `/ws` | WebSocket upgrade |

## Persistence

| Data | Location | Notes |
| --- | --- | --- |
| Learner profile | Platform application-support `progress.json` | Atomic writes |
| Transmission library | Same profile file | Plain text entries |
| Exported messages | `Documents/sangmorse/messages/*.txt` | UTF-8 |
| Exam state | SQLite database passed to the server | Optional, in-memory otherwise |
| PDF/CSV reports | Teacher-chosen documents folder | Signed PDF, BOM CSV |

The app does not use a cloud backend. The exam server is intended for a trusted
LAN; deploy it behind TLS and real authentication before exposing it publicly.

## Security model

- Answers never leave the server except through teacher-authorized review.
- Candidate submissions are idempotent and signed by the server.
- The signing key is derived from a random exam seed and stored alongside the
  exam state.
- Android release builds declare the `INTERNET` permission for LAN exams and
  allow cleartext HTTP because classroom servers normally run plain HTTP. Use
  TLS or a VPN if the network is not trusted.
- Exam kiosk mode blocks navigation and can enable `FLAG_SECURE` on Android.
- No analytics, crash reporting or remote configuration is included.

## Testing

| Layer | Tests |
| --- | --- |
| `morse_core` | alphabet, bản điện, timing, encoding, generation, scoring, diff, Koch, SRS |
| `audio_engine` | synthesis, envelopes, WAV, receiver determinism and bounds |
| `exam_protocol` | ids, seeds, specs, signatures, commands, roster |
| `exam_server` | HTTP/WebSocket flow, concurrency, persistence, audit, CSV |
| `ui_kit` | theme tokens and persistence |
| `sangmorse_app` | widgets, localization, exam client, PDF report, teacher dashboard |

Golden timing tests assert millisecond-level schedules. Scoring is compared
against an OSA reference implementation on random pairs.

## Decisions

Architecture decisions are recorded as ADRs in `docs/adr/`. The initial record
covers scope, platforms, offline-first operation, bilingual UI, licensing and
security. Local planning documents under `docs/` are intentionally not published
in the repository.
