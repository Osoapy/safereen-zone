import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'local_store.dart';

/// Cópia local do Firestore (diário, notas, tarefas...). Ao sair da conta ela
/// é apagada, para não ficar no aparelho.
abstract final class AccountCache {
  static const _pendingKey = 'clearCache';

  /// Espera o servidor receber o que foi gravado sem internet. Falso = ainda
  /// há (ou pode haver) algo só neste aparelho.
  static Future<bool> flush() async {
    try {
      await FirebaseFirestore.instance.waitForPendingWrites().timeout(
        const Duration(seconds: 8),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Apaga a cópia. Chamar já sem conta. Se não der agora, [clearIfPending]
  /// tenta na próxima abertura do app.
  static Future<void> clear() async {
    if (kIsWeb) return;
    await LocalStore.set(_pendingKey, true);
    try {
      await FirebaseFirestore.instance.terminate();
      await _clear();
    } catch (error) {
      debugPrint('Cache será apagado na próxima abertura: $error');
    }
  }

  /// Antes de qualquer leitura do Firestore.
  static Future<void> clearIfPending() async {
    if (kIsWeb || LocalStore.get<bool>(_pendingKey) != true) return;
    try {
      await _clear();
    } catch (error) {
      debugPrint('Falha ao apagar o cache: $error');
    }
  }

  static Future<void> _clear() async {
    await FirebaseFirestore.instance.clearPersistence();
    await LocalStore.set(_pendingKey, null);
  }
}
