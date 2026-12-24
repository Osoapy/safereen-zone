import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'local_store.dart';

/// Bloqueio por digital, rosto ou senha do aparelho (só Android).
abstract final class DeviceLock {
  static const _channel = MethodChannel('safereen/system');
  static const _journalKey = 'journalLock';

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// O diário pede desbloqueio neste aparelho?
  static bool get journalLocked =>
      isSupported && LocalStore.get<bool>(_journalKey) == true;

  static Future<void> setJournalLocked(bool value) =>
      LocalStore.set(_journalKey, value);

  /// O aparelho tem algum bloqueio de tela configurado?
  static Future<bool> isAvailable() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('canAuthenticate') ?? false;
  }

  /// A miniatura nos apps recentes não pode mostrar o conteúdo bloqueado.
  static Future<void> hideFromRecents(bool hide) async {
    if (isSupported) {
      await _channel.invokeMethod('hideFromRecents', {'hide': hide});
    }
  }

  static Future<bool> authenticate(String reason) async {
    try {
      return await _channel.invokeMethod<bool>('authenticate', {
            'reason': reason,
          }) ??
          false;
    } on PlatformException {
      return false;
    }
  }
}
