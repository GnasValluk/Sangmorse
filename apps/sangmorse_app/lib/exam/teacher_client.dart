import 'dart:convert';

import 'package:exam_protocol/exam_protocol.dart';
import 'package:http/http.dart' as http;
import 'package:morse_core/morse_core.dart';

/// Error returned by the LAN exam server while running a teacher session.
final class TeacherClientException implements Exception {
  /// Creates an exception.
  const TeacherClientException(this.message, {this.statusCode});

  /// Human readable message.
  final String message;

  /// HTTP status when the server answered, otherwise `null`.
  final int? statusCode;

  @override
  String toString() => statusCode == null
      ? 'TeacherClientException: $message'
      : 'TeacherClientException($statusCode): $message';
}

/// A freshly created exam and the teacher credentials needed to manage it.
final class TeacherExam {
  /// Creates a session.
  const TeacherExam({
    required this.baseUri,
    required this.examId,
    required this.joinCode,
    required this.joinUri,
    required this.teacherToken,
    required this.createdAt,
    required this.rosterSize,
  });

  /// Server address used for every request.
  final Uri baseUri;

  /// Opaque exam identifier.
  final String examId;

  /// Six-character code candidates type on their device.
  final String joinCode;

  /// `sangmorse://join` payload shown as a QR code.
  final String joinUri;

  /// Bearer token for status, commands and exports.
  final String teacherToken;

  /// Server creation time.
  final DateTime createdAt;

  /// Number of candidates pre-loaded from the roster.
  final int rosterSize;

  /// Parses the create-exam response.
  factory TeacherExam.fromJson(Uri baseUri, Map<String, Object?> json) {
    return TeacherExam(
      baseUri: baseUri,
      examId: _string(json, 'examId'),
      joinCode: _string(json, 'joinCode'),
      joinUri: _string(json, 'joinUri'),
      teacherToken: _string(json, 'teacherToken'),
      createdAt: DateTime.parse(_string(json, 'createdAt')),
      rosterSize: _int(json, 'rosterSize'),
    );
  }

  /// Serializable form used to restore a teacher session after a restart.
  Map<String, Object?> toJson() => {
    'baseUri': baseUri.toString(),
    'examId': examId,
    'joinCode': joinCode,
    'joinUri': joinUri,
    'teacherToken': teacherToken,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'rosterSize': rosterSize,
  };
}

/// One signed result attached to a candidate row.
final class TeacherResult {
  /// Creates a result row.
  const TeacherResult({
    required this.result,
    required this.signature,
    required this.publicKey,
    required this.verified,
  });

  /// Scored submission returned by the server.
  final ExamResult result;

  /// Base64 Ed25519 signature.
  final String signature;

  /// Base64 public key published by the server.
  final String publicKey;

  /// Whether the signature verifies against [publicKey].
  final bool verified;
}

/// Live row for one candidate in the teacher dashboard.
final class TeacherCandidate {
  /// Creates a candidate row.
  const TeacherCandidate({
    required this.candidateId,
    required this.candidateNo,
    required this.name,
    required this.joinedAt,
    required this.submittedAt,
    required this.score,
    required this.focusLosses,
    required this.result,
  });

  /// Opaque candidate identifier.
  final String candidateId;

  /// Candidate number from the roster.
  final String candidateNo;

  /// Candidate name, possibly empty.
  final String name;

  /// When the candidate first joined, or `null`.
  final DateTime? joinedAt;

  /// When the candidate submitted, or `null`.
  final DateTime? submittedAt;

  /// Rounded score, or `null` before submission.
  final int? score;

  /// Number of anti-cheat focus-loss events in the audit log.
  final int focusLosses;

  /// Signed result, or `null` before submission.
  final TeacherResult? result;

  /// Whether the candidate has joined at least once.
  bool get hasJoined => joinedAt != null;

  /// Whether the candidate has submitted.
  bool get hasSubmitted => submittedAt != null;
}

