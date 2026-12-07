/// Signed exam results.
library;

import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// Result of one candidate attempt.
final class ExamResult {
  /// Creates an exam result.
  const ExamResult({
    required this.examId,
    required this.candidateId,
    required this.candidateNo,
    required this.input,
    required this.score,
    required this.correctCharacters,
    required this.substitutions,
    required this.missing,
    required this.extra,
    required this.submittedAt,
  });

  /// Exam identifier.
  final String examId;

  /// Candidate identifier.
  final String candidateId;

  /// Candidate number as entered on the day.
  final String candidateNo;

  /// Normalized input typed by the candidate.
  final String input;

  /// Rounded score 0..100.
  final int score;

  /// Characters that matched.
  final int correctCharacters;

  /// Wrong characters.
  final int substitutions;

  /// Missing characters.
  final int missing;

  /// Extra characters.
  final int extra;

  /// Server reception time (UTC).
  final DateTime submittedAt;

  /// Wire representation.
  Map<String, Object?> toJson() => {
    'examId': examId,
    'candidateId': candidateId,
    'candidateNo': candidateNo,
    'input': input,
    'score': score,
    'correctCharacters': correctCharacters,
    'substitutions': substitutions,
    'missing': missing,
    'extra': extra,
    'submittedAt': submittedAt.toUtc().toIso8601String(),
  };

  /// Canonical bytes covered by the signature: keys sorted, UTF-8 JSON.
  List<int> get canonicalBytes {
    final json = toJson();
    final keys = json.keys.toList()..sort();
    final ordered = <String, Object?>{for (final key in keys) key: json[key]};
    return utf8.encode(jsonEncode(ordered));
  }

  /// Parses a result from the wire.
  factory ExamResult.fromJson(Map<String, Object?> json) {
    final submitted = json['submittedAt'];
    if (submitted is! String) {
      throw const FormatException('submittedAt must be an ISO-8601 string');
    }
    return ExamResult(
      examId: _requireString(json, 'examId'),
      candidateId: _requireString(json, 'candidateId'),
      candidateNo: _requireString(json, 'candidateNo'),
      input: _requireString(json, 'input'),
      score: _requireInt(json, 'score'),
      correctCharacters: _requireInt(json, 'correctCharacters'),
      substitutions: _requireInt(json, 'substitutions'),
      missing: _requireInt(json, 'missing'),
      extra: _requireInt(json, 'extra'),
      submittedAt: DateTime.parse(submitted),
    );
  }
}

/// Ed25519 key pair used by the LAN server to sign results.
final class ResultSigner {
  ResultSigner._(this._keyPair, this.publicKeyBase64);

  static final _algorithm = Ed25519();

  final KeyPair _keyPair;

  /// Base64 Ed25519 public key, shipped with every signed result.
  final String publicKeyBase64;

  /// Generates a fresh signing key.
  static Future<ResultSigner> generate() async {
    final keyPair = await _algorithm.newKeyPair();
    final publicKey = await keyPair.extractPublicKey();
    return ResultSigner._(keyPair, base64Encode(publicKey.bytes));
  }

  /// Rebuilds the signer from a previously stored 32-byte Ed25519 seed.
  ///
  /// The LAN server persists the seed so results signed before a restart still
  /// verify against the key published after it.
  static Future<ResultSigner> fromSeed(List<int> seed) async {
    if (seed.length != 32) {
      throw ArgumentError.value(seed.length, 'seed', 'must be 32 bytes');
    }
    final keyPair = await _algorithm.newKeyPairFromSeed(seed);
    final publicKey = await keyPair.extractPublicKey();
    return ResultSigner._(keyPair, base64Encode(publicKey.bytes));
  }

  /// Signs the canonical bytes of [result].
  Future<String> sign(ExamResult result) async {
    final signature = await _algorithm.sign(
      result.canonicalBytes,
      keyPair: _keyPair,
    );
    return base64Encode(signature.bytes);
  }

  /// Verifies [signatureBase64] over [result] with [publicKeyBase64].
  static Future<bool> verify({
    required String publicKeyBase64,
    required ExamResult result,
    required String signatureBase64,
  }) async {
    try {
      final publicKey = SimplePublicKey(
        base64Decode(publicKeyBase64),
        type: KeyPairType.ed25519,
      );
      return await _algorithm.verify(
        result.canonicalBytes,
        signature: Signature(
          base64Decode(signatureBase64),
          publicKey: publicKey,
        ),
      );
    } on Object {
      return false;
    }
  }
}

String _requireString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String) throw FormatException('$key must be a string');
  return value;
}

int _requireInt(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is int) return value;
  if (value is double && value == value.roundToDouble()) return value.toInt();
  throw FormatException('$key must be an integer');
}
