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
      autoCorrect = data['autoCorrect'] as bool? ?? true,
      suggestions = data['suggestions'] as bool? ?? true,
      numberHints = data['numberHints'] as bool? ?? true,
      symbolHints = data['symbolHints'] as bool? ?? true,
      keyPreview = data['keyPreview'] as bool? ?? true,
      cedillaKey = data['cedillaKey'] as bool? ?? false,
      clipboard = data['clipboard'] as bool? ?? true,
      autoPunctuation = data['autoPunctuation'] as bool? ?? true,
      giphyKey = data['giphyKey'] as String? ?? '',
      gifsReady = data['gifsReady'] as bool? ?? false;

  final String language;
  final bool vibrate;
  final String vibrateStrength;
  final bool sound;
  final bool autoCaps;
  final bool doubleSpacePeriod;
  final bool autoCorrect;
  final bool suggestions;
  final bool numberHints;
  final bool symbolHints;
  final bool keyPreview;
  final bool cedillaKey;
  final bool clipboard;
  final bool autoPunctuation;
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

  /// [spellChecker]: o corretor do sistema (sublinhado) é o do Safereen.
  static Future<({bool enabled, bool selected, bool spellChecker})>
  status() async {
    try {
      final data =
          await _channel.invokeMapMethod<String, dynamic>('status') ?? const {};
      return (
        enabled: data['enabled'] == true,
        selected: data['selected'] == true,
        spellChecker: data['spellChecker'] == true,
      );
    } on PlatformException {
      return (enabled: false, selected: false, spellChecker: false);
    } on MissingPluginException {
      return (enabled: false, selected: false, spellChecker: false);
    }
  }

  static Future<void> openSystemSettings() =>
      _channel.invokeMethod('openSystemSettings');

  /// Escolhe o corretor do Safereen; falso quando o Android não deixa e é
  /// preciso escolher na tela do sistema.
  static Future<bool> useSpellChecker() async =>
      await _channel.invokeMethod<bool>('useSpellChecker') ?? false;
  static Future<void> forgetWords() => _channel.invokeMethod('forgetWords');
  static Future<void> clearClipboard() =>
      _channel.invokeMethod('clearClipboard');
  static Future<void> openSpellChecker() =>
      _channel.invokeMethod('openSpellChecker');
  static Future<void> openGiphy() => _channel.invokeMethod('openGiphy');
  static Future<void> pick() => _channel.invokeMethod('pick');
  static Future<void> close() => _channel.invokeMethod('close');
}
