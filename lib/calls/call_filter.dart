import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../services/offline_write.dart';

/// O que o filtro bloqueia. Os nomes são os mesmos do `CallStore.kt`.
@immutable
class CallConfig {
  const CallConfig(this._data);

  final Map<String, dynamic> _data;

  static const _defaults = {
    'enabled': false,
    'unknown': false,
    'hidden': true,
    'unverified': true,
    'international': false,
    'allowRepeat': true,
    'silence': false,
  };

  bool flag(String name) => _data[name] as bool? ?? _defaults[name]!;

  List<String> list(String name) =>
      (_data[name] as List?)?.whereType<String>().toList() ??
      (name == 'prefixes' ? const ['0303'] : const []);

  CallConfig having(String name, Object value) =>
      CallConfig({..._data, name: value});

  /// Põe o número em [target] ("blocked" ou "allowed") e tira da outra lista.
  CallConfig moving(String number, String target) {
    final other = target == 'blocked' ? 'allowed' : 'blocked';
    return having(target, [
      number,
      ...list(target).where((item) => item != number),
    ]).having(other, [...list(other).where((item) => item != number)]);
  }

  Map<String, dynamic> toMap() => {
    for (final name in _defaults.keys) name: flag(name),
    for (final name in const ['prefixes', 'blocked', 'allowed'])
      name: list(name),
  };
}

typedef ScreenedCall = ({String number, DateTime at, String? reason});

typedef CallFilterState = ({
  /// O celular tem telefone e Android 10 ou mais novo.
  bool available,

  /// O Android deixou o app filtrar.
  bool granted,

  /// Já foi configurado neste aparelho.
  bool configured,
  CallConfig config,
  List<ScreenedCall> history,
});

abstract final class CallFilter {
  static const _channel = MethodChannel('safereen/calls');
  static const _field = 'callFilter';

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  static Future<CallFilterState> state() async {
    final data = (await _channel.invokeMapMethod<String, dynamic>('state'))!;
    final config = data['config'] as String?;
    return (
      available: data['available'] as bool,
      granted: data['granted'] as bool,
      configured: config != null,
      config: CallConfig(
        config == null
            ? const {}
            : (jsonDecode(config) as Map).cast<String, dynamic>(),
      ),
      history: [
        for (final item in jsonDecode(data['history'] as String) as List)
          (
            number: (item as Map)['number'] as String,
            at: DateTime.fromMillisecondsSinceEpoch(item['at'] as int),
            reason: item['reason'] as String?,
          ),
      ],
    );
  }

  static Future<void> requestRole() => _channel.invokeMethod('requestRole');

  /// Vale na hora neste aparelho; na conta, para voltar em outro celular.
  static Future<void> save(
    DocumentReference<Map<String, dynamic>> account,
    CallConfig config,
  ) async {
    final data = config.toMap();
    await _channel.invokeMethod('setConfig', {'config': jsonEncode(data)});
    await account.set({_field: data}, SetOptions(merge: true)).orQueued();
  }

  /// Entrou na conta num aparelho sem filtro: usa o que está na conta.
  static Future<void> restore(
    DocumentReference<Map<String, dynamic>> account,
  ) async {
    if (!isSupported || (await state()).configured) return;
    final saved = (await account.get()).data()?[_field] as Map?;
    if (saved == null) return;
    await _channel.invokeMethod('setConfig', {
      'config': jsonEncode(CallConfig(saved.cast<String, dynamic>()).toMap()),
    });
  }

  static Future<void> clearHistory() => _channel.invokeMethod('clearHistory');

  /// Saiu da conta: os números não ficam no aparelho.
  static Future<void> clear() async {
    if (isSupported) await _channel.invokeMethod('clear');
  }
}
