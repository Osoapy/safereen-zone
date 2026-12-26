import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/flashcards/flashcard_repository.dart';
import 'package:safereen_zone/flashcards/flashcards_page.dart';
import 'package:safereen_zone/flashcards/presets.dart';
import 'package:safereen_zone/flashcards/srs.dart';
import 'package:safereen_zone/screens/counter_page.dart';
import 'package:safereen_zone/screens/timers_page.dart';
import 'package:safereen_zone/services/alarm_service.dart';

const _uid = 'eu';

void main() {
  late FakeFirebaseFirestore db;
  late DocumentReference<Map<String, dynamic>> account;

  setUp(() {
    db = FakeFirebaseFirestore();
    account = db.collection('users').doc(_uid);
  });

  testWidgets('contador bloqueado só mostra o número até desbloquear', (
    tester,
  ) async {
    final counter = account.collection('counters').doc('c');
    await counter.set({
      'name': 'Copos de água com nome comprido',
      'value': 1234,
      'createdAt': Timestamp.now(),
    });
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: CounterPage(account: account)));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byTooltip('Bloquear contador'));
    await tester.tap(find.byTooltip('Bloquear contador'));
    await tester.pumpAndSettle();
    expect((await counter.get()).data()!['locked'], isTrue);
    expect(find.text('1234'), findsOneWidget);
    for (final action in ['Aumentar', 'Diminuir', 'Excluir contador']) {
      expect(find.byTooltip(action), findsNothing, reason: action);
    }

    await tester.tap(find.byTooltip('Desbloquear contador'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Aumentar'));
    await tester.tap(find.byTooltip('Aumentar'));
    await tester.pumpAndSettle();
    expect((await counter.get()).data()!['value'], 1235);
    expect(find.byTooltip('Excluir contador'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('timers: arrastar muda a ordem e um novo entra no fim', (
    tester,
  ) async {
    final timers = account.collection('timers');
    Future<void> add(String name, int minute) => timers.doc(name).set({
      'name': name,
      'seconds': 60,
      'alarmId': minute,
      'createdAt': Timestamp.fromDate(DateTime(2026, 12, 24, 8, minute)),
    });
    for (final (index, name) in ['A', 'B', 'C'].indexed) {
      await add(name, index);
    }
    await tester.pumpWidget(MaterialApp(home: TimersPage(account: account)));
    await tester.pump();
    await tester.pump();
    tester
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorderItem!(2, 0);
    await tester.pump();
    await add('D', 9);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();

    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(top('C'), lessThan(top('A')));
    expect(top('A'), lessThan(top('B')));
    expect(top('B'), lessThan(top('D')));
    await tester.pumpWidget(const SizedBox());
  });

  test('alarmes: mais próximo primeiro, desligado depois, passado no fim', () {
    final now = DateTime(2026, 12, 24, 12); // quinta-feira
    Map<String, dynamic> alarm(
      String title,
      DateTime at, {
      List<int> days = const [],
      bool enabled = true,
      DateTime? skip,
    }) => {
      'title': title,
      'scheduledAt': at,
      'repeatDays': days,
      'enabled': enabled,
      'skipUntil': skip,
    };
    final list = [
      alarm('passou há dias', DateTime(2026, 12, 20, 8)),
      alarm('passou hoje', DateTime(2026, 12, 24, 8)),
      alarm('único sábado', DateTime(2026, 12, 26, 9)),
      // Criado há meses, mas toca amanhã.
      alarm('toda sexta', DateTime(2026, 6, 5, 7), days: [5]),
      alarm(
        'sexta pulada',
        DateTime(2026, 6, 5, 6),
        days: [5],
        skip: DateTime(2026, 12, 25, 6),
      ),
      alarm('desligado', DateTime(2026, 12, 24, 13), enabled: false),
      alarm('hoje à noite', DateTime(2026, 12, 24, 22)),
    ]..sort((a, b) => AlarmService.compareForList(a, b, now));
    expect(list.map((a) => a['title']), [
      'hoje à noite',
      'toda sexta',
      'único sábado',
      'sexta pulada',
      'desligado',
      'passou hoje',
      'passou há dias',
    ]);
  });

  group('flashcards', () {
    final day = DateTime(2026, 12, 24);
    late FlashcardRepository repo;
    setUp(() => repo = FlashcardRepository(db: db, uid: _uid));

    Future<List<String?>> keys() async => [
      for (final deck in await repo.watchDecks().first) deck.presetKey,
    ];

    test('conta nova começa só com as capitais; excluído não volta', () async {
      await repo.ensureDefaults();
      expect(await keys(), ['capitais-brasil', 'capitais-mundo']);
      await repo.deleteDeck((await repo.watchDecks().first).first.id);
      await repo.ensureDefaults();
      expect(await keys(), ['capitais-mundo']);
      await repo.addPreset(brazilCapitalsDeck);
      expect(await keys(), ['capitais-mundo', 'capitais-brasil']);
    });

    test('conta antiga: Morse sai só se nunca foi estudado', () async {
      await account.collection('settings').doc('preferences').set({
        'flashcardsSeeded': true,
      });
      final unused = await repo.addPreset(morseDeck);
      final used = await repo.addPreset(morseDeck);
      final card = (await repo.extraPractice(used)).first;
      await repo.saveReview(
        card,
        card.schedule.review(Grade.good, day),
        day,
        firstToday: true,
      );
      await repo.ensureDefaults();
      final ids = [for (final d in await repo.watchDecks().first) d.id];
      expect(ids, isNot(contains(unused)));
      expect(ids, contains(used));
      expect(ids, hasLength(3));
    });

    test('no máximo 20 cartas por dia, e o resto fica para amanhã', () async {
      final id = await repo.addPreset(worldCapitalsDeck);
      var queue = await repo.todayQueue(id, day);
      expect(queue, hasLength(20));
      expect((await repo.summary(day)).pending, {id: 20});
      for (final card in queue) {
        final next = card.schedule.review(Grade.again, day);
        await repo.saveReview(card, next, day, firstToday: true);
        await repo.saveReview(card, next, day, firstToday: false);
      }
      expect(await repo.todayQueue(id, day), isEmpty);
      expect((await repo.summary(day)).pending, isEmpty);
      expect(await repo.extraPractice(id), hasLength(20));

      // Amanhã: 20 revisões ocupam o dia, sem cartas novas por cima.
      queue = await repo.todayQueue(id, DateTime(2026, 12, 25));
      expect(queue, hasLength(20));
      expect(queue.every((c) => !c.schedule.isNew), isTrue);
    });

    test('deck antigo ganha as cartas que faltavam, uma vez só', () async {
      final old = account.collection('decks').doc('velho');
      await old.set({
        'name': 'Capitais',
        'presetKey': 'capitais-mundo',
        'cardCount': 1,
        'createdAt': DateTime(2026),
      });
      await old.collection('cards').doc('c').set({
        'front': 'Capital da França',
        'back': 'Paris',
        'order': 0,
        'reps': 3,
      });
      await repo.upgradePresets();
      await repo.upgradePresets();
      final cards = await repo.watchCards('velho').first;
      // As famosas que faltam foram excluídas pelo usuário e não voltam.
      expect(cards, hasLength(1 + 138));
      expect(cards.first.schedule.reps, 3);
      expect((await repo.watchDecks().first).single.cardCount, 139);
    });

    test('mais famosos tira o resto e devolve com o progresso', () async {
      for (final preset in [worldCapitalsDeck, periodicTableDeck]) {
        final id = await repo.addPreset(preset);
        final famous = preset.cards.where((c) => !c.extra).length;
        final last = (await repo.watchCards(id).first).last;
        await repo.saveReview(
          last,
          last.schedule.review(Grade.good, day),
          day,
          firstToday: true,
        );
        Future<Deck> deck() async =>
            (await repo.watchDecks().first).firstWhere((d) => d.id == id);

        await repo.setFamousOnly(id, true);
        expect(await repo.watchCards(id).first, hasLength(famous));
        expect((await deck()).cardCount, famous);
        expect((await deck()).famousOnly, isTrue);

        await repo.setFamousOnly(id, false);
        final all = await repo.watchCards(id).first;
        expect(all, hasLength(preset.cards.length));
        expect(all.last.id, last.id);
        expect(all.last.schedule.reps, 1);
        expect((await deck()).cardCount, preset.cards.length);

        await repo.setFamousOnly(id, true);
        await repo.deleteDeck(id);
        final left = account.collection('decks').doc(id).collection('resting');
        expect((await left.get()).docs, isEmpty);
      }
    });

    testWidgets('o deck alterna entre todos e mais famosos', (tester) async {
      await repo.addPreset(worldCapitalsDeck);
      final deck = (await repo.watchDecks().first).single;
      await tester.pumpWidget(
        MaterialApp(
          home: DeckPage(deck: deck, repository: repo),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('196 novas'), findsOneWidget);
      await tester.tap(find.text('Mais famosos'));
      await tester.pumpAndSettle();
      expect(find.textContaining('58 novas'), findsOneWidget);
      await tester.tap(find.text('Todos'));
      await tester.pumpAndSettle();
      expect(find.textContaining('196 novas'), findsOneWidget);
    });

    testWidgets('segurar exclui o deck e arrastar muda a ordem', (
      tester,
    ) async {
      await repo.ensureDefaults();
      await tester.pumpWidget(
        MaterialApp(home: FlashcardsPage(repository: repo)),
      );
      await tester.pumpAndSettle();
      tester
          .widget<ReorderableListView>(find.byType(ReorderableListView))
          .onReorderItem!(1, 0);
      await tester.pumpAndSettle();
      expect(await keys(), ['capitais-mundo', 'capitais-brasil']);

      await tester.longPress(find.text('Capitais do Brasil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 9));
      expect(find.text('Capitais do Brasil'), findsNothing);
      expect(await keys(), ['capitais-mundo']);
    });
  });
}
