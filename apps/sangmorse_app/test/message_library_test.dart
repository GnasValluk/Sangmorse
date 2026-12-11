import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:morse_core/morse_core.dart';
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

  test('saved self-test setup survives a JSON round-trip', () {
    final data = ProgressData.initial(now).copyWith(
      messages: [
        SavedMessage(
          id: 'st1',
          name: 'Morning test',
          text: 'ABCDE FGHIJ',
          createdAt: now,
          selfTest: const SelfTestConfig(
            groups: 25,
            timeLimitMinutes: 12,
            replays: 2,
            kind: MessageKind.digits,
            numeralStyle: NumeralStyle.abbreviated,
            wpm: 24,
            toneHz: 720,
          ),
        ),
      ],
    );

    final decoded = jsonDecode(jsonEncode(data.toJson()));
    final restored = ProgressData.fromJson(
      decoded as Map<String, Object?>,
      now,
    );

    expect(restored.messages, hasLength(1));
    final config = restored.messages.single.selfTest;
    expect(config, isNotNull);
    expect(config!.groups, 25);
    expect(config.timeLimitMinutes, 12);
    expect(config.replays, 2);
    expect(config.kind.name, 'digits');
    expect(config.numeralStyle.name, 'abbreviated');
    expect(config.wpm, 24);
    expect(config.toneHz, 720);
  });

  test('plain saved messages have no self-test setup', () {
    final message = SavedMessage.fromJson({
      'id': 'm1',
      'name': 'Net',
      'text': 'PARIS',
      'createdAt': now.toIso8601String(),
    });

    expect(message.selfTest, isNull);
    expect(message.toJson().containsKey('selfTest'), isFalse);
  });
}
