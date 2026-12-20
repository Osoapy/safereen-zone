import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/launcher/launcher_bridge.dart';
import 'package:safereen_zone/launcher/launcher_config.dart';
import 'package:safereen_zone/launcher/launcher_search.dart';

AppEntry app(String label, [String? pkg]) => AppEntry(
  package: pkg ?? 'com.${label.toLowerCase().replaceAll(' ', '')}',
  activity: 'Main',
  label: label,
);

void main() {
  final apps = [
    app('YouTube'),
    app('WhatsApp'),
    app('Instagram'),
    app('Google Maps'),
    app('Câmera'),
    app('Calculadora'),
    app('2FA Auth'),
    app('Claude'),
  ];

  test('configuração sobrevive ao JSON e ignora lixo', () {
    final config = LauncherConfig()
      ..favorites = ['a/b']
      ..renamed = {'a/b': 'Zap'}
      ..clockSize = 90
      ..gridColumns = 5
      ..iconPack = 'com.pack';
    final back = LauncherConfig.decode(config.encode());
    expect(back.favorites, ['a/b']);
    expect(back.renamed['a/b'], 'Zap');
    expect(back.clockSize, 90);
    expect(back.gridColumns, 5);
    expect(back.iconPack, 'com.pack');

    final broken = LauncherConfig.decode(
      '{"clockSize": "big", "gridColumns": 99}',
    );
    expect(broken.clockSize, LauncherConfig().clockSize);
    expect(broken.gridColumns, 6);
    expect(LauncherConfig.decode('não é json').align, 'left');
  });

  test('estilo pronto mantém favoritos e gestos', () {
    final config = LauncherConfig()
      ..favorites = ['x/y']
      ..doubleTap = 'lock'
      ..textColor = 0xFF000000;
    final grid = config.withPreset('grid');
    expect(grid.favorites, ['x/y']);
    expect(grid.doubleTap, 'lock');
    expect(grid.drawerLayout, 'grid');
    expect(grid.textColor, LauncherConfig().textColor);
    // O original não muda.
    expect(config.drawerLayout, 'list');
  });

  test('busca ignora acentos e prioriza o começo do nome', () {
    final config = LauncherConfig();
    expect(searchApps(apps, config, 'cam').first.label, 'Câmera');
    expect(searchApps(apps, config, 'ca').map((a) => a.label).take(2), [
      'Câmera',
      'Calculadora',
    ]);
    expect(searchApps(apps, config, 'maps').single.label, 'Google Maps');
    expect(searchApps(apps, config, 'gm').first.label, 'Google Maps');
    expect(searchApps(apps, config, 'yt').first.label, 'YouTube');
    expect(searchApps(apps, config, 'xyz'), isEmpty);
  });

  test('busca usa o nome personalizado e respeita ocultos', () {
    final whats = apps[1];
    final config = LauncherConfig()..renamed = {whats.key: 'Zap'};
    expect(searchApps(apps, config, 'zap').single, whats);

    config
      ..hidden = [whats.key]
      ..hiddenInSearch = false;
    expect(searchApps(apps, config, 'zap'), isEmpty);
    expect(visibleApps(apps, config).contains(whats), isFalse);
  });

  test('gaveta em ordem A–Z com números primeiro e índice das letras', () {
    final config = LauncherConfig();
    final list = visibleApps(apps, config);
    expect(list.first.label, '2FA Auth');
    expect(list[1].label, 'Calculadora');
    expect(list[2].label, 'Câmera');
    final index = letterIndex(list, config);
    expect(index['#'], 0);
    expect(index['C'], 1);
    expect(index['Y'], list.length - 1);
    expect(sectionLetter('Ébano'), 'E');
  });

  test('mais usados', () {
    final config = LauncherConfig()
      ..usage = {apps[0].key: 5, apps[2].key: 9, apps[3].key: 0};
    expect(frequentApps(apps, config).map((a) => a.label), [
      'Instagram',
      'YouTube',
    ]);
    config.drawerSort = 'usage';
    expect(visibleApps(apps, config).first.label, 'Instagram');
  });

  test('data e relógio em português', () {
    final date = DateTime(2026, 12, 20, 7, 5, 9);
    expect(formatLauncherDate(date, 'short'), 'dom, 20 dez');
    expect(formatLauncherDate(date, 'long'), 'domingo, 20 de dezembro');
    expect(formatLauncherDate(date, 'weekday'), 'domingo');
    expect(formatLauncherDate(date, 'dayMonth'), '20 de dezembro');
    expect(formatLauncherDate(date, 'dayMonthShort'), '20 dez');
    expect(formatClock(date, h24: true), '07:05');
    expect(formatClock(date, h24: true, seconds: true), '07:05:09');
    expect(formatClock(DateTime(2026, 1, 1, 19, 30), h24: false), '7:30');
    expect(formatClock(DateTime(2026, 1, 1, 0, 0), h24: false), '12:00');
  });
}
