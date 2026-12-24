import 'package:cloud_firestore/cloud_firestore.dart';

import 'offline_write.dart';

/// Ordem escolhida pelo usuário. Quem ainda não tem posição (itens novos ou
/// antigos) fica depois, na ordem em que veio.
///
/// [override] são os ids na ordem que acabou de ser arrastada, enquanto ela
/// ainda está sendo gravada.
List<T> applyOrder<T>(
  Iterable<T> items, {
  required String Function(T item) id,
  required num? Function(T item) position,
  List<String>? override,
}) {
  final indexed = items.indexed.toList();
  num rank((int, T) entry) {
    if (override != null) {
      final index = override.indexOf(id(entry.$2));
      return index < 0 ? double.infinity : index;
    }
    return position(entry.$2) ?? double.infinity;
  }

  indexed.sort((a, b) {
    final byRank = rank(a).compareTo(rank(b));
    return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
  });
  return [for (final entry in indexed) entry.$2];
}

/// Grava a posição de cada documento conforme a ordem da lista.
Future<void> saveOrder(
  List<DocumentReference<Map<String, dynamic>>> references,
) async {
  if (references.isEmpty) return;
  final batch = references.first.firestore.batch();
  for (final (index, reference) in references.indexed) {
    batch.update(reference, {'position': index});
  }
  await batch.commit().orQueued();
}
