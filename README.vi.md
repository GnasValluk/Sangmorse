<div align="center">

<img src="apps/sangmorse_app/assets/icon/icon.png" width="112" alt="Biểu tượng Sangmorse">

# Sangmorse

**Nghe được. Chép được. Thành thạo.**

Nền tảng luyện thu tín hiệu Morse song ngữ, mô phỏng máy thu sóng ngắn và tổ
chức thi, viết bằng Flutter và Dart.

[![CI](https://github.com/GnasValluk/Sangmorse/actions/workflows/ci.yml/badge.svg)](https://github.com/GnasValluk/Sangmorse/actions/workflows/ci.yml)
[![Apple builds](https://github.com/GnasValluk/Sangmorse/actions/workflows/apple.yml/badge.svg)](https://github.com/GnasValluk/Sangmorse/actions/workflows/apple.yml)
[![Bản phát hành](https://img.shields.io/github/v/release/GnasValluk/Sangmorse?sort=semver&display_name=release)](https://github.com/GnasValluk/Sangmorse/releases/latest)
[![Giấy phép](https://img.shields.io/badge/gi%E1%BA%A5y%20ph%C3%A9p-Apache%202.0-blue.svg)](LICENSE)
[![Website](https://img.shields.io/badge/website-live-2b715d?logo=githubpages)](https://gnasvalluk.github.io/Sangmorse/)
[![Flutter](https://img.shields.io/badge/Flutter-3.41%2B-02569B?logo=flutter)](https://flutter.dev)
[![Nền tảng](https://img.shields.io/badge/n%E1%BB%81n%20t%E1%BA%A3ng-Android%20%C2%B7%20Windows%20%C2%B7%20iOS%20%C2%B7%20macOS-2ea44f)](#tải-về)

[English](README.md) · [Tiếng Việt](README.vi.md) · [Website](https://gnasvalluk.github.io/Sangmorse/) · [Kiến trúc](ARCHITECTURE.md) · [Lộ trình](ROADMAP.md) · [Đóng góp](CONTRIBUTING.md)

</div>

---

## Tổng quan

Sangmorse luyện đúng kỹ năng cốt lõi của người làm vô tuyến: chép lại điều mình
nghe. Ứng dụng sinh bản điện Morse tái lặp được theo seed, phát bằng bộ tính thời
gian chuẩn PARIS, mô phỏng máy thu sóng ngắn, chấm từng ký tự và có thể tổ chức
một ca thi hoàn chỉnh với kết quả ký Ed25519.

Bản phát hành hiện tại là **0.2.4** cho **Android**, **Windows x64**, **macOS**
và **iOS simulator**. Toàn bộ mã nguồn nằm trong workspace Dart/Flutter để dùng
chung lõi cho app, server thi và các công cụ dòng lệnh.

Ghé [trang giới thiệu](https://gnasvalluk.github.io/Sangmorse/) để xem tổng quan
song ngữ, điểm nổi bật, ảnh giao diện và liên kết tải về.

## Ảnh giao diện

Chụp ở theme sáng, kích thước 1440 × 1000.

<div align="center">

<img src="screenshots/home.png" width="49%" alt="Màn hình luyện tập với ô bản điện kéo giãn">
<img src="screenshots/morse-table.png" width="49%" alt="Bảng mã Morse với tín hiệu tự tạo">

<sub><b>Luyện tập</b> với ô bản điện kéo giãn · <b>Bảng mã</b> với tín hiệu tự tạo</sub>

<img src="screenshots/self-test.png" width="49%" alt="Cấu hình bài kiểm tra hẹn giờ">
<img src="screenshots/progress.png" width="49%" alt="Bảng tiến độ và lịch sử gần đây">

<sub><b>Kiểm tra hẹn giờ</b> · <b>Tiến độ và lịch sử gần đây</b></sub>

<img src="screenshots/calibration.png" width="49%" alt="Màn hình hiệu chỉnh âm thanh">
<img src="screenshots/lan-exam.png" width="49%" alt="Màn hình vào ca thi">

<sub><b>Hiệu chỉnh âm thanh</b> · <b>Ca thi có ký số</b></sub>

<img src="screenshots/settings.png" width="49%" alt="Màn hình cài đặt">
<img src="screenshots/settings-about.png" width="49%" alt="Mục giới thiệu với liên kết repository và bản phát hành">

<sub><b>Cài đặt</b> · <b>Giới thiệu và liên kết phát hành</b></sub>

</div>

## Vì sao chọn Sangmorse?

- **Luyện đúng việc thật** — ưu tiên thu, chấm theo từng ký tự thay vì chỉ một
  điểm đạt/không đạt.
- **Học ở bất cứ đâu** — dữ liệu học viên nằm trên thiết bị; không tài khoản,
  không cloud, không telemetry.
- **Dạy có kiểm chứng** — đề thi giữ đáp án trên server, chỉ phát audio và trả
  kết quả có chữ ký để kiểm tra lại sau.
- **Bền vững** — các package Dart thuần, test tập trung, giao thức có tài liệu và
  bản dựng tái lặp được.

## Điểm nổi bật

- **Timing chính xác** — bảng mã ITU-R M.1677, chuẩn PARIS, giãn cách Farnsworth,
  tổng hợp sine 48 kHz với envelope raised-cosine và xuất WAV 16-bit.
- **Máy thu chân thực** — nhiễu nền, QSB fading, lụt xụt, băng thông IF, méo tiếng
  và hum, tất định theo seed.
- **Luyện có chủ đích** — khung bản điện Việt `=` … `+`, nhóm 5 từ, bảng số tắt,
  ma trận nhầm lẫn, diff từng ký tự, lộ trình Koch, speed ramp và lịch ôn SM-2.
- **Tự kiểm tra** — đề 5–200 nhóm, giới hạn nghe lại, hết giờ tự nộp, so sánh với
  lần trước và tùy chọn hiện đáp án trong lúc làm hoặc sau khi nộp. Ca thi giáo
  viên luôn giữ kín đáp án.
- **Theo dõi nốt đang phát** — khi phát bản điện, đáp án đang hiển thị được tô
  sáng đúng ký tự đang phát, kèm mẫu Morse và tiến trình phát.
- **Ký hiệu tự tạo** — thêm ký tự mới hoặc đổi tín hiệu có sẵn ngay trong Cài đặt
  hoặc từ bảng mã Morse, có cảnh báo trước khi lưu nếu tín hiệu bị trùng. Ký hiệu
  đã đổi có viền vàng và được dùng ngay trong bản điện của bạn.
- **Thi** — dashboard giáo viên, mã vào thi và QR, roster CSV, lệnh trực tiếp,
  kết quả ký Ed25519, chuỗi audit, phúc khảo và báo cáo PDF.
- **Giao diện song ngữ** — chuyển Việt/Anh tức thời và lưu lựa chọn. Mọi màn hình
  đều được phủ, kể cả dashboard giáo viên và luồng thi.
- **Thư viện bản điện** — tạo bản điện ngẫu nhiên, lưu lại, xuất/nhập file `.txt`
  và dùng lại mọi mục cho luyện nghe tự do hoặc bài kiểm tra hẹn giờ.
- **Trải nghiệm chỉn chu** — ô bản điện kéo giãn được, dải nhóm kéo cuộn bằng
  chuột, theme sáng/tối, màn hình chào có logo và chuyển tab có hiệu ứng, điều
  hướng thích ứng, xử lý audio focus an toàn, wakelock khi phát và kiosk mode cho
  ca thi.

## Tải về

Tải bản mới nhất trên
[trang phát hành](https://github.com/GnasValluk/Sangmorse/releases/latest) hoặc
xem [trang giới thiệu](https://gnasvalluk.github.io/Sangmorse/#download) để có
ghi chú theo từng nền tảng. Liên kết trực tiếp từng bản được liệt kê dưới đây.

| Nền tảng | Tệp | Ghi chú |
| --- | --- | --- |
| Windows 10/11 x64 | `Sangmorse-0.2.4-windows-x64.zip` | Giải nén, chạy `Sangmorse\sangmorse_app.exe` |
| Android 6.0+ | `Sangmorse-0.2.4-android.apk` | Cần bật "Cài đặt từ nguồn không xác định" |
| macOS 10.15+ | `Sangmorse-0.2.4-macos.zip` | Giải nén, mở `Sangmorse.app`; lần đầu bấm chuột phải → Open |
| iOS simulator | `Sangmorse-0.2.4-ios-simulator.zip` | Zip chứa `Runner.app` cho Appetize.io hoặc Xcode Simulator |

Checksum, bản cũ và ghi chú chi tiết nằm trên
[trang phát hành](https://github.com/GnasValluk/Sangmorse/releases).

> APK Android được ký bằng debug key để thử nghiệm nội bộ, chưa phát hành lên
> Google Play. Đọc ghi chú phát hành trước khi cài. Artifact iOS dành cho
> simulator; cài lên iPhone/iPad thật cần chứng chỉ Apple Developer và
> provisioning profile.

### Thử iOS không cần máy Mac

1. Push mã nguồn lên GitHub. Workflow **Apple builds** tự chạy; bạn cũng có thể
   bấm chạy tay ở tab **Actions**.
2. Mở run vừa chạy, tải artifact `ios-simulator-app` (file zip chứa
   `Runner.app`).
3. Upload file zip đó lên [Appetize.io](https://appetize.io) và mở app ngay trên
   trình duyệt Windows, Linux hoặc Android.

Workflow **Release** cũng dựng zip iOS simulator này, cùng gói Android, Windows
và macOS, khi push tag `v*` (hoặc chạy tay với tag).

## Cách hoạt động

```text
  Khung soạn / đề thi
          │
          ▼
  morse_core ──► audio_engine ──► app Flutter / client thi
  (bảng mã,       (sine, WAV,      (luyện, tự kiểm tra,
   timing,         máy thu)         thư viện, thi)
   chấm điểm, SRS)
          │
          └────────► exam_protocol ──► exam_server
                     (mã vào thi,     (shelf + WebSocket
                      kết quả ký)      + SQLite)
```

Xem [ARCHITECTURE.md](ARCHITECTURE.md) để biết bản đồ package, luồng dữ liệu,
giao thức thi và mô hình bảo mật.

## Cấu trúc dự án

```text
packages/
  morse_core/        bảng mã ITU, timing, sinh đề, chấm điểm, SRS, bản điện
  audio_engine/      tổng hợp sine, xuất WAV, mô phỏng máy thu sóng ngắn
  exam_protocol/     mã vào thi, seed, kết quả ký, roster CSV, lệnh
  ui_kit/            design token, theme, logo, widget dùng chung
apps/
  sangmorse_app/     app Flutter (Android, Windows, iOS, macOS)
  exam_server/       server thi (shelf HTTP + WebSocket + SQLite)
site/                landing page tĩnh (GitHub Pages, Việt/Anh, sáng/tối)
```

## Yêu cầu

- Flutter **3.41+** / Dart **3.11+**
- Windows: Visual Studio 2022 **Desktop development with C++**
- Android: Android SDK 36, JDK 17
- iOS/macOS: Xcode 16+, CocoaPods và máy chủ macOS

> **Lưu ý Windows:** nếu chưa bật Developer Mode, `flutter pub get` không tạo được
> symlink plugin. Bật Developer Mode (`start ms-settings:developers`) hoặc tạo
> junction trong `apps/sangmorse_app/windows/flutter/ephemeral/.plugin_symlinks`.

## Build và test

```powershell
# Tại thư mục gốc workspace
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze
dart test packages/morse_core
dart test packages/audio_engine
dart test packages/exam_protocol

# Test cần native asset, chạy trong từng package
cd apps/exam_server; dart test
cd packages/ui_kit; flutter test
cd apps/sangmorse_app; flutter test

# Build bản phát hành
cd apps/sangmorse_app
flutter build windows --release
flutter build apk --release
flutter build macos --release
flutter build ios --simulator --debug

# Công cụ phụ trợ
cd packages/audio_engine; dart run tool/render_demo.dart
cd apps/exam_server; dart run bin/server.dart --port 8080 --db exam.sqlite3
```

## Bắt đầu nhanh ca thi

1. Chạy server trên máy chủ lớp:
   `dart run bin/server.dart --port 8080 --db exam.sqlite3`.
2. Trong app mở **Thi → Ca thi**, tạo ca và nhập roster CSV
   (`candidateNo,name`).
3. Chia sẻ mã QR hoặc link `sangmorse://join?...` cho thí sinh.
4. Theo dõi vào thi/nộp bài/mất focus, gửi lệnh trực tiếp rồi xuất CSV hoặc báo
   cáo PDF có ký.

Server giữ đáp án trong bộ nhớ, chỉ phát WAV cho thí sinh và lưu seed ký để các
vấn kiểm tra được sau khi khởi động lại. Server thiết kế cho mạng tin cậy; cần TLS
và xác thực thật trước khi mở ra internet.

## Quyền riêng tư và dữ liệu cục bộ

Sangmorse không tạo tài khoản, không gọi về máy chủ và không có analytics. Tiến
độ, cài đặt và thư viện bản điện được lưu trong thư mục application-support của
hệ điều hành dưới dạng `progress.json`, ghi atomic. Bản điện xuất ra là file
UTF-8 `.txt` thuần trong `Documents/sangmorse/messages`. Kết quả thi nằm trên máy
chủ lớp và trong file PDF/CSV giáo viên chọn lưu. Xem [PRIVACY.md](PRIVACY.md).

## Đóng góp

Rất hoan nghênh báo lỗi và pull request. Vui lòng đọc
[CONTRIBUTING.md](CONTRIBUTING.md) và [Quy tắc ứng xử](CODE_OF_CONDUCT.md) trước.
Vấn đề bảo mật xin gửi theo [SECURITY.md](SECURITY.md), không mở issue công khai.

Bắt đầu dễ dàng: thêm một test, cải thiện chuỗi Việt/Anh hoặc chọn một mục trong
[lộ trình](ROADMAP.md).

## Giấy phép và ghi công

Bản quyền 2026 thuộc các tác giả Sangmorse. Phát hành theo
[Apache License, Version 2.0](LICENSE). Xem [NOTICE](NOTICE) để biết ghi công và
thông báo bên thứ ba.

Dự án lấy cảm hứng từ phần mềm dạy Morse 10 (VB6). Mã Morse ITU là chuẩn quốc tế;
phần triển khai, design system và tài liệu trong kho này là tác phẩm gốc. Tên
**Sangmorse** và biểu tượng ứng dụng dùng để nhận diện dự án; xem
[TRADEMARK.md](TRADEMARK.md).
