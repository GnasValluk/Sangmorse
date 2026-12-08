import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:audio_engine/audio_engine.dart';
import 'package:crypto/crypto.dart';
import 'package:exam_protocol/exam_protocol.dart';
import 'package:morse_core/morse_core.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'sqlite_store.dart';

/// LAN exam server used by the P0 spike.
///
/// Answers stay in [_Candidate.message] on the server. HTTP and WebSocket
/// responses only carry audio, scores and signed results; the message text is
/// never serialized to a client. Pass [store] to persist exams, candidates,
/// results and the audit chain across restarts.
final class ExamServer {
  /// Creates a server.
  ///
  /// [random] and [clock] are injectable for deterministic tests. When [store]
  /// is supplied, previously saved exams are restored immediately.
  ExamServer({Random? random, DateTime Function()? clock, this.store})
    : _random = random ?? Random.secure(),
      _clock = clock ?? DateTime.now {
    _restoreFromStore();
  }

  final Random _random;
  final DateTime Function() _clock;
  final Map<String, _Exam> _exams = {};
  final Map<String, _Candidate> _candidatesByToken = {};
  final Map<String, Set<WebSocketChannel>> _socketsByCandidate = {};
  final Set<WebSocketChannel> _sockets = {};

  /// Optional durable storage.
  final SqliteExamStore? store;

  ResultSigner? _signer;
  HttpServer? _server;

  /// Bound port, or 0 before [start].
  int get port => _server?.port ?? 0;

  /// Base HTTP URI of the running server.
  Uri get url {
    final server = _server;
    if (server == null) throw StateError('ExamServer is not running');
    final address = server.address;
    final host =
        (address == InternetAddress.anyIPv4 ||
            address == InternetAddress.anyIPv6 ||
            address.isLoopback)
        ? '127.0.0.1'
        : address.address;
    return Uri(scheme: 'http', host: host, port: server.port);
  }

  /// Base64 public key used to verify signed results.
  String get publicKeyBase64 => _signer?.publicKeyBase64 ?? '';

  /// Starts serving HTTP and WebSocket traffic.
  Future<void> start({
    int port = 8080,
    InternetAddress? address,
    bool logTraffic = false,
  }) async {
    if (_server != null) throw StateError('ExamServer is already running');
    final pipeline = const Pipeline();
    final handler =
        (logTraffic ? pipeline.addMiddleware(logRequests()) : pipeline)
            .addHandler(_handle);
    _server = await shelf_io.serve(
      handler,
      address ?? InternetAddress.anyIPv4,
      port,
    );
    await _ensureSigner();
  }

  Future<void> _ensureSigner() async {
    if (_signer != null) return;
    final storage = store;
    if (storage != null) {
      final savedSeed = storage.getSetting('resultSignerSeed');
      if (savedSeed != null) {
        _signer = await ResultSigner.fromSeed(base64Decode(savedSeed));
        return;
      }
      final seed = List<int>.generate(32, (_) => _random.nextInt(256));
      _signer = await ResultSigner.fromSeed(seed);
      storage.setSetting('resultSignerSeed', base64Encode(seed));
      return;
    }
    _signer = await ResultSigner.generate();
  }

  /// Stops the server and closes every WebSocket.
  Future<void> stop({bool force = false}) async {
    for (final socket in [..._sockets]) {
      try {
        await socket.sink.close();
      } on Object {
        // The peer may already be gone.
      }
    }
    _sockets.clear();
    _socketsByCandidate.clear();
    final server = _server;
    _server = null;
    await server?.close(force: force);
  }

  /// Stops the server and closes the database.
  Future<void> dispose({bool force = false}) async {
    await stop(force: force);
    store?.close();
  }

