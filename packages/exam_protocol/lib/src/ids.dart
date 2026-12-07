/// Random, human-friendly identifiers for exams and candidates.
library;

import 'dart:math';

/// Crockford base32: no I, L, O or U, so codes are hard to misread.
const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/// Generates [length] random characters from the Crockford alphabet.
///
/// Pass [random] in tests to make the output deterministic. Production callers
/// should leave it `null` so [Random.secure] is used.
String randomCode({int length = 16, Random? random}) {
  if (length <= 0) {
    throw ArgumentError.value(length, 'length', 'must be > 0');
  }
  final rng = random ?? Random.secure();
  final buffer = StringBuffer();
  for (var i = 0; i < length; i++) {
    buffer.write(_alphabet[rng.nextInt(_alphabet.length)]);
  }
  return buffer.toString();
}

/// Six-character join code shown as text and encoded in the QR payload.
String newJoinCode({Random? random}) => randomCode(length: 6, random: random);

/// Opaque exam or candidate identifier used in signed payloads.
String newEntityId({Random? random}) => randomCode(length: 20, random: random);