/// Everything the dashboard needs to render one exam.
final class TeacherStatus {
  /// Creates a status snapshot.
  const TeacherStatus({
    required this.examId,
    required this.joinCode,
    required this.spec,
    required this.createdAt,
    required this.startedAt,
    required this.endsAt,
    required this.paused,
    required this.finishedAt,
    required this.serverTime,
    required this.rosterEnforced,
    required this.candidates,
  });

  /// Opaque exam identifier.
  final String examId;

  /// Join code.
  final String joinCode;

  /// Exam settings.
  final ExamSpec spec;

  /// Creation time.
  final DateTime createdAt;

  /// When the clock started, or `null` before the first join.
  final DateTime? startedAt;

  /// Current deadline, or `null` before the first join.
  final DateTime? endsAt;

  /// Whether the teacher paused the room.
  final bool paused;

  /// When the teacher ended the exam, or `null`.
  final DateTime? finishedAt;

  /// Server clock at the time of the snapshot.
  final DateTime serverTime;

  /// Whether only roster candidates may join.
  final bool rosterEnforced;

  /// Candidate rows, in server order.
  final List<TeacherCandidate> candidates;

  /// Candidates who joined at least once.
  int get joinedCount => candidates.where((row) => row.hasJoined).length;

  /// Candidates who submitted.
  int get submittedCount => candidates.where((row) => row.hasSubmitted).length;

  /// Average score over submitted candidates, or `null`.
  double? get averageScore {
    final scores = [
      for (final row in candidates)
        if (row.score != null) row.score!,
    ];
    if (scores.isEmpty) return null;
    return scores.reduce((a, b) => a + b) / scores.length;
  }

  /// Focus-loss events across the room.
  int get focusLosses =>
      candidates.fold(0, (sum, row) => sum + row.focusLosses);

  /// Whether the teacher ended the exam.
  bool get isFinished => finishedAt != null;
}

/// Response to a teacher command.
final class TeacherCommandAck {
  /// Creates an acknowledgement.
  const TeacherCommandAck({
    required this.commandId,
    required this.type,
    required this.recipients,
    required this.paused,
    required this.finishedAt,
  });

  /// Opaque command identifier.
  final String commandId;

  /// Command type, one of [ExamCommand.types].
  final String type;

  /// Number of candidate sockets that received the command.
  final int recipients;

  /// Room paused state after the command.
  final bool paused;

  /// Exam finish time after the command, when finished.
  final DateTime? finishedAt;
}

/// One entry in the server audit chain, as shown during a review.
final class TeacherAuditEvent {
  /// Creates an audit event.
  const TeacherAuditEvent({
    required this.sequence,
    required this.actor,
    required this.action,
    required this.at,
    required this.meta,
  });

  /// Monotonic sequence within the exam.
  final int sequence;

  /// Who caused the event, e.g. `teacher` or `candidate:01`.
  final String actor;

  /// Event type, e.g. `exam.join` or `client.exam.focus_lost`.
  final String action;

  /// Server time.
  final DateTime at;

  /// Extra event fields.
  final Map<String, Object?> meta;

  /// Parses one audit row.
  factory TeacherAuditEvent.fromJson(Map<String, Object?> json) {
    final rawMeta = json['meta'];
    return TeacherAuditEvent(
      sequence: _int(json, 'sequence'),
      actor: _string(json, 'actor'),
      action: _string(json, 'action'),
      at: DateTime.parse(_string(json, 'at')),
      meta: rawMeta is Map<String, Object?> ? rawMeta : const {},
    );
  }
}

/// Full paper returned by the teacher-only review endpoint (phúc khảo).
final class TeacherCandidateDetail {
  /// Creates a review snapshot.
  const TeacherCandidateDetail({
    required this.candidateId,
    required this.candidateNo,
    required this.name,
    required this.joinedAt,
    required this.submittedAt,
    required this.score,
    required this.answer,
    required this.input,
    required this.diff,
    required this.result,
    required this.audit,
    required this.serverTime,
  });