  /// Creates an exam and returns the teacher-facing summary.
  ///
  /// [publicUri] is the URI the teacher used to reach the server; it is used to
  /// build the QR join URI. When omitted, the first LAN address is used.
  /// [candidates] pre-seeds the roster: when non-empty, only listed candidate
  /// numbers may join and their names come from the roster.
  Future<Map<String, Object?>> createExam(
    ExamSpec spec, {
    Uri? publicUri,
    List<RosterEntry> candidates = const [],
  }) async {
    final exam = _Exam(
      id: newEntityId(random: _random),
      code: _uniqueJoinCode(),
      teacherToken: randomCode(length: 32, random: _random),
      masterSeed: base64Encode(
        List<int>.generate(32, (_) => _random.nextInt(256)),
      ),
      spec: spec,
      createdAt: _clock(),
    );

    final seen = <String>{};
    for (final entry in candidates) {
      final candidateNo = entry.candidateNo.trim();
      if (candidateNo.isEmpty) {
        throw const FormatException('candidateNo must not be empty');
      }
      if (!seen.add(candidateNo)) {
        throw FormatException('duplicate candidateNo: $candidateNo');
      }
      final id = newEntityId(random: _random);
      final candidate = _Candidate(
        exam: exam,
        id: id,
        no: candidateNo,
        name: entry.name.trim(),
        token: randomCode(length: 40, random: _random),
        message: generateCandidateMessage(
          masterSeed: exam.masterSeed,
          candidateId: id,
          config: spec.messageConfig,
          alphabet: spec.alphabet,
        ),
        joinedAt: null,
      );
      exam.candidatesByNo[candidateNo] = candidate;
      _candidatesByToken[candidate.token] = candidate;
    }

    _exams[exam.code] = exam;
    exam.rosterEnforced = candidates.isNotEmpty;
    _persistExam(exam);
    for (final candidate in exam.candidatesByNo.values) {
      _persistCandidate(candidate);
    }
    _audit(
      exam,
      actor: 'teacher',
      action: 'exam.create',
      target: exam.id,
      meta: {'title': spec.title, 'rosterSize': candidates.length},
    );
    if (candidates.isNotEmpty) {
      _audit(
        exam,
        actor: 'teacher',
        action: 'exam.roster',
        target: exam.id,
        meta: {'candidates': candidates.length},
      );
    }

    final host = publicUri?.host ?? await _bestLanHost();
    final effectivePort = publicUri?.port ?? port;
    final joinUri = Uri(
      scheme: 'sangmorse',
      host: 'join',
      queryParameters: {
        'host': host,
        'port': '$effectivePort',
        'code': exam.code,
      },
    );

    return {
      'examId': exam.id,
      'joinCode': exam.code,
      'joinUri': joinUri.toString(),
      'teacherToken': exam.teacherToken,
      'createdAt': exam.createdAt.toUtc().toIso8601String(),
      'endsAt': exam.endsAt?.toUtc().toIso8601String(),
      'rosterSize': candidates.length,
    };
  }

  /// Server-side message for [token]. **Never send this over the wire.**
  ///
  /// Exposed for in-process reports, teacher exports and tests only.
  String? serverSideAnswerFor(String token) =>
      _candidatesByToken[token]?.message;

  String _uniqueJoinCode() {
    while (true) {
      final code = newJoinCode(random: _random);
      if (!_exams.containsKey(code)) return code;
    }
  }

  void _persistExam(_Exam exam) {
    store?.saveExam({
      'code': exam.code,
      'id': exam.id,
      'teacherToken': exam.teacherToken,
      'masterSeed': exam.masterSeed,
      'specJson': jsonEncode(exam.spec.toJson()),
      'createdAt': exam.createdAt.toUtc().toIso8601String(),
      'startedAt': exam.startedAt?.toUtc().toIso8601String(),
      'endsAt': exam.endsAt?.toUtc().toIso8601String(),
      'paused': exam.paused,
      'pausedRemainingMs': exam.pausedRemaining.inMilliseconds,
      'finishedAt': exam.finishedAt?.toUtc().toIso8601String(),
      'rosterEnforced': exam.rosterEnforced,
    });
  }

  void _persistCandidate(_Candidate candidate) {
    store?.saveCandidate(candidate.exam.code, {
      'id': candidate.id,
      'no': candidate.no,
      'name': candidate.name,
      'token': candidate.token,
      'joinedAt': candidate.joinedAt?.toUtc().toIso8601String(),
      'score': candidate.score,
      'resultJson': candidate.signedResult == null
          ? null
          : jsonEncode(candidate.signedResult),
    });
  }

  void _persistAudit(_Exam exam, _AuditEntry entry) {
    store?.appendAudit(exam.code, entry.toJson());
  }

