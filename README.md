# Sangmorse

Nền tảng huấn luyện thu / phát tín hiệu Morse, viết lại từ phần mềm mẫu **Morse 10 (VB6)** bằng **Flutter + Dart**, hướng tới phát hành đa nền tảng (Android, Windows, iOS, macOS, Linux, Web).

## Tài liệu

- [Kế hoạch phát triển chi tiết](docs/KE_HOACH_SANGMORSE.md) — phân tích bản mẫu, phạm vi, kiến trúc, đặc tả chức năng, UX/UI, dữ liệu, lộ trình, QA, rủi ro.
- [Backlog ưu tiên](docs/BACKLOG.csv) — 71 story, estimate theo ngày công, phase và tiêu chí nghiệm thu.
- [Nhật ký tiến độ](docs/PROGRESS.md) — việc đã làm, bằng chứng kiểm thử, việc kế tiếp.
- [ADR tổng hợp](docs/adr/0001-pham-vi-va-nen-tang.md) — D1–D10 và hệ quả kiến trúc.
- [Kế hoạch Sprint 1](docs/SPRINT_1.md).

## Trạng thái

Đang ở **P0–P4**, đã có lõi Morse hoàn chỉnh, walking skeleton Flutter chạy trên Android + Windows và server thi LAN tối thiểu.

Đã có:

