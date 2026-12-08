import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:exam_protocol/exam_protocol.dart';
import 'package:exam_server/exam_server.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

void main() {
  late ExamServer server;

  setUp(() async {
    server = ExamServer();
    await server.start(address: InternetAddress.loopbackIPv4, port: 0);
  });

  tearDown(() async {
    await server.stop(force: true);
  });

  test('health check', () async {
    final response = await http.get(server.url.resolve('/api/health'));
    expect(response.statusCode, 200);
    final body = jsonDecode(response.body) as Map<String, Object?>;
    expect(body['status'], 'ok');
    expect(body['protocolVersion'], 1);
  });

  test('create, join and serve audio without leaking the answer', () async {
    final created = await _createExam(server);
    final code = created['joinCode']! as String;
    final join = await _post(server, '/api/exams/$code/join', {
      'candidateNo': '01',
      'name': 'Nguyen An',
    });

    expect(join['token'], isA<String>());
    expect(join['exam'], isA<Map<String, Object?>>());
    expect((join['exam']! as Map<String, Object?>)['wpm'], 20.0);
    expect(join.containsKey('message'), isFalse);
    expect(join.containsKey('answer'), isFalse);

    final answer = server.serverSideAnswerFor(join['token']! as String)!;
    expect(answer.split(' '), hasLength(2));
    expect(join.toString().contains(answer), isFalse);

    final audio = await http.get(
      server.url.resolve(join['audioUrl']! as String),
    );
    expect(audio.statusCode, 200);
    expect(audio.headers['content-type'], 'audio/wav');
    expect(String.fromCharCodes(audio.bodyBytes.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(audio.bodyBytes.sublist(8, 12)), 'WAVE');
    expect(audio.bodyBytes.length, greaterThan(44));
  });

  test('five candidates join, heartbeat and submit over WebSocket', () async {
    final created = await _createExam(server);
    final code = created['joinCode']! as String;
    const candidateCount = 5;

    final joins = <Map<String, Object?>>[];
    for (var i = 1; i <= candidateCount; i++) {
      joins.add(
        await _post(server, '/api/exams/$code/join', {
          'candidateNo': i.toString().padLeft(2, '0'),
          'name': 'Học viên $i',
        }),
      );
    }
    expect(joins, hasLength(candidateCount));

    final clients = <_WsClient>[];
    try {
      for (final join in joins) {
        final client = _WsClient(
          server.url.replace(
            scheme: 'ws',
            path: '/ws',
            queryParameters: {'token': join['token']! as String},
          ),
        );
        clients.add(client);
        final welcome = await client.next();
        expect(welcome['type'], 'welcome');
        expect(welcome['candidateNo'], join['candidateNo']);
        expect(welcome.containsKey('message'), isFalse);

        client.send({'type': 'heartbeat'});
        final pong = await client.next();
        expect(pong['type'], 'heartbeat');
      }

      await Future.wait([
        for (var i = 0; i < candidateCount; i++)
          () async {
            final token = joins[i]['token']! as String;
            final answer = server.serverSideAnswerFor(token)!;
            clients[i].send({'type': 'submit', 'input': answer});
            final result = await clients[i].next();
            expect(result['type'], 'result');
            expect(result['score'], 100);

            final parsed = ExamResult.fromJson(result);
            expect(
              await ResultSigner.verify(
                publicKeyBase64: result['publicKey']! as String,
                result: parsed,
                signatureBase64: result['signature']! as String,
              ),
              isTrue,
            );
          }(),
      ]);
    } finally {
      for (final client in clients) {
        await client.close();
      }
    }
  });

  test('submissions are idempotent and teacher can export results', () async {
    final created = await _createExam(server);
    final code = created['joinCode']! as String;
    final join = await _post(server, '/api/exams/$code/join', {
      'candidateNo': '07',
      'name': 'Trần Bình',
    });
    final token = join['token']! as String;
    final answer = server.serverSideAnswerFor(token)!;

    final first = await _post(server, '/api/exams/$code/submit', {
      'input': answer,
    }, token: token);
    final second = await _post(server, '/api/exams/$code/submit', {
      'input': answer,
    }, token: token);
    expect(second['signature'], first['signature']);
    expect(first['score'], 100);

    final status = await _get(
      server,
      '/api/exams/$code',
      token: created['teacherToken']! as String,
    );
    expect(status['candidates'], hasLength(1));
    expect(status['results'], hasLength(1));
    final audit = status['audit']! as List<Object?>;
    expect(audit, hasLength(3));
    final firstEntry = audit.first! as Map<String, Object?>;
    expect(firstEntry['prevHash'], 'genesis');
    expect(firstEntry['action'], 'exam.create');
  });

  test('client anti-cheat events are appended to the audit chain', () async {
    final created = await _createExam(server);
    final code = created['joinCode']! as String;
    final join = await _post(server, '/api/exams/$code/join', {
      'candidateNo': '09',
      'name': 'Lê Chi',
    });
    final token = join['token']! as String;

    final accepted = await _post(
      server,
      '/api/exams/$code/events',
      {
        'type': 'exam.focus_lost',
        'at': '2026-12-07T09:00:00Z',
        'detail': {'state': 'paused', 'focusLosses': 1},
      },
      token: token,
      expectStatus: 202,
    );
    expect(accepted['ok'], isTrue);

    final unauthorized = await _post(
      server,
      '/api/exams/$code/events',
      {'type': 'exam.focus_lost'},
      token: 'not-a-token',
      expectStatus: 401,
    );
    expect(unauthorized['error'], 'unauthorized');

    final status = await _get(
      server,
      '/api/exams/$code',
      token: created['teacherToken']! as String,
    );
    final audit = status['audit']! as List<Object?>;
    final event = audit.cast<Map<String, Object?>>().firstWhere(
      (entry) => entry['action'] == 'client.exam.focus_lost',
    );
    expect(event['actor'], 'candidate:09');
    expect((event['meta']! as Map<String, Object?>)['state'], 'paused');
    expect(event['prevHash'], isNot('genesis'));
  });

  test(
    'load test: 50 roster candidates join and submit without loss',
    () async {
      final csv = [
        'candidateNo,name',
        for (var i = 1; i <= 50; i++)
          '${i.toString().padLeft(2, '0')},Học viên $i',
      ].join('\n');
      final created = await _createExam(server, extra: {'candidatesCsv': csv});
      final code = created['joinCode']! as String;
      expect(created['rosterSize'], 50);

      final clients = <_WsClient>[];
      try {
        final joins = await Future.wait([
          for (var i = 1; i <= 50; i++)
            _post(server, '/api/exams/$code/join', {
              'candidateNo': i.toString().padLeft(2, '0'),
            }),
        ]);
        expect(joins, hasLength(50));

        for (final join in joins) {
          final client = _WsClient(
            server.url.replace(
              scheme: 'ws',
              path: '/ws',
              queryParameters: {'token': join['token']! as String},
            ),
          );
          clients.add(client);
          final welcome = await client.next();
          expect(welcome['type'], 'welcome');
        }

        final submitClock = Stopwatch()..start();
        await Future.wait([
          for (var i = 0; i < 50; i++)
            () async {
              final token = joins[i]['token']! as String;
              clients[i].send({
                'type': 'submit',
                'input': server.serverSideAnswerFor(token)!,
              });
              final result = await clients[i].next();
              expect(result['type'], 'result');
              expect(result['score'], 100);
            }(),
        ]);
        submitClock.stop();
        expect(
          submitClock.elapsed,
          lessThan(const Duration(seconds: 10)),
          reason: '50 concurrent submissions took ${submitClock.elapsed}',
        );

        final status = await _get(
          server,
          '/api/exams/$code',
          token: created['teacherToken']! as String,
        );
        expect(status['results'], hasLength(50));
        expect(status['candidates'], hasLength(50));
        // create + roster + 50 joins + 50 submits.
        expect(status['audit'], hasLength(102));
      } finally {
        for (final client in clients) {
          await client.close();
        }
      }
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );

  test('roster limits joins and teacher can export results CSV', () async {
    final created = await _createExam(
      server,
      extra: {
        'candidatesCsv':
            'candidateNo,name\r\n'
            '01,"Nguyễn An"\r\n'
            '02,Trần Bình\r\n',
      },
    );
    expect(created['rosterSize'], 2);
    final code = created['joinCode']! as String;

    final rejected = await _post(server, '/api/exams/$code/join', {
      'candidateNo': '99',
      'name': 'Người lạ',
    }, expectStatus: 403);
    expect(rejected['error'], 'not_on_roster');

    final join = await _post(server, '/api/exams/$code/join', {
      'candidateNo': '01',
      'name': 'Tên khác',
    });
    expect(join['candidateName'], 'Nguyễn An');
    final token = join['token']! as String;

    final rejoin = await _post(server, '/api/exams/$code/join', {
      'candidateNo': '01',
      'name': 'Tên khác',
    });
    expect(rejoin['token'], token);

    final answer = server.serverSideAnswerFor(token)!;
    await _post(server, '/api/exams/$code/submit', {
      'input': answer,
    }, token: token);

    final status = await _get(
      server,
      '/api/exams/$code',
      token: created['teacherToken']! as String,
    );
    final candidates = (status['candidates']! as List<Object?>)
        .cast<Map<String, Object?>>();
    expect(candidates, hasLength(2));
    expect(candidates.first['joinedAt'], isNotNull);
    expect(candidates.first['score'], 100);
    expect(candidates.last['joinedAt'], isNull);
    expect(candidates.last['score'], isNull);
    expect(status['audit'], hasLength(4));

    final csv = await http.get(
      server.url.resolve('/api/exams/$code/results.csv'),
      headers: {'authorization': 'Bearer ${created['teacherToken']}'},
    );
    expect(csv.statusCode, 200);
    expect(csv.headers['content-type'], startsWith('text/csv'));
    expect(csv.headers['content-disposition'], contains('results.csv'));
    expect(
      csv.body,
      contains('candidateNo,name,score,submittedAt,correctCharacters'),
    );
    expect(csv.body, contains('01,Nguyễn An,100,'));
    expect(csv.body, contains('02,Trần Bình,,,'));

    final unauthorized = await http.get(
      server.url.resolve('/api/exams/$code/results.csv'),
    );
    expect(unauthorized.statusCode, 401);
  });

  test('teacher reviews a submitted paper with a character diff', () async {
    final created = await _createExam(server);
    final code = created['joinCode']! as String;
    final teacher = created['teacherToken']! as String;
    final join = await _post(server, '/api/exams/$code/join', {
      'candidateNo': '01',
      'name': 'Nguyễn An',
    });
    final token = join['token']! as String;
    final candidateId = join['candidateId']! as String;
    final answer = server.serverSideAnswerFor(token)!;
    final typed = 'X${answer.substring(1)}';
    await _post(server, '/api/exams/$code/submit', {
      'input': typed,
    }, token: token);

    final unauthorized = await http.get(
      server.url.resolve('/api/exams/$code/candidates/$candidateId'),
    );
    expect(unauthorized.statusCode, 401);

    final detail = await _get(
      server,
      '/api/exams/$code/candidates/$candidateId',
      token: teacher,
    );
    expect(detail['candidateNo'], '01');
    expect(detail['name'], 'Nguyễn An');
    expect(detail['answer'], answer);
    expect(detail['input'], typed);
    final diff = (detail['diff']! as List<Object?>)
        .cast<Map<String, Object?>>();
    expect(diff, isNotEmpty);
    expect(diff.where((row) => row['kind'] == 'substitution'), hasLength(1));
    expect(
      diff.where((row) => row['kind'] == 'match'),
      hasLength(answer.length - 1),
    );
    final result = detail['result']! as Map<String, Object?>;
    expect(result['signature'], isNotNull);
    expect(result['score'], lessThan(100));

    final audit = (detail['audit']! as List<Object?>)
        .cast<Map<String, Object?>>();
    expect(
      audit.where((entry) => entry['action'] == 'exam.review'),
      hasLength(1),
    );
    expect(
      audit.where((entry) => entry['action'] == 'exam.submit'),
      hasLength(1),
    );

    final pending = await _post(server, '/api/exams/$code/join', {
      'candidateNo': '02',
    });
    final notSubmitted = await http.get(
      server.url.resolve(
        '/api/exams/$code/candidates/${pending['candidateId']}',
      ),
      headers: {'authorization': 'Bearer $teacher'},
    );
    expect(notSubmitted.statusCode, 409);
    expect(notSubmitted.body, contains('not_submitted'));
  });

  test('invalid or duplicate roster CSV is rejected with 400', () async {
    final response = await http.post(
      server.url.resolve('/api/exams'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'spec': const ExamSpec(title: 'Trùng SBD').toJson(),
        'candidatesCsv': '01,An\n01,Binh\n',
      }),
    );
    expect(response.statusCode, 400);
    expect(response.body, contains('duplicate candidateNo'));
  });

  test(
    'rejects unknown exam codes, audio tokens and teacher requests',
    () async {
      final missing = await http.get(server.url.resolve('/api/audio/nope.wav'));
      expect(missing.statusCode, 404);

      final unknown = await _post(server, '/api/exams/NOPE00/join', {
        'candidateNo': '01',
      }, expectStatus: 404);
      expect(unknown['error'], 'exam_not_found');

      final created = await _createExam(server);
      final unauthorized = await http.get(
        server.url.resolve('/api/exams/${created['joinCode']}'),
      );
      expect(unauthorized.statusCode, 401);
    },
  );

  test('teacher commands reach candidates and update exam state', () async {
    final created = await _createExam(server);
    final code = created['joinCode']! as String;
    final teacher = created['teacherToken']! as String;

    final joins = [
      await _post(server, '/api/exams/$code/join', {'candidateNo': '01'}),
      await _post(server, '/api/exams/$code/join', {'candidateNo': '02'}),
    ];
    final clients = <_WsClient>[];
    try {
      for (final join in joins) {
        final client = _WsClient(
          server.url.replace(
            scheme: 'ws',
            path: '/ws',
            queryParameters: {'token': join['token']! as String},
          ),
        );
        clients.add(client);
        expect((await client.next())['type'], 'welcome');
      }

      final paused = await _post(server, '/api/exams/$code/command', {
        'type': ExamCommand.pause,
      }, token: teacher);
      expect(paused['recipients'], 2);
      expect(paused['paused'], isTrue);
      for (final client in clients) {
        final command = await client.next();
        expect(command['type'], ExamCommand.pause);
        expect(command['id'], isA<String>());
        clients[clients.indexOf(client)].send({
          'type': 'command.ack',
          'commandId': command['id'],
        });
        final ack = await client.next();
        expect(ack['type'], 'command.ack');
      }

      final extended = await _post(server, '/api/exams/$code/command', {
        'type': ExamCommand.extend,
        'minutes': 5,
      }, token: teacher);
      expect(extended['recipients'], 2);
      for (final client in clients) {
        final command = await client.next();
        expect(command['type'], ExamCommand.extend);
        expect(command['minutes'], 5);
      }

      final resumed = await _post(server, '/api/exams/$code/command', {
        'type': ExamCommand.resume,
      }, token: teacher);
      expect(resumed['paused'], isFalse);
      expect(resumed['endsAt'], isNotNull);
      for (final client in clients) {
        expect((await client.next())['type'], ExamCommand.resume);
      }

      final announced = await _post(server, '/api/exams/$code/command', {
        'type': ExamCommand.announce,
        'message': 'Còn 5 phút',
        'candidateNo': '01',
      }, token: teacher);
      expect(announced['recipients'], 1);
      expect(announced['message'], 'Còn 5 phút');
      final announcement = await clients.first.next();
      expect(announcement['type'], ExamCommand.announce);
      expect(announcement['message'], 'Còn 5 phút');

      final rejected = await _post(
        server,
        '/api/exams/$code/command',
        {'type': 'exam.rewind'},
        token: teacher,
        expectStatus: 400,
      );
      expect(rejected['error'], 'unknown_command');

      final unauthorized = await _post(
        server,
        '/api/exams/$code/command',
        {'type': ExamCommand.pause},
        token: 'not-teacher',
        expectStatus: 401,
      );
      expect(unauthorized['error'], 'unauthorized');

      final finished = await _post(server, '/api/exams/$code/command', {
        'type': ExamCommand.finish,
      }, token: teacher);
      expect(finished['recipients'], 2);
      expect(finished['finishedAt'], isNotNull);
      for (final client in clients) {
        expect((await client.next())['type'], ExamCommand.finish);
      }

      final status = await _get(server, '/api/exams/$code', token: teacher);
      expect(status['paused'], isFalse);
      expect(status['finishedAt'], isNotNull);
      final audit = (status['audit']! as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(
        audit.where((entry) => entry['action'] == 'exam.command'),
        hasLength(5),
      );
      expect(
        audit.where((entry) => entry['action'] == 'exam.command_ack'),
        hasLength(2),
      );
    } finally {
      for (final client in clients) {
        await client.close();
      }
    }
  });

  test('exams, signatures and audit chain survive a restart', () async {
    final directory = Directory.systemTemp.createTempSync('sangmorse-exam-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final databasePath = '${directory.path}/exam.sqlite3';

    final firstStore = SqliteExamStore.open(databasePath);
    final first = ExamServer(store: firstStore);
    Map<String, Object?> created;
    Map<String, Object?> join;
    Map<String, Object?> submission;
    try {
      await first.start(address: InternetAddress.loopbackIPv4, port: 0);
      created = await _createExam(first);
      final code = created['joinCode']! as String;
      join = await _post(first, '/api/exams/$code/join', {
        'candidateNo': '01',
        'name': 'Nguyễn An',
      });
      final token = join['token']! as String;
      submission = await _post(first, '/api/exams/$code/submit', {
        'input': first.serverSideAnswerFor(token)!,
      }, token: token);
      expect(submission['score'], 100);
      final paused = await _post(first, '/api/exams/$code/command', {
        'type': ExamCommand.pause,
      }, token: created['teacherToken']! as String);
      expect(paused['paused'], isTrue);
    } finally {
      await first.stop(force: true);
      firstStore.close();
    }

    final secondStore = SqliteExamStore.open(databasePath);
    addTearDown(secondStore.close);
    final second = ExamServer(store: secondStore);
    try {
      await second.start(address: InternetAddress.loopbackIPv4, port: 0);
      final code = created['joinCode']! as String;
      final token = join['token']! as String;

      expect(second.publicKeyBase64, isNotEmpty);
      expect(
        second.serverSideAnswerFor(token),
        first.serverSideAnswerFor(token),
      );

      final status = await _get(
        second,
        '/api/exams/$code',
        token: created['teacherToken']! as String,
      );
      expect(status['candidates'], hasLength(1));
      expect(status['results'], hasLength(1));
      expect(status['paused'], isTrue);
      expect(status['audit'], hasLength(4));
      final restored =
          (status['results']! as List<Object?>).first! as Map<String, Object?>;
      expect(restored['signature'], submission['signature']);

      final parsed = ExamResult.fromJson(restored);
      expect(
        await ResultSigner.verify(
          publicKeyBase64: restored['publicKey']! as String,
          result: parsed,
          signatureBase64: restored['signature']! as String,
        ),
        isTrue,
      );
      expect(restored['publicKey'], second.publicKeyBase64);

      final resubmitted = await _post(second, '/api/exams/$code/submit', {
        'input': '',
      }, token: token);
      expect(resubmitted['signature'], submission['signature']);

      final rejoined = await _post(second, '/api/exams/$code/join', {
        'candidateNo': '01',
      });
      expect(rejoined['token'], token);

      final resumed = await _post(second, '/api/exams/$code/command', {
        'type': ExamCommand.resume,
      }, token: created['teacherToken']! as String);
      expect(resumed['paused'], isFalse);
      expect(resumed['endsAt'], isNotNull);
    } finally {
      await second.stop(force: true);
    }
  });
}

Future<Map<String, Object?>> _createExam(
  ExamServer server, {
  Map<String, Object?> extra = const {},
}) async {
  const spec = ExamSpec(
    title: 'Thi thử 5 máy',
    groups: 2,
    groupSize: 4,
    wpm: 20,
    durationMinutes: 15,
  );
  final response = await http.post(
    server.url.resolve('/api/exams'),
    headers: {'content-type': 'application/json'},
    body: jsonEncode({'spec': spec.toJson(), ...extra}),
  );
  expect(response.statusCode, 201, reason: response.body);
  return jsonDecode(response.body) as Map<String, Object?>;
}

Future<Map<String, Object?>> _post(
  ExamServer server,
  String path,
  Map<String, Object?> body, {
  String? token,
  int expectStatus = 200,
}) async {
  final response = await http.post(
    server.url.resolve(path),
    headers: {
      'content-type': 'application/json',
      if (token != null) 'authorization': 'Bearer $token',
    },
    body: jsonEncode(body),
  );
  expect(response.statusCode, expectStatus, reason: response.body);
  return jsonDecode(response.body) as Map<String, Object?>;
}

Future<Map<String, Object?>> _get(
  ExamServer server,
  String path, {
  required String token,
}) async {
  final response = await http.get(
    server.url.resolve(path),
    headers: {'authorization': 'Bearer $token'},
  );
  expect(response.statusCode, 200, reason: response.body);
  return jsonDecode(response.body) as Map<String, Object?>;
}

final class _WsClient {
  _WsClient(Uri uri) : _channel = WebSocketChannel.connect(uri) {
    _channel.stream.listen(_onMessage, onError: _onError, onDone: _onDone);
  }

  final WebSocketChannel _channel;
  final List<Map<String, Object?>> _pending = [];
  final List<Completer<Map<String, Object?>>> _waiters = [];

  void _onMessage(Object? raw) {
    final message = jsonDecode('$raw') as Map<String, Object?>;
    if (_waiters.isNotEmpty) {
      _waiters.removeAt(0).complete(message);
    } else {
      _pending.add(message);
    }
  }

  void _onError(Object error) {
    for (final waiter in _waiters) {
      if (!waiter.isCompleted) waiter.completeError(error);
    }
    _waiters.clear();
  }

  void _onDone() {
    for (final waiter in _waiters) {
      if (!waiter.isCompleted) {
        waiter.completeError(StateError('socket closed'));
      }
    }
    _waiters.clear();
  }

  Future<Map<String, Object?>> next() {
    if (_pending.isNotEmpty) return Future.value(_pending.removeAt(0));
    final completer = Completer<Map<String, Object?>>();
    _waiters.add(completer);
    return completer.future.timeout(const Duration(seconds: 10));
  }

  void send(Map<String, Object?> message) {
    _channel.sink.add(jsonEncode(message));
  }

  Future<void> close() => _channel.sink.close();
}
