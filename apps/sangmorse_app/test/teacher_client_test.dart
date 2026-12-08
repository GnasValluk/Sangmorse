import 'dart:io';

import 'package:exam_protocol/exam_protocol.dart';
import 'package:exam_server/exam_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morse_core/morse_core.dart';
import 'package:sangmorse_app/exam/exam_client.dart';
import 'package:sangmorse_app/exam/teacher_client.dart';

void main() {
  late ExamServer server;
  late TeacherClient teacher;

  setUp(() async {
    server = ExamServer();
    await server.start(address: InternetAddress.loopbackIPv4, port: 0);
    teacher = TeacherClient();
  });

  tearDown(() async {
    await server.stop(force: true);
  });

  test(
    'creates a roster exam, watches submissions and sends commands',
    () async {
      final exam = await teacher.createExam(
        baseUri: server.url,
        spec: const ExamSpec(
          title: 'Ca thi HK1',
          groups: 2,
          groupSize: 5,
          wpm: 20,
          durationMinutes: 15,
        ),
        rosterCsv: '01,Nguyễn An\n02,Trần Bình',
      );

      expect(exam.joinCode, hasLength(6));
      expect(exam.joinUri, startsWith('sangmorse://join?'));
      expect(exam.joinUri, contains('code=${exam.joinCode}'));
      expect(exam.rosterSize, 2);
      expect(exam.teacherToken, isNotEmpty);

      var status = await teacher.fetchStatus(exam);
      expect(status.candidates, hasLength(2));
      expect(status.rosterEnforced, isTrue);
      expect(status.joinedCount, 0);
      expect(status.submittedCount, 0);
      expect(status.averageScore, isNull);
      expect(status.paused, isFalse);
      expect(status.isFinished, isFalse);

      final candidate = ExamClient();
      final join = await candidate.join(
        baseUri: server.url,
        joinCode: exam.joinCode,
        candidateNo: '01',
      );
      final answer = server.serverSideAnswerFor(join.token)!;
      await candidate.reportEvent(
        join: join,
        type: 'exam.focus_lost',
        detail: const {'state': 'inactive'},
      );
      await candidate.submit(join: join, input: answer);

      status = await teacher.fetchStatus(exam);
      final first = status.candidates.firstWhere(
        (row) => row.candidateNo == '01',
      );
      expect(first.name, 'Nguyễn An');
      expect(first.hasJoined, isTrue);
      expect(first.hasSubmitted, isTrue);
      expect(first.score, 100);
      expect(first.focusLosses, 1);
      expect(first.result, isNotNull);
      expect(first.result!.verified, isTrue);
      expect(status.submittedCount, 1);
      expect(status.averageScore, 100);

      final ack = await teacher.sendCommand(
        exam: exam,
        type: ExamCommand.pause,
      );
      expect(ack.type, ExamCommand.pause);
      expect(ack.paused, isTrue);
      expect(ack.recipients, 0);

      status = await teacher.fetchStatus(exam);
      expect(status.paused, isTrue);

      final csv = await teacher.fetchResultsCsv(exam);
      expect(csv, contains('candidateNo,name'));
      expect(csv, contains('Nguyễn An'));
      expect(csv, contains('100'));
    },
  );

  test(
    'teacher reviews a submitted paper with diff, signature and audit',
    () async {
      final exam = await teacher.createExam(
        baseUri: server.url,
        spec: const ExamSpec(title: 'Ca thi phúc khảo'),
        rosterCsv: '01,Nguyễn An',
      );
      final candidate = ExamClient();
      final join = await candidate.join(
        baseUri: server.url,
        joinCode: exam.joinCode,
        candidateNo: '01',
      );
      final answer = server.serverSideAnswerFor(join.token)!;
      final typed = 'X${answer.substring(1)}';
      await candidate.submit(join: join, input: typed);

      final detail = await teacher.fetchCandidateDetail(exam, join.candidateId);
      expect(detail.candidateNo, '01');
      expect(detail.name, 'Nguyễn An');
      expect(detail.answer, answer);
      expect(detail.input, typed);
      expect(detail.score, lessThan(100));
      expect(
        detail.diff.where((segment) => segment.kind == DiffKind.substitution),
        hasLength(1),
      );
      expect(
        detail.diff.where((segment) => segment.kind == DiffKind.match),
        hasLength(answer.length - 1),
      );
      expect(detail.result, isNotNull);
      expect(detail.result!.verified, isTrue);
      expect(
        detail.audit.map((event) => event.action),
        containsAll(<String>['exam.join', 'exam.submit', 'exam.review']),
      );

      final restored = TeacherExam.fromJson(exam.baseUri, exam.toJson());
      expect(restored.joinCode, exam.joinCode);
      expect(restored.teacherToken, exam.teacherToken);
      expect(restored.rosterSize, exam.rosterSize);
      expect(restored.createdAt, exam.createdAt);
    },
  );

  test('rejects unknown teacher tokens with a 401', () async {
    final exam = await teacher.createExam(
      baseUri: server.url,
      spec: const ExamSpec(title: 'Ca thi thử'),
    );
    final forged = TeacherExam(
      baseUri: exam.baseUri,
      examId: exam.examId,
      joinCode: exam.joinCode,
      joinUri: exam.joinUri,
      teacherToken: 'not-the-token',
      createdAt: exam.createdAt,
      rosterSize: exam.rosterSize,
    );

    await expectLater(
      teacher.fetchStatus(forged),
      throwsA(
        isA<TeacherClientException>().having(
          (error) => error.statusCode,
          'statusCode',
          401,
        ),
      ),
    );
  });

  test('reports invalid roster CSV from the server', () async {
    await expectLater(
      teacher.createExam(
        baseUri: server.url,
        spec: const ExamSpec(title: 'Ca thi thử'),
        rosterCsv: '01,An\n01,Bình',
      ),
      throwsA(isA<TeacherClientException>()),
    );
  });
}
