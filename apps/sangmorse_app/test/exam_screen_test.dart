import 'dart:typed_data';

import 'package:audio_engine/audio_engine.dart';
import 'package:exam_protocol/exam_protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/exam/exam_client.dart';
import 'package:sangmorse_app/exam/kiosk_mode.dart';
import 'package:sangmorse_app/screens/exam_screen.dart';
import 'package:ui_kit/ui_kit.dart';

import 'support/fakes.dart';

final _startedAt = DateTime.utc(2026, 12, 7, 9);

ExamJoin _join() => ExamJoin(
  joinCode: 'ABC123',
  baseUri: Uri.parse('http://192.168.1.10:8080'),
  candidateId: 'candidate-1',
  candidateNo: '01',
  candidateName: 'Nguyễn An',
  token: 'token-1',
  exam: const ExamSpec(
    title: 'Ca thi thử',
    groups: 2,
    groupSize: 5,
    wpm: 20,
    durationMinutes: 15,
  ),
  audioUrl: '/api/audio/token-1.wav',
  startedAt: _startedAt,
  endsAt: _startedAt.add(const Duration(minutes: 15)),
);

ExamSubmission _submission() => ExamSubmission(
  result: ExamResult(
    examId: 'exam-1',
    candidateId: 'candidate-1',
    candidateNo: '01',
    input: 'PARIS PARIS',
    score: 100,
    correctCharacters: 10,
    substitutions: 0,
    missing: 0,
    extra: 0,
    submittedAt: _startedAt,
  ),
  signature: 'c2lnbmF0dXJl',
  publicKey: 'cHVibGljLWtleQ==',
);

Uint8List _wav() {
  final samples = Float32List(4800); // 100 ms at 48 kHz
  return encodeWav16(samples, sampleRate: 48000);
}

Future<void> _pumpScreen(
  WidgetTester tester,
  FakeMorsePlayer player,
  FakeExamGateway gateway, {
  FakeKioskMode? kiosk,
  FakeExamEventReporter? events,
  FakeExamCommandChannel? commands,
  ValueChanged<bool>? onSessionChanged,
}) async {
  tester.view.physicalSize = const Size(1280, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      home: ExamScreen(
        player: player,
        gateway: gateway,
        kiosk: kiosk,
        events: events,
        commands: commands,
        onSessionChanged: onSessionChanged,
      ),
    ),
  );
}

