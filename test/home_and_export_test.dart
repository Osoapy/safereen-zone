import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/services/data_export.dart';
import 'package:safereen_zone/services/home_widgets.dart';
import 'package:safereen_zone/services/local_store.dart';
import 'package:safereen_zone/widgets/global_search.dart';
import 'package:safereen_zone/widgets/today_card.dart';

void main() {
  late DocumentReference<Map<String, dynamic>> account;

  setUp(() async {
    LocalStore.reset();
    account = FakeFirebaseFirestore().collection('users').doc('eu');
    await account.collection('tasks').doc('t1').set({
      'title': 'Comprar pão',
      'done': false,
      'position': 1,
    });
    await account.collection('tasks').doc('t2').set({
      'title': 'Pagar a luz',
      'done': false,
      'position': 0,
    });
    await account.collection('counters').doc('c1').set({
      'name': 'Água',
      'value': 3,
      'step': 2,
    });
  });

  test('toques nos widgets vão para a conta, no dia do toque', () async {
    await HomeWidgets.applyQueue(account, [
      jsonEncode({'type': 'task', 'id': 't1', 'at': 0}),
      jsonEncode({'type': 'task', 'id': 'apagada', 'at': 0}),
      jsonEncode({
        'type': 'counter',
        'id': 'c1',
        'amount': 2,
        'at': DateTime(2026, 12, 20, 10).millisecondsSinceEpoch,
      }),
    ]);
    final task = await account.collection('tasks').doc('t1').get();
    expect(task.data()!['done'], true);
    final counter = account.collection('counters').doc('c1');
    expect((await counter.get()).data()!['value'], 5);
    final days = (await counter.collection('days').get()).docs;
    expect(days.single.id, '2026-12-20');
  });

  test('o widget recebe só tarefas pendentes, na ordem da lista', () async {
    await account.collection('tasks').add({'title': 'Feita', 'done': true});
    final data = await HomeWidgets.collect(account);
    expect((data['tasks']! as List).map((t) => (t as Map)['title']), [
      'Pagar a luz',
      'Comprar pão',
    ]);
    expect((data['counters']! as List).single, {
      'id': 'c1',
      'title': 'Água',
      'value': 3,
      'step': 2,
      'locked': false,
    });
    jsonEncode(data);
  });

  test('CSV protege separadores e fórmulas', () async {
    await account.collection('tasks').doc('t1').set({
      'title': 'a;b "c"\nd',
      'done': true,
    });
    await account.collection('tasks').doc('t2').set({'title': '=1+1'});
    final csv = utf8.decode(await DataExport.csv(account, 'tasks'));
    expect(csv, contains('"a;b ""c""\nd"'));
    expect(csv, contains("'=1+1"));
    expect(csv, contains('sim'));
  });

  test('JSON leva as sublistas e as datas', () async {
    await account.set({'name': 'Eu'});
    await account
        .collection('counters')
        .doc('c1')
        .collection('days')
        .doc('2026-12-20')
        .set({'day': '2026-12-20', 'at': Timestamp(0, 0)});
    final data =
        jsonDecode(utf8.decode(await DataExport.json(account)))
            as Map<String, dynamic>;
    expect((data['perfil'] as Map)['name'], 'Eu');
    final counter = (data['counters'] as List).single as Map;
    expect(((counter['days'] as List).single as Map)['day'], '2026-12-20');
  });

  testWidgets('busca geral ignora acento e maiúscula', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: GlobalSearch(account: account, query: 'PAO'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Comprar pão'), findsWidgets);
    expect(find.textContaining('Pagar a luz'), findsNothing);
  });

  testWidgets('resumo de hoje abre no tema claro e no escuro', (tester) async {
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
            body: SingleChildScrollView(
              child: TodayCard(
                key: ValueKey(brightness),
                account: account,
                settings: const {},
                refresh: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(TodayCard), findsOneWidget);
    }
  });
}
