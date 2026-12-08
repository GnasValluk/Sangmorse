# exam_server

The Sangmorse LAN exam server: a `shelf` HTTP + WebSocket service with optional
SQLite persistence. It owns the answer text, the master seed and the signing
key, and streams only rendered audio to candidates.

## Run

```powershell
dart pub get
dart run bin/server.dart --port 8080 --db exam.sqlite3
```

Then open **Thi LAN → Ca thi LAN** in the Sangmorse app, create an exam and
share the join code or QR with candidates. The server is designed for a trusted
classroom LAN; put it behind TLS and real authentication before exposing it to
the internet.

## HTTP surface

| Method | Path | Auth |
| --- | --- | --- |
| `GET` | `/api/health` | none |
| `GET` | `/api/public-key` | none |
| `POST` | `/api/exams` | teacher creates |
| `GET` | `/api/exams/{code}` | teacher token |
| `POST` | `/api/exams/{code}/join` | exam code |
| `GET` | `/api/audio/{token}.wav` | candidate token |
| `POST` | `/api/exams/{code}/submit` | candidate token |
| `POST` | `/api/exams/{code}/events` | candidate token |
| `POST` | `/api/exams/{code}/command` | teacher token |
| `GET` | `/api/exams/{code}/results.csv` | teacher token |
| `GET` | `/api/exams/{code}/candidates/{id}` | teacher token |
| `GET` | `/ws` | WebSocket upgrade |

## Development

```powershell
dart test
dart analyze
```

Licensed under Apache-2.0; see the repository `LICENSE` and `NOTICE` files.
