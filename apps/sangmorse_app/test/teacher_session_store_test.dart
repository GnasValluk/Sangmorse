import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/exam/teacher_client.dart';
import 'package:sangmorse_app/exam/teacher_session_store.dart';

TeacherExam _exam() => TeacherExam(
  baseUri: Uri.parse('http://192.168.1.10:8080'),
  examId: 'exam-1',
  joinCode: 'ABC123',
  joinUri: 'sangmorse://join?host=192.168.1.10&port=8080&code=ABC123',
  teacherToken: 'teacher-token',
  createdAt: DateTime.utc(2026, 12, 8, 8),
  rosterSize: 2,
);

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('sangmorse_session');
  });

  tearDown(() async {
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  FileTeacherSessionStore store() =>
      FileTeacherSessionStore(directoryProvider: () async => directory);

  test('writes, reads and clears a teacher session atomically', () async {
    final sessions = store();
    expect(await sessions.read(), isNull);

    await sessions.write(_exam());
    final restored = await sessions.read();
    expect(restored, isNotNull);
    expect(restored!.joinCode, 'ABC123');
    expect(restored.teacherToken, 'teacher-token');
    expect(restored.baseUri, Uri.parse('http://192.168.1.10:8080'));
    expect(restored.rosterSize, 2);
    expect(restored.createdAt, DateTime.utc(2026, 12, 8, 8));

    final folder = Directory(
      '${directory.path}${Platform.pathSeparator}sangmorse',
    );
    expect(
      File(
        '${folder.path}${Platform.pathSeparator}teacher_session.json.tmp',
      ).existsSync(),
      isFalse,
    );

    await sessions.clear();
    expect(await sessions.read(), isNull);
  });

  test('treats a corrupt session file as no session', () async {
    final sessions = store();
    await sessions.write(_exam());
    final folder = Directory(
      '${directory.path}${Platform.pathSeparator}sangmorse',
    );
    await File(
      '${folder.path}${Platform.pathSeparator}teacher_session.json',
    ).writeAsString('{not json');

    expect(await sessions.read(), isNull);

    await sessions.write(_exam());
    expect((await sessions.read())!.joinCode, 'ABC123');
  });
}
