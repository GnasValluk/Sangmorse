# Roadmap

This roadmap is a direction, not a promise. Priorities are driven by classroom
use, bug reports and contributions. Items may move between releases.

## 0.1.x — foundation (current)

- [x] Deterministic Morse generation, PARIS timing and Farnsworth spacing
- [x] Shortwave receiver model and 16-bit WAV export
- [x] Per-character scoring, confusion matrix and diff
- [x] Koch progression and SM-2 spaced repetition
- [x] Timed self-tests with replay limits and answer options
- [x] LAN exam server, QR join, signed results and audit chain
- [x] Bilingual Vietnamese/English interface on every screen
- [x] Local transmission library with `.txt` import/export
- [x] Apache-2.0 licensing, security policy and community files
- [x] iOS simulator and macOS builds with automated Apple CI

## 0.2 — field readiness

- [ ] Test on physical Android tablets and Windows classroom hardware
- [ ] Signed release builds with a documented key-handling process
- [ ] Windows installer (MSIX) alongside the portable zip
- [ ] More exam-room edge cases: resume after network loss, long sessions
- [ ] Accessibility pass: screen readers, focus order, large text
- [ ] Screenshot tour in both languages

## 1.0 — classroom release

- [ ] Lesson packs aligned with common training syllabi
- [ ] Teacher report templates and class/cohort aggregation
- [ ] Offline license or deployment guide for training centres
- [ ] Backup/restore for learner profiles
- [ ] Stable protocol version and migration policy

## After 1.0 — explore

- [ ] Sending practice with a straight key or paddle
- [ ] Linux builds
- [ ] Optional cloud sync for multi-device learners
- [ ] Plugin API for custom training content

## How to help

Pick an item, open an issue to agree on the approach, and send a pull request.
Small, tested changes are always welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).
