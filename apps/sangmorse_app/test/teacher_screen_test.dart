import 'package:exam_protocol/exam_protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/exam/teacher_client.dart';
import 'package:sangmorse_app/screens/teacher_screen.dart';
import 'package:ui_kit/ui_kit.dart';

import 'support/fakes.dart';

final _createdAt = DateTime.utc(2026, 12, 8, 8);
final _startedAt = DateTime.utc(2026, 12, 8, 8, 1);

TeacherExam _exam() => TeacherExam(
  baseUri: Uri.parse('http://192.168.1.10:8080'),
  examId: 'exam-1',
  joinCode: 'ABC123',
  joinUri: 'sangmorse://join?host=192.168.1.10&port=8080&code=ABC123',
  teacherToken: 'teacher-token',
  createdAt: _createdAt,
  rosterSize: 2,
);

TeacherStatus _status() => TeacherStatus(
  examId: 'exam-1',
  joinCode: 'ABC123',
  spec: const ExamSpec(
    title: 'Ca thi thử',
    groups: 2,
    groupSize: 5,
    wpm: 20,
    durationMinutes: 15,
  ),
  createdAt: _createdAt,
  startedAt: _startedAt,
  endsAt: _startedAt.add(const Duration(minutes: 15)),
  paused: false,
  finishedAt: null,
  serverTime: _startedAt,
  rosterEnforced: true,
  candidates: [
    TeacherCandidate(
      candidateId: 'candidate-1',
      candidateNo: '01',
      name: 'Nguyễn An',
      joinedAt: _startedAt,
      submittedAt: _startedAt,
      score: 100,
      focusLosses: 0,
      result: TeacherResult(
        result: ExamResult(
          examId: 'exam-1',
          candidateId: 'candidate-1',
          candidateNo: '01',
          input: 'PARIS',
          score: 100,
          correctCharacters: 5,
          substitutions: 0,
          missing: 0,
          extra: 0,
          submittedAt: _startedAt,
        ),
        signature: 'c2ln',
        publicKey: 'cHVi',
        verified: true,
      ),
    ),
    TeacherCandidate(
      candidateId: 'candidate-2',
      candidateNo: '02',
      name: 'Trần Bình',
      joinedAt: _startedAt,
      submittedAt: null,
      score: null,
      focusLosses: 1,
      result: null,
    ),
  ],
);

Future<void> _pump(WidgetTester tester, FakeTeacherGateway gateway) async {
  tester.view.physicalSize = const Size(1280, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      home: TeacherScreen(gateway: gateway),
    ),
  );
}

Future<void> _createExam(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const Key('teacherRoster')),
    '01,Nguyễn An\n02,Trần Bình',
  );
  await tester.pump();
  await tester.tap(find.byKey(const Key('teacherCreateButton')));
  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('creates an exam and shows the QR, roster and score', (
    tester,
  ) async {
    final gateway = FakeTeacherGateway()
      ..createResult = _exam()
      ..statusResult = _status();
    await _pump(tester, gateway);

    expect(find.text('Mở ca thi trên mạng LAN.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('teacherRoster')),
      '01,Nguyễn An\n02,Trần Bình',
    );
    await tester.pump();
    expect(find.text('2 thí sinh'), findsOneWidget);

    await tester.tap(find.byKey(const Key('teacherCreateButton')));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(gateway.creates, 1);
    expect(gateway.fetches, greaterThanOrEqualTo(1));
    expect(find.text('ABC123'), findsOneWidget);
    expect(find.byKey(const Key('teacherQr')), findsOneWidget);
    expect(find.text('Nguyễn An'), findsOneWidget);
    expect(find.text('Trần Bình'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(find.text('1/2 đã nộp'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sends pause, extend, announcement and finish commands', (
    tester,
  ) async {
    final gateway = FakeTeacherGateway()
      ..createResult = _exam()
      ..statusResult = _status();
    await _pump(tester, gateway);
    await _createExam(tester);

    await tester.tap(find.byKey(const Key('teacherPause')));
    await tester.pumpAndSettle();
    expect(gateway.commands.first.type, ExamCommand.pause);
    expect(find.textContaining('Đã tạm dừng ca thi'), findsOneWidget);

    await tester.tap(find.byKey(const Key('teacherExtend')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('teacherExtendMinutes')), '7');
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Gia hạn'),
      ),
    );
    await tester.pumpAndSettle();
    expect(gateway.commands.last.type, ExamCommand.extend);
    expect(gateway.commands.last.minutes, 7);

    await tester.tap(find.byKey(const Key('teacherAnnounce')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('teacherAnnouncement')),
      'Còn 5 phút.',
    );
    await tester.tap(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('Gửi')),
    );
    await tester.pumpAndSettle();
    expect(gateway.commands.last.type, ExamCommand.announce);
    expect(gateway.commands.last.message, 'Còn 5 phút.');

    await tester.tap(find.byKey(const Key('teacherFinish')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Kết thúc'),
      ),
    );
    await tester.pumpAndSettle();
    expect(gateway.commands.last.type, ExamCommand.finish);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('exports the results CSV into a copy dialog', (tester) async {
    final gateway = FakeTeacherGateway()
      ..createResult = _exam()
      ..statusResult = _status()
      ..resultsCsv = '\uFEFFcandidateNo,name\r\n01,Nguyễn An\r\n';
    await _pump(tester, gateway);
    await _createExam(tester);

    await tester.tap(find.byTooltip('Xuất CSV'));
    await tester.pumpAndSettle();

    expect(find.textContaining('candidateNo,name'), findsOneWidget);
    expect(find.text('Sao chép CSV'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('surfaces a create error and keeps the form', (tester) async {
    final gateway = FakeTeacherGateway()
      ..createError = const TeacherClientException('Máy chủ không phản hồi.');
    await _pump(tester, gateway);

    await tester.tap(find.byKey(const Key('teacherCreateButton')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('teacherError')), findsOneWidget);
    expect(find.textContaining('Máy chủ không phản hồi'), findsOneWidget);
    expect(find.byKey(const Key('teacherCreateButton')), findsOneWidget);
    expect(gateway.creates, 1);
  });
}
