import 'dart:convert';

/// Tudo que dá para personalizar no Safereen Launcher. Fica salvo no aparelho
/// (SharedPreferences nativo), compartilhado entre o app e a tela inicial.
class LauncherConfig {
  LauncherConfig();

  // Apps
  List<String> favorites = [];
  Map<String, String> renamed = {};
  List<String> hidden = [];
  Map<String, int> usage = {};

  // Tela inicial
  String align = 'left'; // left | center | right
  String favPosition = 'center'; // top | center | bottom
  bool favIcons = true;
  double favFontSize = 20;
  double favSpacing = 14;
  String favWeight = 'regular'; // light | regular | bold

  // Relógio
  String clockStyle = 'digital'; // digital | stacked | analog | none
  double clockSize = 64;
  String clockWeight = 'light'; // thin | light | regular | bold
  bool clock24h = true;
  bool clockSeconds = false;
  bool showDate = true;
  String dateFormat = 'short'; // short | long
  bool showNextAlarm = true;
  bool showBattery = false;

  // Texto e cores
  String font = 'default'; // default | condensed | serif | mono | app
  int textColor = 0xFFFFFFFF;
  bool textShadow = true;
  bool uppercase = false;

  // Fundo
  String background = 'wallpaper'; // wallpaper | color
  int backgroundColor = 0xFF101014;
  double dim = 0.15;
  double drawerDim = 0.55;
  bool hideStatusBar = false;

  // Ícones
  String? iconPack;
  String iconShape = 'system'; // system | circle | squircle | rounded | square
  double iconSize = 40;
  bool iconMono = false;
  int monoColor = 0xFFFFFFFF;
  int monoBackground = 0xFF31313D;

  // Gaveta de apps
  String drawerLayout = 'list'; // list | grid
  int gridColumns = 4;
  bool drawerIcons = true;
  double drawerFontSize = 18;
  String drawerSort = 'az'; // az | usage
  bool showFrequent = true;
  bool alphabetBar = true;
  String alphabetSide = 'right'; // right | left
  // Deslizar para cima abre só a lista; o teclado vem ao deslizar para baixo.
  bool autoKeyboard = false;
  bool enterOpensFirst = true;
  bool hiddenInSearch = true;

  // Gestos
  String swipeDown = 'notifications'; // notifications | search | none
  String doubleTap = 'none'; // none | lock | app
  String? doubleTapApp;
  String? swipeLeftApp;
  String? swipeRightApp;
  String clockTap = 'alarms'; // alarms | app | none
  String? clockApp;
  String dateTap = 'calendar'; // calendar | none

  /// Muda o desenho dos ícones: invalida o cache.
  String get iconKey =>
      '$iconPack|$iconShape|$iconMono|$monoColor|$monoBackground';

  String labelFor(String key, String original) => renamed[key] ?? original;

  LauncherConfig copy() => LauncherConfig.fromJson(toJson());

  Map<String, dynamic> toJson() => {
    'favorites': favorites,
    'renamed': renamed,
    'hidden': hidden,
    'usage': usage,
    'align': align,
    'favPosition': favPosition,
    'favIcons': favIcons,
    'favFontSize': favFontSize,
    'favSpacing': favSpacing,
    'favWeight': favWeight,
    'clockStyle': clockStyle,
    'clockSize': clockSize,
    'clockWeight': clockWeight,
    'clock24h': clock24h,
    'clockSeconds': clockSeconds,
    'showDate': showDate,
    'dateFormat': dateFormat,
    'showNextAlarm': showNextAlarm,
    'showBattery': showBattery,
    'font': font,
    'textColor': textColor,
    'textShadow': textShadow,
    'uppercase': uppercase,
    'background': background,
    'backgroundColor': backgroundColor,
    'dim': dim,
    'drawerDim': drawerDim,
    'hideStatusBar': hideStatusBar,
    'iconPack': iconPack,
    'iconShape': iconShape,
    'iconSize': iconSize,
    'iconMono': iconMono,
    'monoColor': monoColor,
    'monoBackground': monoBackground,
    'drawerLayout': drawerLayout,
    'gridColumns': gridColumns,
    'drawerIcons': drawerIcons,
    'drawerFontSize': drawerFontSize,
    'drawerSort': drawerSort,
    'showFrequent': showFrequent,
    'alphabetBar': alphabetBar,
    'alphabetSide': alphabetSide,
    'keyboardOnOpen': autoKeyboard,
    'enterOpensFirst': enterOpensFirst,
    'hiddenInSearch': hiddenInSearch,
    'swipeDownAction': swipeDown,
    'doubleTap': doubleTap,
    'doubleTapApp': doubleTapApp,
    'swipeLeftApp': swipeLeftApp,
    'swipeRightApp': swipeRightApp,
    'clockTap': clockTap,
    'clockApp': clockApp,
    'dateTap': dateTap,
  };

