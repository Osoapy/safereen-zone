import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Preferências do Teclado Safereen (guardadas no Android).
class KeyboardPrefs {
  KeyboardPrefs(Map<String, dynamic> data)
    : language = data['language'] as String? ?? 'pt',
      vibrate = data['vibrate'] as bool? ?? true,
      vibrateStrength = data['vibrateStrength'] as String? ?? 'light',
      sound = data['sound'] as bool? ?? true,
      autoCaps = data['autoCaps'] as bool? ?? true,
      doubleSpacePeriod = data['doubleSpacePeriod'] as bool? ?? true,
      numberHints = data['numberHints'] as bool? ?? true,
      symbolHints = data['symbolHints'] as bool? ?? true,
      keyPreview = data['keyPreview'] as bool? ?? true,
      cedillaKey = data['cedillaKey'] as bool? ?? false,
      giphyKey = data['giphyKey'] as String? ?? '',
      gifsReady = data['gifsReady'] as bool? ?? false;

  final String language;
  final bool vibrate;
  final String vibrateStrength;
  final bool sound;
  final bool autoCaps;
  final bool doubleSpacePeriod;
  final bool numberHints;
  final bool symbolHints;
  final bool keyPreview;
  final bool cedillaKey;
  final String giphyKey;

  /// Há uma chave do GIPHY (digitada aqui ou incluída no build).
  final bool gifsReady;
}

abstract final class KeyboardBridge {
  static const _channel = MethodChannel('safereen/keyboard');

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  static Future<KeyboardPrefs> prefs() async => KeyboardPrefs(
    await _channel.invokeMapMethod<String, dynamic>('getPrefs') ?? const {},
  );

  static Future<KeyboardPrefs> set(String key, Object value) async =>
      KeyboardPrefs(
        await _channel.invokeMapMethod<String, dynamic>('setPrefs', {
              key: value,
            }) ??
            const {},
      );

  static Future<({bool enabled, bool selected})> status() async {
    try {
      final data =
          await _channel.invokeMapMethod<String, dynamic>('status') ?? const {};
      return (
        enabled: data['enabled'] == true,
        selected: data['selected'] == true,
      );
    } on PlatformException {
      return (enabled: false, selected: false);
    } on MissingPluginException {
      return (enabled: false, selected: false);
    }
  }

  static Future<void> openSystemSettings() =>
      _channel.invokeMethod('openSystemSettings');
  static Future<void> openSpellChecker() =>
      _channel.invokeMethod('openSpellChecker');
  static Future<void> openGiphy() => _channel.invokeMethod('openGiphy');
  static Future<void> pick() => _channel.invokeMethod('pick');
  static Future<void> close() => _channel.invokeMethod('close');
}
