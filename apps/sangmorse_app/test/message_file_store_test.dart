import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/data/message_file_store.dart';
import 'package:sangmorse_app/data/progress_models.dart';

void main() {
  late Directory folder;
  late MessageFileStore store;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('sangmorse-msg-');
    store = MessageFileStore(directoryOverride: folder);
  });

  tearDown(() async {
    if (await folder.exists()) await folder.delete(recursive: true);
  });

  test('exports a message as UTF-8 txt and imports it back', () async {
    final message = SavedMessage(
      id: 'm1',
      name: 'Morning net',
      text: 'PARIS PARIS',
      createdAt: DateTime.utc(2026, 12, 8, 9),
    );

    final path = await store.exportMessage(message);
    final file = File(path);
    expect(await file.exists(), isTrue);
    final raw = await file.readAsString();
    expect(raw, contains('# name: Morning net'));
    expect(raw, contains('PARIS PARIS'));

    final imported = await store.importDirectory();
    expect(imported, hasLength(1));
    expect(imported.single.name, 'Morning net');
    expect(imported.single.text, 'PARIS PARIS');
  });

  test('parses a raw txt payload without a header', () {
    final message = store.parse('CQ CQ DE SANGMORSE\n');
    expect(message.text.trim(), 'CQ CQ DE SANGMORSE');
    expect(message.name, isNotEmpty);
  });
}
