import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../services/local_store.dart';

/// Endereço de um Bismuto. [path] só existe quando veio num link de convite.
typedef BismutoAddress = ({String home, String path});

/// O Bismuto (rede social da Brasilianite) aberto pelo site do servidor de
/// quem hospeda. A conta, as conversas e as chaves são dele, não do Safereen.
abstract final class Bismuto {
  static const _channel = MethodChannel('safereen/bismuto');
  static const _key = 'bismutoHome';

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Fica só neste aparelho: o endereço do túnel de teste muda sempre.
  static String? get home => LocalStore.get<String>(_key);

  static Future<void> save(String home) => LocalStore.set(_key, home);

  /// Aceita o endereço com ou sem https, e também o link de convite. Fora do
  /// próprio aparelho, sempre https.
  static BismutoAddress? parse(String text) {
    var value = text.trim();
    if (value.isEmpty || value.contains(RegExp(r'\s'))) return null;
    if (!value.contains('://')) {
      final local = RegExp(
        r'^(localhost|127\.0\.0\.1)([:/]|$)',
        caseSensitive: false,
      ).hasMatch(value);
      value = '${local ? 'http' : 'https'}://$value';
    }
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    if (!const {'http', 'https'}.contains(uri.scheme)) return null;
    final local = const {'localhost', '127.0.0.1'}.contains(uri.host);
    if (!local && !uri.host.contains('.')) return null;
    final home = Uri(
      scheme: local ? uri.scheme : 'https',
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
    );
    return (
      home: '$home',
      path: RegExp(r'^/convite/[\w-]+$').hasMatch(uri.path) ? uri.path : '',
    );
  }

  /// Só um Bismuto responde às configurações públicas com o login dele.
  static bool isConfig(String body) {
    try {
      final data = jsonDecode(body);
      return data is Map && data.containsKey('firebase');
    } on FormatException {
      return false;
    }
  }

  /// Confere se há um Bismuto ligado nesse endereço.
  static Future<bool> answers(String home) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      return await () async {
        final request = await client.getUrl(Uri.parse('$home/api/config'));
        final response = await request.close();
        if (response.statusCode != 200) return false;
        return isConfig(await response.transform(utf8.decoder).join());
      }().timeout(const Duration(seconds: 15));
    } catch (error) {
      debugPrint('Bismuto sem resposta: $error');
      return false;
    } finally {
      client.close(force: true);
    }
  }

  /// Abre o Bismuto, ou volta ao que já está aberto.
  static Future<void> open(String home, {String path = ''}) =>
      _channel.invokeMethod<void>('open', {'home': home, 'path': path});

  /// [onChange] é chamado quando a tela de erro pede para trocar o endereço.
  static void listen(VoidCallback onChange) {
    if (!isSupported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changeAddress') onChange();
    });
  }

  static void stop() {
    if (isSupported) _channel.setMethodCallHandler(null);
  }
}