  /// Opaque candidate identifier.
  final String candidateId;

  /// Candidate number.
  final String candidateNo;

  /// Candidate name.
  final String name;

  /// When the candidate joined, or `null`.
  final DateTime? joinedAt;

  /// When the candidate submitted, or `null`.
  final DateTime? submittedAt;

  /// Rounded score.
  final int? score;

  /// Server-side expected text. Only ever returned to the teacher.
  final String answer;

  /// Normalized text typed by the candidate.
  final String input;

  /// Character-level alignment between [answer] and [input].
  final List<DiffSegment> diff;

  /// Signed result, when the signature verified.
  final TeacherResult? result;

  /// Audit entries that target this candidate.
  final List<TeacherAuditEvent> audit;

  /// Server clock at review time.
  final DateTime serverTime;

  /// Number of focus-loss events recorded for this candidate.
  int get focusLosses =>
      audit.where((event) => event.action == 'client.exam.focus_lost').length;
}

/// Gateway used by the teacher dashboard.
///
/// Implemented by [TeacherClient] over HTTP; tests inject a fake to avoid
/// opening sockets.
abstract interface class TeacherGateway {
  /// Creates an exam on [baseUri].
  Future<TeacherExam> createExam({
    required Uri baseUri,
    required ExamSpec spec,
    String rosterCsv = '',
  });

  /// Fetches the live status of [exam].
  Future<TeacherStatus> fetchStatus(TeacherExam exam);

  /// Sends a command to the room or a single candidate.
  Future<TeacherCommandAck> sendCommand({
    required TeacherExam exam,
    required String type,
    String? candidateNo,
    int minutes = 0,
    String message = '',
  });

  /// Downloads the results CSV, including candidates who have not submitted.
  Future<String> fetchResultsCsv(TeacherExam exam);

  /// Loads one submitted paper for review (phúc khảo).
  Future<TeacherCandidateDetail> fetchCandidateDetail(
    TeacherExam exam,
    String candidateId,
  );
}

