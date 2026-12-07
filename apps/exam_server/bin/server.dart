import 'dart:async';
import 'dart:io';

import 'package:exam_protocol/exam_protocol.dart';
import 'package:exam_server/exam_server.dart';

Future<void> main(List<String> args) async {
  final port = _intArg(args, '--port') ?? 8080;
  final rosterPath = _stringArg(args, '--roster');
  final dbPath = _stringArg(args, '--db');
  final roster = rosterPath == null
      ? const <RosterEntry>[]
      : parseCandidateCsv(File(rosterPath).readAsStringSync());
  final store = dbPath == null ? null : SqliteExamStore.open(dbPath);
  final server = ExamServer(store: store);
  await server.start(port: port);

  final summary = await server.createExam(
    const ExamSpec(
      title: 'Ca thi demo',
      groups: 10,
      groupSize: 5,
      wpm: 18,
      durationMinutes: 15,
    ),
    candidates: roster,
  );

  stdout.writeln('Sangmorse exam server');
  stdout.writeln('  HTTP      : ${server.url}');
  stdout.writeln('  Join code : ${summary['joinCode']}');
  stdout.writeln('  Join URI  : ${summary['joinUri']}');
  stdout.writeln('  Teacher   : ${summary['teacherToken']}');
  stdout.writeln('  Public key: ${server.publicKeyBase64}');
  stdout.writeln(
    '  Storage   : ${dbPath ?? 'in-memory'} '
    '(restored ${store?.examCount ?? 0} exam(s) plus this one)',
  );
  if (roster.isNotEmpty) {
    stdout.writeln('  Roster    : ${roster.length} thí sinh ($rosterPath)');
  }
  stdout.writeln('Press Ctrl+C to stop.');

  await ProcessSignal.sigint.watch().first;
  await server.dispose(force: true);
  exit(0);
}

int? _intArg(List<String> args, String name) {
  final index = args.indexOf(name);
  if (index < 0 || index + 1 >= args.length) return null;
  return int.tryParse(args[index + 1]);
}

String? _stringArg(List<String> args, String name) {
  final index = args.indexOf(name);
  if (index < 0 || index + 1 >= args.length) return null;
  return args[index + 1];
}
