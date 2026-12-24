import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:safereen_zone/flashcards/flashcard_repository.dart';
import 'package:safereen_zone/rpg/rpg_repository.dart';
import 'package:safereen_zone/screens/journal_page.dart';
import 'package:safereen_zone/screens/tasks_page.dart';
import 'package:safereen_zone/services/account_data.dart';
import 'package:safereen_zone/services/account_sync.dart';
import 'package:safereen_zone/services/media_codec.dart';

const _uid = 'eu';

void main() {
  late FakeFirebaseFirestore db;
  late DocumentReference<Map<String, dynamic>> account;

  setUp(() {
    db = FakeFirebaseFirestore();
    account = db.collection('users').doc(_uid);
  });

  test('excluir a conta apaga tudo dela e nada dos outros', () async {
    final other = db.collection('users').doc('outra');
    for (final user in [account, other]) {
      await user.set({'avatar': 'x'});
      for (final name in AccountData.collections) {
        await user.collection(name).doc('a').set({'v': 1});
      }
      // Mais de uma página de cartas.
      for (var i = 0; i < 130; i++) {
        await user.collection('decks/a/cards').add({'order': i});
      }
    }
    final campaign = db.doc('rpg/$_uid/campaigns/c');
    await campaign.set({'name': 'C'});
    await campaign.collection('categories').add({'name': 'NPCs'});
    await campaign.collection('entries').doc('e').set({'name': 'E'});
    for (final media in ['voice', 'image']) {
      await campaign.collection('entries/e/media').doc(media).set({'v': 1});
    }

    await AccountData.delete(_uid, includeRpg: true, firestore: db);

    expect((await account.get()).exists, isFalse);
    for (final path in [
      for (final name in AccountData.collections) 'users/$_uid/$name',
      'users/$_uid/decks/a/cards',
      'rpg/$_uid/campaigns',
      'rpg/$_uid/campaigns/c/categories',
      'rpg/$_uid/campaigns/c/entries',
      'rpg/$_uid/campaigns/c/entries/e/media',
    ]) {
      expect((await db.collection(path).get()).docs, isEmpty, reason: path);
    }
    expect((await other.get()).exists, isTrue);
    expect((await other.collection('decks/a/cards').get()).docs.length, 130);
  });

  test('outro celular: só fica agendado o que a conta ainda tem', () async {
    final now = DateTime(2026, 12, 24, 12);
    final soon = Timestamp.fromDate(now.add(const Duration(hours: 1)));
    final past = Timestamp.fromDate(now.subtract(const Duration(hours: 1)));
    Future<void> alarm(int id, bool enabled, [List<int> days = const []]) =>
        account.collection('alarms').add({
          'notificationId': id,
          'scheduledAt': soon,
          'enabled': enabled,
          'repeatDays': days,
        });
    await alarm(100, true);
    await alarm(200, false); // desligado em outro celular
    await alarm(300, true, [1, 5]);
    await account.collection('timers').add({'alarmId': 400, 'endsAt': soon});
    await account.collection('timers').add({'alarmId': 500, 'endsAt': past});
    await account.collection('timers').add({'alarmId': 600});

    final result = await AccountSync(account).alarms(now);
    expect(result.expected, {100, 301, 305, 400});
    expect(result.data.length, 3);
  });

  group('flashcards', () {
    final day = DateTime(2026, 12, 24);

    test('contagem do servidor bate com a contagem carta a carta', () async {
      final repo = FlashcardRepository(db: db, uid: _uid);
      final deck = await repo.createDeck('D');
      final cards = account.collection('decks/$deck/cards');
      var order = 0;
      Future<void> card([int? due]) => cards.add({
        'order': order++,
        if (due != null) 'due': Timestamp.fromDate(DateTime(2026, 12, due)),
      });
      for (final due in [20, 24, 26, 30, null, null, null]) {
        await card(due);
      }
      final server = await repo.deckCounts(deck, day, useServer: true);
      final local = await repo.deckCounts(deck, day, useServer: false);
      for (final counts in [server, local]) {
        expect((counts.due, counts.fresh), (2, 3));
        expect(counts.nextDue, DateTime(2026, 12, 26));
      }

      final summary = await repo.summary(day);
      expect(summary.pending, {deck: 5});
    });
  });

  group('RPG', () {
    final photo = img.encodeJpg(img.Image(width: 640, height: 640));
    final image = MediaCodec.encode(photo);

    test('salvar separa a miniatura da imagem inteira', () async {
      final repo = RpgRepository(db: db, uid: _uid);
      final campaign = await repo.createCampaign('C', '');
      Future<String> save(String? id, String? image) => repo.saveEntry(
        campaign,
        id: id,
        name: 'Ana',
        description: '',
        age: '',
        categoryId: null,
        image: image,
      );
      final id = await save(null, image);
      final entry = db.doc('rpg/$_uid/campaigns/$campaign/entries/$id');
      expect((await entry.get()).data(), isNot(contains('image')));
      expect((await repo.watchEntry(campaign, id).first)!.thumb, isNotNull);
      expect(await repo.watchImage(campaign, id).first, photo);

      await save(id, null); // editar só o texto mantém a imagem
      expect(await repo.watchImage(campaign, id).first, photo);

      await save(id, ''); // remover tira as duas
      expect((await repo.watchEntry(campaign, id).first)!.thumb, isNull);
      expect(await repo.watchImage(campaign, id).first, isNull);
    });

    test('fichas antigas são convertidas sem perder a imagem', () async {
      final repo = RpgRepository(db: db, uid: _uid);
      final campaign = await repo.createCampaign('C', '');
      final entries = db.collection('rpg/$_uid/campaigns/$campaign/entries');
      await entries.doc('velha').set({
        'name': 'Bia',
        'nameFolded': 'bia',
        'image': image,
      });
      await entries.doc('sem').set({'name': 'Caio', 'nameFolded': 'caio'});
      // Antes da conversão ela já aparece.
      expect((await repo.watchEntry(campaign, 'velha').first)!.thumb, photo);

      await repo.migrateImages(campaign);

      final data = (await entries.doc('velha').get()).data()!;
      expect(data, isNot(contains('image')));
      expect(data['name'], 'Bia');
      expect(data['thumb'], isNotEmpty);
      expect(await repo.watchImage(campaign, 'velha').first, photo);
      await repo.migrateImages(campaign); // de novo não muda nada
      expect(await repo.watchImage(campaign, 'velha').first, photo);
    });
  });

  testWidgets('diário: dois registros no mesmo dia, nenhum se perde', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(home: JournalPage(account: account)));
    for (final text in ['Manhã boa', 'Noite boa']) {
      await tester.pumpAndSettle();
      await tester.tap(find.text('Novo registro'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Escreva livremente…'),
        text,
      );
      await tester.ensureVisible(find.text('Salvar no diário'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar no diário'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.text('Manhã boa'), findsOneWidget);
    expect(find.text('Noite boa'), findsOneWidget);
    expect((await account.collection('journalEntries').get()).docs.length, 2);
  });

  testWidgets('tarefas: mover grava só a tarefa movida', (tester) async {
    final tasks = account.collection('tasks');
    for (final (index, title) in ['A', 'B', 'C'].indexed) {
      await tasks.doc(title).set({'title': title, 'position': index});
    }
    await tester.pumpWidget(MaterialApp(home: TasksPage(account: account)));
    await tester.pumpAndSettle();

    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    list.onReorderItem!(2, 0); // C vai para o topo
    await tester.pumpAndSettle();

    double top(String title) => tester.getTopLeft(find.text(title)).dy;
    expect(top('C'), lessThan(top('A')));
    expect(top('A'), lessThan(top('B')));
    final saved = {
      for (final doc in (await tasks.get()).docs) doc.id: doc.data(),
    };
    expect(saved['C'], contains('updatedAt'));
    expect(saved['A'], isNot(contains('updatedAt')));
    expect(saved['B'], isNot(contains('updatedAt')));
  });

  testWidgets('tarefas: criar põe no fim e não regrava as outras', (
    tester,
  ) async {
    final tasks = account.collection('tasks');
    await tasks.doc('A').set({'title': 'A', 'position': 7});
    await tester.pumpWidget(MaterialApp(home: TasksPage(account: account)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adicionar tarefa'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Nova');
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));

    final docs = (await tasks.get()).docs;
    final created = docs.singleWhere((doc) => doc.id != 'A').data();
    expect((created['title'], created['position']), ('Nova', 8));
    expect(
      docs.singleWhere((doc) => doc.id == 'A').data(),
      isNot(contains('updatedAt')),
    );
  });
}
