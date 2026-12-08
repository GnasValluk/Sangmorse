import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'teacher_client.dart';

/// Persists the teacher dashboard session so closing the app does not lose the
/// exam code and teacher token.
abstract interface class TeacherSessionStore {
  /// Reads the saved session, or `null` when there is none.
  Future<TeacherExam?> read();

  /// Saves [exam], replacing any previous session.
  Future<void> write(TeacherExam exam);

  /// Removes the saved session.
  Future<void> clear();
}

/// File-backed store under the application support directory.
///
/// Writes are atomic (temporary file + rename) and read errors are treated as
/// "no session" so a corrupt file never blocks the dashboard.
final class FileTeacherSessionStore implements TeacherSessionStore {
  /// Creates a store.
  ///
  /// [fileName] and [directoryProvider] are injectable for tests and future
  /// migrations.
  FileTeacherSessionStore({
    this.fileName = 'teacher_session.json',
    Future<Directory> Function()? directoryProvider,
  }) : _directoryProvider =
           directoryProvider ?? getApplicationSupportDirectory;

  /// Name of the JSON file.
  final String fileName;

  final Future<Directory> Function() _directoryProvider;

  Future<File> _file() async {
    final directory = await _directoryProvider();
    final folder = Directory(
      '${directory.path}${Platform.pathSeparator}sangmorse',
    );
    await folder.create(recursive: true);
    return File('${folder.path}${Platform.pathSeparator}$fileName');
  }

  @override
  Future<TeacherExam?> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return null;
      final text = await file.readAsString();
      if (text.trim().isEmpty) return null;
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, Object?>) return null;
      final baseUri = Uri.tryParse((decoded['baseUri'] ?? '').toString());
      if (baseUri == null || !baseUri.hasScheme) return null;
      return TeacherExam.fromJson(baseUri, decoded);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(TeacherExam exam) async {
    final file = await _file();
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(exam.toJson()), flush: true);
    await temporary.rename(file.path);
  }

  @override
  Future<void> clear() async {
    try {
      final file = await _file();
      if (await file.exists()) await file.delete();
    } on Object {
      // A missing or locked file is not fatal: the next write replaces it.
    }
  }
}

/// In-memory store used by widget tests and previews.
final class MemoryTeacherSessionStore implements TeacherSessionStore {
  /// Creates a store, optionally with a saved session.
  MemoryTeacherSessionStore([this.value]);

  /// Current saved session.
  TeacherExam? value;

  @override
  Future<TeacherExam?> read() async => value;

  @override
  Future<void> write(TeacherExam exam) async => value = exam;

  @override
  Future<void> clear() async => value = null;
}
