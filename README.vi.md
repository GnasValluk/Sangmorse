<div align="center">

# Sangmorse

**Nghe được. Chép được. Thành thạo.**

Nền tảng luyện thu tín hiệu Morse và tổ chức thi trên mạng LAN, viết lại từ phần
mềm mẫu **Morse 10 (VB6)** bằng **Flutter + Dart**.

[![CI](https://github.com/GnasValluk/Sangmorse/actions/workflows/ci.yml/badge.svg)](https://github.com/GnasValluk/Sangmorse/actions/workflows/ci.yml)
[![Bản phát hành](https://img.shields.io/github/v/release/GnasValluk/Sangmorse?sort=semver)](https://github.com/GnasValluk/Sangmorse/releases/latest)
[![Giấy phép](https://img.shields.io/badge/gi%E1%BA%A5y%20ph%C3%A9p-Apache%202.0-blue.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-3.41%2B-02569B?logo=flutter)](https://flutter.dev)

[English](README.md) · [Tiếng Việt](README.vi.md)

</div>

---

## Tổng quan

Sangmorse luyện đúng kỹ năng cốt lõi của người làm vô tuyến: chép lại điều mình
nghe. Ứng dụng sinh bản điện Morse tái lập được theo seed, phát bằng bộ tính
thời gian chuẩn PARIS, mô phỏng máy thu sóng ngắn, chấm từng ký tự và có thể tổ
chức trọn một ca thi LAN với kết quả được ký số.

Bản phát hành hiện tại là **0.1.5** cho **Android** và **Windows x64**. Toàn bộ
mã nguồn nằm trong workspace Dart/Flutter để dùng chung lõi cho app, server thi
LAN và các công cụ dòng lệnh.

## Điểm nổi bật

- **Timing chính xác** — bảng mã ITU-R M.1677, chuẩn PARIS, giãn cách Farnsworth,
  tổng hợp sine 48 kHz với envelope raised-cosine và xuất WAV 16-bit.
- **Máy thu chân thực** — nhiễu nền, QSB fading, lẹt xẹt, băng thông IF, méo
  tiếng và hum, tất định theo seed.
- **Luyện có chủ đích** — khung bản điện Việt `=` … `+`, nhóm 5 từ, bảng số tắt,
  ma trận nhầm lẫn, diff từng ký tự, lộ trình Koch, speed ramp và lịch ôn SM-2.
- **Tự kiểm tra** — đề 5–50 nhóm, giới hạn nghe lại, hết giờ tự nộp, so sánh
  với lần trước và tùy chọn hiện đáp án trong lúc làm hoặc sau khi nộp. Ca thi
  giáo viên mở trên LAN luôn giữ kín đáp án.
- **Theo dõi nốt đang phát** — khi phát bản điện, app tô sáng ký tự hiện tại,
  hiện mẫu Morse và tiến trình phát.
- **Thi LAN** — dashboard giáo viên, join code và QR, roster CSV, lệnh trực
  tiếp, kết quả ký Ed25519, chuỗi audit, phúc khảo và báo cáo PDF.
- **Song ngữ** — chuyển Việt/Anh ngay trong app, lựa chọn được ghi nhớ.
- **Thư viện bản điện** — tạo bài ngẫu nhiên, lưu vào thư viện và xuất/nhập file
  `.txt` thuần văn bản.
- **Trải nghiệm chỉn chu** — theme sáng/tối, điều hướng responsive, xử lý audio
  focus an toàn, giữ màn hình sáng khi phát và kiosk khi thi.

## Tải về

| Nền tảng | Tệp | Ghi chú |
| --- | --- | --- |
| Windows 10/11 x64 | `Sangmorse-0.1.5-windows-x64.zip` | Giải nén, chạy `Sangmorse\sangmorse_app.exe` |
| Android | `Sangmorse-0.1.5-android.apk` | Cần bật “Cài đặt từ nguồn không xác định” |

Xem [trang phát hành](https://github.com/GnasValluk/Sangmorse/releases) để tải
bản cũ, checksum và ghi chú chi tiết.

## Cấu trúc dự án

```text
packages/
  morse_core/        bảng mã ITU, timing, sinh đề, chấm điểm, SRS, bản điện
  audio_engine/      tổng hợp sine, xuất WAV, mô phỏng máy thu sóng ngắn
  exam_protocol/     join code, seed, kết quả ký số, roster CSV, lệnh ca thi
  ui_kit/            design token, theme, logo, widget dùng chung
apps/
  sangmorse_app/     ứng dụng Flutter (Android, Windows, desktop, web)
  exam_server/       server thi LAN (shelf HTTP + WebSocket + SQLite)
docs/                ghi chú kiến trúc và quyết định kỹ thuật (cục bộ)
```

## Yêu cầu

- Flutter **3.41+** / Dart **3.11+**
- Windows: Visual Studio 2022 **Desktop development with C++**
- Android: Android SDK 36, JDK 17

> **Ghi chú Windows:** nếu Developer Mode đang tắt, `flutter pub get` không tạo
> được symlink plugin. Bật Developer Mode (`start ms-settings:developers`) hoặc
> tạo junction trong `apps/sangmorse_app/windows/flutter/ephemeral/.plugin_symlinks`.

## Build và kiểm thử

```powershell
# Tại thư mục gốc workspace
dart pub get
dart analyze
dart test packages/morse_core
dart test packages/audio_engine
dart test packages/exam_protocol

# Test cần native asset phải chạy trong package
cd apps/exam_server; dart test
cd packages/ui_kit; flutter test
cd apps/sangmorse_app; flutter test

# Build bản phát hành
cd apps/sangmorse_app
flutter build windows --release
flutter build apk --release

# Công cụ phụ trợ
cd packages/audio_engine; dart run tool/render_demo.dart
cd apps/exam_server; dart run bin/server.dart --port 8080 --db exam.sqlite3
```

## Bắt đầu nhanh ca thi LAN

1. Chạy server trên máy chủ lớp:
   `dart run bin/server.dart --port 8080 --db exam.sqlite3`.
2. Trong app mở **Thi LAN → Ca thi LAN**, tạo ca và nhập roster CSV
   (`candidateNo,name`).
3. Chia sẻ mã QR hoặc link `sangmorse://join?...` cho thí sinh.
4. Theo dõi vào thi/nộp bài/mất focus, gửi lệnh trực tiếp rồi xuất CSV hoặc báo
   cáo PDF có ký số.

Server giữ đáp án trong bộ nhớ, chỉ phát WAV cho thí sinh và lưu seed ký để
chữ ký cũ vẫn kiểm tra được sau khi khởi động lại. Server thiết kế cho LAN tin
cậy; cần TLS và xác thực thật trước khi mở ra internet.

## Dữ liệu cục bộ

App lưu tiến độ, cài đặt và thư viện bản điện trong thư mục application-support
của hệ điều hành dưới dạng `progress.json`, ghi atomic. Bản điện xuất ra là file
UTF-8 `.txt` thuần trong `Documents/sangmorse/messages`, có thể sao lưu, sửa
hoặc chia sẻ bằng bất kỳ trình soạn thảo nào.

## Đóng góp

Rất hoan nghênh báo lỗi và pull request. Vui lòng đọc
[CONTRIBUTING.md](CONTRIBUTING.md) và [Quy tắc ứng xử](CODE_OF_CONDUCT.md)
trước. Vấn đề bảo mật xin gửi theo [SECURITY.md](SECURITY.md), không mở issue
công khai.

## Giấy phép

Bản quyền 2026 thuộc các tác giả Sangmorse. Phát hành theo
[Apache License, Version 2.0](LICENSE). Xem [NOTICE](NOTICE) để biết ghi công.

Dự án lấy cảm hứng từ phần mềm dạy Morse 10 (VB6). Mã Morse ITU là chuẩn quốc tế;
phần triển khai, design system và tài liệu trong kho này là tác phẩm gốc.
