import 'package:cloud_firestore/cloud_firestore.dart';

import 'account_data.dart';
import 'offline_write.dart';

typedef _Doc = ({
  DocumentReference<Map<String, dynamic>> ref,
  Map<String, dynamic> data,
});

/// Documentos (com as subcoleções) guardados na memória para poder desfazer a
/// exclusão.
class DeletedTree {
  DeletedTree._(this._docs);

  final List<_Doc> _docs;

  static Future<DeletedTree> capture(
    Iterable<DocumentSnapshot<Map<String, dynamic>>> documents,
  ) async {
    final docs = <_Doc>[];
    Future<void> add(DocumentSnapshot<Map<String, dynamic>> doc) async {
      final data = doc.data();
      if (data == null) return;
      final ref = doc.reference.firestore.doc(doc.reference.path);
      docs.add((ref: ref, data: {...data}));
      final children = AccountData.children[doc.reference.parent.id];
      for (final child in children ?? const <String>[]) {
        final page = await doc.reference.collection(child).get();
        for (final item in page.docs) {
          await add(item);
        }
      }
    }

    for (final document in documents) {
      await add(document);
    }
    return DeletedTree._(docs);
  }

  Future<void> delete() => _commit((batch, doc) => batch.delete(doc.ref));

  Future<void> restore() =>
      _commit((batch, doc) => batch.set(doc.ref, doc.data));

  /// Lotes pequenos: uma nota com fotos passa fácil do limite de 10 MiB.
  Future<void> _commit(void Function(WriteBatch batch, _Doc doc) write) async {
    if (_docs.isEmpty) return;
    var batch = _docs.first.ref.firestore.batch();
    var count = 0;
    for (final doc in _docs) {
      final heavy = doc.ref.parent.id == 'media';
      if (count >= 400 || (heavy && count > 0)) {
        await batch.commit().orQueued();
        batch = doc.ref.firestore.batch();
        count = 0;
      }
      write(batch, doc);
      count += heavy ? 400 : 1;
    }
    await batch.commit().orQueued();
  }
}
