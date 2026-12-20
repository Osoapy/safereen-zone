import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/screens/sudoku_page.dart';

String _clues(WidgetTester tester) => tester
    .widget<Text>(find.textContaining('números iniciais · uma solução'))
    .data!;

void main() {
  testWidgets('changes difficulty and starts a new Sudoku', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SudokuPage()));

    expect(find.text('Sudoku'), findsOneWidget);
    expect(find.text('0 erros'), findsOneWidget);

    await tester.tap(find.text('Difícil'));
    await tester.pumpAndSettle();
    expect(_clues(tester), startsWith('28'));

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Ver solução'), findsOneWidget);
    expect(find.text('Novo jogo'), findsOneWidget);
  });

  testWidgets('switching difficulty keeps each game', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SudokuPage()));
    await tester.tap(find.text('Fácil'));
    await tester.pumpAndSettle();

    // Revela a solução do fácil; ao voltar para ele, continua resolvido.
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver solução'));
    await tester.pumpAndSettle();
    expect(
      find.text('Solução revelada (não conta no placar).'),
      findsOneWidget,
    );

    await tester.drag(find.byType(ListView), const Offset(0, 500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Intermediário'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Solução revelada (não conta no placar).'), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, 500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fácil'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(
      find.text('Solução revelada (não conta no placar).'),
      findsOneWidget,
    );
  });
}
