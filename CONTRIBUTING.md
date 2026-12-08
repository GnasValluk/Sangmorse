# Contributing to Sangmorse / Đóng góp cho Sangmorse

Thanks for helping improve Sangmorse! This guide is bilingual: English first,
then Vietnamese.

Cảm ơn bạn đã giúp Sangmorse tốt hơn! Hướng dẫn có cả tiếng Anh và tiếng Việt.

## Before you start / Trước khi bắt đầu

1. Search existing issues and pull requests.
2. For a large change, open an issue first to agree on the design.
3. Read `README.md`, `ARCHITECTURE.md`, `SECURITY.md` and `docs/` architecture
   notes.

1. Tìm trong issue và pull request hiện có.
2. Với thay đổi lớn, mở issue trước để thống nhất thiết kế.
3. Đọc `README.md`, `SECURITY.md` và ghi chú kiến trúc trong `docs/`.

## Development workflow / Quy trình phát triển

```powershell
dart pub get
dart analyze
dart test packages/morse_core
dart test packages/audio_engine
dart test packages/exam_protocol
cd apps/exam_server; dart test
cd packages/ui_kit; flutter test
cd apps/sangmorse_app; flutter analyze
cd apps/sangmorse_app; flutter test
```

- Keep packages decoupled: `morse_core`, `audio_engine` and `exam_protocol` must
  stay pure Dart with no Flutter or plugin dependencies.
- Add tests for behaviour changes. Bug fixes should come with a regression test.
- Follow the existing style: small widgets, documented public APIs, and
  descriptive names. `dart format .` before committing.
- Do not commit `build/`, `release/`, `artifacts/`, `docs/`, `*.sqlite3` or
  machine-specific files.

## Release checklist / Danh sách kiểm tra phát hành

1. Bump `version` in `apps/sangmorse_app/pubspec.yaml` and update `CHANGELOG.md`
   in both languages.
2. Run `dart format --output=none --set-exit-if-changed .`, `dart analyze` and
   every test command above.
3. Build the Android APK, Windows x64 zip, macOS app and iOS simulator app;
   compute SHA-256 checksums.
4. Tag `vX.Y.Z`; the `Release` workflow publishes every artifact and the
   checksums, and marks the release as latest.
5. Update the README download table and the repository description if the
   supported platforms changed.

1. Nâng `version` trong `apps/sangmorse_app/pubspec.yaml` và cập nhật
   `CHANGELOG.md` bằng cả hai ngôn ngữ.
2. Chạy `dart format --output=none --set-exit-if-changed .`, `dart analyze` và
   toàn bộ lệnh test ở trên.
3. Build APK Android, zip Windows x64, app macOS và app iOS simulator; tính
   checksum SHA-256.
4. Gắn tag `vX.Y.Z`; workflow `Release` phát hành mọi artifact và checksum, đặt
   làm bản mới nhất.
5. Cập nhật bảng tải trong README và mô tả repository nếu nền tảng hỗ trợ thay
   đổi.


- Giữ các package tách biệt: `morse_core`, `audio_engine`, `exam_protocol` phải
  là Dart thuần, không phụ thuộc Flutter/plugin.
- Thêm test cho thay đổi hành vi. Sửa lỗi nên kèm test tái hiện.
- Theo phong cách sẵn có: widget nhỏ, API công khai có doc comment, tên rõ
  nghĩa. Chạy `dart format .` trước khi commit.
- Không commit `build/`, `release/`, `artifacts/`, `docs/`, `*.sqlite3` hoặc file
  riêng của máy.

## Commit messages / Thông điệp commit

Use Conventional Commits: `feat(ui): ...`, `fix(audio): ...`, `docs: ...`,
`test(core): ...`, `chore: ...`.

Dùng Conventional Commits: `feat(ui): ...`, `fix(audio): ...`, `docs: ...`,
`test(core): ...`, `chore: ...`.

## Pull requests / Pull request

- Describe the problem, the approach and the user-visible effect.
- Link the related issue.
- Include screenshots or recordings for UI changes.
- Confirm that analyze and tests pass.
- Update `CHANGELOG.md` for user-visible changes, in both languages.

- Mô tả vấn đề, cách làm và tác động tới người dùng.
- Liên kết issue liên quan.
- Kèm ảnh hoặc video với thay đổi giao diện.
- Xác nhận analyze và test đều qua.
- Cập nhật `CHANGELOG.md` cho thay đổi người dùng thấy được, bằng cả hai ngôn ngữ.

## License / Giấy phép

By contributing you agree that your contribution is licensed under the
[Apache License 2.0](LICENSE), and you confirm you have the right to submit it.

Khi đóng góp, bạn đồng ý nội dung của mình được phát hành theo
[Apache License 2.0](LICENSE) và xác nhận bạn có quyền gửi nội dung đó.
