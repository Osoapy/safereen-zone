import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Pequenos estados que são só deste aparelho (tema, foco em andamento,
/// bloqueio do diário), num arquivo JSON. Funciona sem conta e sem internet.
abstract final class LocalStore {
  static final Map<String, Object?> _values = {};
  static File? _file;
  static Future<void> _writing = Future.value();

  /// Chaves apagadas ao sair da conta.
  static const _accountKeys = ['focus'];

  /// Lê o arquivo. Sem ele (testes, web), vale só a memória.
  static Future<void> load() async {
    if (kIsWeb) return;
    try {
      final dir = await getApplicationSupportDirectory();
      final file = File('${dir.path}/local_state.json');
      _file = file;
      if (!await file.exists()) return;
      final data = jsonDecode(await file.readAsString());
      if (data is Map<String, dynamic>) {
        _values
          ..clear()
          ..addAll(data);
      }
    } catch (error) {
      debugPrint('Estado local indisponível: $error');
    }
  }

  static T? get<T>(String key) {
    final value = _values[key];
    return value is T ? value : null;
  }

  static Future<void> set(String key, Object? value) {
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
    return _save();
  }

  static Future<void> clearAccount() {
    _accountKeys.forEach(_values.remove);
    return _save();
  }

  @visibleForTesting
  static void reset() => _values.clear();

  /// Uma gravação por vez; o arquivo novo só substitui o antigo já completo.
  static Future<void> _save() => _writing = _writing.then((_) async {
    final file = _file;
    if (file == null) return;
    try {
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(jsonEncode(_values), flush: true);
      await temp.rename(file.path);
    } catch (error) {
      debugPrint('Falha ao gravar o estado local: $error');
    }
  });
}
