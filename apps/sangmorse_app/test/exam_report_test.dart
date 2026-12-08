import 'package:exam_protocol/exam_protocol.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/exam/exam_report_assets.dart';
import 'package:sangmorse_app/exam/teacher_client.dart';

final _createdAt = DateTime.utc(2026, 12, 8, 8);
final _startedAt = DateTime.utc(2026, 12, 8, 8, 1);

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
      focusLosses: 1,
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
      focusLosses: 0,
      result: null,
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('builds an A4 PDF report with the exam and candidate table', () async {
    final bytes = await buildExamReportPdfFromAssets(
      _status(),
      generatedAt: _startedAt,
    );

    expect(bytes.length, greaterThan(1000));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(String.fromCharCodes(bytes.take(1024)), contains('ABC123'));
  });
}
