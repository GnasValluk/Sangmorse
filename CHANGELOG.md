# Changelog

All notable changes to Sangmorse are documented here. Each entry is provided in
English and Vietnamese. The format follows [Keep a Changelog](https://keepachangelog.com/)
and the project follows [Semantic Versioning](https://semver.org/).

Mọi thay đổi đáng chú ý được ghi ở đây bằng cả tiếng Anh và tiếng Việt.

## [0.1.6] — 2026-12-08

### Added / Thêm mới

- **Custom symbols** — the Settings tab can add new characters or change the
  dot-dash signal of any built-in character. Invalid symbols and patterns are
  rejected, and a duplicate-signal warning requires confirmation before saving.
  **Ký hiệu tự tạo** — tab Cài đặt cho phép thêm ký tự mới hoặc đổi tín hiệu
  chấm-gạch của ký tự có sẵn. Ký hiệu/tín hiệu không hợp lệ bị từ chối, và cảnh
  báo trùng tín hiệu phải xác nhận trước khi lưu.
- **Persisted overrides** — custom symbols are stored with the learner profile and
  used by the trainer, self-test, Koch progression, SRS deck and every playback
  path.
  **Lưu thay đổi** — ký hiệu tự tạo được lưu cùng hồ sơ và dùng trong màn luyện,
  tự kiểm tra, lộ trình Koch, bộ ôn SRS và mọi luồng phát.

### Changed / Thay đổi

- **In-place playback highlighting** — the answer now highlights the character
  currently being keyed directly in the transmission text. The separate
  auto-scrolling character strip was removed.
  **Tô sáng ngay trong đáp án** — đáp án tô sáng đúng ký tự đang phát ngay trong
  nội dung bản điện. Dải ký tự tự cuộn riêng đã được bỏ.
- Version bumped to `0.1.6+6`.
  Nâng phiên bản lên `0.1.6+6`.

### Fixed / Sửa lỗi

- Receiver audio no longer jumps between noticeably loud and quiet passages: the
  AGC range, fading depth and receiver gain were tightened, and marked elements
  are normalized back to the configured amplitude after the radio simulation.
  Âm thanh máy thu không còn lúc to lúc nhỏ rõ rệt: biên AGC, độ sâu fading và
  gain máy thu được thu hẹp, và các phần tử có tín hiệu được chuẩn hóa về biên độ
  đã cấu hình sau khi mô phỏng vô tuyến.
- Abbreviated numerals `3` and `7` now keep their full ITU patterns (`...--` and
  `--...`) instead of being shortened.
  Số tắt `3` và `7` nay giữ nguyên mẫu ITU đầy đủ (`...--` và `--...`) thay vì bị
  rút gọn.



### Added / Thêm mới

- **Settings tab** — a dedicated settings screen reachable from the gear icon in
  the top app bar and the navigation rail/bar.
  **Tab cài đặt** — màn cài đặt riêng, mở bằng icon bánh răng trên thanh trên
  và từ thanh điều hướng.
- **Runtime language switch** — Vietnamese and English for the app chrome, home
  trainer, progress dashboard, settings and transmission library; the choice is
  persisted with the learner profile.
  **Chuyển ngôn ngữ tức thời** — Việt/Anh cho khung app, màn luyện, tiến độ, cài
  đặt và thư viện bản điện; lựa chọn được lưu cùng hồ sơ.
- **Random transmissions** — generate a fresh bản điện from the composer with one
  tap.
  **Bản điện ngẫu nhiên** — tạo bản điện mới ngay trong khung soạn với một nút.
- **Transmission library** — save transmissions, reuse them later, and export or
  import plain UTF-8 `.txt` files under `Documents/sangmorse/messages`.
  **Thư viện bản điện** — lưu, dùng lại và xuất/nhập file `.txt` UTF-8 trong
  `Documents/sangmorse/messages`.
- **Live character tracking** — while a transmission is keyed, the trainer shows
  the current character, its Morse pattern, a progress bar and a highlighted
  character strip.
  **Theo dõi nốt đang phát** — khi phát bản điện, màn luyện hiển thị ký tự hiện
  tại, mẫu Morse, thanh tiến trình và dải ký tự được tô sáng.
- **Test answer options** — a self-test can reveal the answer during the timer
  and/or after submitting. Teacher-hosted LAN exams never reveal answers.
  **Tùy chọn đáp án bài thi** — bài tự kiểm tra có thể hiện đáp án trong lúc làm
  và/hoặc sau khi nộp. Ca thi giáo viên mở trên LAN luôn giữ kín đáp án.
- **Branded launcher icons** — the in-app logo is now the Android adaptive icon,
  the Windows `.ico` and the launch screen mark.
  **Biểu tượng ứng dụng** — logo trong app nay là icon thích ứng Android, file
  `.ico` Windows và ảnh màn hình khởi động.
- **Repository polish** — Apache 2.0 license, NOTICE, bilingual README,
  architecture/privacy/trademark/roadmap/support documents, changelog, security
  policy, contribution guide, code of conduct, citation metadata and GitHub
  issue/PR templates.
  **Hoàn thiện kho mã** — giấy phép Apache 2.0, NOTICE, README song ngữ, tài liệu
  kiến trúc/quyền riêng tư/nhãn hiệu/lộ trình/hỗ trợ, changelog, chính sách bảo
  mật, hướng dẫn đóng góp, quy tắc ứng xử, metadata trích dẫn và mẫu issue/PR.
- **Complete bilingual coverage** — the self-test, LAN exam client and teacher
  dashboard are now fully Vietnamese/English, including dialogs, validation,
  tables, review view and export messages.
  **Phủ song ngữ đầy đủ** — màn tự kiểm tra, client thi LAN và dashboard giáo viên
  nay hoàn toàn Việt/Anh, gồm hộp thoại, kiểm tra nhập liệu, bảng, phúc khảo và
  thông báo xuất file.

### Changed / Thay đổi

- Version bumped to `0.1.5+5`.
  Nâng phiên bản lên `0.1.5+5`.

### Fixed / Sửa lỗi

- Settings edited from the new tab now propagate to the training screen
  immediately.
  Cài đặt sửa từ tab mới được áp dụng tức thì ở màn luyện tập.
- Android release builds now declare `INTERNET` and allow cleartext HTTP so LAN
  exams work on API 28+ devices.
  Bản Android release nay khai báo quyền `INTERNET` và cho phép HTTP cleartext
  để thi LAN hoạt động trên thiết bị API 28+.
- The language selector and every translated screen keep their chosen language
  after navigating away and back.
  Bộ chọn ngôn ngữ và mọi màn hình đã dịch giữ đúng ngôn ngữ sau khi chuyển màn.

### Verification / Kiểm chứng

- `dart analyze`: clean; 242 tests pass across `morse_core` (91),
  `audio_engine` (29), `exam_protocol` (27), `exam_server` (12), `ui_kit` (5)
  and `sangmorse_app` (78).
  `dart analyze`: sạch; 242 test xanh trên toàn bộ package và app.


## [0.1.4] — 2026-12-08

### Added / Thêm mới

- Dark theme with `ThemeModeController`/`ThemeModeScope` and a light/dark toggle
  on every screen; the preference is persisted.
  Theme tối với `ThemeModeController`/`ThemeModeScope` và nút chuyển sáng/tối
  trên mọi màn hình; lựa chọn được lưu lại.
- New quiet radio-console palette: warm paper/ink light theme, charcoal dark
  theme, green accent and amber signal.
  Bảng màu bảng điều khiển vô tuyến mới: giấy/mực ấm cho theme sáng, than cho
  theme tối, điểm nhấn xanh và amber tín hiệu.

### Changed / Thay đổi

- Redesigned home trainer, settings sheet, signal indicators and metric chips.
  Thiết kế lại màn luyện, sheet cài đặt, chỉ báo tín hiệu và chip thông số.
- Richer shortwave receiver chain: 2-pole IF filter, resonant static, low rumble,
  multipath QSB flutter, crackle tails and gentle AGC pumping.
  Chuỗi máy thu sóng ngắn phong phú hơn: lọc IF 2 cực, nền tĩnh cộng hưởng,
  rumble tần thấp, QSB đa đường, đuôi crackle và AGC bơm nhẹ.

## [0.1.3] — 2026-12-08

### Added / Thêm mới

- Light ambient redesign with a dedicated shortwave receiver panel.
  Thiết kế lại giao diện sáng với bảng máy thu sóng ngắn riêng.

## [0.1.2] — 2026-12-08

### Changed / Thay đổi

- Redesigned training experience, bản điện framing and numeral styles.
  Thiết kế lại trải nghiệm luyện, khung bản điện và kiểu số.

## [0.1.0] — 2026-12-08

### Added / Thêm mới

- First public build for Android and Windows.
  Bản phát hành công khai đầu tiên cho Android và Windows.
- ITU alphabet, PARIS timing, Farnsworth, generation, scoring, Koch, SRS, audio
  synthesis and WAV export.
  Bảng mã ITU, timing PARIS, Farnsworth, sinh đề, chấm điểm, Koch, SRS, tổng hợp
  âm thanh và xuất WAV.
- LAN exam server and client with signed results and audit chain.
  Server và client thi LAN với kết quả ký số và chuỗi audit.