- `packages/morse_core`: bảng mã ITU, chuẩn hóa tiếng Việt, timing PARIS ±1 ms, Farnsworth, sinh bản điện theo seed, chấm điểm Damerau–Levenshtein + ma trận nhầm lẫn + **diff từng ký tự**, Koch, speed ramp, `encodePattern` cho prosign, lịch ôn **SM-2** cho flashcard. **76 test xanh.**
- `packages/audio_engine`: tổng hợp sine 48 kHz, envelope raised-cosine 5 ms, âm thử liên tục cho hiệu chỉnh, xuất WAV 16-bit và đọc thời lượng WAV; đã render 3 file mẫu trong `artifacts/`. **16 test xanh.**
- `packages/ui_kit`: design token navy/teal/amber, theme Material 3 sáng/tối, nút 56 px, bo góc 12–16 px. **2 test xanh.**
- `packages/exam_protocol`: join code Crockford, seed bản điện theo thí sinh bằng HMAC-SHA256, `ExamSpec`, kết quả ký **Ed25519** với canonical bytes, **parse roster CSV** (quote/BOM/header Việt-Anh), **lệnh ca thi** (tạm dừng/tiếp tục/gia hạn/thông báo/kết thúc) và khôi phục khóa ký từ seed. **25 test xanh.**
- `apps/exam_server`: server LAN `shelf` + WebSocket, đáp án chỉ nằm ở server, audio WAV stream, audit nối hash, endpoint tạo ca thi/join/submit/events/**command**/health/public-key/**phúc khảo bài nộp**; **roster CSV** (chỉ SBD trong danh sách được join), **xuất kết quả CSV**, **lưu SQLite** (ca thi, thí sinh, kết quả, audit và khóa ký sống qua restart) và **load test 50 thí sinh join/nộp concurrent**. Test 5 client join → heartbeat → submit → verify chữ ký, audit chống gian lận, **broadcast lệnh + ack**, **khôi phục sau restart** và **phúc khảo trả đáp án + diff + audit**. **12 test xanh.**
- `apps/sangmorse_app`: Android + Windows, màn luyện thu (Farnsworth, tốc độ hiệu dụng đo được, chấm điểm), **tự kiểm tra 5–50 nhóm chữ/số** (hẹn giờ, tự nộp, diff từng ký tự, so sánh lần trước), bảng mã ITU tương tác, màn hiệu chỉnh (âm thử tự dừng, cảnh báo tai nghe, đo độ trễ bằng chạm), **tab Tiến độ** (chuỗi ngày, điểm trung bình, bản đồ ký tự, ký tự yếu, lịch sử, hồ sơ lưu cục bộ), **ôn tập SRS** và **lộ trình Koch**, **màn thi LAN** (nhập/dán/quét QR link ca thi, tải & phát đề từ server, nộp bài, điểm ký Ed25519, watermark SBD, kiosk `FLAG_SECURE`, chặn back, audit mất focus, **nhận lệnh giáo viên qua WebSocket**: tạm dừng, gia hạn, thông báo, kết thúc và tự nộp) và **bảng điều khiển giáo viên** (tạo ca + roster CSV, mã QR/link vào thi, theo dõi vào thi/nộp bài/mất focus, kiểm tra chữ ký Ed25519, gửi lệnh trực tiếp, xuất CSV, **khôi phục phiên sau khi đóng app**, **xuất báo cáo PDF có nhúng font tiếng Việt**, **phúc khảo từng bài với diff ký tự và nhật ký audit**); phát WAV tổng hợp qua SoLoud, giữ màn hình sáng và dừng đúng khi mất audio focus/rút tai nghe. **65 test xanh.**
- Workspace Dart + melos, lint chặt, CI GitHub Actions.

Chưa có:

- Đo latency tuyệt đối/độ trôi audio trên thiết bị Android thật và laptop thật (màn hiệu chỉnh mới đo độ trễ cảm nhận, gồm cả phản xạ tay).
- Kiểm chứng hành vi audio session trong cuộc gọi thật trên Android (đã có xử lý interruption nhưng chưa test thiết bị).
- Kiểm thử quét QR ca thi bằng camera và kiosk `FLAG_SECURE` trên tablet Android thật (quyền camera, ánh sáng yếu, cuộc gọi/cử chỉ hệ thống).
- Chuyển tiến độ luyện tập từ JSON sang Drift/SQLite khi lịch sử lớn, kèm backup `.sgb`.

> Ghi chú Windows: nếu Developer Mode đang tắt, `flutter pub get` không tạo được symlink plugin. Bật Developer Mode (`start ms-settings:developers`) hoặc tạo junction trong `apps/sangmorse_app/windows/flutter/ephemeral/.plugin_symlinks` như ghi trong `docs/PROGRESS.md`.

## Quyết định đã chốt (07/12/2026)

- D1 — v1.0 chỉ thu + thi LAN, luyện phát để v1.1.
- D2 — iOS dời sang v1.1; v1.0 phát hành Android + Windows.
- D3 — offline + LAN server, cloud để v1.1.
- D4 — phục vụ cả trung tâm/quân sự và ham radio.
- D5 — tiếng Việt + tiếng Anh.
- D6 — miễn phí core + license trường/đơn vị, không quảng cáo.
- D7 — 16 tuần với 2 dev.
- D8 — được dùng lại toàn bộ tài liệu/âm thanh bản mẫu (ghi nguồn).
- D9 — baseline ATTT: local-first, đáp án thi ở server, ký Ed25519, audit append-only.
- D10 — thi trên Android tablet + Windows laptop.

## Lệnh thường dùng

```powershell
dart pub get                                   # workspace root
dart analyze
dart test packages/morse_core
dart test packages/audio_engine
dart test packages/exam_protocol
cd apps/exam_server; dart test   # chạy trong package để build native sqlite3
cd packages/ui_kit; flutter test
cd apps/sangmorse_app; flutter test
cd apps/sangmorse_app; flutter build windows --debug
cd apps/sangmorse_app; flutter build apk --debug
cd packages/audio_engine; dart run tool/render_demo.dart   # render artifacts/*.wav
cd apps/exam_server; dart run bin/server.dart --port 8080 --db exam.sqlite3
```

## Bước tiếp theo

1. Chạy app trên 1 Android tablet + 1 laptop Windows, đo latency tuyệt đối và độ trôi của SoLoud (E2-02); đối chiếu với số đo trên màn Hiệu chỉnh.
2. Thử ngắt âm thanh thật: rút tai nghe và nhận cuộc gọi khi đang phát để xác nhận player dừng và phát lại được sau đó (E2-09).
3. Kiểm thử quét QR ca thi bằng camera và kiosk `FLAG_SECURE` trên tablet Android thật (E5-03/E5-06).
4. Chuyển tiến độ luyện tập sang Drift/SQLite, thêm backup `.sgb`, khi lịch sử lớn (E0-04); bổ sung đăng nhập/TLS cho server và kiểm thử phúc khảo/PDF trên dữ liệu ca thi thật.
