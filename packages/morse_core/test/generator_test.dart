import 'package:morse_core/morse_core.dart';
import 'package:test/test.dart';

void main() {
  group('generateMessage', () {
    test('is reproducible from a seed', () {
      const config = MessageConfig(groups: 8, groupSize: 5);
      final first = generateMessage(config, seed: 12345);
      final second = generateMessage(config, seed: 12345);
      expect(first.text, second.text);
      expect(first.seed, 12345);
    });

    test('different seeds produce different messages', () {
      const config = MessageConfig(groups: 10, groupSize: 5);
      final a = generateMessage(config, seed: 1);
      final b = generateMessage(config, seed: 2);
      expect(a.text, isNot(b.text));
    });

    test('honours group count and group size', () {
      final message = generateMessage(
        const MessageConfig(
          groups: 50,
          groupSize: 5,
          kind: MessageKind.letters,
        ),
        seed: 7,
      );
      final groups = message.text.split(' ');
      expect(groups, hasLength(50));
      expect(groups.every((g) => g.length == 5), isTrue);
    });

    test('letters kind only emits A-Z', () {
      final message = generateMessage(
        const MessageConfig(
          groups: 20,
          groupSize: 5,
          kind: MessageKind.letters,
        ),
        seed: 99,
      );
      expect(RegExp(r'^[A-Z ]+$').hasMatch(message.text), isTrue);
    });

    test('digits kind only emits 0-9', () {
      final message = generateMessage(
        const MessageConfig(groups: 20, groupSize: 5, kind: MessageKind.digits),
        seed: 99,
      );
      expect(RegExp(r'^[0-9 ]+$').hasMatch(message.text), isTrue);
    });

    test('custom alphabet is normalized and filtered', () {
      final message = generateMessage(
        const MessageConfig(
          groups: 5,
          groupSize: 4,
          kind: MessageKind.custom,
          customAlphabet: 'km đ€',
        ),
        seed: 3,
      );
      expect(RegExp(r'^[KMD ]+$').hasMatch(message.text), isTrue);
    });

    test('rejects invalid configuration', () {
      expect(
        () => generateMessage(const MessageConfig(groups: 0), seed: 1),
        throwsArgumentError,
      );
      expect(
        () => generateMessage(
          const MessageConfig(
            groups: 1,
            kind: MessageKind.custom,
            customAlphabet: '€',
          ),
          seed: 1,
        ),
        throwsArgumentError,
      );
    });
  });
}
