import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/notes/drawing_page.dart';
import 'package:safereen_zone/notes/note.dart';
import 'package:safereen_zone/notes/note_editor.dart';
import 'package:safereen_zone/notes/note_repository.dart';
import 'package:safereen_zone/notes/notes_page.dart';
import 'package:safereen_zone/notes/rich_text.dart';
import 'package:safereen_zone/services/local_store.dart';

void main() {
  late DocumentReference<Map<String, dynamic>> account;
  late NoteRepository repo;

  setUp(() {
    LocalStore.reset();
    account = FakeFirebaseFirestore().collection('users').doc('eu');
    repo = NoteRepository(account);
  });

  Future<List<Note>> all() async => [
    for (final doc in (await account.collection('notes').get()).docs)
      Note.fromDoc(doc),
  ];

  group('texto formatado', () {
    RichTextController typed(String text) =>
        RichTextController(text: text)
          ..selection = TextSelection.collapsed(offset: text.length);

    void type(RichTextController field, String text) {
      final at = field.selection.start;
      field.value = TextEditingValue(
        text: field.text.replaceRange(at, at, text),
        selection: TextSelection.collapsed(offset: at + text.length),
      );
    }

    List<(int, int, int)> runs(RichTextController field) => [
      for (final run in field.runs) (run.start, run.end, run.bits),
    ];

    test('o formato acompanha o texto em volta', () {
      final field = typed('olá mundo')
        ..selection = const TextSelection(baseOffset: 4, extentOffset: 9)
        ..toggle(TextFormat.bold);
      expect(runs(field), [(4, 9, TextFormat.bold)]);
      field.selection = const TextSelection.collapsed(offset: 0);
      type(field, 'e ');
      expect(runs(field), [(6, 11, TextFormat.bold)]);
      field.selection = const TextSelection.collapsed(offset: 11);
      type(field, '!');
      expect(runs(field), [(6, 12, TextFormat.bold)]);
    });

    test('formato escolhido sem seleção vale para o que for digitado', () {
      final field = typed('a')..toggle(TextFormat.italic);
      type(field, 'b');
      type(field, 'c');
      expect(runs(field), [(1, 3, TextFormat.italic)]);
      field.toggle(TextFormat.italic);
      type(field, 'd');
      expect(runs(field), [(1, 3, TextFormat.italic)]);
    });

    test('título vale para a linha inteira e só para ela', () {
      final field = typed('um\ndois')
        ..selection = const TextSelection.collapsed(offset: 1)
        ..toggle(TextFormat.heading1);
      expect(field.current, TextFormat.heading1);
      field.selection = const TextSelection.collapsed(offset: 7);
      expect(field.current, 0);
      field.toggle(TextFormat.heading2);
      expect(field.runs.last.bits, TextFormat.heading2);
      expect(field.runs.last.start, 3);
    });
  });

  test('links e texto corrido da nota', () {
    const note = Note(
      id: 'n',
      title: 'Compras',
      isList: true,
      items: [NoteItem('pão', done: true), NoteItem('ver www.site.com.')],
    );
    expect(note.links, {'www.site.com'});
    expect(note.plain, 'Compras\n\n[x] pão\n[ ] ver www.site.com.');
    expect(note.matches('pao'), isTrue);
  });

  test('desenho guarda e lê os traços', () {
    final json = encodeStrokes([
      DrawStroke(DrawTool.marker, const Color(0xFF2B7DE9), 8, [
        const Offset(1, 2),
        const Offset(30, 40),
      ]),
    ]);
    final stroke = decodeStrokes(json).single;
    expect(stroke.tool, DrawTool.marker);
    expect(stroke.color, const Color(0xFF2B7DE9));
    expect(stroke.points, const [Offset(1, 2), Offset(30, 40)]);
  });

  test('lixeira guarda 7 dias e apaga a mídia junto', () async {
    final now = DateTime(2026, 12, 24);
    for (final (id, days) in [('velha', 8), ('nova', 6)]) {
      await account.collection('notes').doc(id).set({
        'trashedAt': Timestamp.fromDate(now.subtract(Duration(days: days))),
      });
      await account.collection('notes/$id/media').doc('m').set({'type': 'x'});
    }
    await account.collection('notes').doc('viva').set({'title': 'oi'});
    await repo.purgeTrash(now);
    expect({for (final note in await all()) note.id}, {'nova', 'viva'});
    expect((await account.collection('notes/velha/media').get()).docs, isEmpty);
  });

  test('renomear e apagar marcador muda as notas', () async {
    await repo.addLabel('Casa');
    await repo.save('n', {
      'labels': ['Casa', 'Lar'],
    }, create: true);
    await repo.changeLabel('Casa', 'Lar');
    expect((await all()).single.labels, ['Lar']);
    expect(await repo.watchLabels().first, ['Lar']);
    await repo.changeLabel('Lar', null);
    expect((await all()).single.labels, isEmpty);
    expect(await repo.watchLabels().first, isEmpty);
  });

  test('copiar leva a mídia e deixa o lembrete para trás', () async {
    await repo.save('n', {
      'title': 'A',
      'pinned': true,
      'reminderId': 5,
      'reminderAt': Timestamp.now(),
    }, create: true);
    await account.collection('notes/n/media').doc('m').set({'type': 'image'});
    final copy = (await repo.read(await repo.copy((await all()).single)))!;
    expect((copy.title, copy.pinned, copy.reminderId), ('A', false, null));
    final media = await account.collection('notes/${copy.id}/media').get();
    expect(media.docs, hasLength(1));
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: NotesPage(account: account)));
    await tester.pumpAndSettle();
  }

  Finder field(String hint) => find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.hintText == hint,
  );

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('nota nova é salva sozinha; vazia é descartada', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Nova nota'));
    await tester.pumpAndSettle();
    await back(tester);
    expect(await all(), isEmpty);

    await tester.tap(find.byTooltip('Nova nota'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Título'), 'Ideias');
    await tester.enterText(field('Nota'), 'escrever mais');
    await tester.pump(const Duration(seconds: 1));
    expect((await all()).single.text, 'escrever mais');
    await back(tester);
    expect(find.text('Ideias'), findsOneWidget);
  });

  testWidgets('lista: novo item, marcar, desfazer e virar texto', (
    tester,
  ) async {
    await repo.save('n', {
      'title': 'Feira',
      'isList': true,
      'items': [
        for (final text in ['Frutas', 'maçã', 'Pão'])
          NoteItem(text, indent: text == 'maçã').toJson(),
      ],
    }, create: true);
    await open(tester);
    await tester.tap(find.text('Feira'));
    await tester.pumpAndSettle();

    // Marcar o de cima marca o recuado.
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('2 itens marcados'), findsOneWidget);
    expect(
      [for (final item in (await all()).single.items) item.done],
      [true, true, false],
    );

    await tester.tap(find.byTooltip('Desfazer'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect((await all()).single.items.any((item) => item.done), isFalse);

    await tester.tap(find.text('Item da lista'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Leite\nOvos');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(
      [for (final item in (await all()).single.items) item.text],
      ['Frutas', 'maçã', 'Pão', 'Leite', 'Ovos'],
    );

    await tester.tap(find.byTooltip('Mais opções'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transformar em texto'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    final note = (await all()).single;
    expect(note.isList, isFalse);
    expect(note.text, 'Frutas\nmaçã\nPão\nLeite\nOvos');
    await back(tester);
  });

  testWidgets('seleção: excluir manda para a lixeira e desfaz', (tester) async {
    for (final title in ['Um', 'Dois']) {
      await repo.save(title, {'title': title}, create: true);
    }
    await open(tester);
    await tester.longPress(find.text('Um'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dois'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mais opções'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Excluir'));
    await tester.pumpAndSettle();
    expect((await all()).every((note) => note.trashed), isTrue);
    expect(find.text('Um'), findsNothing);
    await tester.tap(find.text('Desfazer'));
    await tester.pumpAndSettle();
    expect((await all()).any((note) => note.trashed), isFalse);
    expect(find.text('Um'), findsOneWidget);
  });

  testWidgets('busca ignora acentos e filtra por tipo', (tester) async {
    await repo.save('a', {'title': 'Café da manhã'}, create: true);
    await repo.save('b', {
      'title': 'Lista',
      'isList': true,
      'items': [const NoteItem('cafe').toJson()],
    }, create: true);
    await open(tester);
    await tester.tap(find.byTooltip('Buscar'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Buscar nas notas'), 'CAFE');
    await tester.pumpAndSettle();
    expect(find.text('Café da manhã'), findsOneWidget);
    expect(find.text('Lista'), findsOneWidget);
    await tester.tap(find.text('Listas'));
    await tester.pumpAndSettle();
    expect(find.text('Café da manhã'), findsNothing);
  });

  testWidgets('texto recebido de outro app vira nota', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NoteEditor(repo: repo, initialText: 'veio de fora'),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect((await all()).single.text, 'veio de fora');
  });
}
