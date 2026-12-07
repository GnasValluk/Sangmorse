import 'package:flutter_test/flutter_test.dart';
import 'package:sangmorse_app/exam/join_link.dart';

void main() {
  group('JoinLink', () {
    test('parses the QR payload produced by the exam server', () {
      final link = JoinLink.parse(
        'sangmorse://join?host=192.168.1.10&port=8080&code=abc123',
      );
      expect(link, isNotNull);
      expect(link!.host, '192.168.1.10');
      expect(link.port, 8080);
      expect(link.joinCode, 'ABC123');
      expect(link.baseUri, Uri.parse('http://192.168.1.10:8080'));
    });

    test('accepts the short scheme form', () {
      final link = JoinLink.parse(
        'sangmorse:join?host=10.0.0.5&port=9000&code=K7M2',
      );
      expect(link?.host, '10.0.0.5');
      expect(link?.joinCode, 'K7M2');
    });

    test('rejects unrelated QR payloads', () {
      expect(JoinLink.parse('https://example.com'), isNull);
      expect(JoinLink.parse('just text'), isNull);
      expect(JoinLink.parse(''), isNull);
    });

    test('rejects missing or invalid fields', () {
      expect(JoinLink.parse('sangmorse://join?port=8080&code=ABC'), isNull);
      expect(JoinLink.parse('sangmorse://join?host=x&port=0&code=ABC'), isNull);
      expect(
        JoinLink.parse('sangmorse://join?host=x&port=70000&code=ABC'),
        isNull,
      );
      expect(JoinLink.parse('sangmorse://join?host=x&port=8080'), isNull);
    });

    test('round-trips through toUri', () {
      const link = JoinLink(host: '10.0.0.5', port: 8080, joinCode: 'ABC123');
      expect(JoinLink.parse(link.toUri().toString())?.joinCode, 'ABC123');
    });
  });
}
