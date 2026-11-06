import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/screens/sudoku_page.dart';

void main() {
  testWidgets('changes difficulty and starts a new Sudoku', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SudokuPage()));

    expect(find.text('Sudoku'), findsOneWidget);
    expect(
      find.textContaining('números iniciais · uma solução'),
      findsOneWidget,
    );

    await tester.tap(find.text('Difícil'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('números iniciais · uma solução'),
      findsOneWidget,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Ver solução'), findsOneWidget);
    expect(find.text('Novo jogo'), findsOneWidget);
  });
}
