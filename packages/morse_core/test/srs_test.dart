import 'package:morse_core/morse_core.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 7, 9);

  group('SrsCard', () {
    test('a new card is due immediately and not mastered', () {
      final card = SrsCard.newCard('K', now);
      expect(card.character, 'K');
      expect(card.isDue(now), isTrue);
      expect(card.isNew, isTrue);
      expect(card.isMastered, isFalse);
      expect(card.repetitions, 0);
      expect(card.intervalDays, 0);
    });

    test('good reviews follow 1 day, 6 days, then interval × ease', () {
      var card = SrsCard.newCard('K', now);

      card = card.review(4, now);
      expect(card.repetitions, 1);
      expect(card.intervalDays, 1);
      expect(card.dueAt, now.add(const Duration(days: 1)));
      expect(card.isNew, isFalse);

      card = card.review(4, card.dueAt);
      expect(card.repetitions, 2);
      expect(card.intervalDays, 6);
      expect(card.dueAt, now.add(const Duration(days: 7)));

      final before = card;
      card = card.review(4, card.dueAt);
      expect(card.repetitions, 3);
      expect(card.intervalDays, greaterThan(6));
      expect(card.dueAt.isAfter(before.dueAt), isTrue);
    });

    test('a lapse resets repetitions, increments lapses and retries soon', () {
      var card = SrsCard.newCard('K', now).review(5, now);
      card = card.review(1, card.dueAt);

      expect(card.repetitions, 0);
      expect(card.intervalDays, 0);
      expect(card.lapses, 1);
      expect(card.dueAt, card.lastReviewedAt!.add(const Duration(minutes: 10)));
      expect(card.easeFactor, lessThan(3.0));
    });

    test('ease factor is clamped to [1.3, 3.0]', () {
      var hard = SrsCard.newCard('K', now);
      for (var i = 0; i < 20; i++) {
        hard = hard.review(0, now);
      }
      expect(hard.easeFactor, 1.3);

      var easy = SrsCard.newCard('M', now);
      for (var i = 0; i < 20; i++) {
        easy = easy.review(5, now);
      }
      expect(easy.easeFactor, 3.0);
    });

    test('rejects grades outside 0..5', () {
      final card = SrsCard.newCard('K', now);
      expect(() => card.review(-1, now), throwsArgumentError);
      expect(() => card.review(6, now), throwsArgumentError);
    });

    test('mastery needs at least 21 days and three repetitions', () {
      var card = SrsCard.newCard('K', now);
      card = card.review(5, now);
      card = card.review(5, card.dueAt);
      card = card.review(5, card.dueAt);
      expect(card.isMastered, isFalse);

      card = card.review(5, card.dueAt);
      expect(card.intervalDays, greaterThanOrEqualTo(21));
      expect(card.isMastered, isTrue);
    });
  });

  group('SrsDeck', () {
    test('starts with every character due', () {
      final deck = SrsDeck.fromCharacters(['K', 'M', 'R'], now);
      expect(deck.length, 3);
      expect(deck.dueCount(now), 3);
      expect(deck.masteredCount, 0);
      expect(deck.due(now).map((card) => card.character), ['K', 'M', 'R']);
    });

    test('reviewing one card updates only that card', () {
      final deck = SrsDeck.fromCharacters(['K', 'M'], now);
      final updated = deck.review('K', 5, now);

      expect(updated.cardFor('M')!.isDue(now), isTrue);
      expect(updated.cardFor('K')!.isDue(now), isFalse);
      expect(deck.cardFor('K')!.isDue(now), isTrue);
      expect(updated.dueCount(now), 1);
    });

    test('unknown characters are ignored', () {
      final deck = SrsDeck.fromCharacters(['K'], now);
      expect(identical(deck.review('?', 5, now), deck), isTrue);
    });

    test('due list is ordered by due time', () {
      final deck = SrsDeck([
        SrsCard(
          character: 'K',
          dueAt: now.subtract(const Duration(minutes: 5)),
        ),
        SrsCard(
          character: 'M',
          dueAt: now.subtract(const Duration(minutes: 20)),
        ),
      ]);
      final due = deck.due(now);
      expect(due.map((card) => card.character), ['M', 'K']);
    });

    test('next due time is the earliest card', () {
      var deck = SrsDeck.fromCharacters(['K', 'M'], now);
      deck = deck.review('K', 5, now);
      expect(deck.nextDueAt, now);
      deck = deck.review('M', 5, now);
      expect(deck.nextDueAt, now.add(const Duration(days: 1)));
    });
  });
}
