/// Random Morse message generation, reproducible from a seed.
library;

import 'dart:math';

import 'alphabet.dart';

/// Content pool used by [generateMessage].
enum MessageKind {
  /// A-Z only.
  letters,

  /// 0-9 only.
  digits,

  /// Letters and digits.
  mixed,

  /// Punctuation only.
  punctuation,

  /// Letters, digits and punctuation.
  full,

  /// Characters taken from [MessageConfig.customAlphabet].
  custom,
}

/// Generation settings for one message.
final class MessageConfig {
  /// Creates a message configuration.
  const MessageConfig({
    this.groups = 10,
    this.groupSize = 5,
    this.kind = MessageKind.mixed,
    this.customAlphabet = '',
    this.seed,
  });

  /// Number of groups (words).
  final int groups;

  /// Number of characters per group.
  final int groupSize;

  /// Content pool.
  final MessageKind kind;

  /// Extra characters used when [kind] is [MessageKind.custom].
  final String customAlphabet;

  /// Optional fixed seed; when omitted a non-deterministic seed is used.
  final int? seed;

  /// Validates the configuration, throwing [ArgumentError] when invalid.
  void validate(MorseAlphabet alphabet) {
    if (groups <= 0) {
      throw ArgumentError.value(groups, 'groups', 'must be > 0');
    }
    if (groupSize <= 0) {
      throw ArgumentError.value(groupSize, 'groupSize', 'must be > 0');
    }
    if (kind == MessageKind.custom && _customPool(alphabet).isEmpty) {
      throw ArgumentError.value(
        customAlphabet,
        'customAlphabet',
        'must contain at least one character supported by the alphabet',
      );
    }
  }

  List<String> _customPool(MorseAlphabet alphabet) {
    return customAlphabet
        .split('')
        .where((c) => !RegExp(r'\s').hasMatch(c))
        .map((c) => stripVietnameseDiacritics(c).toUpperCase())
        .where(alphabet.supports)
        .toSet()
        .toList()
      ..sort();
  }

  /// The character pool for [kind], sorted and deduplicated.
  List<String> pool(MorseAlphabet alphabet) {
    final List<String> result;
    switch (kind) {
      case MessageKind.letters:
        result = alphabet.letters;
      case MessageKind.digits:
        result = alphabet.digits;
      case MessageKind.mixed:
        result = [...alphabet.letters, ...alphabet.digits];
      case MessageKind.punctuation:
        result = alphabet.punctuation;
      case MessageKind.full:
        result = alphabet.characters;
      case MessageKind.custom:
        result = _customPool(alphabet);
    }
    if (result.isEmpty) {
      throw StateError('Empty character pool for kind ${kind.name}');
    }
    return result;
  }
}

/// A generated message plus the seed needed to reproduce it.
final class GeneratedMessage {
  /// Creates a generated message.
  const GeneratedMessage({
    required this.text,
    required this.seed,
    required this.config,
  });

  /// Space-separated groups.
  final String text;

  /// Seed used for the random generator.
  final int seed;

  /// Configuration used to generate the message.
  final MessageConfig config;

  @override
  String toString() => 'GeneratedMessage(seed: $seed, text: $text)';
}

/// Generates a reproducible message.
GeneratedMessage generateMessage(
  MessageConfig config, {
  MorseAlphabet alphabet = MorseAlphabet.itu,
  int? seed,
}) {
  config.validate(alphabet);
  final pool = config.pool(alphabet);
  final effectiveSeed =
      seed ?? config.seed ?? DateTime.now().microsecondsSinceEpoch;
  final random = Random(effectiveSeed);
  final groups = <String>[];

  for (var g = 0; g < config.groups; g++) {
    final chars = <String>[];
    for (var c = 0; c < config.groupSize; c++) {
      chars.add(pool[random.nextInt(pool.length)]);
    }
    groups.add(chars.join());
  }

  return GeneratedMessage(
    text: groups.join(' '),
    seed: effectiveSeed,
    config: config,
  );
}
