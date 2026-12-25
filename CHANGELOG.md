# Changelog

All notable changes to Sangmorse are documented here. Each entry is provided in
English and Vietnamese. The format follows [Keep a Changelog](https://keepachangelog.com/)
and the project follows [Semantic Versioning](https://semver.org/).

Mọi thay đổi đáng chú ý được ghi ở đây bằng cả tiếng Anh và tiếng Việt.

## [0.2.6] - 2026-12-25

### Changed / Thay đổi

- **Four-tab navigation and merged exam/progress** — Calibration moved into
  Settings; Exam and Progress now share one tab with a segmented switch that is
  hidden and locked to the exam view during an active exam session. The teacher
  shortcut moved into that combined tab.
  **Điều hướng bốn thẻ và gộp Thi với Tiến độ** — Hiệu chỉnh được chuyển vào
  Cài đặt; Thi và Tiến độ dùng chung một thẻ với nút chuyển đoạn, tự ẩn và khóa
  ở màn thi khi ca thi đang diễn ra. Lối tắt giáo viên chuyển sang thẻ này.
- **Focused Train screen** — the composer is now **Compose** / **Soạn điện**;
  redundant headers, subtitles and card copy were removed, compact side padding
  was reduced, and the teacher tile was dropped from the practice card.
  **Màn Luyện tập gọn hơn** — khung soạn đổi tên thành **Soạn điện**; bỏ tiêu
  đề, mô tả và nội dung thẻ thừa, giảm lề hai bên trên màn hẹp và bỏ mục giáo
  viên khỏi thẻ luyện tập.
- **Five groups per row on phones** — the bản điện group display is a fixed
  five-column grid (five groups of five characters per row, with `=` and `+`
  rendered separately) instead of a horizontally scrolling ribbon.
  **Năm nhóm mỗi dòng trên điện thoại** — phần hiển thị nhóm của bản điện là
  lưới cố định năm cột (năm nhóm, mỗi nhóm năm ký tự mỗi dòng, dấu `=` và `+`
  hiển thị riêng) thay cho dải cuộn ngang.
- **Editable transmission library** — added an add-new action and an edit
  content action (name and text dialog) to the library while keeping save,
  import, export and reuse flows.
  **Thư viện bản điện có thể sửa** — thêm nút thêm mới và sửa nội dung (hộp
  thoại tên và nội dung) trong thư viện, giữ nguyên các luồng lưu, nhập, xuất
  và dùng lại.
- **Condensed secondary screens** — tighter compact layouts and shorter text on
  self-test, settings, alphabet, progress and exam; exam candidate number and
  full name fields stack on narrow screens.
  **Các màn phụ gọn hơn** — bố cục thu gọn và chữ ngắn hơn ở tự kiểm tra, cài
  đặt, bảng mã, tiến độ và bài thi; ô số báo danh và họ tên xếp chồng trên màn
  hình hẹp.

### Fixed / Sửa lỗi

- **Playback survives notification and system sounds** — transient duck events
  are ignored, `androidWillPauseWhenDucked` is disabled, and the audio session
  is restored when a true interruption ends while still active. Phone calls and
  unplugged headphones still stop playback safely.
  **Phát lại không bị ngắt bởi thông báo và âm hệ thống** — bỏ qua sự kiện
  giảm âm tạm thời (duck), tắt `androidWillPauseWhenDucked`, và khôi phục
  phiên âm thanh khi ngắt thật kết thúc trong lúc vẫn đang hoạt động. Cuộc gọi
  và rút tai nghe vẫn dừng phát an toàn.
- **Stable volume** — SoLoud initialization is serialized, and global and
  per-voice volume are reset to unity on init and on every new voice.
  **Âm lượng ổn định** — khởi tạo SoLoud được tuần tự hóa, âm lượng chung và
  từng giọng được đặt lại về mức 1 khi khởi tạo và cho mỗi giọng mới.
- Version bumped to `0.2.6+19`.
  Nâng phiên bản lên `0.2.6+19`.

### Verification / Kiểm chứng

- `flutter analyze`: clean.
- All 120 app tests pass, including new coverage for the combined tab,
  calibration inside Settings, library add/edit, and the five-groups-per-row
  phone layout.
  Toàn bộ 120 kiểm thử ứng dụng đạt, gồm kiểm thử mới cho thẻ hợp nhất, hiệu
  chỉnh trong Cài đặt, thêm/sửa thư viện và lưới năm nhóm mỗi dòng trên điện
  thoại.

## [0.2.5] - 2026-12-18

### Fixed / Sửa lỗi

- **Calibrated speed now sticks to the transmission** — on the practice screen,
  changing the composer text, switching numeral style, loading a library item or
  starting quick practice now preserves the real characters-per-minute rate.
  For example, choosing `125 chữ/phút` and then pasting abbreviated digits sends
  about 125 characters per minute instead of drifting to ~95 or ~117, and quick
  practice targets stay at 125 instead of falling to ~86 or ~117. The header,
  calibration notes, settings sheet and practice metrics all follow the audio
  that is actually playing.
  **Tốc độ đã hiệu chỉnh bám đúng bản điện** — ở màn luyện nghe, khi sửa nội dung
  ô soạn, đổi kiểu số, nạp mục từ thư viện hoặc bắt đầu luyện nhanh, tốc độ ký tự
  mỗi phút thực tế được giữ nguyên. Ví dụ chọn `125 chữ/phút` rồi dán số tắt sẽ
  phát khoảng 125 ký tự mỗi phút thay vì lệch xuống ~95 hoặc ~117; đề luyện nhanh
  cũng giữ 125 thay vì tụt xuống ~86 hoặc ~117. Tiêu đề, ghi chú hiệu chỉnh, bảng
  cài đặt và chỉ số luyện tập đều theo đúng âm thanh đang phát.
- **Live controls stay on the practice target** — adjusting speed or tone while a
  generated practice target is playing now hands off the remaining characters of
  that target instead of the composer preview.
  **Điều khiển trực tiếp bám đúng đề luyện** — khi chỉnh tốc độ hoặc âm sắc lúc
  đề luyện nhanh đang phát, phần còn lại của chính đề đó được chuyển tiếp thay vì
  nội dung ô soạn.
- Version bumped to `0.2.5+18`.
  Nâng phiên bản lên `0.2.5+18`.

### Verification / Kiểm chứng

- `flutter analyze`: clean.
- Added widget regression tests for preserving `125 chữ/phút` across pasted
  abbreviated digits, digit-style switches, quick practice and live speed
  changes; the `morse_core` and app test suites pass.
  Thêm kiểm thử widget cho việc giữ `125 chữ/phút` khi dán số tắt, đổi kiểu số,
  luyện nhanh và đổi tốc độ trực tiếp; bộ kiểm thử `morse_core` và ứng dụng đều
  đạt.

## [0.2.4] — 2026-12-17

### Added / Thêm mới

- **Content-aware speed calibration** — characters per minute are now measured
  from the real Morse timing of what is being sent: letters, full digits,
  abbreviated digits (“số tắt”), mixed text and punctuation, including the
  `=` / `+` framing markers, group gaps and slowed signals. A 25 WPM abbreviated
  digit drill now shows its true rate instead of `125` CPM.
  **Hiệu chỉnh tốc độ theo nội dung** — số ký tự mỗi phút giờ được tính từ thời
  lượng Morse thật của nội dung đang phát: chữ, số đầy đủ, số tắt, chữ và số xen
  kẽ, dấu câu, kể cả mốc `=` / `+`, khoảng cách nhóm và tín hiệu làm chậm. Bài
  luyện số tắt 25 WPM giờ hiển thị đúng tốc độ thật thay vì `125` CPM.
- **Calibration notes in the UI** — practice, self-test, settings, Koch,
  progress and LAN exam/teacher screens show a short bilingual note explaining
  which content profile the displayed speed is calibrated for and the
  equivalent keying speed. When Farnsworth spacing is enabled the note also
  states the actual listening rate.
  **Ghi chú hiệu chỉnh trong giao diện** — các màn luyện nghe, tự kiểm tra, cài
  đặt, Koch, tiến độ và thi LAN/giáo viên hiển thị ghi chú song ngữ ngắn giải
  thích tốc độ đang hiển thị được hiệu chỉnh cho loại nội dung nào và tương
  đương bao nhiêu tốc độ ký hiệu. Khi bật giãn cách Farnsworth, ghi chú cũng nêu
  tốc độ nghe thực tế.

### Changed / Thay đổi

- **Sliders show calibrated CPM** — speed sliders in practice, self-test,
  settings and live controls display and accept calibrated characters per minute
  while keeping keying WPM internally. The self-test keeps the displayed CPM when
  the content type, digit style or group layout changes.
  **Thanh trượt hiển thị CPM đã hiệu chỉnh** — thanh trượt tốc độ ở luyện nghe,
  tự kiểm tra, cài đặt và điều khiển trực tiếp hiển thị và nhận số ký tự mỗi
  phút đã hiệu chỉnh trong khi vẫn giữ WPM ký hiệu ở bên trong. Tự kiểm tra giữ
  nguyên CPM hiển thị khi đổi loại nội dung, kiểu số hoặc bố cục nhóm.
- **Farnsworth effective rate** — the effective readout uses the measured
  schedule pace, so it matches the audio even for dense digits and slowed
  signals.
  **Tốc độ hiệu dụng Farnsworth** — chỉ số hiệu dụng dùng tốc độ đo từ lịch phát,
  khớp với âm thanh ngay cả với số dày hoặc tín hiệu làm chậm.
- Core API additions: `SpeedCalibration`, `calibrationForText`,
  `calibrationForMessageConfig`, `ScheduleResult.effectiveCpm`, and a
  `cpmPerWpm` override in `ui_kit` speed formatting.
  Bổ sung API lõi: `SpeedCalibration`, `calibrationForText`,
  `calibrationForMessageConfig`, `ScheduleResult.effectiveCpm` và tham số
  `cpmPerWpm` cho định dạng tốc độ trong `ui_kit`.
- Version bumped to `0.2.4+17`.
  Nâng phiên bản lên `0.2.4+17`.

### Verification / Kiểm chứng

- `flutter analyze`: clean.
- New unit and widget tests cover text/config calibration, calibrated
  formatting, slider/readout updates and the calibration note across practice,
  self-test, exam, teacher and Koch screens; the `morse_core`, `ui_kit` and app
  test suites pass.
  Có thêm kiểm thử đơn vị và widget cho hiệu chỉnh văn bản/cấu hình, định dạng
  đã hiệu chỉnh, cập nhật thanh trượt/chỉ số và ghi chú hiệu chỉnh ở các màn
  luyện nghe, tự kiểm tra, thi, giáo viên và Koch; bộ kiểm thử `morse_core`,
  `ui_kit` và ứng dụng đều đạt.

## [0.2.3] — 2026-12-11

### Added / Thêm mới

- **Dual-use library actions** — every saved item now offers both “Luyện nghe”
  and “Tự kiểm tra”. A saved self-test can be loaded into free practice without
  starting its timer, and any plain transmission or custom script can be loaded
  into the timed self-test as its target.
  **Thư viện dùng được cả hai chế độ** — mỗi mục đã lưu có cả nút “Luyện nghe” và
  “Tự kiểm tra”. Bài tự kiểm tra đã lưu có thể nạp vào luyện nghe tự do mà không
  chạy đồng hồ; mọi bản điện thường hoặc kịch bản tự soạn đều có thể nạp làm đề
  cho bài kiểm tra hẹn giờ.
- **Practice hand-back from the self-test** — choosing “Luyện nghe” in the
  self-test library closes the test and puts the saved text back in the practice
  composer.
  **Trả bài về luyện nghe từ tự kiểm tra** — chọn “Luyện nghe” trong thư viện của
  màn tự kiểm tra sẽ đóng bài kiểm tra và đưa nội dung đã lưu về ô soạn ở màn
  luyện.

### Changed / Thay đổi

- **No automatic mode switch** — using a saved self-test from the practice
  library no longer opens the timer by itself; the learner picks the mode
  explicitly. Saved setup is still restored when “Tự kiểm tra” is chosen.
  **Không tự đổi chế độ** — dùng bài tự kiểm tra đã lưu ở thư viện màn luyện
  không còn tự mở đồng hồ; người học chọn chế độ rõ ràng. Cấu hình đã lưu vẫn
  được khôi phục khi chọn “Tự kiểm tra”.
- Version bumped to `0.2.3+16`.
  Nâng phiên bản lên `0.2.3+16`.

### Verification / Kiểm chứng

- `flutter analyze`: clean.
- New widget coverage for using a saved self-test in practice, loading a plain
  transmission as a test, and handing a library item back to practice; the full
  app suite passes.
  Có thêm kiểm thử widget cho việc dùng bài tự kiểm tra ở chế độ luyện, nạp bản
  điện thường làm bài kiểm tra và trả mục thư viện về luyện nghe; toàn bộ bộ kiểm
  thử của ứng dụng đều đạt.

## [0.2.2] — 2026-12-11

### Added / Thêm mới

- **Save self-tests to the library** — the timed self-test now has a “Lưu đề”
  button while running and on the result screen. It stores the exact target plus
  the groups, clock, replays, content type, speed and tone, and shows a
  “Tự kiểm tra” badge in the library.
  **Lưu bài tự kiểm tra vào thư viện** — bài kiểm tra hẹn giờ có nút “Lưu đề” khi
  đang làm và ở màn kết quả. Nút lưu đúng đề cùng số nhóm, thời gian, số lần nghe
  lại, kiểu nội dung, tốc độ và âm sắc; mục đã lưu có nhãn “Tự kiểm tra” trong
  thư viện.
- **Load a saved test back into the self-test** — the setup screen has a
  “Thư viện” button. Choosing a saved test restores its target and setup; from
  the home library, the same action opens the timed test with that target ready.
  **Nạp lại bài đã lưu vào tự kiểm tra** — màn cấu hình có nút “Thư viện”. Chọn
  một bài đã lưu sẽ khôi phục đề và thông số; từ thư viện ở màn luyện, thao tác
  này mở luôn bài kiểm tra hẹn giờ với đề đã nạp.

### Changed / Thay đổi

- **Self-test setup is remembered** — groups, duration, replays, content type,
  speed, tone and digit style are saved as you adjust them, so leaving the screen
  no longer resets the next test to defaults.
  **Ghi nhớ cấu hình tự kiểm tra** — số nhóm, thời gian, số lần nghe lại, kiểu
  nội dung, tốc độ, âm sắc và kiểu số được lưu ngay khi chỉnh, nên rời màn hình
  không còn phải cài lại từ đầu ở lần sau.
- **Library entries show test details** — saved self-tests list their groups,
  clock and replay allowance next to the date.
  **Thư viện hiện thông số bài** — bài tự kiểm tra đã lưu hiển thị số nhóm, thời
  gian và số lần nghe lại cạnh ngày lưu.
- Version bumped to `0.2.2+15`.
  Nâng phiên bản lên `0.2.2+15`.

### Verification / Kiểm chứng

- `dart analyze`: clean.
- New widget and model coverage for saving, loading and restoring self-test
  setup, plus the existing suite.
  Có thêm kiểm thử widget và model cho việc lưu, nạp và khôi phục cấu hình tự
  kiểm tra, cùng toàn bộ bộ kiểm thử hiện có.

## [0.2.1] — 2026-12-11

> Re-released as `0.2.1+14` with a cleaner live-control layout and one-unit
> speed steps. The `v0.2.1` tag and download names are unchanged.
> Phát hành lại dưới dạng `0.2.1+14` với bố cục chỉnh trực tiếp gọn hơn và tăng
> tốc độ từng đơn vị. Thẻ `v0.2.1` và tên tệp tải xuống được giữ nguyên.

### Added / Thêm mới

- **Speed unit setting** — speeds are now shown in one chosen unit instead of
  both WPM and characters per minute. Choose `Chữ/phút` (default) or `WPM` in
  Settings; every readout follows it, including the home card, Morse table,
  self-test, Koch progress and exam cards.
  **Cài đặt đơn vị tốc độ** — tốc độ nay chỉ hiển thị theo một đơn vị đã chọn
  thay vì cả WPM lẫn chữ/phút. Chọn `Chữ/phút` (mặc định) hoặc `WPM` trong Cài
  đặt; mọi nơi đều theo đơn vị này, gồm thẻ luyện, bảng Morse, tự kiểm tra, tiến
  độ Koch và thẻ bài thi.
- **Live control style** — the live speed and tone adjustments can be shown as
  sliders or as minus/value/plus buttons. The compact button layout is the
  default and centres the value between the two buttons.
  **Kiểu chỉnh khi phát** — phần chỉnh tốc độ và âm sắc trực tiếp có thể hiển thị
  dạng thanh trượt hoặc nút trừ/giá trị/cộng. Kiểu nút gọn là mặc định và đặt giá
  trị ở giữa hai nút.
- **Self-test card visibility** — the practice card can hide its embedded quick
  self-test while keeping the timed-test and exam shortcuts. `Tự động` (default)
  hides it on phones and shows it on wide screens; `Hiện` and `Ẩn` override this.
  **Hiện thẻ tự kiểm tra** — thẻ luyện có thể ẩn phần tự kiểm tra nhanh bên trong
  mà vẫn giữ lối vào bài kiểm tra hẹn giờ và bài thi. `Tự động` (mặc định) ẩn
  trên điện thoại và hiện trên màn hình rộng; `Hiện` và `Ẩn` ghi đè lựa chọn này.

### Changed / Thay đổi

- **Phones start with the compact practice card** — by default, mobile only
  shows “Bài kiểm tra hẹn giờ” and the exam entry instead of the embedded
  self-test steps.
  **Điện thoại bắt đầu với thẻ luyện gọn** — mặc định trên di động chỉ hiện “Bài
  kiểm tra hẹn giờ” và lối vào bài thi, không hiện các bước tự kiểm tra nhanh.
- **Simpler exam labels** — “Thi LAN” is now “Thi”, “Ca thi LAN” is now “Ca thi”,
  and “Thi trên LAN” is now “Bài thi”.
  **Nhãn bài thi gọn hơn** — “Thi LAN” nay là “Thi”, “Ca thi LAN” nay là “Ca
  thi”, và “Thi trên LAN” nay là “Bài thi”.
- **Cleaner live controls** — speed and tone now sit in two clearly separated
  halves with a divider, circular minus/plus buttons and a larger centred value.
  They stay stacked on narrow phones.
  **Bố cục chỉnh trực tiếp gọn hơn** — tốc độ và âm sắc nay nằm ở hai phần tách
  bẳn, có đường phân cách, nút tròn trừ/cộng và giá trị ở giữa lớn hơn. Trên điện
  thoại hẹp, hai phần vẫn xếp chồng.
- **One-unit speed steps** — the live speed buttons and every speed slider now
  move one displayed unit at a time, so `145 chữ/phút` becomes `146` instead of
  jumping to `150`. In WPM mode each step is still `1 WPM`.
  **Tăng tốc độ từng đơn vị** — nút chỉnh tốc độ trực tiếp và mọi thanh trượt
  tốc độ nay tăng/giảm một đơn vị hiển thị mỗi lần, nên `145 chữ/phút` thành
  `146` thay vì nhảy lên `150`. Ở chế độ WPM, mỗi bước vẫn là `1 WPM`.
- Version bumped to `0.2.1+14`.
  Nâng phiên bản lên `0.2.1+14`.

## [0.2.0] — 2026-12-10

### Added / Thêm mới

- **Live speed and tone controls** — once a transmission starts, speed and tone
  sliders appear under the bản điện box. Moving them prepares the new audio in
  the background and hands over at the next character gap instead of restarting
  from the beginning. The timed self-test has the same two sliders next to the
  answer-reveal option.
  **Chỉnh tốc độ và âm sắc trực tiếp** — khi bản điện bắt đầu phát, hai thanh
  trượt tốc độ và âm sắc hiện ngay dưới ô bản điện. Kéo thanh trượt sẽ dựng sẵn
  âm thanh mới và chuyển sang ở khoảng nghỉ giữa hai ký tự kế tiếp thay vì quay
  lại từ đầu. Bài tự kiểm tra hẹn giờ cũng có hai thanh trượt này cạnh tùy chọn
  hiện đáp án.
- **Signal slowdown settings** — a new “Làm chậm tín hiệu” section stretches
  selected symbols while gaps between characters keep the chosen speed. It is on
  by default for `=` and `+` at 50%, adjustable from 0–80%, and any symbol can be
  added or removed.
  **Cài đặt làm chậm tín hiệu** — mục “Làm chậm tín hiệu” mới kéo dài các ký hiệu
  được chọn trong khi khoảng nghỉ giữa các ký tự vẫn giữ tốc độ. Mặc định bật
  cho `=` và `+` ở mức 50%, chỉnh được 0–80%, và có thể thêm hoặc bớt ký hiệu.

### Changed / Thay đổi

- **Composer framing is editable** — “Nghe thử” no longer inserts `=` and `+`
  during playback. Both markers are pre-filled into the field, can be deleted,
  and playback follows what remains. Practice and self-test messages are still
  framed automatically.
  **Mốc bản điện do người dùng quyết định** — “Nghe thử” không còn tự thêm `=`
  và `+` khi phát. Hai mốc được điền sẵn vào ô, có thể xóa, và bản phát bám theo
  phần còn lại. Bài luyện và bài tự kiểm tra vẫn tự thêm mốc.
- **The current character blinks in the composer** — while playing, the character
  being keyed is highlighted in the bản điện field, matching the self-test reveal
  text.
  **Ký tự đang đọc nhấp nháy trong ô bản điện** — khi phát, ký tự đang đọc được
  tô sáng ngay trong ô bản điện, giống phần đáp án của bài tự kiểm tra.
- **Simpler preview card** — “Chuẩn hóa” and “Thư viện” moved to the bottom of
  the card, and the “Tạo bài ngẫu nhiên” button was removed.
  **Thẻ nghe thử gọn hơn** — “Chuẩn hóa” và “Thư viện” được chuyển xuống cuối
  thẻ, nút “Tạo bài ngẫu nhiên” đã được bỏ.
- **Answers are visible during self-tests by default** — the personal option now
  starts enabled.
  **Mặc định hiện đáp án trong lúc thi** — tùy chọn cá nhân nay bật sẵn.
- Version bumped to `0.2.0+12`.
  Nâng phiên bản lên `0.2.0+12`.

### Fixed / Sửa lỗi

- **Live changes wait for the next gap** — moving the speed or tone slider no
  longer replays the character that is already sounding. The replacement is
  prepared while the old voice keeps playing and starts at the next
  inter-character gap. If rendering crosses a boundary, playback skips ahead to
  the real gap instead of repeating a character, and the highlight stays on the
  current character until the new voice takes over.
  **Chỉnh trực tiếp đợi đến khoảng nghỉ** — kéo thanh tốc độ hoặc âm sắc không
  còn phát lại ký tự đang đọc. Bản mới được dựng trong lúc tín hiệu cũ vẫn kêu và
  bắt đầu ở khoảng nghỉ giữa hai ký tự kế tiếp. Nếu việc dựng vượt qua một mốc
  ký tự, bản phát nhảy tới đúng khoảng nghỉ thật thay vì lặp lại ký tự, và ký tự
  đang đọc vẫn nhấp nháy cho tới khi bản mới tiếp quản.
- **Smooth live speed and tone changes** — changing speed or tone during playback
  now renders the replacement while the current signal is still sounding, then
  hands over at the next character gap. Playback no longer goes silent or
  stutters at the moment of adjustment.
  **Đổi tốc độ và âm sắc mượt hơn** — khi chỉnh tốc độ hoặc âm sắc lúc đang phát,
  bản mới được dựng trong lúc tín hiệu cũ vẫn kêu rồi chuyển sang ở khoảng nghỉ
  kế tiếp. Bản phát không còn bị im lặng hay khựng khi vừa chỉnh.

## [0.1.9] — 2026-12-09

### Added / Thêm mới

- **Random transmission options** — the random button now offers short numbers
  (abbreviated digits), long numbers (full ITU digits), letters, and mixed text.
  Mixed text always uses full digits, because abbreviated digits are ambiguous
  next to letters.
  **Tùy chọn bài ngẫu nhiên** — nút ngẫu nhiên nay cho chọn số ngắn (số tắt), số
  dài (số đầy đủ), chữ, và chữ tạp. Chữ tạp luôn dùng số dài vì số tắt dễ bị nhầm
  với chữ.
- **Tap a slider value to type it** — every slider now has a tappable value
  button. On a phone the label and value move above a full-width track, and
  tapping the number opens a numeric input for exact values.
  **Chạm vào số để nhập** — mọi thanh trượt nay có nút số bấm được. Trên điện
  thoại, nhãn và số nằm phía trên thanh trượt rộng hết cỡ; chạm vào số sẽ mở ô
  nhập để đặt giá trị chính xác.

### Changed / Thay đổi

- **Mobile layout cleanup** — phones use tighter page and card padding, the
  group ribbon, Morse preview and duplicate metric chips are hidden on small
  screens, and the bottom bar only shows the selected tab label. The composer
  keeps every action that is not duplicated elsewhere.
  **Gọn giao diện di động** — điện thoại dùng lề trang và lề thẻ nhỏ hơn; dải
  nhóm, xem trước Morse và các chip thông số trùng lặp được ẩn trên màn hình
  nhỏ; thanh điều hướng dưới chỉ hiện nhãn của tab đang chọn. Phần soạn bản điện
  vẫn giữ đủ các thao tác không bị trùng ở nơi khác.
- Text in headers, step labels and toolbars now wraps or ellipsizes instead of
  overflowing on narrow screens.
  Chữ ở tiêu đề, nhãn bước và thanh công cụ nay tự xuống dòng hoặc rút gọn thay
  vì tràn ra ngoài trên màn hình hẹp.
- Version bumped to `0.1.9+9`.
  Nâng phiên bản lên `0.1.9+9`.

### Verification / Kiểm chứng

- `dart analyze`: clean.
- 264 tests pass: morse_core 96, audio_engine 31, exam_protocol 28, exam_server
  12, ui_kit 5, sangmorse_app 92.

## [0.1.8] — 2026-12-09

### Added / Thêm mới

- **Resizable transmission box** — drag the handle under “Bản điện” to show more
  lines, up to 340 px, and drag it back when you want a compact trainer.
  **Ô bản điện kéo giãn** — kéo tay nắm dưới “Bản điện” để hiện thêm dòng, tối đa
  340 px, và kéo lại khi muốn giao diện gọn.
- **Drag-scrollable group ribbon** — the row of five-character groups now accepts
  mouse, trackpad and touch drags and shows a scrollbar, so long transmissions
  are easy to scan.
  **Dải nhóm kéo cuộn** — hàng nhóm 5 ký tự giờ kéo được bằng chuột, trackpad và
  cảm ứng, có thanh cuộn, nên bản điện dài dễ xem hơn.
- **Signal editor in the Morse table** — long-press a key, or switch on edit mode,
  to override its signal or add a new symbol. Overridden keys get an amber border
  in the table and in the live preview.
  **Sửa tín hiệu ngay trong bảng mã** — giữ một phím hoặc bật chế độ sửa để đổi
  tín hiệu hay thêm ký hiệu mới. Phím đã đổi có viền vàng trong bảng và ở phần
  xem trước.
- **Brand intro and tab transitions** — a short logo animation plays before the
  app opens, and switching tabs cross-fades with a subtle slide.
  **Màn hình chào và chuyển tab** — logo có hiệu ứng ngắn trước khi vào app, và
  chuyển tab mờ dần kèm trượt nhẹ.
- **About links** — the About card now links to the GitHub repository and the
  latest release.
  **Liên kết giới thiệu** — thẻ Giới thiệu có liên kết tới GitHub và bản phát
  hành mới nhất.
- **Raised limits** — configure up to 200 groups in self-tests and LAN exams, and
  raise the tone ceiling from 1000 Hz to 1500 Hz across the app and protocol.
  **Nâng giới hạn** — cấu hình tới 200 nhóm cho tự kiểm tra và thi LAN, nâng trần
  âm sắc từ 1000 Hz lên 1500 Hz trên toàn app và giao thức.

### Changed / Thay đổi

- Custom-signal editing now shares one dialog between Settings and the Morse
  table, including duplicate-signal warnings.
  Việc sửa tín hiệu riêng dùng chung một hộp thoại giữa Cài đặt và bảng mã, kèm
  cảnh báo khi tín hiệu bị trùng.
- Version bumped to `0.1.8+8`.
  Nâng phiên bản lên `0.1.8+8`.

### Verification / Kiểm chứng

- `dart analyze`: clean.
- 258 tests pass: morse_core 96, audio_engine 31, exam_protocol 28, exam_server
  12, ui_kit 5, sangmorse_app 86.

## [0.1.7] — 2026-12-08

### Added / Thêm mới

- **iOS and macOS builds** — the Flutter project now has iOS and macOS
  runners. A new `Apple builds` workflow runs on every push to `main` and on
  manual dispatch; it uploads the `ios-simulator-app` artifact (a zip containing
  `Runner.app`) for Appetize.io and a runnable macOS app.
  **Bản dựng iOS và macOS** — dự án Flutter nay có runner iOS và macOS. Workflow
  `Apple builds` chạy mỗi lần push lên `main` và khi bấm chạy tay; workflow tải
  lên artifact `ios-simulator-app` (zip chứa `Runner.app`) để thử trên
  Appetize.io và bản app macOS chạy được.
- **Automated releases** — the `Release` workflow builds Android, Windows,
  macOS and the iOS simulator app for a `v*` tag (or manual dispatch) and
  publishes them to the GitHub release.
  **Phát hành tự động** — workflow `Release` dựng Android, Windows, macOS và app
  iOS simulator cho tag `v*` (hoặc chạy tay) rồi đăng lên GitHub release.

### Changed / Thay đổi

- **Responsive audio rendering** — PCM synthesis and the shortwave receiver
  simulation now run on a worker isolate, so the interface stays responsive
  while a transmission is prepared. A generation counter cancels stale renders
  when the learner taps again.
  **Phát âm thanh mượt hơn** — tổng hợp PCM và mô phỏng máy thu nay chạy trên
  isolate riêng để giao diện không bị đứng khi chuẩn bị bản điện. Bộ đếm thế hệ
  hủy các lần dựng cũ khi người học bấm tiếp.
- **Fewer redundant rebuilds** — playback highlighting and the character preview
  only rebuild when the keyed character or key state changes, not on every
  32 ms progress tick.
  **Giảm dựng lại giao diện** — phần tô sáng và xem trước ký tự chỉ dựng lại khi
  ký tự đang phát hoặc trạng thái phím thay đổi, không phải mỗi nhịp 32 ms.
- **Tap guards and input limits** — the trainer, Morse table, Koch, self-test and
  exam screens ignore repeated play taps while audio is loading, and message
  inputs are capped at 2000 characters to avoid pathological layout work.
  **Chặn bấm lặp và giới hạn nhập** — màn luyện, bảng Morse, Koch, tự kiểm tra và
  thi bỏ qua các lần bấm phát lặp khi âm thanh đang tải; ô nhập bản điện giới hạn
  2000 ký tự để tránh xử lý bố cục quá nặng.
- Version bumped to `0.1.7+7`.
  Nâng phiên bản lên `0.1.7+7`.

### Fixed / Sửa lỗi

- **`RangeError` during playback** — sample counts are now allocated from the
  sum of the rounded segment durations instead of the rounded total duration.
  Some speeds (for example 22 WPM) rounded each segment one sample past the
  buffer, so the last tone element crashed with `RangeError`.
  **`RangeError` khi phát** — số mẫu nay được cấp phát theo tổng thời lượng từng
  đoạn đã làm tròn thay vì tổng thời lượng làm tròn một lần. Một số tốc độ (ví dụ
  22 WPM) làm tròn vượt buffer một mẫu khiến phần tử tín hiệu cuối bị
  `RangeError`.
- **Rapid taps no longer queue stale audio** — a new tap stops the current voice
  and supersedes any render still in flight, instead of playing a backlog.
  **Bấm nhanh không còn xếp hàng âm thanh cũ** — lần bấm mới dừng giọng đang phát
  và thay thế lần dựng còn dang dở thay vì phát tồn đọng.
- **Playback tracker hardening** — the tracker ignores ticks after disposal and
  mismatched schedule/segment lists, so leaving a screen during playback cannot
  throw.
  **Ổn định bộ theo dõi phát** — bộ theo dõi bỏ qua nhịp sau khi dispose và khi
  danh sách đoạn không khớp, nên rời màn hình khi đang phát không còn lỗi.
- **Apple permissions** — iOS declares camera, local-network and local HTTP
  access; macOS release builds allow network client and server access for LAN
  exams.
  **Quyền trên Apple** — iOS khai báo quyền camera, mạng cục bộ và HTTP nội bộ;
  bản macOS release cho phép kết nối client/server để thi LAN.

### Verification / Kiểm chứng

- `dart analyze`: clean; 253 tests pass across `morse_core` (96),
  `audio_engine` (31), `exam_protocol` (27), `exam_server` (12), `ui_kit` (5)
  and `sangmorse_app` (82).
  `dart analyze`: sạch; 253 test xanh trên toàn bộ package và app.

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



## [0.1.5] — 2026-12-08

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
