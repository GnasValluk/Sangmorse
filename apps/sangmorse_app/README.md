# Sangmorse app / Ứng dụng Sangmorse

The Flutter front end for Sangmorse: a Morse reception trainer and LAN exam
client for Android, Windows and other Flutter targets.

Giao diện Flutter của Sangmorse: luyện thu Morse và client thi LAN cho Android,
Windows và các nền tảng Flutter khác.

## Run / Chạy

```powershell
flutter pub get
flutter run -d windows
flutter run -d <android-device>
```

From the repository root, run `dart pub get` first so the workspace packages
(`morse_core`, `audio_engine`, `exam_protocol`, `ui_kit`) resolve correctly.

Từ thư mục gốc, chạy `dart pub get` trước để các package workspace được phân
giải đúng.

## Test / Kiểm thử

```powershell
flutter analyze
flutter test
```

## Build / Đóng gói

```powershell
flutter build windows --release
flutter build apk --release
```

Outputs:

- `build/windows/x64/runner/Release/`
- `build/app/outputs/flutter-apk/app-release.apk`

The Android release build is currently signed with the debug key for internal
testing. Configure a real signing key before publishing to a store.

Bản Android hiện ký bằng debug key để thử nghiệm nội bộ. Cần cấu hình khóa ký
thật trước khi phát hành lên store.

## Features / Tính năng

- Bilingual Vietnamese/English interface with a persisted language preference.
- Dedicated settings tab (gear icon in the top bar and navigation).
- Random transmission generation, local library and `.txt` import/export.
- Light/dark themes, responsive rail/bottom navigation.
- Farnsworth, WPM/CPM conversion, numeral styles, confusion matrix, per-character
  diff, Koch progression, SM-2 review and timed self-tests.
- LAN exam joining (link, manual code, QR), kiosk mode, teacher dashboard, PDF
  reports and result review.

See the root [README](../README.md) for the full project overview.