  void _restoreFromStore() {
    final storage = store;
    if (storage == null) return;
    for (final saved in storage.loadExams()) {
      final row = saved.row;
      final exam = _Exam(
        id: row['id']! as String,
        code: row['code']! as String,
        teacherToken: row['teacher_token']! as String,
        masterSeed: row['master_seed']! as String,
        spec: ExamSpec.fromJson(
          jsonDecode(row['spec_json']! as String) as Map<String, Object?>,
        ),
        createdAt: DateTime.parse(row['created_at']! as String),
      );
      exam.startedAt = _parseTime(row['started_at']);
      exam.endsAt = _parseTime(row['ends_at']);
      exam.paused = (row['paused'] as int? ?? 0) == 1;
      exam.pausedRemaining = Duration(
        milliseconds: row['paused_remaining_ms'] as int? ?? 0,
      );
      exam.finishedAt = _parseTime(row['finished_at']);
      exam.rosterEnforced = (row['roster_enforced'] as int? ?? 0) == 1;

      for (final candidateRow in saved.candidates) {
        final id = candidateRow['id']! as String;
        final candidate = _Candidate(
          exam: exam,
          id: id,
          no: candidateRow['no']! as String,
          name: candidateRow['name']! as String,
          token: candidateRow['token']! as String,
          message: generateCandidateMessage(
            masterSeed: exam.masterSeed,
            candidateId: id,
            config: exam.spec.messageConfig,
            alphabet: exam.spec.alphabet,
          ),
          joinedAt: _parseTime(candidateRow['joined_at']),
        );
        candidate.score = candidateRow['score'] as int?;
        final resultJson = candidateRow['result_json'];
        if (resultJson is String && resultJson.isNotEmpty) {
          candidate.signedResult =
              jsonDecode(resultJson) as Map<String, Object?>;
        }
        exam.candidatesByNo[candidate.no] = candidate;
        _candidatesByToken[candidate.token] = candidate;
      }

      for (final auditRow in saved.audit) {
        final entry = _AuditEntry(
          sequence: auditRow['sequence']! as int,
          actor: auditRow['actor']! as String,
          action: auditRow['action']! as String,
          target: auditRow['target']! as String,
          at: DateTime.parse(auditRow['at']! as String),
          meta:
              jsonDecode(auditRow['meta_json']! as String)
                  as Map<String, Object?>,
          prevHash: auditRow['prev_hash']! as String,
        );
        if (entry.hash != auditRow['hash']) {
          throw StateError(
            'Audit chain for exam ${exam.code} does not verify at '
            'sequence ${entry.sequence}',
          );
        }
        exam.audit.add(entry);
      }

      _exams[exam.code] = exam;
    }
  }

  static DateTime? _parseTime(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.parse(value);
  }

