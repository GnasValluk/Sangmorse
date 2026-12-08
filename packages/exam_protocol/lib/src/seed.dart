/// Deterministic per-candidate message derivation.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:morse_core/morse_core.dart';

/// Derives the 31-bit PRNG seed used for [candidateId].
///
/// The server keeps [masterSeed] secret and sends only audio to candidates, so
/// knowing the seed is not enough to recover the message in transit. Both sides
/// can reproduce the same message from the seed for auditing.
int deriveSeed(String masterSeed, String candidateId) {
  final mac = Hmac(sha256, utf8.encode(masterSeed));
  final bytes = mac.convert(utf8.encode(candidateId)).bytes;
  final value =
      (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
  return value & 0x7fffffff;
}

/// Generates the message for a candidate without ever exposing it over HTTP.
String generateCandidateMessage({
  required String masterSeed,
  required String candidateId,
  required MessageConfig config,
  MorseAlphabet alphabet = MorseAlphabet.itu,
}) {
  return generateMessage(
    config,
    alphabet: alphabet,
    seed: deriveSeed(masterSeed, candidateId),
  ).text;
}
