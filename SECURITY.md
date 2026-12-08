# Security Policy / Chính sách bảo mật

## Supported versions / Phiên bản được hỗ trợ

| Version | Supported / Hỗ trợ |
| --- | --- |
| 0.1.x | ✅ |
| < 0.1.0 | ❌ |

## Reporting a vulnerability / Báo lỗ hổng

**English** — Please do **not** open a public issue for security problems. Use
GitHub's private vulnerability reporting on the repository
(**Security → Report a vulnerability**) or email the maintainer listed in the
repository profile. Include:

- affected version and platform;
- a short description and impact;
- reproduction steps or a proof of concept;
- any suggested fix.

We aim to acknowledge reports within 3 working days and to publish a coordinated
advisory after a fix is available. Please give us reasonable time before public
disclosure.

**Tiếng Việt** — Vui lòng **không** mở issue công khai cho vấn đề bảo mật. Hãy
dùng tính năng báo lỗ hổng riêng tư của GitHub
(**Security → Report a vulnerability**) hoặc email người bảo trì trong hồ sơ
repository. Nội dung nên có:

- phiên bản và nền tảng bị ảnh hưởng;
- mô tả ngắn và tác động;
- bước tái hiện hoặc proof of concept;
- đề xuất sửa nếu có.

Chúng tôi cố gắng phản hồi trong 3 ngày làm việc và công bố advisory sau khi có
bản sửa. Vui lòng cho thời gian hợp lý trước khi công khai.

## Scope and hardening notes / Phạm vi và ghi chú

- The LAN exam server is intended for a **trusted local network**. It does not
  ship with TLS or full teacher authentication; deploy it behind a reverse proxy
  with TLS and real identity before exposing it.
- Exam answers are generated on the server from a seed and are not sent to
  candidates; candidates receive WAV audio and Ed25519-signed results.
- The app stores progress and the transmission library locally in
  `progress.json`. Exported `.txt` transmissions contain only the text the user
  deliberately saved.
- Never commit signing keys, teacher tokens, real rosters or candidate data.
  `*.sqlite3`, `build/`, `release/`, `artifacts/` and `docs/` are gitignored.

- Server thi LAN chỉ dành cho **mạng nội bộ tin cậy**. Chưa có TLS và xác thực
  giáo viên đầy đủ; cần đặt sau reverse proxy có TLS và danh tính thật trước khi
  mở ra ngoài.
- Đáp án sinh trên server từ seed và không gửi cho thí sinh; thí sinh chỉ nhận
  WAV và kết quả ký Ed25519.
- App lưu tiến độ và thư viện bản điện cục bộ trong `progress.json`. File `.txt`
  xuất ra chỉ chứa nội dung người dùng chủ động lưu.
- Không commit khóa ký, token giáo viên, roster thật hoặc dữ liệu thí sinh.