  static int _intValue(Object? value, {required int fallback}) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is double && value == value.roundToDouble()) return value.toInt();
    return -1;
  }

  Future<String> _bestLanHost() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          if (!address.isLoopback) return address.address;
        }
      }
    } on Object {
      // Fall through to loopback on platforms without NetworkInterface.
    }
    return '127.0.0.1';
  }

  Future<Response> _handle(Request request) async {
    try {
      final segments = request.url.pathSegments;

      if (request.method == 'GET' &&
          segments.length == 2 &&
          segments[0] == 'api' &&
          segments[1] == 'health') {
        return _json(200, {'status': 'ok', 'protocolVersion': 1});
      }

      if (request.method == 'GET' &&
          segments.length == 2 &&
          segments[0] == 'api' &&
          segments[1] == 'public-key') {
        return _json(200, {
          'algorithm': 'ed25519',
          'publicKey': publicKeyBase64,
        });
      }

      if (request.method == 'POST' &&
          segments.length == 2 &&
          segments[0] == 'api' &&
          segments[1] == 'exams') {
        final body = await _readJson(request);
        final specJson = body['spec'];
        final spec = ExamSpec.fromJson(
          specJson is Map<String, Object?> ? specJson : body,
        );
        final summary = await createExam(
          spec,
          candidates: _rosterFromBody(body),
          publicUri: request.requestedUri,
        );
        return _json(201, summary);
      }

      if (segments.length == 4 &&
          segments[0] == 'api' &&
          segments[1] == 'exams') {
        final exam = _exams[segments[2]];
        if (exam == null) return _json(404, {'error': 'exam_not_found'});
        if (request.method == 'POST' && segments[3] == 'join') {
          return await _join(request, exam);
        }
        if (request.method == 'POST' && segments[3] == 'submit') {
          return await _submitHttp(request, exam);
        }
        if (request.method == 'POST' && segments[3] == 'events') {
          return await _clientEvent(request, exam);
        }
        if (request.method == 'POST' && segments[3] == 'command') {
          return await _command(request, exam);
        }
        if (request.method == 'GET' && segments[3] == 'results.csv') {
          return _resultsCsv(request, exam);
        }
      }

      if (request.method == 'GET' &&
          segments.length == 5 &&
          segments[0] == 'api' &&
          segments[1] == 'exams' &&
          segments[3] == 'candidates') {
        final exam = _exams[segments[2]];
        if (exam == null) return _json(404, {'error': 'exam_not_found'});
        return _candidateDetail(request, exam, segments[4]);
      }

      if (request.method == 'GET' &&
          segments.length == 3 &&
          segments[0] == 'api' &&
          segments[1] == 'exams') {
        return _examStatus(request, _exams[segments[2]]);
      }

      if (request.method == 'GET' &&
          segments.length == 3 &&
          segments[0] == 'api' &&
          segments[1] == 'audio') {
        return _audio(segments[2]);
      }

      if (request.method == 'GET' &&
          segments.length == 1 &&
          segments[0] == 'ws') {
        final token = request.url.queryParameters['token'];
        final candidate = token == null ? null : _candidatesByToken[token];
        if (candidate == null) {
          return _json(401, {'error': 'unauthorized'});
        }
        final handler = webSocketHandler(
          (channel, protocol) => _onSocket(channel, candidate),
        );
        return handler(request);
      }

      return _json(404, {'error': 'not_found'});
    } on FormatException catch (error) {
      return _json(400, {'error': 'bad_request', 'message': error.message});
    } on HijackException {
      // The WebSocket handler took over the socket; shelf_io handles the rest.
      rethrow;
    } on Object catch (error) {
      return _json(500, {'error': 'internal_error', 'message': '$error'});
    }
  }

  Future<Response> _join(Request request, _Exam exam) async {
    final body = await _readJson(request);
    final candidateNo = (body['candidateNo'] ?? '').toString().trim();
    final name = (body['name'] ?? '').toString().trim();
    if (candidateNo.isEmpty) {
      throw const FormatException('candidateNo is required');
    }
    if (exam.finishedAt != null) {
      return _json(409, {'error': 'exam_finished'});
    }

    var candidate = exam.candidatesByNo[candidateNo];
    if (candidate == null) {
      if (exam.rosterEnforced) {
        return _json(403, {'error': 'not_on_roster'});
      }
      if (exam.candidatesByNo.length >= 500) {
        return _json(409, {'error': 'exam_full'});
      }
      final id = newEntityId(random: _random);
      candidate = _Candidate(
        exam: exam,
        id: id,
        no: candidateNo,
        name: name,
        token: randomCode(length: 40, random: _random),
        message: generateCandidateMessage(
          masterSeed: exam.masterSeed,
          candidateId: id,
          config: exam.spec.messageConfig,
          alphabet: exam.spec.alphabet,
        ),
        joinedAt: null,
      );
      exam.candidatesByNo[candidateNo] = candidate;
      _candidatesByToken[candidate.token] = candidate;
    }

    if (candidate.joinedAt == null) {
      candidate.joinedAt = _clock();
      if (candidate.name.isEmpty && name.isNotEmpty) {
        candidate.name = name;
      }
      _audit(
        exam,
        actor: 'candidate:$candidateNo',
        action: 'exam.join',
        target: candidate.id,
        meta: {'name': candidate.name, 'roster': exam.rosterEnforced},
      );
    }

    exam.startedAt ??= _clock();
    exam.endsAt ??= exam.startedAt!.add(
      Duration(minutes: exam.spec.durationMinutes),
    );
    _persistExam(exam);
    _persistCandidate(candidate);
    return _json(200, {
      'candidateId': candidate.id,
      'candidateNo': candidate.no,
      'candidateName': candidate.name,
      'token': candidate.token,
      'exam': exam.spec.toJson(),
      'audioUrl': '/api/audio/${candidate.token}.wav',
      'startedAt': exam.startedAt!.toUtc().toIso8601String(),
      'endsAt': exam.endsAt!.toUtc().toIso8601String(),
      'paused': exam.paused,
      'serverTime': _clock().toUtc().toIso8601String(),
    });
  }

  Future<Response> _submitHttp(Request request, _Exam exam) async {
    final candidate = _candidateFromRequest(request, exam);
    if (candidate == null) {
      return _json(401, {'error': 'unauthorized'});
    }
    final body = await _readJson(request);
    final payload = await _submit(candidate, (body['input'] ?? '').toString());
    return _json(200, payload);
  }

  /// Records a client-side anti-cheat event (focus loss, kiosk exit, …).
  ///
  /// Events are append-only and hashed into the same audit chain as joins and
  /// submissions. The body is limited to a type, a timestamp and a small map so
  /// a malicious client cannot flood the log with arbitrary blobs.
  Future<Response> _clientEvent(Request request, _Exam exam) async {
    final candidate = _candidateFromRequest(request, exam);
    if (candidate == null) {
      return _json(401, {'error': 'unauthorized'});
    }
    final body = await _readJson(request);
    final type = (body['type'] ?? '').toString().trim();
    if (type.isEmpty || type.length > 64) {
      return _json(400, {'error': 'event_type_required'});
    }
    final rawDetail = body['detail'];
    final detail = rawDetail is Map<String, Object?>
        ? {
            for (final entry in rawDetail.entries.take(12))
              _clip(entry.key, 32): _clip(entry.value, 160),
          }
        : <String, Object?>{};

    _audit(
      exam,
      actor: 'candidate:${candidate.no}',
      action: 'client.$type',
      target: candidate.id,
      meta: {
        'at': (body['at'] ?? _clock().toUtc().toIso8601String()).toString(),
        ...detail,
      },
    );
    return _json(202, {'ok': true});
  }

  /// Teacher-issued command delivered to one candidate or the whole room.
  Future<Response> _command(Request request, _Exam exam) async {
    if (!_isTeacher(request, exam)) {
      return _json(401, {'error': 'unauthorized'});
    }
    final body = await _readJson(request);
    final type = (body['type'] ?? '').toString();
    if (!ExamCommand.types.contains(type)) {
      return _json(400, {'error': 'unknown_command'});
    }
    if (exam.finishedAt != null && type != ExamCommand.announce) {
      return _json(409, {'error': 'exam_finished'});
    }

    String? candidateNo;
    final rawNo = body['candidateNo'];
    if (rawNo != null && rawNo.toString().trim().isNotEmpty) {
      candidateNo = rawNo.toString().trim();
      if (!exam.candidatesByNo.containsKey(candidateNo)) {
        return _json(404, {'error': 'candidate_not_found'});
      }
    }

    final minutes = type == ExamCommand.extend
        ? _intValue(body['minutes'], fallback: 5)
        : 0;
    if (type == ExamCommand.extend && (minutes < 1 || minutes > 120)) {
      return _json(400, {'error': 'minutes_out_of_range'});
    }
    final message = _clip((body['message'] ?? '').toString().trim(), 500);
    if (type == ExamCommand.announce && message.isEmpty) {
      return _json(400, {'error': 'message_required'});
    }

    final now = _clock();
    switch (type) {
      case ExamCommand.start:
        exam.startedAt ??= now;
        exam.endsAt ??= exam.startedAt!.add(
          Duration(minutes: exam.spec.durationMinutes),
        );
      case ExamCommand.pause:
        if (!exam.paused) {
          exam.pausedAt = now;
          exam.pausedRemaining = _remaining(exam, now);
          exam.paused = true;
        }
      case ExamCommand.resume:
        if (exam.paused) {
          exam.endsAt = now.add(exam.pausedRemaining);
          exam.paused = false;
          exam.pausedAt = null;
        }
      case ExamCommand.extend:
        if (exam.paused) {
          exam.pausedRemaining += Duration(minutes: minutes);
        } else {
          final end = exam.endsAt ?? now;
          exam.endsAt = end.add(Duration(minutes: minutes));
        }
      case ExamCommand.finish:
        exam.finishedAt = now;
        exam.endsAt = now;
        exam.paused = false;
    }

    final command = ExamCommand(
      id: randomCode(length: 16, random: _random),
      type: type,
      issuedAt: now,
      message: message,
      minutes: minutes,
      endsAt: exam.endsAt,
    );
    _audit(
      exam,
      actor: 'teacher',
      action: 'exam.command',
      target: candidateNo ?? exam.id,
      meta: {
        'type': type,
        if (minutes != 0) 'minutes': minutes,
        if (message.isNotEmpty) 'message': message,
      },
    );
    _persistExam(exam);
    final recipients = _broadcastCommand(
      exam,
      command,
      candidateNo: candidateNo,
    );
    return _json(200, {
      ...command.toJson(),
      'recipients': recipients,
      'paused': exam.paused,
      'finishedAt': exam.finishedAt?.toUtc().toIso8601String(),
      'serverTime': now.toUtc().toIso8601String(),
    });
  }

  Duration _remaining(_Exam exam, DateTime now) {
    final end = exam.endsAt;
    if (end == null) return Duration.zero;
    final left = end.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  int _broadcastCommand(
    _Exam exam,
    ExamCommand command, {
    String? candidateNo,
  }) {
    final targets = candidateNo == null
        ? exam.candidatesByNo.values.toList()
        : [
            if (exam.candidatesByNo[candidateNo] != null)
              exam.candidatesByNo[candidateNo]!,
          ];
    var recipients = 0;
    for (final candidate in targets) {
      final sockets = _socketsByCandidate[candidate.id];
      if (sockets == null) continue;
      for (final socket in [...sockets]) {
        _send(socket, command.toJson());
        recipients++;
      }
    }
    return recipients;
  }

  /// Parses `candidatesCsv` or `candidates` from the create-exam body.
  static List<RosterEntry> _rosterFromBody(Map<String, Object?> body) {
    final rawCsv = body['candidatesCsv'];
    if (rawCsv is String && rawCsv.trim().isNotEmpty) {
      return parseCandidateCsv(rawCsv);
    }
    final rawList = body['candidates'];
    if (rawList == null) return const [];
    if (rawList is! List) {
      throw const FormatException('candidates must be a list or CSV string');
    }
    final entries = <RosterEntry>[];
    for (final item in rawList) {
      if (item is! Map<String, Object?>) {
        throw const FormatException('each candidate must be an object');
      }
      entries.add(RosterEntry.fromJson(item));
    }
    return entries;
  }

  _Candidate? _candidateFromRequest(Request request, _Exam exam) {
    final header = request.headers['authorization'];
    final token = header != null && header.startsWith('Bearer ')
        ? header.substring('Bearer '.length).trim()
        : request.headers['x-candidate-token'];
    if (token == null) return null;
    final candidate = _candidatesByToken[token];
    if (candidate == null || candidate.exam != exam) return null;
    return candidate;
  }

  Future<Map<String, Object?>> _submit(
    _Candidate candidate,
    String input,
  ) async {
    final existing = candidate.signedResult;
    if (existing != null) return existing;

    final report = score(candidate.message, stripBanDienFraming(input));
    final result = ExamResult(
      examId: candidate.exam.id,
      candidateId: candidate.id,
      candidateNo: candidate.no,
      input: report.input,
      score: report.score,
      correctCharacters: report.correctCharacters,
      substitutions: report.substitutions,
      missing: report.missing,
      extra: report.extra,
      submittedAt: _clock().toUtc(),
    );
    final signer = _signer;
    if (signer == null) throw StateError('ExamServer is not started');
    final signature = await signer.sign(result);
    final payload = <String, Object?>{
      ...result.toJson(),
      'signature': signature,
      'publicKey': signer.publicKeyBase64,
    };
    candidate.score = report.score;
    candidate.signedResult = payload;
    _audit(
      candidate.exam,
      actor: 'candidate:${candidate.no}',
      action: 'exam.submit',
      target: candidate.id,
      meta: {'score': report.score},
    );
    _persistCandidate(candidate);
    return payload;
  }

  Response _examStatus(Request request, _Exam? exam) {
    if (exam == null) return _json(404, {'error': 'exam_not_found'});
    if (!_isTeacher(request, exam)) {
      return _json(401, {'error': 'unauthorized'});
    }
    return _json(200, {
      'examId': exam.id,
      'joinCode': exam.code,
      'spec': exam.spec.toJson(),
      'createdAt': exam.createdAt.toUtc().toIso8601String(),
      'startedAt': exam.startedAt?.toUtc().toIso8601String(),
      'endsAt': exam.endsAt?.toUtc().toIso8601String(),
      'paused': exam.paused,
      'finishedAt': exam.finishedAt?.toUtc().toIso8601String(),
      'rosterEnforced': exam.rosterEnforced,
      'serverTime': _clock().toUtc().toIso8601String(),
      'candidates': [
        for (final candidate in exam.candidatesByNo.values)
          {
            'candidateId': candidate.id,
            'candidateNo': candidate.no,
            'name': candidate.name,
            'joinedAt': candidate.joinedAt?.toUtc().toIso8601String(),
            'submittedAt': candidate.signedResult?['submittedAt'],
            'score': candidate.score,
          },
      ],
      'results': [
        for (final candidate in exam.candidatesByNo.values)
          if (candidate.signedResult != null) candidate.signedResult!,
      ],
      'audit': [for (final entry in exam.audit) entry.toJson()],
    });
  }

  /// Teacher-only CSV export, including candidates who have not submitted yet.
  Response _resultsCsv(Request request, _Exam exam) {
    if (!_isTeacher(request, exam)) {
      return _json(401, {'error': 'unauthorized'});
    }
    final rows = <List<String>>[
      const [
        'candidateNo',
        'name',
        'score',
        'submittedAt',
        'correctCharacters',
        'substitutions',
        'missing',
        'extra',
      ],
      for (final candidate in exam.candidatesByNo.values)
        [
          candidate.no,
          candidate.name,
          _csvValue(candidate.signedResult?['score']),
          _csvValue(candidate.signedResult?['submittedAt']),
          _csvValue(candidate.signedResult?['correctCharacters']),
          _csvValue(candidate.signedResult?['substitutions']),
          _csvValue(candidate.signedResult?['missing']),
          _csvValue(candidate.signedResult?['extra']),
        ],
    ];
    final csv =
        '\uFEFF${rows.map((row) => row.map(_csvCell).join(',')).join('\r\n')}\r\n';
    return Response.ok(
      csv,
      headers: {
        'content-type': 'text/csv; charset=utf-8',
        'content-disposition':
            'attachment; filename="exam-${exam.code}-results.csv"',
        'cache-control': 'no-store',
      },
    );
  }

  /// Teacher-only review of one submitted paper (phúc khảo).
  ///
  /// The answer is read from the in-memory candidate, never from the client.
  /// Every review is appended to the audit chain so the school can prove who
  /// opened which paper and when.
  Response _candidateDetail(Request request, _Exam exam, String candidateId) {
    if (!_isTeacher(request, exam)) {
      return _json(401, {'error': 'unauthorized'});
    }
    _Candidate? candidate;
    for (final row in exam.candidatesByNo.values) {
      if (row.id == candidateId) {
        candidate = row;
        break;
      }
    }
    if (candidate == null) {
      return _json(404, {'error': 'candidate_not_found'});
    }
    final result = candidate.signedResult;
    if (result == null) {
      return _json(409, {'error': 'not_submitted'});
    }
    final input = (result['input'] ?? '').toString();
    final diff = [
      for (final segment in diffCharacters(candidate.message, input))
        {
          'kind': segment.kind.name,
          'expected': segment.expected,
          'input': segment.input,
        },
    ];
    _audit(
      exam,
      actor: 'teacher',
      action: 'exam.review',
      target: candidate.id,
      meta: {'candidateNo': candidate.no, 'score': candidate.score},
    );
    return _json(200, {
      'candidateId': candidate.id,
      'candidateNo': candidate.no,
      'name': candidate.name,
      'joinedAt': candidate.joinedAt?.toUtc().toIso8601String(),
      'submittedAt': result['submittedAt'],
      'score': candidate.score,
      'answer': candidate.message,
      'input': input,
      'result': result,
      'diff': diff,
      'audit': [
        for (final entry in exam.audit)
          if (entry.target == candidate.id) entry.toJson(),
      ],
      'serverTime': _clock().toUtc().toIso8601String(),
    });
  }

  static String _csvValue(Object? value) => value == null ? '' : '$value';

  static String _csvCell(String value) {
    final needsQuotes =
        value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r');
    if (!needsQuotes) return value;
    return '"${value.replaceAll('"', '""')}"';
  }

  bool _isTeacher(Request request, _Exam exam) {
    final header = request.headers['authorization'];
    final token = header != null && header.startsWith('Bearer ')
        ? header.substring('Bearer '.length).trim()
        : request.headers['x-teacher-token'];
    return token == exam.teacherToken;
  }

  Response _audio(String fileName) {
    if (!fileName.endsWith('.wav')) {
      return _json(404, {'error': 'not_found'});
    }
    final token = fileName.substring(0, fileName.length - '.wav'.length);
    final candidate = _candidatesByToken[token];
    if (candidate == null) return _json(404, {'error': 'not_found'});
    try {
      final wav = candidate.wav ??= _renderWav(candidate);
      return Response.ok(
        wav,
        headers: {
          'content-type': 'audio/wav',
          'content-length': '${wav.length}',
          'cache-control': 'no-store',
        },
      );
    } on StateError catch (error) {
      _audit(
        candidate.exam,
        actor: 'system',
        action: 'exam.audio_error',
        target: candidate.id,
        meta: {'error': error.message},
      );
      return _json(409, {
        'error': 'empty_audio',
        'message': 'Đề không có nội dung âm thanh.',
      });
    }
  }

  Uint8List _renderWav(_Candidate candidate) {
    final dien = BanDien.fromGenerated(
      candidate.message,
      numeralStyle: candidate.exam.spec.numeralStyle,
    );
    if (!dien.hasContent) {
      throw StateError('empty_exam_message');
    }
    final timeline = schedule(
      encode(dien.playable, alphabet: candidate.exam.spec.alphabet),
      candidate.exam.spec.timing,
    );
    final audio = synthesizeMorse(
      timeline,
      config: ToneConfig(frequencyHz: candidate.exam.spec.frequencyHz),
    );
    if (audio.samples.isEmpty) {
      throw StateError('empty_exam_audio');
    }
    return encodeWav16(audio.samples, sampleRate: audio.sampleRate);
  }

  void _onSocket(WebSocketChannel channel, _Candidate candidate) {
    _sockets.add(channel);
    _socketsByCandidate
        .putIfAbsent(candidate.id, () => <WebSocketChannel>{})
        .add(channel);
    _send(channel, {
      'type': 'welcome',
      'protocolVersion': 1,
      'candidateId': candidate.id,
      'candidateNo': candidate.no,
      'candidateName': candidate.name,
      'exam': candidate.exam.spec.toJson(),
      'audioUrl': '/api/audio/${candidate.token}.wav',
      'startedAt': candidate.exam.startedAt?.toUtc().toIso8601String(),
      'endsAt': candidate.exam.endsAt?.toUtc().toIso8601String(),
      'paused': candidate.exam.paused,
      'finishedAt': candidate.exam.finishedAt?.toUtc().toIso8601String(),
      'serverTime': _clock().toUtc().toIso8601String(),
    });

    channel.stream.listen(
      (raw) async {
        try {
          final decoded = jsonDecode('$raw');
          if (decoded is! Map<String, Object?>) {
            _send(channel, {'type': 'error', 'message': 'message_not_object'});
            return;
          }
          final type = decoded['type'];
          if (type == 'heartbeat') {
            _send(channel, {
              'type': 'heartbeat',
              'at': _clock().toUtc().toIso8601String(),
              'paused': candidate.exam.paused,
              'endsAt': candidate.exam.endsAt?.toUtc().toIso8601String(),
              'finishedAt': candidate.exam.finishedAt
                  ?.toUtc()
                  .toIso8601String(),
            });
            return;
          }
          if (type == 'command.ack') {
            final commandId = (decoded['commandId'] ?? '').toString();
            if (commandId.isEmpty || commandId.length > 64) {
              _send(channel, {
                'type': 'error',
                'message': 'commandId_required',
              });
              return;
            }
            _audit(
              candidate.exam,
              actor: 'candidate:${candidate.no}',
              action: 'exam.command_ack',
              target: candidate.id,
              meta: {'commandId': commandId},
            );
            _send(channel, {
              'type': 'command.ack',
              'commandId': commandId,
              'at': _clock().toUtc().toIso8601String(),
            });
            return;
          }
          if (type == 'submit') {
            final payload = await _submit(
              candidate,
              (decoded['input'] ?? '').toString(),
            );
            _send(channel, {'type': 'result', ...payload});
            return;
          }
          _send(channel, {'type': 'error', 'message': 'unknown_type'});
        } on Object catch (error) {
          _send(channel, {'type': 'error', 'message': '$error'});
        }
      },
      onDone: () {
        _sockets.remove(channel);
        _removeCandidateSocket(candidate.id, channel);
      },
      onError: (Object _) {
        _sockets.remove(channel);
        _removeCandidateSocket(candidate.id, channel);
      },
      cancelOnError: true,
    );
  }

  void _removeCandidateSocket(String candidateId, WebSocketChannel channel) {
    final sockets = _socketsByCandidate[candidateId];
    if (sockets == null) return;
    sockets.remove(channel);
    if (sockets.isEmpty) _socketsByCandidate.remove(candidateId);
  }

  void _send(WebSocketChannel channel, Map<String, Object?> message) {
    try {
      channel.sink.add(jsonEncode(message));
    } on Object {
      _sockets.remove(channel);
    }
  }

  void _audit(
    _Exam exam, {
    required String actor,
    required String action,
    required String target,
    required Map<String, Object?> meta,
  }) {
    final previous = exam.audit.isEmpty ? 'genesis' : exam.audit.last.hash;
    final entry = _AuditEntry(
      sequence: exam.audit.length + 1,
      actor: actor,
      action: action,
      target: target,
      at: _clock(),
      meta: meta,
      prevHash: previous,
    );
    exam.audit.add(entry);
    _persistAudit(exam, entry);
  }

  static Future<Map<String, Object?>> _readJson(Request request) async {
    final text = await request.readAsString();
    if (text.trim().isEmpty) return const {};
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('body must be a JSON object');
    }
    return decoded;
  }

  static Response _json(int status, Object? body) => Response(
    status,
    body: jsonEncode(body),
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  static String _clip(Object? value, int maxLength) {
    final text = '$value';
    return text.length <= maxLength ? text : text.substring(0, maxLength);
  }
}

