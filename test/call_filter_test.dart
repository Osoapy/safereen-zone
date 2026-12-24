import 'dart:convert';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/calls/call_filter.dart';
import 'package:safereen_zone/calls/call_filter_page.dart';

void main() {
  test('um número fica só numa das listas', () {
    final config = const CallConfig(
      {},
    ).moving('1133334444', 'blocked').moving('1133334444', 'allowed');
    expect(config.list('blocked'), isEmpty);
    expect(config.list('allowed'), ['1133334444']);
    expect(config.list('prefixes'), ['0303']);
    expect(config.flag('enabled'), false);
  });

  testWidgets('ligar pede a permissão, salva na conta e marca golpe', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final account = FakeFirebaseFirestore().collection('users').doc('eu');
    String? config;
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('safereen/calls'),
      (call) async {
        calls.add(call.method);
        if (call.method == 'setConfig') {
          config = (call.arguments as Map)['config'] as String;
        }
        if (call.method != 'state') return null;
        return {
          'available': true,
          'granted': false,
          'config': config,
          'history': jsonEncode([
            {'number': '1133334444', 'at': 0, 'reason': null},
          ]),
        };
      },
    );
    await tester.pumpWidget(
      MaterialApp(home: CallFilterPage(account: account)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bloquear chamadas de golpe'));
    await tester.pumpAndSettle();
    expect(calls, contains('requestRole'));
    expect(find.text('Falta permitir'), findsOneWidget);

    await tester.tap(find.text('1133334444'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('É golpe: bloquear sempre'));
    await tester.pumpAndSettle();
    final saved = (await account.get()).data()!['callFilter'] as Map;
    expect(saved['enabled'], true);
    expect(saved['blocked'], ['1133334444']);
    expect((jsonDecode(config!) as Map)['blocked'], ['1133334444']);
  });
}
