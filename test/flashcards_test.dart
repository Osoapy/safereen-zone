import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/flashcards/presets.dart';
import 'package:safereen_zone/flashcards/srs.dart';

void main() {
  final today = DateTime(2026, 12, 1, 15, 30);

  group('SM-2', () {
    test('always "Bom": 1 → 6 → 15 → 38 → 95 days', () {
      var card = const CardSchedule();
      final intervals = <int>[];
      var day = today;
      for (var i = 0; i < 5; i++) {
        card = card.review(Grade.good, day);
        intervals.add(card.interval);
        day = card.due!;
      }
      expect(intervals, [1, 6, 15, 38, 95]);
      expect(card.ease, 2.5);
    });

    test('easy spaces faster, hard slower', () {
      var easy = const CardSchedule();
      var hard = const CardSchedule();
      for (var i = 0; i < 4; i++) {
        easy = easy.review(Grade.easy, today);
        hard = hard.review(Grade.hard, today);
      }
      expect(easy.interval, greaterThan(hard.interval * 3));
      expect(easy.ease, greaterThan(hard.ease));
    });

    test('wrong answer resets reps, drops ease, returns tomorrow', () {
      final learned = const CardSchedule(
        ease: 2.5,
        interval: 15,
        reps: 3,
      ).review(Grade.again, today);
      expect(learned.reps, 0);
      expect(learned.lapses, 1);
      expect(learned.ease, closeTo(2.3, 1e-9));
      expect(learned.due, DateTime(2026, 12, 2));
    });

    test('ease never goes below 1.3', () {
      var card = const CardSchedule();
      for (var i = 0; i < 20; i++) {
        card = card.review(Grade.again, today);
      }
      expect(card.ease, CardSchedule.minEase);
    });

    test('due and new', () {
      const fresh = CardSchedule();
      expect(fresh.isNew, isTrue);
      expect(fresh.isDue(today), isFalse);
      final tomorrow = fresh.review(Grade.good, today);
      expect(tomorrow.isDue(today), isFalse);
      expect(tomorrow.isDue(DateTime(2026, 12, 2, 8)), isTrue);
    });
  });

  group('answers', () {
    test('ignores case, accents and spaces', () {
      expect(answerMatches('  sao luis ', 'São Luís'), isTrue);
      expect(answerMatches('BRASILIA', 'Brasília'), isTrue);
      expect(answerMatches('Recife', 'Salvador'), isFalse);
      expect(answerMatches('', 'Salvador'), isFalse);
    });

    test('accepts alternatives separated by |', () {
      expect(answerMatches('canberra', 'Camberra|Canberra'), isTrue);
      expect(answerMatches('Camberra', 'Camberra|Canberra'), isTrue);
    });

    test('morse accepts dots, dashes and pretty symbols', () {
      expect(answerMatches('.-', '.-'), isTrue);
      expect(answerMatches('·−', '.-'), isTrue);
      expect(answerMatches('. -', '.-'), isTrue);
      expect(answerMatches('-.', '.-'), isFalse);
      expect(prettyAnswer('.-'), '· −');
    });

    test('element symbol case does not matter', () {
      expect(answerMatches('fe', 'Fe'), isTrue);
    });
  });

  test('todos os países e elementos, com os famosos separados', () {
    List<PresetCard> famous(PresetDeck deck) =>
        deck.cards.where((c) => !c.extra).toList();

    // 193 da ONU + Vaticano + Palestina, e a Inglaterra que já existia.
    expect(worldCapitalsDeck.cards, hasLength(196));
    expect(famous(worldCapitalsDeck), hasLength(58));

    final symbols = {
      for (final card in periodicTableDeck.cards)
        if (card.front.startsWith('Símbolo')) card.back,
    };
    expect(symbols, hasLength(118));
    expect(periodicTableDeck.cards, hasLength(236));
    expect(famous(periodicTableDeck), hasLength(96));
    expect(morseDeck.hasFamousMode, isFalse);
  });

  test("apóstrofo é opcional", () {
    expect(answerMatches('ndjamena', "N'Djamena"), isTrue);
    expect(answerMatches('saint john’s', "Saint John's"), isTrue);
  });

  test('presets are well formed', () {
    expect(morseDeck.cards, hasLength(36));
    expect(morseDeck.cards.first.front, 'Letra A em Morse');
    expect(morseDeck.cards.first.back, '.-');
    expect(brazilCapitalsDeck.cards, hasLength(27));
    expect(
      periodicTableDeck.cards.where((c) => c.front == 'Símbolo do Ferro'),
      hasLength(1),
    );
    expect(
      periodicTableDeck.cards.any((c) => c.front == 'Símbolo da Prata'),
      isTrue,
    );
    for (final deck in presetDecks) {
      expect(
        deck.cards.map((c) => c.front).toSet(),
        hasLength(deck.cards.length),
      );
    }
  });
}