/// HTTP implementation of [TeacherGateway].
final class TeacherClient implements TeacherGateway {
  /// Creates a teacher client.
  ///
  /// [httpClient] is injectable for tests; [timeout] bounds every request.
  TeacherClient({
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 15),
  }) : _http = httpClient ?? http.Client();

  final http.Client _http;

  /// Per-request timeout.
  final Duration timeout;

  @override
  Future<TeacherExam> createExam({
    required Uri baseUri,
    required ExamSpec spec,
    String rosterCsv = '',
  }) async {
    final response = await _jsonRequest(
      'POST',
      baseUri.resolve('/api/exams'),
      body: {
        'spec': spec.toJson(),
        if (rosterCsv.trim().isNotEmpty) 'candidatesCsv': rosterCsv,
      },
    );
    return TeacherExam.fromJson(baseUri, response);
  }

  @override
  Future<TeacherStatus> fetchStatus(TeacherExam exam) async {
    final uri = exam.baseUri.resolve('/api/exams/${exam.joinCode}');
    final response = await _jsonRequest('GET', uri, token: exam.teacherToken);

    final rawCandidates = response['candidates'];
    final candidateRows = rawCandidates is List ? rawCandidates : const [];
    final resultByCandidate = await _resultsById(response['results']);
    final audit = response['audit'];
    final focusByCandidate = <String, int>{};
    if (audit is List) {
      for (final entry in audit) {
        if (entry is! Map<String, Object?>) continue;
        if (entry['action'] != 'client.exam.focus_lost') continue;
        final target = entry['target'];
        if (target is String) {
          focusByCandidate[target] = (focusByCandidate[target] ?? 0) + 1;
        }
      }
    }

    return TeacherStatus(
      examId: _string(response, 'examId'),
      joinCode: _string(response, 'joinCode'),
      spec: ExamSpec.fromJson(_map(response, 'spec')),
      createdAt: DateTime.parse(_string(response, 'createdAt')),
      startedAt: _optionalDate(response['startedAt']),
      endsAt: _optionalDate(response['endsAt']),
      paused: response['paused'] == true,
      finishedAt: _optionalDate(response['finishedAt']),
      serverTime: DateTime.parse(_string(response, 'serverTime')),
      rosterEnforced: response['rosterEnforced'] == true,
      candidates: [
        for (final row in candidateRows)
          if (row is Map<String, Object?>)
            TeacherCandidate(
              candidateId: _string(row, 'candidateId'),
              candidateNo: _string(row, 'candidateNo'),
              name: (row['name'] ?? '').toString(),
              joinedAt: _optionalDate(row['joinedAt']),
              submittedAt: _optionalDate(row['submittedAt']),
              score: _optionalInt(row['score']),
              focusLosses: focusByCandidate[_string(row, 'candidateId')] ?? 0,
              result: resultByCandidate[_string(row, 'candidateId')],
            ),
      ],
    );
  }

  @override
  Future<TeacherCommandAck> sendCommand({
    required TeacherExam exam,
    required String type,
    String? candidateNo,
    int minutes = 0,
    String message = '',
  }) async {
    final uri = exam.baseUri.resolve('/api/exams/${exam.joinCode}/command');
    final response = await _jsonRequest(
      'POST',
      uri,
      token: exam.teacherToken,
      body: {
        'type': type,
        if (candidateNo != null && candidateNo.isNotEmpty)
          'candidateNo': candidateNo,
        if (minutes != 0) 'minutes': minutes,
        if (message.isNotEmpty) 'message': message,
      },
    );
    return TeacherCommandAck(
      commandId: _string(response, 'id'),
      type: _string(response, 'type'),
      recipients: _int(response, 'recipients'),
      paused: response['paused'] == true,
      finishedAt: _optionalDate(response['finishedAt']),
    );
  }

  @override
  Future<String> fetchResultsCsv(TeacherExam exam) async {
    final uri = exam.baseUri.resolve('/api/exams/${exam.joinCode}/results.csv');
    final response = await _rawRequest('GET', uri, token: exam.teacherToken);
    return utf8.decode(response.bodyBytes);
  }

  @override
  Future<TeacherCandidateDetail> fetchCandidateDetail(
    TeacherExam exam,
    String candidateId,
  ) async {
    final uri = exam.baseUri.resolve(
      '/api/exams/${exam.joinCode}/candidates/$candidateId',
    );
    final response = await _jsonRequest('GET', uri, token: exam.teacherToken);
    final rawResult = response['result'];
    final result = rawResult is Map<String, Object?>
        ? await _teacherResult(rawResult)
        : null;
    return TeacherCandidateDetail(
      candidateId: _string(response, 'candidateId'),
      candidateNo: _string(response, 'candidateNo'),
      name: (response['name'] ?? '').toString(),
      joinedAt: _optionalDate(response['joinedAt']),
      submittedAt: _optionalDate(response['submittedAt']),
      score: _optionalInt(response['score']),
      answer: _string(response, 'answer'),
      input: _string(response, 'input'),
      diff: _diffFromJson(response['diff']),
      result: result,
      audit: _auditFromJson(response['audit']),
      serverTime: DateTime.parse(_string(response, 'serverTime')),
    );
  }

  Future<Map<String, TeacherResult>> _resultsById(Object? raw) async {
    final results = <String, TeacherResult>{};
    if (raw is! List) return results;
    for (final item in raw) {
      if (item is! Map<String, Object?>) continue;
      final parsed = await _teacherResult(item);
      if (parsed != null) results[parsed.result.candidateId] = parsed;
    }
    return results;
  }

  Future<TeacherResult?> _teacherResult(Map<String, Object?> item) async {
    final signature = item['signature'];
    final publicKey = item['publicKey'];
    if (signature is! String || publicKey is! String) return null;
    final ExamResult result;
    try {
      result = ExamResult.fromJson(item);
    } on FormatException {
      return null;
    }
    final verified = await ResultSigner.verify(
      publicKeyBase64: publicKey,
      result: result,
      signatureBase64: signature,
    );
    return TeacherResult(
      result: result,
      signature: signature,
      publicKey: publicKey,
      verified: verified,
    );
  }

  static List<DiffSegment> _diffFromJson(Object? raw) {
    if (raw is! List) return const [];
    final segments = <DiffSegment>[];
    for (final item in raw) {
      if (item is! Map<String, Object?>) continue;
      final kindName = item['kind'];
      DiffKind? kind;
      for (final candidate in DiffKind.values) {
        if (candidate.name == kindName) {
          kind = candidate;
          break;
        }
      }
      if (kind == null) continue;
      segments.add(
        DiffSegment(
          kind: kind,
          expected: (item['expected'] ?? '').toString(),
          input: (item['input'] ?? '').toString(),
        ),
      );
    }
    return List.unmodifiable(segments);
  }

  static List<TeacherAuditEvent> _auditFromJson(Object? raw) {
    if (raw is! List) return const [];
    final events = <TeacherAuditEvent>[];
    for (final item in raw) {
      if (item is! Map<String, Object?>) continue;
      try {
        events.add(TeacherAuditEvent.fromJson(item));
      } on Object {
        // Ignore malformed rows instead of failing the whole review.
      }
    }
    return List.unmodifiable(events);
  }

  Future<Map<String, Object?>> _jsonRequest(
    String method,
    Uri uri, {
    String? token,
    Map<String, Object?>? body,
  }) async {
    final response = await _rawRequest(method, uri, token: token, body: body);
    final text = utf8.decode(response.bodyBytes);
    if (text.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, Object?>) return decoded;
    } on FormatException {
      // Fall through to the friendly error below.
    }
    throw const TeacherClientException('Máy chủ trả về dữ liệu không hợp lệ.');
  }

  Future<http.Response> _rawRequest(
    String method,
    Uri uri, {
    String? token,
    Map<String, Object?>? body,
  }) async {
    final http.Response response;
    try {
      final request = http.Request(method, uri)
        ..headers.addAll({
          if (body != null) 'content-type': 'application/json',
          if (token != null) 'authorization': 'Bearer $token',
        });
      if (body != null) request.body = jsonEncode(body);
      final streamed = await _http.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed).timeout(timeout);
    } on Object catch (error) {
      throw TeacherClientException('Không kết nối được máy chủ: $error');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = _errorMessage(response);
      throw TeacherClientException(message, statusCode: response.statusCode);
    }
    return response;
  }

  static String _errorMessage(http.Response response) {
    final text = utf8.decode(response.bodyBytes);
    if (text.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map<String, Object?>) {
          final value = decoded['message'] ?? decoded['error'];
          if (value != null) return '$value';
        }
      } on FormatException {
        // Return the raw body below.
      }
      if (text.length <= 200) return text;
    }
    return 'Lỗi máy chủ (${response.statusCode}).';
  }
}

Map<String, Object?> _map(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! Map<String, Object?>) {
    throw TeacherClientException('Thiếu trường "$key" trong phản hồi.');
  }
  return value;
}

String _string(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String) {
    throw TeacherClientException('Thiếu trường "$key" trong phản hồi.');
  }
  return value;
}

int _int(Map<String, Object?> json, String key) {
  final value = _optionalInt(json[key]);
  if (value == null) {
    throw TeacherClientException('Thiếu trường "$key" trong phản hồi.');
  }
  return value;
}

int? _optionalInt(Object? value) {
  if (value is int) return value;
  if (value is double && value == value.roundToDouble()) return value.toInt();
  return null;
}

DateTime? _optionalDate(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.parse(value);
}
