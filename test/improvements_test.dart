import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/flashcards/card_import.dart';
import 'package:safereen_zone/flashcards/flashcard_repository.dart';
import 'package:safereen_zone/screens/counter_page.dart';
import 'package:safereen_zone/screens/focus_page.dart';
import 'package:safereen_zone/screens/journal_page.dart';
import 'package:safereen_zone/screens/tasks_page.dart';
import 'package:safereen_zone/services/deleted_tree.dart';
import 'package:safereen_zone/services/focus_timer.dart';
import 'package:safereen_zone/services/local_store.dart';

void main() {
  late DocumentReference<Map<String, dynamic>> account;

  setUp(() {
    LocalStore.reset();
    account = FakeFirebaseFirestore().collection('users').doc('eu');
  });

  Future<void> show(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pumpAndSettle();
  }

  group('foco', () {
    test(
      'sessão que acabou com o app fechado conta uma vez, no dia do fim',
      () async {
        final start = DateTime(2026, 12, 23, 23, 30);
        await FocusTimer.save(
          FocusTimer.read('eu').withLengths(25, 5).start(start),
        );
        final now = DateTime(2026, 12, 24, 9);
        await FocusTimer.settle(account, now);
        await FocusTimer.settle(account, now);
        final days = (await account.collection('focus').get()).docs;
        expect(days.single.id, '2026-12-23');
        expect(days.single.data()['sessions'], 1);
        expect(days.single.data()['minutes'], 25);
        expect(FocusTimer.read('eu').phase, FocusPhase.rest);
        expect(FocusTimer.read('eu').running, isFalse);
      },
    );

    test('pausar guarda o que falta', () {
      final start = DateTime(2026, 12, 24, 10);
      final paused = FocusTimer.read('eu')
          .withLengths(25, 5)
          .start(start)
          .pause(start.add(const Duration(minutes: 10)));
      expect(
        paused.left(start.add(const Duration(hours: 3))),
        const Duration(minutes: 15),
      );
    });

    testWidgets('a tela mostra o resumo e o gráfico da semana', (tester) async {
      final now = DateTime.now();
      String two(int value) => value.toString().padLeft(2, '0');
      await account
          .collection('focus')
          .doc('${now.year}-${two(now.month)}-${two(now.day)}')
          .set({'sessions': 2, 'minutes': 50});
      await show(tester, FocusPage(account: account));
      expect(find.textContaining('2 sessões'), findsOneWidget);
      expect(find.text('50 min'), findsOneWidget);
      expect(find.text('Hoje'), findsOneWidget);
    });
  });

  test('desfazer traz de volta o que havia dentro do documento', () async {
    final deck = account.collection('decks').doc('d');
    await deck.set({'name': 'D'});
    await deck.collection('cards').doc('c').set({'front': 'a'});
    final tree = await DeletedTree.capture([await deck.get()]);
    await tree.delete();
    expect((await deck.get()).exists, isFalse);
    expect((await deck.collection('cards').get()).docs, isEmpty);
    await tree.restore();
    expect((await deck.get()).data(), {'name': 'D'});
    expect((await deck.collection('cards').get()).docs.single.id, 'c');
  });

  group('importar cartas', () {
    test('separadores comuns', () {
      for (final text in [
        'casa;house\ncão;dog',
        'casa\thouse\ncão\tdog',
        'casa - house\ncão - dog',
        'casa,house\r\ncão,dog\r\n',
        'frente;verso\ncasa;house\ncão;dog',
      ]) {
        expect(parseCards(text), [
          (front: 'casa', back: 'house'),
          (front: 'cão', back: 'dog'),
        ], reason: text);
      }
    });

    test('aspas de CSV, vírgula no verso e linhas inválidas', () {
      expect(parseCards('"a, b","diz ""oi"""\nsem separador\nx,'), [
        (front: 'a, b', back: 'diz "oi"'),
      ]);
      expect(parseCards('cor,azul, verde').single.back, 'azul, verde');
      expect(parseCards('só texto'), isEmpty);
    });
  });

  test('limite diário por deck e cartas importadas', () async {
    final repo = FlashcardRepository(db: account.firestore, uid: 'eu');
    final id = await repo.createDeck('D');
    await repo.importCards(id, [
      for (var i = 0; i < 30; i++) (front: 'f$i', back: 'v$i'),
    ]);
    await repo.setDeckOptions(id, dailyLimit: 25, reversed: true);
    final deck = (await repo.watchDecks().first).single;
    expect((deck.cardCount, deck.dailyLimit, deck.reversed), (30, 25, true));
    expect(await repo.todayQueue(id, DateTime.now()), hasLength(25));
  });

  testWidgets('tarefas: concluídas à parte, subtarefas e limpar', (
    tester,
  ) async {
    final tasks = account.collection('tasks');
    await tasks.doc('a').set({
      'title': 'Aberta',
      'done': false,
      'position': 0,
      'subtasks': [
        {'title': 'Passo', 'done': false},
      ],
    });
    await tasks.doc('b').set({'title': 'Feita', 'done': true, 'position': 1});
    await show(tester, TasksPage(account: account));

    expect(find.text('Feita'), findsNothing);
    await tester.tap(find.text('Concluídas (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Feita'), findsOneWidget);

    await tester.tap(find.text('Passo'));
    await tester.pumpAndSettle();
    expect(subtasksOf((await tasks.doc('a').get()).data()!).single.done, true);

    await tester.tap(find.text('Limpar concluídas'));
    await tester.pumpAndSettle();
    expect((await tasks.get()).docs, hasLength(1));
    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
    expect((await tasks.get()).docs, hasLength(2));
  });

  testWidgets('contador com passo, meta e histórico do dia', (tester) async {
    final counter = account.collection('counters').doc('c');
    await counter.set({
      'name': 'Água',
      'value': 3,
      'step': 5,
      'goal': 10,
      'createdAt': Timestamp.now(),
    });
    await show(tester, CounterPage(account: account));
    await tester.tap(find.byTooltip('Aumentar 5'));
    await tester.pumpAndSettle();
    expect((await counter.get()).data()!['value'], 8);
    expect(find.textContaining('8 de 10'), findsOneWidget);
    await tester.tap(find.text('Água'));
    await tester.pumpAndSettle();
    expect(find.text('+5'), findsWidgets);
    final days = (await counter.collection('days').get()).docs;
    expect(days.single.data()['change'], 5);
  });

  testWidgets('diário carrega aos poucos e a busca acha o que não carregou', (
    tester,
  ) async {
    final today = DateTime.now();
    for (var i = 0; i < 40; i++) {
      final day = DateTime(today.year, today.month, today.day - i);
      await account.collection('journalEntries').add({
        'title': 'Dia $i',
        'content': i == 39 ? 'Fui à praia' : 'nada',
        'entryDate': Timestamp.fromDate(day),
      });
    }
    await show(tester, JournalPage(account: account));
    expect(find.text('Dia 0'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Dia 39'),
      600,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Dia 39'), findsOneWidget);

    await tester.tap(find.byTooltip('Buscar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'fui a praia');
    await tester.pumpAndSettle();
    expect(find.text('Dia 39'), findsOneWidget);
    expect(find.text('Dia 0'), findsNothing);
  });
}