  factory LauncherConfig.fromJson(Map<String, dynamic> json) {
    final c = LauncherConfig();
    T read<T>(String key, T fallback) {
      final value = json[key];
      if (value is T) return value;
      if (fallback is double && value is num) return value.toDouble() as T;
      if (fallback is int && value is num) return value.toInt() as T;
      return fallback;
    }

    String? readNullable(String key) => json[key] is String ? json[key] : null;

    c.favorites = [
      for (final item in json['favorites'] as List? ?? const [])
        if (item is String) item,
    ];
    c.hidden = [
      for (final item in json['hidden'] as List? ?? const [])
        if (item is String) item,
    ];
    c.renamed = {
      for (final entry in (json['renamed'] as Map? ?? const {}).entries)
        if (entry.key is String && entry.value is String)
          entry.key as String: entry.value as String,
    };
    c.usage = {
      for (final entry in (json['usage'] as Map? ?? const {}).entries)
        if (entry.key is String && entry.value is num)
          entry.key as String: (entry.value as num).toInt(),
    };
    c.align = read('align', c.align);
    c.favPosition = read('favPosition', c.favPosition);
    c.favIcons = read('favIcons', c.favIcons);
    c.favFontSize = read('favFontSize', c.favFontSize);
    c.favSpacing = read('favSpacing', c.favSpacing);
    c.favWeight = read('favWeight', c.favWeight);
    c.clockStyle = read('clockStyle', c.clockStyle);
    c.clockSize = read('clockSize', c.clockSize);
    c.clockWeight = read('clockWeight', c.clockWeight);
    c.clock24h = read('clock24h', c.clock24h);
    c.clockSeconds = read('clockSeconds', c.clockSeconds);
    c.showDate = read('showDate', c.showDate);
    c.dateFormat = read('dateFormat', c.dateFormat);
    c.showNextAlarm = read('showNextAlarm', c.showNextAlarm);
    c.showBattery = read('showBattery', c.showBattery);
    c.font = read('font', c.font);
    c.textColor = read('textColor', c.textColor);
    c.textShadow = read('textShadow', c.textShadow);
    c.uppercase = read('uppercase', c.uppercase);
    c.background = read('background', c.background);
    c.backgroundColor = read('backgroundColor', c.backgroundColor);
    c.dim = read('dim', c.dim);
    c.drawerDim = read('drawerDim', c.drawerDim);
    c.hideStatusBar = read('hideStatusBar', c.hideStatusBar);
    c.iconPack = readNullable('iconPack');
    c.iconShape = read('iconShape', c.iconShape);
    c.iconSize = read('iconSize', c.iconSize);
    c.iconMono = read('iconMono', c.iconMono);
    c.monoColor = read('monoColor', c.monoColor);
    c.monoBackground = read('monoBackground', c.monoBackground);
    c.drawerLayout = read('drawerLayout', c.drawerLayout);
    c.gridColumns = read('gridColumns', c.gridColumns).clamp(3, 6);
    c.drawerIcons = read('drawerIcons', c.drawerIcons);
    c.drawerFontSize = read('drawerFontSize', c.drawerFontSize);
    c.drawerSort = read('drawerSort', c.drawerSort);
    c.showFrequent = read('showFrequent', c.showFrequent);
    c.alphabetBar = read('alphabetBar', c.alphabetBar);
    c.alphabetSide = read('alphabetSide', c.alphabetSide);
    c.autoKeyboard = read('keyboardOnOpen', c.autoKeyboard);
    c.enterOpensFirst = read('enterOpensFirst', c.enterOpensFirst);
    c.hiddenInSearch = read('hiddenInSearch', c.hiddenInSearch);
    c.swipeDown = read('swipeDownAction', c.swipeDown);
    c.doubleTap = read('doubleTap', c.doubleTap);
    c.doubleTapApp = readNullable('doubleTapApp');
    c.swipeLeftApp = readNullable('swipeLeftApp');
    c.swipeRightApp = readNullable('swipeRightApp');
    c.clockTap = read('clockTap', c.clockTap);
    c.clockApp = readNullable('clockApp');
    c.dateTap = read('dateTap', c.dateTap);
    return c;
  }

  String encode() => jsonEncode(toJson());

  static LauncherConfig decode(String? raw) {
    if (raw == null || raw.isEmpty) return LauncherConfig();
    try {
      final json = jsonDecode(raw);
      if (json is Map<String, dynamic>) return LauncherConfig.fromJson(json);
    } catch (_) {
      // Configuração corrompida: volta ao padrão.
    }
    return LauncherConfig();
  }

  /// Novo config com um estilo pronto, mantendo favoritos, nomes, ocultos,
  /// uso, gestos e pacote de ícones.
  LauncherConfig withPreset(String preset) {
    final base = _keepingPersonal()
      ..swipeDown = swipeDown
      ..doubleTap = doubleTap
      ..doubleTapApp = doubleTapApp
      ..swipeLeftApp = swipeLeftApp
      ..swipeRightApp = swipeRightApp
      ..clockTap = clockTap
      ..clockApp = clockApp
      ..dateTap = dateTap
      ..iconPack = iconPack;
    switch (preset) {
      case 'minimal':
        base
          ..favIcons = false
          ..drawerIcons = false
          ..favFontSize = 26
          ..favSpacing = 18
          ..clockWeight = 'thin'
          ..clockSize = 72
          ..showFrequent = false
          ..dim = 0.3;
      case 'centered':
        base
          ..align = 'center'
          ..favIcons = false
          ..favFontSize = 24
          ..clockStyle = 'stacked'
          ..clockSize = 84
          ..clockWeight = 'bold'
          ..font = 'condensed'
          ..uppercase = true;
      case 'grid':
        base
          ..align = 'center'
          ..favPosition = 'bottom'
          ..iconShape = 'squircle'
          ..iconSize = 48
          ..drawerLayout = 'grid'
          ..gridColumns = 4
          ..clockStyle = 'analog'
          ..clockSize = 70;
      case 'mono':
        base
          ..iconMono = true
          ..iconShape = 'circle'
          ..font = 'mono'
          ..clockWeight = 'regular'
          ..background = 'color'
          ..backgroundColor = 0xFF0E0E10
          ..textShadow = false;
      default:
        break; // 'classic' = padrão (como no print)
    }
    return base;
  }

  /// Novo config com o visual padrão, mantendo favoritos, nomes, ocultos e uso.
  LauncherConfig resetLook() => _keepingPersonal();

  LauncherConfig _keepingPersonal() => LauncherConfig()
    ..favorites = [...favorites]
    ..renamed = {...renamed}
    ..hidden = [...hidden]
    ..usage = {...usage};
}