final class _Exam {
  _Exam({
    required this.id,
    required this.code,
    required this.teacherToken,
    required this.masterSeed,
    required this.spec,
    required this.createdAt,
  });

  final String id;
  final String code;
  final String teacherToken;
  final String masterSeed;
  final ExamSpec spec;
  final DateTime createdAt;

  DateTime? startedAt;
  DateTime? endsAt;
  DateTime? pausedAt;
  DateTime? finishedAt;
  Duration pausedRemaining = Duration.zero;
  bool paused = false;
  bool rosterEnforced = false;
  final Map<String, _Candidate> candidatesByNo = {};
  final List<_AuditEntry> audit = [];
}

final class _Candidate {
  _Candidate({
    required this.exam,
    required this.id,
    required this.no,
    required this.name,
    required this.token,
    required this.message,
    required this.joinedAt,
  });

  final _Exam exam;
  final String id;
  final String no;
  final String token;
  final String message;

  String name;
  DateTime? joinedAt;
  Uint8List? wav;
  int? score;
  Map<String, Object?>? signedResult;
}

final class _AuditEntry {
  _AuditEntry({
    required this.sequence,
    required this.actor,
    required this.action,
    required this.target,
    required this.at,
    required this.meta,
    required this.prevHash,
  }) : hash = sha256
           .convert(
             utf8.encode(
               '$prevHash|$sequence|$actor|$action|$target|'
               '${at.toUtc().toIso8601String()}|${jsonEncode(meta)}',
             ),
           )
           .toString();

  final int sequence;
  final String actor;
  final String action;
  final String target;
  final DateTime at;
  final Map<String, Object?> meta;
  final String prevHash;
  final String hash;

  Map<String, Object?> toJson() => {
    'sequence': sequence,
    'actor': actor,
    'action': action,
    'target': target,
    'at': at.toUtc().toIso8601String(),
    'meta': meta,
    'prevHash': prevHash,
    'hash': hash,
  };
}
