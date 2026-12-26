import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/bismuto/bismuto.dart';
import 'package:safereen_zone/bismuto/bismuto_page.dart';
import 'package:safereen_zone/services/local_store.dart';
import 'package:safereen_zone/services/user_preferences.dart';

void main() {
  const channel = MethodChannel('safereen/bismuto');
  final opened = <Map<Object?, Object?>>[];

  setUp(() {
    LocalStore.reset();
    opened.clear();
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          opened.add(call.arguments as Map<Object?, Object?>);
          return null;
        });
  });

  test('endereço: completa, limpa e aceita convite', () {
    expect(Bismuto.parse(' bismuto.exemplo.com '), (
      home: 'https://bismuto.exemplo.com',
      path: '',
    ));
    expect(Bismuto.parse('https://a.trycloudflare.com/convite/Ab_9-x'), (
      home: 'https://a.trycloudflare.com',
      path: '/convite/Ab_9-x',
    ));
    expect(Bismuto.parse('https://a.com:8443/conversas?x=1'), (
      home: 'https://a.com:8443',
      path: '',
    ));
    expect(Bismuto.parse('localhost:8790')?.home, 'http://localhost:8790');
  });

  test('endereço: fora do aparelho é sempre https', () {
    expect(Bismuto.parse('http://exemplo.com')?.home, 'https://exemplo.com');
  });

  test('endereço: recusa o que não é um site', () {
    for (final text in [
      '',
      'bismuto',
      'meu bismuto.com',
      'javascript://a.com',
      'file:///etc/hosts',
      'https://nome:senha@a.com',
    ]) {
      expect(Bismuto.parse(text), isNull, reason: text);
    }
  });

  test('só um Bismuto passa na conferência', () {
    expect(Bismuto.isConfig('{"firebase":{},"ready":true}'), isTrue);
    expect(Bismuto.isConfig('{"ok":true}'), isFalse);
    expect(Bismuto.isConfig('<html></html>'), isFalse);
  });

  test('vem escondido', () {
    expect(
      UserPreferences.value(null, 'showBismuto', fallback: false),
      isFalse,
    );
  });

  Future<void> start(WidgetTester tester, {bool found = true}) =>
      tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => BismutoPage(answers: (_) async => found),
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      );

  testWidgets('guarda o endereço e abre pelo convite', (tester) async {
    await start(tester);
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'b.com/convite/abc');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(Bismuto.home, 'https://b.com');
    expect(opened.single, {'home': 'https://b.com', 'path': '/convite/abc'});
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('endereço errado não é guardado', (tester) async {
    await start(tester, found: false);
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'b.com');
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Não achei um Bismuto'), findsOneWidget);
    expect(Bismuto.home, isNull);
    expect(opened, isEmpty);
  });

  testWidgets('com endereço abre direto', (tester) async {
    // Sem esperar: a gravação em fila fica presa ao relógio do teste anterior.
    unawaited(Bismuto.save('https://b.com'));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => openBismuto(context),
            child: const Text('card'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('card'));
    await tester.pumpAndSettle();
    expect(opened, hasLength(1));
    expect(find.byType(BismutoPage), findsNothing);
  });
}
