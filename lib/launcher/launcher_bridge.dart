import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'launcher_config.dart';

/// Um app instalado que aparece na gaveta.
class AppEntry {
  const AppEntry({
    required this.package,
    required this.activity,
    required this.label,
    this.system = false,
  });

  final String package;
  final String activity;
  final String label;
  final bool system;

  /// Identificador estável usado em favoritos, nomes e ocultos.
  String get key => '$package/$activity';
}

/// Situação do launcher no aparelho.
class LauncherStatus {
  const LauncherStatus(this._data);
  final Map<String, dynamic> _data;

  bool get enabled => _data['enabled'] == true;
  bool get isDefault => _data['isDefault'] == true;
  bool get lockService => _data['lockService'] == true;
  bool get xiaomi => _data['xiaomi'] == true;
  bool get gesturesForced => _data['gesturesForced'] == true;

  /// Escolha salva do usuário (o sistema pode desligar a chave sozinho).
  bool get wantGestures => _data['wantGestures'] == true;
  bool get canWriteSecure => _data['canWriteSecure'] == true;
  bool get suPresent => _data['suPresent'] == true;

  /// Gestos próprios do Safereen (faixas nas bordas).
  bool get ownGestures => _data['ownGestures'] == true;
  bool get bankMode => _data['bankMode'] == true;
  bool get bankNotification => _data['bankNotification'] == true;

  /// Os 3 botões do sistema estão escondidos.
  bool get buttonsHidden => _data['buttonsHidden'] == true;

  /// HyperOS (2/3) só libera os gestos para outro launcher com root.
  bool get hyperOs => (osVersion ?? '').toUpperCase().startsWith('OS');

  /// O modo banco só serve para quem usa os gestos do Safereen: por padrão,
  /// só o HyperOS precisa deles.
  bool get needsBankMode => hyperOs || ownGestures || bankMode;
  String get device => _data['device'] as String? ?? '';
  String? get osVersion => _data['osVersion'] as String?;
  String get package => _data['package'] as String? ?? '';
}

/// Resultado da verificação de root.
class RootCheck {
  const RootCheck(this._data);
  final Map<String, dynamic> _data;

  bool get granted => _data['granted'] == true;
  bool get lsposed => _data['lsposed'] == true;
  bool get hyperLauncher => _data['hyperLauncher'] == true;
  bool get ready => granted && lsposed && hyperLauncher;
}

/// Canal com o lado nativo do launcher (`safereen/launcher`).
abstract final class LauncherBridge {
  static const _channel = MethodChannel('safereen/launcher');
  static final _events = StreamController<String>.broadcast();
  static bool _listening = false;
  static final _icons = <String, Future<Uint8List?>>{};

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  /// "configChanged", "appsChanged" e "home" (botão de início).
  static Stream<String> get events {
    _ensureHandler();
    return _events.stream;
  }

