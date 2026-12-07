import 'dart:async';
import 'dart:io';

import 'package:exam_protocol/exam_protocol.dart';
import 'package:exam_server/exam_server.dart';

Future<void> main(List<String> args) async {
  final port = _intArg(args, '--port') ?? 8080;
  final server = ExamServer();
  await server.start(port: port);

  final summary = await server.createExam(
    const ExamSpec(
      title: 'Ca thi demo',
      groups: 10,
      groupSize: 5,
      wpm: 18,
      durationMinutes: 15,
    ),
  );

  stdout.writeln('Sangmorse exam server');
  stdout.writeln('  HTTP      : ${server.url}');
  stdout.writeln('  Join code : ${summary['joinCode']}');
  stdout.writeln('  Join URI  : ${summary['joinUri']}');
  stdout.writeln('  Teacher   : ${summary['teacherToken']}');
  stdout.writeln('  Public key: ${server.publicKeyBase64}');
  stdout.writeln('Press Ctrl+C to stop.');

  await ProcessSignal.sigint.watch().first;
  await server.stop(force: true);
  exit(0);
}

int? _intArg(List<String> args, String name) {
  final index = args.indexOf(name);
  if (index < 0 || index + 1 >= args.length) return null;
  return int.tryParse(args[index + 1]);
}