Future<void> _joinExam(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('examCode')), 'abc123');
  await tester.enterText(find.byKey(const Key('examCandidateNo')), '01');
  await tester.enterText(find.byKey(const Key('examName')), 'Nguyễn An');
  await tester.tap(find.byKey(const Key('examJoinButton')));
  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('joins an exam, plays the streamed audio and submits', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    final gateway = FakeExamGateway()
      ..joinResult = _join()
      ..audio = _wav()
      ..submissionResult = _submission();
    await _pumpScreen(tester, player, gateway);

    expect(find.text('Vào ca thi do giáo viên mở.'), findsOneWidget);
    await _joinExam(tester);

    expect(gateway.joins, 1);
    expect(gateway.fetches, 1);
    expect(player.wavs, hasLength(1));
    expect(find.text('Ca thi thử'), findsOneWidget);
    expect(find.text('SBD 01'), findsOneWidget);
    expect(find.byKey(const Key('examSpeedCalibrationNote')), findsOneWidget);
    expect(find.textContaining('hiệu chỉnh theo chữ và số'), findsWidgets);
    expect(find.text('Phát lại đề'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('examAnswer')), 'PARIS PARIS');
    await tester.tap(find.byKey(const Key('examSubmitButton')));
    await tester.pumpAndSettle();

    expect(gateway.submissions, 1);
    expect(gateway.submittedInput, 'PARIS PARIS');
    expect(find.textContaining('100 điểm'), findsOneWidget);
    expect(find.textContaining('Kết quả đã được ký Ed25519'), findsOneWidget);
    expect(player.stopCount, greaterThan(0));
  });

  testWidgets('shows a friendly error when the join fails', (tester) async {
    final player = FakeMorsePlayer();
    final gateway = FakeExamGateway()
      ..joinError = const ExamClientException('Không tìm thấy ca thi.');
    await _pumpScreen(tester, player, gateway);

    await _joinExam(tester);

    expect(find.textContaining('Không tìm thấy ca thi'), findsOneWidget);
    expect(find.text('Vào ca thi do giáo viên mở.'), findsOneWidget);
    expect(player.wavs, isEmpty);
  });

  testWidgets('requires a candidate number before joining', (tester) async {
    final player = FakeMorsePlayer();
    final gateway = FakeExamGateway()..joinResult = _join();
    await _pumpScreen(tester, player, gateway);

    await tester.tap(find.byKey(const Key('examJoinButton')));
    await tester.pump();

    expect(gateway.joins, 0);
    expect(find.textContaining('số báo danh'), findsOneWidget);
  });

  testWidgets('fills the form from a QR join link', (tester) async {
    final player = FakeMorsePlayer();
    final gateway = FakeExamGateway()..joinResult = _join();
    await _pumpScreen(tester, player, gateway);

    await tester.enterText(
      find.byKey(const Key('examJoinLink')),
      'sangmorse://join?host=10.1.2.3&port=9000&code=abc123',
    );
    await tester.tap(find.byTooltip('Điền thông tin'));
    await tester.pump();

    expect(
      tester
          .widget<TextField>(find.byKey(const Key('examHost')))
          .controller!
          .text,
      '10.1.2.3',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('examPort')))
          .controller!
          .text,
      '9000',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('examCode')))
          .controller!
          .text,
      'ABC123',
    );
  });

  testWidgets('enables kiosk, locks navigation and reports focus loss', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    final gateway = FakeExamGateway()
      ..joinResult = _join()
      ..audio = _wav()
      ..submissionResult = _submission();
    final kiosk = FakeKioskMode();
    final events = FakeExamEventReporter();
    final sessionChanges = <bool>[];
    await _pumpScreen(
      tester,
      player,
      gateway,
      kiosk: kiosk,
      events: events,
      onSessionChanged: sessionChanges.add,
    );

    await _joinExam(tester);

    expect(kiosk.enabled, isTrue);
    expect(sessionChanges, [true]);
    expect(events.events.map((event) => event.type), contains('exam.joined'));
    expect(events.events.map((event) => event.type), contains('audio.loaded'));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(
      events.events.map((event) => event.type),
      containsAll(['exam.focus_lost', 'exam.focus_resumed']),
    );
    expect(find.textContaining('mất focus'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('examAnswer')), 'PARIS PARIS');
    await tester.tap(find.byKey(const Key('examSubmitButton')));
    await tester.pumpAndSettle();

    expect(kiosk.enabled, isFalse);
    expect(sessionChanges, [true, false]);
    expect(
      events.events.map((event) => event.type),
      contains('exam.submitted'),
    );
  });

  testWidgets('applies pause, extension, announcement and finish commands', (
    tester,
  ) async {
    final player = FakeMorsePlayer();
    final gateway = FakeExamGateway()
      ..joinResult = _join()
      ..audio = _wav()
      ..submissionResult = _submission();
    final commands = FakeExamCommandChannel();
    await _pumpScreen(tester, player, gateway, commands: commands);

    await _joinExam(tester);
    expect(commands.connects, 1);
    expect(find.text('Lệnh trực tiếp'), findsOneWidget);

    commands.emit(
      ExamCommand(
        id: 'cmd-pause',
        type: ExamCommand.pause,
        issuedAt: _startedAt,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('examPausedBanner')), findsOneWidget);
    expect(find.text('Tạm dừng'), findsOneWidget);
    expect(player.stopCount, greaterThan(0));
    final playButton = tester.widget<FilledButton>(
      find.byKey(const Key('examPlayButton')),
    );
    expect(playButton.onPressed, isNull);

    commands.emit(
      ExamCommand(
        id: 'cmd-resume',
        type: ExamCommand.resume,
        issuedAt: _startedAt,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('examPausedBanner')), findsNothing);

    final extendedEnd = _startedAt.add(const Duration(minutes: 20));
    commands.emit(
      ExamCommand(
        id: 'cmd-extend',
        type: ExamCommand.extend,
        issuedAt: _startedAt,
        minutes: 5,
        endsAt: extendedEnd,
      ),
    );
    await tester.pumpAndSettle();
    final local = extendedEnd.toLocal();
    final label =
        'Kết thúc ${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    expect(find.text(label), findsOneWidget);

    commands.emit(
      ExamCommand(
        id: 'cmd-announce',
        type: ExamCommand.announce,
        issuedAt: _startedAt,
        message: 'Còn 5 phút, kiểm tra bài làm.',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Còn 5 phút, kiểm tra bài làm.'), findsOneWidget);

    commands.emit(
      ExamCommand(
        id: 'cmd-finish',
        type: ExamCommand.finish,
        issuedAt: _startedAt,
        endsAt: _startedAt,
      ),
    );
    await tester.pumpAndSettle();
    expect(gateway.submissions, 1);
    expect(gateway.submittedInput, '');
    expect(find.text('Đã kết thúc'), findsOneWidget);
    expect(find.textContaining('100 điểm'), findsOneWidget);
  });
}
