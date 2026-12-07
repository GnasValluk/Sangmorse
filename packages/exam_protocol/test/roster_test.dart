import 'package:exam_protocol/exam_protocol.dart';
import 'package:test/test.dart';

void main() {
  group('parseCandidateCsv', () {
    test('parses numbers and names with a header', () {
      final roster = parseCandidateCsv(
        'candidateNo,name\r\n'
        '01,Nguyen An\r\n'
        '02,Tran Binh\r\n',
      );

      expect(roster, hasLength(2));
      expect(roster.first.candidateNo, '01');
      expect(roster.first.name, 'Nguyen An');
      expect(roster.last.toJson(), {'candidateNo': '02', 'name': 'Tran Binh'});
    });

    test('accepts a Vietnamese header and a BOM', () {
      final roster = parseCandidateCsv(
        '\uFEFFSBD,Họ tên\n'
        '01,Nguyễn An\n',
      );

      expect(roster, hasLength(1));
      expect(roster.single.name, 'Nguyễn An');
    });

    test('supports quoted fields with commas and escaped quotes', () {
      final roster = parseCandidateCsv(
        'no,name\n'
        '01,"Nguyen ""An"", lop A"\n',
      );

      expect(roster.single.name, 'Nguyen "An", lop A');
    });

    test('allows a roster with numbers only', () {
      final roster = parseCandidateCsv('01\n02\n03');
      expect(roster.map((entry) => entry.candidateNo), ['01', '02', '03']);
      expect(roster.every((entry) => entry.name.isEmpty), isTrue);
    });

    test('skips blank lines', () {
      final roster = parseCandidateCsv('01,An\n\n02,Binh\n');
      expect(roster, hasLength(2));
    });

    test('rejects duplicate candidate numbers', () {
      expect(
        () => parseCandidateCsv('01,An\n01,Binh\n'),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('duplicate candidateNo: 01'),
          ),
        ),
      );
    });

    test('rejects an empty candidate number', () {
      expect(() => parseCandidateCsv(',An\n'), throwsA(isA<FormatException>()));
    });

    test('rejects an unterminated quote', () {
      expect(
        () => parseCandidateCsv('01,"An\n'),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('unterminated'),
          ),
        ),
      );
    });

    test('rejects a roster larger than the limit', () {
      expect(
        () => parseCandidateCsv(
          List.generate(4, (index) => '0$index').join('\n'),
          maxCandidates: 3,
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('RosterEntry', () {
    test('requires a candidate number in JSON', () {
      expect(
        () => RosterEntry.fromJson(const {'name': 'An'}),
        throwsA(isA<FormatException>()),
      );
    });

    test('trims JSON values', () {
      final entry = RosterEntry.fromJson(const {
        'candidateNo': ' 01 ',
        'name': ' An ',
      });
      expect(entry.candidateNo, '01');
      expect(entry.name, 'An');
    });
  });
}
