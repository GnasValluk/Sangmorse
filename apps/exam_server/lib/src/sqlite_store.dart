/// SQLite persistence for the LAN exam server.
library;

import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

/// One exam read back from the database, including children.
final class StoredExam {
  /// Creates a snapshot.
  const StoredExam({
    required this.row,
    required this.candidates,
    required this.audit,
  });

  /// Columns of the `exams` table.
  final Map<String, Object?> row;

  /// Rows of the `candidates` table ordered by candidate number.
  final List<Map<String, Object?>> candidates;

  /// Rows of the `audit` table ordered by sequence.
  final List<Map<String, Object?>> audit;
}

/// Durable exam storage backed by SQLite.
///
/// The server keeps answers out of every response; the database only stores the
/// master seed (used to regenerate each candidate message), candidate tokens,
/// signed results and the append-only audit chain. The schema is created on
/// first open and is safe to reopen after a restart.
final class SqliteExamStore {
  SqliteExamStore._(this._db) {
    _migrate();
  }

  /// Opens (or creates) a database file at [path].
  factory SqliteExamStore.open(String path) =>
      SqliteExamStore._(sqlite3.open(path));

  /// Opens a throwaway in-memory database, mainly for tests.
  factory SqliteExamStore.inMemory() =>
      SqliteExamStore._(sqlite3.openInMemory());

  final Database _db;

  static const int _schemaVersion = 1;

  void _migrate() {
    _db.execute('PRAGMA foreign_keys = ON');
    final version = _db.select('PRAGMA user_version').first.values.first as int;
    if (version >= _schemaVersion) return;

    _db.execute('BEGIN');
    try {
      _db.execute('''
        CREATE TABLE IF NOT EXISTS settings (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )
      ''');
      _db.execute('''
        CREATE TABLE IF NOT EXISTS exams (
          code TEXT PRIMARY KEY,
          id TEXT NOT NULL UNIQUE,
          teacher_token TEXT NOT NULL,
          master_seed TEXT NOT NULL,
          spec_json TEXT NOT NULL,
          created_at TEXT NOT NULL,
          started_at TEXT,
          ends_at TEXT,
          paused INTEGER NOT NULL DEFAULT 0,
          paused_remaining_ms INTEGER NOT NULL DEFAULT 0,
          finished_at TEXT,
          roster_enforced INTEGER NOT NULL DEFAULT 0
        )
      ''');
      _db.execute('''
        CREATE TABLE IF NOT EXISTS candidates (
          exam_code TEXT NOT NULL,
          id TEXT NOT NULL,
          no TEXT NOT NULL,
          name TEXT NOT NULL,
          token TEXT NOT NULL UNIQUE,
          joined_at TEXT,
          score INTEGER,
          result_json TEXT,
          PRIMARY KEY (exam_code, id)
        )
      ''');
      _db.execute('''
        CREATE TABLE IF NOT EXISTS audit (
          exam_code TEXT NOT NULL,
          sequence INTEGER NOT NULL,
          actor TEXT NOT NULL,
          action TEXT NOT NULL,
          target TEXT NOT NULL,
          at TEXT NOT NULL,
          meta_json TEXT NOT NULL,
          prev_hash TEXT NOT NULL,
          hash TEXT NOT NULL,
          PRIMARY KEY (exam_code, sequence)
        )
      ''');
      _db.execute('PRAGMA user_version = $_schemaVersion');
      _db.execute('COMMIT');
    } on Object {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Reads every exam with its roster and audit chain.
  List<StoredExam> loadExams() {
    final exams = _db.select('SELECT * FROM exams ORDER BY created_at');
    return [
      for (final exam in exams)
        StoredExam(
          row: _toMap(exam),
          candidates: [
            for (final candidate in _db.select(
              'SELECT * FROM candidates WHERE exam_code = ? ORDER BY no',
              [exam['code']],
            ))
              _toMap(candidate),
          ],
          audit: [
            for (final entry in _db.select(
              'SELECT * FROM audit WHERE exam_code = ? ORDER BY sequence',
              [exam['code']],
            ))
              _toMap(entry),
          ],
        ),
    ];
  }

  /// Inserts or replaces one exam row.
  void saveExam(Map<String, Object?> row) {
    _db.execute(
      '''
      INSERT INTO exams (
        code, id, teacher_token, master_seed, spec_json, created_at,
        started_at, ends_at, paused, paused_remaining_ms, finished_at,
        roster_enforced
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(code) DO UPDATE SET
        id = excluded.id,
        teacher_token = excluded.teacher_token,
        master_seed = excluded.master_seed,
        spec_json = excluded.spec_json,
        created_at = excluded.created_at,
        started_at = excluded.started_at,
        ends_at = excluded.ends_at,
        paused = excluded.paused,
        paused_remaining_ms = excluded.paused_remaining_ms,
        finished_at = excluded.finished_at,
        roster_enforced = excluded.roster_enforced
      ''',
      [
        row['code'],
        row['id'],
        row['teacherToken'],
        row['masterSeed'],
        row['specJson'],
        row['createdAt'],
        row['startedAt'],
        row['endsAt'],
        row['paused'] == true ? 1 : 0,
        row['pausedRemainingMs'] ?? 0,
        row['finishedAt'],
        row['rosterEnforced'] == true ? 1 : 0,
      ],
    );
  }

  /// Inserts or replaces one candidate row.
  void saveCandidate(String examCode, Map<String, Object?> row) {
    _db.execute(
      '''
      INSERT INTO candidates (
        exam_code, id, no, name, token, joined_at, score, result_json
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(exam_code, id) DO UPDATE SET
        no = excluded.no,
        name = excluded.name,
        token = excluded.token,
        joined_at = excluded.joined_at,
        score = excluded.score,
        result_json = excluded.result_json
      ''',
      [
        examCode,
        row['id'],
        row['no'],
        row['name'],
        row['token'],
        row['joinedAt'],
        row['score'],
        row['resultJson'],
      ],
    );
  }

  /// Appends one audit row; the caller owns hash-chain construction.
  void appendAudit(String examCode, Map<String, Object?> entry) {
    _db.execute(
      '''
      INSERT OR IGNORE INTO audit (
        exam_code, sequence, actor, action, target, at, meta_json,
        prev_hash, hash
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        examCode,
        entry['sequence'],
        entry['actor'],
        entry['action'],
        entry['target'],
        entry['at'],
        jsonEncode(entry['meta']),
        entry['prevHash'],
        entry['hash'],
      ],
    );
  }

  /// Reads a server setting, or `null` when missing.
  String? getSetting(String key) {
    final rows = _db.select('SELECT value FROM settings WHERE key = ?', [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  /// Writes a server setting.
  void setSetting(String key, String value) {
    _db.execute(
      '''
      INSERT INTO settings (key, value) VALUES (?, ?)
      ON CONFLICT(key) DO UPDATE SET value = excluded.value
      ''',
      [key, value],
    );
  }

  /// Number of stored exams.
  int get examCount =>
      _db.select('SELECT COUNT(*) AS total FROM exams').first['total'] as int;

  /// Closes the database.
  void close() => _db.close();

  static Map<String, Object?> _toMap(Row row) => {
    for (final key in row.keys) key: row[key],
  };
}