  static void _ensureHandler() {
    if (_listening) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'appsChanged') _icons.clear();
      _events.add(call.method);
    });
  }

  static Future<LauncherConfig> loadConfig() async =>
      LauncherConfig.decode(await _channel.invokeMethod<String>('getConfig'));

  /// Salva e avisa as telas deste lado (o nativo avisa o outro lado).
  static Future<void> saveConfig(LauncherConfig config) async {
    await _channel.invokeMethod('setConfig', {'json': config.encode()});
    _ensureHandler();
    _events.add('configChanged');
  }

  static Future<List<AppEntry>> apps() async {
    final raw = await _channel.invokeListMethod<Map>('getApps') ?? const [];
    return [
      for (final item in raw)
        AppEntry(
          package: item['package'] as String,
          activity: item['activity'] as String,
          label: item['label'] as String? ?? '',
          system: item['system'] == true,
        ),
    ];
  }

  static Future<Uint8List?> icon(
    AppEntry app,
    LauncherConfig config,
    int sizePx,
  ) {
    final key = '${app.key}|${config.iconKey}|$sizePx';
    return _icons.putIfAbsent(key, () async {
      try {
        return await _channel.invokeMethod<Uint8List>('getIcon', {
          'package': app.package,
          'activity': app.activity,
          'size': sizePx,
          'pack': config.iconPack,
          'shape': config.iconShape,
          'mono': config.iconMono,
          'monoColor': config.monoColor,
          'monoBackground': config.monoBackground,
        });
      } catch (_) {
        return null;
      }
    });
  }

  static void clearIcons() => _icons.clear();

  static Future<List<({String package, String label})>> iconPacks() async {
    final raw =
        await _channel.invokeListMethod<Map>('getIconPacks') ?? const [];
    return [
      for (final item in raw)
        (package: item['package'] as String, label: item['label'] as String),
    ];
  }

  static Future<bool> launch(AppEntry app, {Rect? from}) async =>
      await _channel.invokeMethod<bool>('launch', {
        'package': app.package,
        'activity': app.activity,
        if (from != null)
          'rect': [
            from.left.round(),
            from.top.round(),
            from.width.round(),
            from.height.round(),
          ],
      }) ??
      false;

  static Future<void> appInfo(AppEntry app) =>
      _channel.invokeMethod('appInfo', {'package': app.package});

  static Future<void> uninstall(AppEntry app) =>
      _channel.invokeMethod('uninstall', {'package': app.package});

  static Future<bool> _bool(String method, [Map<String, dynamic>? args]) async {
    try {
      return await _channel.invokeMethod<bool>(method, args) ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> openAlarms() => _bool('openAlarms');
  static Future<bool> openCalendar() => _bool('openCalendar');
  static Future<bool> webSearch(String query) =>
      _bool('webSearch', {'query': query});
  static Future<bool> storeSearch(String query) =>
      _bool('storeSearch', {'query': query});
  static Future<bool> expandNotifications() => _bool('expandNotifications');
  static Future<bool> lockScreen() => _bool('lockScreen');
  static Future<bool> openAccessibilitySettings() =>
      _bool('openAccessibilitySettings');
  static Future<bool> requestDefault() => _bool('requestDefault');
  static Future<bool> openHomeSettings() => _bool('openHomeSettings');
  static Future<bool> openLauncher() => _bool('openLauncher');
  static Future<bool> openSafereen() => _bool('openSafereen');
  static Future<bool> openSettings() => _bool('openSettings');
  static Future<bool> setForceGestures(bool enabled) =>
      _bool('setForceGestures', {'enabled': enabled});

  static Future<bool> openUrl(String url) => _bool('openUrl', {'url': url});

  /// Pede root (abre o aviso do Magisk/KernelSU) e verifica LSPosed e o módulo.
  static Future<RootCheck> rootCheck() async => RootCheck(
    await _channel.invokeMapMethod<String, dynamic>('rootCheck') ?? const {},
  );

  /// Com root: dá a permissão ao app, liga os gestos e reinicia o launcher da Xiaomi.
  static Future<bool> rootApplyGestures() => _bool('rootApplyGestures');

  /// Desliga (ou religa) o serviço de acessibilidade. Devolve false quando
  /// falta o usuário religar nas Configurações do Android.
  static Future<bool> setBankMode(bool enabled) async =>
      await _channel.invokeMethod<bool>('setBankMode', {'enabled': enabled}) ??
      false;

  static Future<void> setBankNotification(bool enabled) =>
      _channel.invokeMethod('setBankNotification', {'enabled': enabled});

  static Future<void> setOwnGestures(bool enabled) =>
      _channel.invokeMethod('setOwnGestures', {'enabled': enabled});

  static Future<void> setEnabled(bool enabled) =>
      _channel.invokeMethod('setEnabled', {'enabled': enabled});

  static Future<LauncherStatus> status() async => LauncherStatus(
    await _channel.invokeMapMethod<String, dynamic>('status') ?? const {},
  );

  static Future<DateTime?> nextAlarm() async {
    final value = await _channel.invokeMethod<num>('nextAlarm');
    return value == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(value.toInt());
  }

  static Future<({int level, bool charging})?> battery() async {
    final data = await _channel.invokeMapMethod<String, dynamic>('battery');
    if (data == null) return null;
    return (
      level: (data['level'] as num? ?? 0).toInt(),
      charging: data['charging'] == true,
    );
  }

  /// [target]: "home", "lock" ou "both".
  static Future<void> setWallpaper(String path, String target) =>
      _channel.invokeMethod('setWallpaper', {'path': path, 'target': target});
}
