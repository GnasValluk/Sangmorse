<div align="center">

<img src="apps/sangmorse_app/assets/icon/icon.png" width="112" alt="Sangmorse app icon">

# Sangmorse

**Hear it. Copy it. Master it.**

A bilingual Morse reception trainer, realistic shortwave receiver and signed
exam platform built with Flutter and Dart.

[![CI](https://github.com/GnasValluk/Sangmorse/actions/workflows/ci.yml/badge.svg)](https://github.com/GnasValluk/Sangmorse/actions/workflows/ci.yml)
[![Apple builds](https://github.com/GnasValluk/Sangmorse/actions/workflows/apple.yml/badge.svg)](https://github.com/GnasValluk/Sangmorse/actions/workflows/apple.yml)
[![Latest release](https://img.shields.io/github/v/release/GnasValluk/Sangmorse?sort=semver&display_name=release)](https://github.com/GnasValluk/Sangmorse/releases/latest)
[![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)
[![Website](https://img.shields.io/badge/website-live-2b715d?logo=githubpages)](https://gnasvalluk.github.io/Sangmorse/)
[![Flutter](https://img.shields.io/badge/Flutter-3.41%2B-02569B?logo=flutter)](https://flutter.dev)
[![Platforms](https://img.shields.io/badge/platforms-Android%20%C2%B7%20Windows%20%C2%B7%20iOS%20%C2%B7%20macOS-2ea44f)](#download)

[English](README.md) · [Tiếng Việt](README.vi.md) · [Website](https://gnasvalluk.github.io/Sangmorse/) · [Architecture](ARCHITECTURE.md) · [Roadmap](ROADMAP.md) · [Contributing](CONTRIBUTING.md)

</div>

---

## Overview

Sangmorse trains the skill that matters in radio work: copying what you hear. It
generates reproducible Morse transmissions, renders them with a precise PARIS
timing engine, models a shortwave receiver, scores every copied character, and
can run a complete examination with Ed25519-signed results.

The current release is **0.2.5** for **Android**, **Windows x64**, **macOS**
and the **iOS simulator**. The codebase is a Dart/Flutter workspace, so the same
core powers the app, the exam server and the command-line tools.

Explore the [landing page](https://gnasvalluk.github.io/Sangmorse/) for a
bilingual overview, feature highlights, screenshots and download links.

## Screenshots

Captured from the light theme at 1440 × 1000.

<div align="center">

<img src="screenshots/home.png" width="49%" alt="Practice screen with the resizable transmission box">
<img src="screenshots/morse-table.png" width="49%" alt="Morse alphabet with a customised signal">

<sub><b>Practice</b> with the resizable transmission box · <b>Morse alphabet</b> with a custom signal</sub>

<img src="screenshots/self-test.png" width="49%" alt="Timed self-test configuration">
<img src="screenshots/progress.png" width="49%" alt="Progress dashboard and recent history">

<sub><b>Timed self-test</b> · <b>Progress and recent history</b></sub>

<img src="screenshots/calibration.png" width="49%" alt="Audio calibration screen">
<img src="screenshots/lan-exam.png" width="49%" alt="Exam join screen">

<sub><b>Audio calibration</b> · <b>Signed exam</b></sub>

<img src="screenshots/settings.png" width="49%" alt="Settings screen">
<img src="screenshots/settings-about.png" width="49%" alt="About section with repository and release links">

<sub><b>Settings</b> · <b>About and release links</b></sub>

</div>

## Why Sangmorse?

- **Practice what real operators do** — reception first, with per-character
  scoring instead of a single pass/fail number.
- **Train anywhere** — all learner data stays on the device; no account, no
  cloud, no telemetry.
- **Teach with confidence** — exams keep answers on the server, stream only
  audio, and return signed results that can be verified later.
- **Built to last** — pure Dart packages with focused tests, a documented
  protocol and reproducible builds.

## Highlights

- **Accurate timing** — ITU-R M.1677 alphabet, PARIS standard, Farnsworth
  spacing, 48 kHz sine synthesis with a raised-cosine envelope and 16-bit WAV
  export.
- **Realistic receiver** — background noise, QSB fading, crackle, IF bandwidth,
  saturation and hum, all deterministic by seed.
- **Deliberate practice** — Vietnamese bản điện framing (`=` … `+`), five-word
  groups, abbreviated numeral table, confusion matrix, per-character diff, Koch
  progression, speed ramp and SM-2 spaced repetition.
- **Self-tests** — timed 5–200 group tests with replay limits, automatic submit,
  comparison against the previous attempt and optional answer reveal during or
  after the test. Teacher-hosted exams never reveal answers.
- **Live character tracking** — while a transmission plays, the displayed answer
  highlights the character being keyed in place, alongside its Morse pattern and
  overall playback progress.
- **Custom symbols** — add new characters or override a built-in signal from
  Settings or straight from the Morse table, with a warning before saving a
  duplicate pattern. Overridden keys carry an amber border and the learner's
  own transmission uses them immediately.
- **Exams** — teacher dashboard, join codes and QR links, roster CSV, live
  commands, Ed25519-signed results, audit chain, review mode and PDF reports.
- **Bilingual UI** — Vietnamese and English can be switched at runtime and the
  choice is persisted. Every screen is covered, including the teacher dashboard
  and exam flow.
- **Transmission library** — generate random transmissions, keep them in a local
  library, import/export plain `.txt` files and reuse any item for either free
  practice or a timed self-test.
- **Thoughtful UX** — a resizable transmission box, a drag-scrollable group
  ribbon, light and dark themes, a branded splash and animated tab changes,
  responsive navigation, safe audio focus handling, wakelock during playback and
  kiosk mode for exams.

## Download

Get the latest builds from the
[releases page](https://github.com/GnasValluk/Sangmorse/releases/latest) or
visit the [landing page](https://gnasvalluk.github.io/Sangmorse/#download) for
platform notes. Direct links to each release are listed below.

| Platform | File | Notes |
| --- | --- | --- |
| Windows 10/11 x64 | `Sangmorse-0.2.5-windows-x64.zip` | Unzip and run `Sangmorse\sangmorse_app.exe` |
| Android 6.0+ | `Sangmorse-0.2.5-android.apk` | Allow installation from unknown sources |
| macOS 10.15+ | `Sangmorse-0.2.5-macos.zip` | Unzip and open `Sangmorse.app`; right-click → Open on first launch |
| iOS simulator | `Sangmorse-0.2.5-ios-simulator.zip` | Zip containing `Runner.app` for Appetize.io or Xcode Simulator |

Checksums, older versions and detailed notes are on the
[releases page](https://github.com/GnasValluk/Sangmorse/releases).

> The Android release is signed with the project debug key for internal testing.
> It is not published to Google Play. See the release notes before installing.
> The iOS artifact targets the simulator; a physical iPhone/iPad build requires
> an Apple Developer certificate and provisioning profile.

### Try iOS without a Mac

1. Push the repository to GitHub. The **Apple builds** workflow runs
   automatically; you can also start it from the **Actions** tab.
2. Open the run and download the `ios-simulator-app` artifact (a zip containing
   `Runner.app`).
3. Upload that zip to [Appetize.io](https://appetize.io) and launch the app in
   your browser on Windows, Linux or Android.

The **Release** workflow builds the same iOS simulator zip, plus Android,
Windows and macOS packages, when a `v*` tag is pushed (or when started manually
with a tag).

## How it works

```text
  Composer / exam spec
          │
          ▼
  morse_core ──► audio_engine ──► Flutter app / exam client
  (alphabet,      (sine, WAV,      (practice, self-test,
   timing,         receiver)        library, exam)
   scoring, SRS)
          │
          └────────► exam_protocol ──► exam_server
                     (join codes,      (shelf + WebSocket
                      signed results)   + SQLite)
```

See [ARCHITECTURE.md](ARCHITECTURE.md) for the package map, data flow, exam
protocol and security model.

## Project layout

```text
packages/
  morse_core/        ITU alphabet, timing, generation, scoring, SRS, bản điện
  audio_engine/      sine synthesis, WAV export, shortwave receiver model
  exam_protocol/     join codes, seeds, signed results, roster CSV, commands
  ui_kit/            design tokens, themes, logo, shared widgets
apps/
  sangmorse_app/     Flutter app (Android, Windows, iOS, macOS)
  exam_server/       exam server (shelf HTTP + WebSocket + SQLite)
site/                static landing page (GitHub Pages, VI/EN, light/dark)
```

## Requirements

- Flutter **3.41+** / Dart **3.11+**
- Windows: Visual Studio 2022 **Desktop development with C++**
- Android: Android SDK 36, JDK 17
- iOS/macOS: Xcode 16+, CocoaPods and a macOS host

> **Windows note:** if Developer Mode is disabled, `flutter pub get` cannot
> create plugin symlinks. Enable Developer Mode (`start ms-settings:developers`)
> or create junctions under
> `apps/sangmorse_app/windows/flutter/ephemeral/.plugin_symlinks`.

## Build and test

```powershell
# Workspace root
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze
dart test packages/morse_core
dart test packages/audio_engine
dart test packages/exam_protocol

# Package-local tests that need native assets
cd apps/exam_server; dart test
cd packages/ui_kit; flutter test
cd apps/sangmorse_app; flutter test

# Release builds
cd apps/sangmorse_app
flutter build windows --release
flutter build apk --release
flutter build macos --release
flutter build ios --simulator --debug

# Utilities
cd packages/audio_engine; dart run tool/render_demo.dart
cd apps/exam_server; dart run bin/server.dart --port 8080 --db exam.sqlite3
```

## Exam quick start

1. Start the exam server on the classroom host:
   `dart run bin/server.dart --port 8080 --db exam.sqlite3`.
2. Open **Thi → Ca thi** in the app, create an exam and import a roster
   CSV (`candidateNo,name`).
3. Share the QR code or `sangmorse://join?...` link with candidates.
4. Monitor joins, submissions and focus events, send live commands, then export
   CSV or a signed PDF report.

The server keeps answers in memory, streams only WAV audio to candidates and
stores the signing seed so old signatures remain verifiable after a restart.
It is designed for a trusted network; put it behind TLS and real authentication
before exposing it to the internet.

## Privacy and local data

Sangmorse does not create an account, phone home or include analytics. Progress,
settings and the transmission library are stored under the platform
application-support directory as `progress.json`, written atomically. Exported
transmissions are plain UTF-8 `.txt` files under `Documents/sangmorse/messages`.
Exam results stay on the classroom host and in the PDF/CSV files the teacher
chooses to save. See [PRIVACY.md](PRIVACY.md) for details.

## Contributing

Bug reports and pull requests are welcome. Please read
[CONTRIBUTING.md](CONTRIBUTING.md) and the
[Code of Conduct](CODE_OF_CONDUCT.md) first. Security issues should follow
[SECURITY.md](SECURITY.md) instead of opening a public issue.

Good first steps: add a test, improve a Vietnamese/English string, or pick an
item from the [roadmap](ROADMAP.md).

## License and attribution

Copyright 2026 Sangmorse contributors. Licensed under the
[Apache License, Version 2.0](LICENSE). See [NOTICE](NOTICE) for attribution and
third-party notices.

The project was inspired by the Morse 10 (VB6) teaching sample. ITU Morse code
is an international standard; the implementation, design system and
documentation in this repository are original work. The name **Sangmorse** and
the app icon identify this project; see [TRADEMARK.md](TRADEMARK.md).
