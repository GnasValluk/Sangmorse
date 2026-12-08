import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/data/progress_models.dart';

void main() {
  final now = DateTime.utc(2026, 12, 8, 9);

  test('language and saved messages survive a JSON round-trip', () {
    var data = ProgressData.initial(now);
    data = data.copyWith(
      settings: data.settings.copyWith(language: 'en'),
      messages: [
        SavedMessage(
          id: 'm1',
          name: 'Morning net',
          text: 'PARIS PARIS',
          createdAt: now,
        ),
      ],
    );

    final decoded = jsonDecode(jsonEncode(data.toJson()));
    final restored = ProgressData.fromJson(
      decoded as Map<String, Object?>,
      now,
    );

    expect(restored.settings.language, 'en');
    expect(restored.messages, hasLength(1));
    expect(restored.messages.single.name, 'Morning net');
    expect(restored.messages.single.text, 'PARIS PARIS');
  });

  test(
    'missing language defaults to Vietnamese and ignores empty messages',
    () {
      final restored = ProgressData.fromJson({
        'messages': [
          {'id': 'a', 'name': 'empty', 'text': '   '},
        ],
      }, now);

      expect(restored.settings.language, 'vi');
      expect(restored.messages, isEmpty);
    },
  );
}
