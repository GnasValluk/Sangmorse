import 'dart:io';

import 'package:audio_engine/audio_engine.dart';
import 'package:exam_protocol/exam_protocol.dart';
import 'package:exam_server/exam_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/exam/exam_client.dart';

void main() {
  late ExamServer server;

  setUp(() async {
    server = ExamServer();
    await server.start(address: InternetAddress.loopbackIPv4, port: 0);
  });

  tearDown(() async {
    await server.stop(force: true);
  });

  test('joins, downloads audio and submits through the real server', () async {
    final created = await server.createExam(
      const ExamSpec(
        title: 'Ca thi thử',
        groups: 2,
        groupSize: 5,
        wpm: 20,
        durationMinutes: 15,
      ),
    );
    final client = ExamClient();

    final join = await client.join(
      baseUri: server.url,
      joinCode: created['joinCode']! as String,
      candidateNo: '01',
      name: 'Nguyễn An',
    );

    expect(join.exam.title, 'Ca thi thử');
    expect(join.exam.wpm, 20);
    expect(join.candidateNo, '01');
    expect(join.audioUri.toString(), contains('/api/audio/'));
    expect(join.endsAt.isAfter(join.startedAt), isTrue);

    final wav = await client.fetchAudio(join);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(wavDuration(wav), greaterThan(const Duration(seconds: 1)));

    final answer = server.serverSideAnswerFor(join.token)!;
    final submission = await client.submit(join: join, input: '= $answer +');

    expect(submission.result.score, 100);
    expect(submission.result.candidateNo, '01');
    expect(submission.signature, isNotEmpty);
    expect(submission.publicKey, server.publicKeyBase64);
  });

  test('surfaces server errors with their status code', () async {
    final client = ExamClient();

    await expectLater(
      client.join(baseUri: server.url, joinCode: 'NOPE00', candidateNo: '01'),
      throwsA(
        isA<ExamClientException>()
            .having((error) => error.statusCode, 'statusCode', 404)
            .having(
              (error) => error.message,
              'message',
              contains('exam_not_found'),
            ),
      ),
    );
  });
}
