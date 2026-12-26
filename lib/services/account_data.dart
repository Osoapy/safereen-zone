import 'package:cloud_firestore/cloud_firestore.dart';

import '../notes/shared_notes.dart';

/// Apaga do Firestore tudo o que pertence a uma conta.
abstract final class AccountData {
  /// Coleções de users/{uid}. Toda coleção nova precisa entrar aqui (o teste
  /// account_and_sync_test.dart confere isso no código).
  static const collections = [
    'alarms',
    'automations',
    'counters',
    'decks',
    'expenses', // app Gastos, removido: limpa os dados antigos
    'focus',
    'journalEntries',
    'moods',
    'notes',
    'settings',
    'tasks',
    'timers',
  ];

  /// 'campaigns' e 'entries' são do antigo módulo de RPG.
  ///
  /// Subcoleções: o Firestore não as apaga junto com o documento pai.
  static const children = <String, List<String>>{
    'counters': ['days'],
    'decks': ['cards', 'resting'],
    'notes': ['media'],
    'campaigns': ['categories', 'entries'],
    'entries': ['media'],
  };

  /// Espera o servidor confirmar cada etapa: só depois disso a conta pode ser
  /// excluída, porque sem login não há mais permissão para apagar.
  static Future<void> delete(
    String uid, {
    required bool includeRpg,
    FirebaseFirestore? firestore,
  }) async {
    final db = firestore ?? FirebaseFirestore.instance;
    final user = db.collection('users').doc(uid);
    if (includeRpg) {
      await _deleteCollection(
        db.collection('rpg').doc(uid).collection('campaigns'),
      );
    }
    await SharedNotes(user).forgetAll();
    for (final name in collections) {
      await _deleteCollection(user.collection(name));
    }
    await user.delete();
  }

  static Future<void> _deleteCollection(
    CollectionReference<Map<String, dynamic>> collection,
  ) async {
    const server = GetOptions(source: Source.server);
    while (true) {
      final page = await collection.limit(100).get(server);
      if (page.docs.isEmpty) return;
      for (final child in children[collection.id] ?? const <String>[]) {
        for (final document in page.docs) {
          await _deleteCollection(document.reference.collection(child));
        }
      }
      final batch = collection.firestore.batch();
      for (final document in page.docs) {
        batch.delete(document.reference);
      }
      await batch.commit();
    }
  }
}
