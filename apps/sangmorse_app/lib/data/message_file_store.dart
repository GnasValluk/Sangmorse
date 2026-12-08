import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'progress_models.dart';

/// Reads and writes transmissions as plain UTF-8 `.txt` files.
///
/// Files live under `Documents/sangmorse/messages` on every platform that
/// exposes a documents directory. The body is plain text so a transmission can
/// be edited in any text editor; an optional `#` header keeps its name.
final class MessageFileStore {
  /// Creates a store.
  ///
  /// [directoryOverride] is injectable for tests.
  MessageFileStore({Directory? directoryOverride})
    : _directoryOverride = directoryOverride;

  final Directory? _directoryOverride;

  /// Resolves (and creates) the messages folder.
  Future<Directory> directory() async {
    final override = _directoryOverride;
    if (override != null) {
      await override.create(recursive: true);
      return override;
    }
    final documents = await getApplicationDocumentsDirectory();
    final folder = Directory(
      '${documents.path}${Platform.pathSeparator}sangmorse'
      '${Platform.pathSeparator}messages',
    );
    await folder.create(recursive: true);
    return folder;
  }

  /// Writes [message] to a `.txt` file and returns the absolute path.
  Future<String> exportMessage(SavedMessage message) async {
    final folder = await directory();
    final base = _slug(message.name.isEmpty ? message.text : message.name);
    final stamp = message.createdAt.toUtc().millisecondsSinceEpoch;
    final file = File(
      '${folder.path}${Platform.pathSeparator}$base-$stamp.txt',
    );
    final buffer = StringBuffer()
      ..writeln('# Sangmorse transmission')
      ..writeln('# name: ${message.name}')
      ..writeln('# exported: ${DateTime.now().toUtc().toIso8601String()}')
      ..writeln()
      ..write(message.text);
    await file.writeAsString(buffer.toString(), flush: true);
    return file.path;
  }

  /// Writes every message to its own `.txt` file and returns the paths.
  Future<List<String>> exportAll(List<SavedMessage> messages) async {
    final paths = <String>[];
    for (final message in messages) {
      paths.add(await exportMessage(message));
    }
    return paths;
  }

  /// Reads every `.txt` file in the messages folder.
  Future<List<SavedMessage>> importDirectory() async {
    final folder = await directory();
    if (!await folder.exists()) return const [];
    final result = <SavedMessage>[];
    await for (final entity in folder.list()) {
      if (entity is! File || !entity.path.toLowerCase().endsWith('.txt')) {
        continue;
      }
      final content = await entity.readAsString();
      result.add(
        parse(
          content,
          fallbackName: _baseName(entity.path),
          createdAt: await entity.lastModified(),
        ),
      );
    }
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  /// Reads a single `.txt` file.
  Future<SavedMessage> importFile(String path) async {
    final file = File(path);
    return parse(
      await file.readAsString(),
      fallbackName: _baseName(path),
      createdAt: await file.lastModified(),
    );
  }

  /// Parses a `.txt` payload, accepting both the header format and a raw body.
  SavedMessage parse(
    String content, {
    String fallbackName = '',
    DateTime? createdAt,
  }) {
    var name = fallbackName;
    final body = <String>[];
    for (final line in content.split(RegExp(r'\r?\n'))) {
      final trimmed = line.trimLeft();
      if (trimmed.startsWith('#')) {
        final header = trimmed.substring(1).trim();
        if (header.toLowerCase().startsWith('name:')) {
          name = header.substring(5).trim();
        }
        continue;
      }
      body.add(line);
    }
    final text = body.join('\n').trim();
    final stamp = createdAt ?? DateTime.now();
    return SavedMessage(
      id: 'msg-${stamp.microsecondsSinceEpoch}',
      name: name.trim().isEmpty
          ? (text.length > 24 ? '${text.substring(0, 24)}…' : text)
          : name.trim(),
      text: text,
      createdAt: stamp,
    );
  }

  String _baseName(String path) {
    final name = path.split(Platform.pathSeparator).last;
    return name.toLowerCase().endsWith('.txt')
        ? name.substring(0, name.length - 4)
        : name;
  }

  String _slug(String value) {
    final normalized = value
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return normalized.isEmpty ? 'ban-dien' : normalized;
  }
}
