import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/launcher/launcher_config.dart';
import 'package:safereen_zone/launcher/launcher_home.dart';
import 'package:safereen_zone/launcher/launcher_settings_page.dart';

void main() {
  const channel = MethodChannel('safereen/launcher');
  String? saved;
  final launched = <String>[];

  setUp(() {
    saved = (LauncherConfig()..favorites = ['com.whatsapp/Main', 'com.yt/Main'])
        .encode();
    launched.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'getConfig':
              return saved;
            case 'setConfig':
              saved = (call.arguments as Map)['json'] as String;
              return null;
            case 'getApps':
              return [
                for (final (pkg, label) in const [
                  ('com.whatsapp', 'WhatsApp'),
                  ('com.yt', 'YouTube'),
                  ('com.cam', 'Câmera'),
                  ('com.calc', 'Calculadora'),
                ])
                  {
                    'package': pkg,
                    'activity': 'Main',
                    'label': label,
                    'system': false,
                  },
              ];
            case 'launch':
              launched.add((call.arguments as Map)['package'] as String);
              return true;
            case 'battery':
              return {'level': 76, 'charging': false};
            case 'status':
              return {
                'enabled': true,
                'isDefault': false,
                'xiaomi': true,
                'gesturesForced': false,
                'canWriteSecure': false,
                'package': 'com.safereenzone.safereen_hub',
              };
            case 'getIconPacks':
              return <Map>[];
            default:
              return null;
          }
        });
  });

  testWidgets('tela inicial mostra favoritos e abre a gaveta com busca', (
    tester,
  ) async {
    await tester.pumpWidget(const LauncherApp());
    await tester.pumpAndSettle();

    // A gaveta fica na árvore (invisível) para o teclado abrir rápido.
    expect(find.text('WhatsApp').hitTestable(), findsOneWidget);
    expect(find.text('YouTube').hitTestable(), findsOneWidget);
    expect(find.text('Câmera').hitTestable(), findsNothing);

    await tester.tap(find.text('WhatsApp').hitTestable());
    await tester.pump(const Duration(milliseconds: 500));
    expect(launched, ['com.whatsapp']);

    // Deslizar para cima abre a gaveta.
    await tester.fling(
      find.text('YouTube').hitTestable(),
      const Offset(0, -400),
      1500,
    );
    await tester.pumpAndSettle();
    expect(find.text('Câmera'), findsOneWidget);
    expect(find.text('Buscar apps'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'calc');
    await tester.pumpAndSettle();
    expect(find.text('Calculadora'), findsOneWidget);
    expect(find.text('Câmera'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Buscar "zzz" na web'), findsOneWidget);
  });

  testWidgets('configurações do launcher abrem sem erros', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: LauncherSettingsPage()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Usar os gestos do Safereen'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Usar os gestos do Safereen'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Grade'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grade'));
    await tester.pumpAndSettle();
    expect(LauncherConfig.decode(saved).drawerLayout, 'grid');

    await tester.scrollUntilVisible(
      find.text('Backup'),
      600,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
