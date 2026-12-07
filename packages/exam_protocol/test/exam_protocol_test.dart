import 'dart:math';

import 'package:exam_protocol/exam_protocol.dart';
import 'package:morse_core/morse_core.dart';
import 'package:test/test.dart';

void main() {
  group('ids', () {
    test('join codes use the unambiguous Crockford alphabet', () {
      final random = Random(7);
      final codes = {for (var i = 0; i < 200; i++) newJoinCode(random: random)};
      expect(codes, hasLength(greaterThan(150)));
      for (final code in codes) {
        expect(code, hasLength(6));
        expect(code, matches(RegExp(r'^[0-9A-HJKMNP-TV-Z]+$')));
      }
    });

    test('random codes are deterministic with a seeded random', () {
      expect(
        randomCode(length: 10, random: Random(42)),
        randomCode(length: 10, random: Random(42)),
      );
    });

    test('rejects non-positive lengths', () {
      expect(() => randomCode(length: 0), throwsArgumentError);
    });
  });

  group('seed derivation', () {
    test('is deterministic for the same candidate', () {
      expect(
        deriveSeed('master', 'candidate-1'),
        deriveSeed('master', 'candidate-1'),
      );
    });

    test('differs between candidates and master seeds', () {
      final first = deriveSeed('master', 'candidate-1');
      expect(deriveSeed('master', 'candidate-2'), isNot(first));
      expect(deriveSeed('other', 'candidate-1'), isNot(first));
      expect(first, inInclusiveRange(0, 0x7fffffff));
    });

    test('candidate messages are reproducible and well shaped', () {
      const config = MessageConfig(groups: 4, groupSize: 5);
      final message = generateCandidateMessage(
        masterSeed: 'secret',
        candidateId: 'candidate-1',
        config: config,
      );
      expect(
        message,
        generateCandidateMessage(
          masterSeed: 'secret',
          candidateId: 'candidate-1',
          config: config,
        ),
      );
      final groups = message.split(' ');
      expect(groups, hasLength(4));
      expect(groups.every((group) => group.length == 5), isTrue);
      expect(
        message,
        isNot(
          generateCandidateMessage(
            masterSeed: 'secret',
            candidateId: 'candidate-2',
            config: config,
          ),
        ),
      );
    });
  });

  group('ExamSpec', () {
    test('round-trips through JSON', () {
      const spec = ExamSpec(
        title: 'Thi thử',
        groups: 8,
        groupSize: 5,
        wpm: 22,
        farnsworthWpm: 12,
        durationMinutes: 20,
        frequencyHz: 700,
      );
      final copy = ExamSpec.fromJson(spec.toJson());
      expect(copy.toJson(), spec.toJson());
      expect(copy.timing.wpm, 22);
      expect(copy.timing.farnsworthWpm, 12);
      expect(copy.messageConfig.groups, 8);
    });

    test('rejects out-of-range values', () {
      expect(
        () => ExamSpec.fromJson({'title': '', 'groups': 10}),
        throwsFormatException,
      );
      expect(
        () => ExamSpec.fromJson({'title': 'x', 'wpm': 100}),
        throwsFormatException,
      );
      expect(
        () => ExamSpec.fromJson({'title': 'x', 'wpm': 10, 'farnsworthWpm': 15}),
        throwsFormatException,
      );
      expect(
        () => ExamSpec.fromJson({'title': 'x', 'groups': 0}),
        throwsFormatException,
      );
    });
  });

  group('signed results', () {
    final result = ExamResult(
      examId: 'exam-1',
      candidateId: 'candidate-1',
      candidateNo: '01',
      input: 'PARIS PARIS',
      score: 100,
      correctCharacters: 10,
      substitutions: 0,
      missing: 0,
      extra: 0,
      submittedAt: DateTime.utc(2026, 12, 7, 10, 30),
    );

    test('sign and verify with Ed25519', () async {
      final signer = await ResultSigner.generate();
      final signature = await signer.sign(result);
      expect(
        await ResultSigner.verify(
          publicKeyBase64: signer.publicKeyBase64,
          result: result,
          signatureBase64: signature,
        ),
        isTrue,
      );
    });

    test('tampering or a wrong key fails verification', () async {
      final signer = await ResultSigner.generate();
      final other = await ResultSigner.generate();
      final signature = await signer.sign(result);

      final tampered = ExamResult(
        examId: result.examId,
        candidateId: result.candidateId,
        candidateNo: result.candidateNo,
        input: result.input,
        score: 99,
        correctCharacters: result.correctCharacters,
        substitutions: result.substitutions,
        missing: result.missing,
        extra: result.extra,
        submittedAt: result.submittedAt,
      );

      expect(
        await ResultSigner.verify(
          publicKeyBase64: signer.publicKeyBase64,
          result: tampered,
          signatureBase64: signature,
        ),
        isFalse,
      );
      expect(
        await ResultSigner.verify(
          publicKeyBase64: other.publicKeyBase64,
          result: result,
          signatureBase64: signature,
        ),
        isFalse,
      );
    });

    test('canonical bytes are stable regardless of JSON key order', () {
      final json = result.toJson();
      final reordered = <String, Object?>{
        for (final key in json.keys.toList().reversed) key: json[key],
      };
      final reparsed = ExamResult.fromJson(reordered);
      expect(reparsed.canonicalBytes, result.canonicalBytes);
    });
  });
}
