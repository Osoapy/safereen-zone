import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../services/offline_write.dart';
import '../services/task_reminders.dart';
import 'note.dart';

/// Quem está usando o app.
class NoteUser {
  const NoteUser({
    required this.email,
    required this.name,
    this.verified = true,
  });

  final String email;
  final String name;

  /// Só quem confirmou o e-mail recebe convites: sem isso, alguém poderia
  /// criar uma conta com o e-mail de outra pessoa e ler as notas dela.
  final bool verified;

  static NoteUser? get current {
    if (Firebase.apps.isEmpty) return null;
    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email?.toLowerCase();
    if (user == null || email == null) return null;
    final name = user.displayName?.trim() ?? '';
    return NoteUser(
      email: email,
      name: name.isEmpty ? email : name,
      verified: user.emailVerified,
    );
  }
}

typedef NotePerson = ({String uid, String name, String email});

/// Quem participa de uma nota e quem ainda não respondeu.
typedef NoteShare = ({
  String owner,
  List<NotePerson> people,
  List<String> invites,
});

typedef NoteInvite = ({String id, String title, String from});

/// Notas com colaboradores, em sharedNotes/{nota}.
///
/// O conteúdo compartilhado mora lá. Cada pessoa tem também uma cópia em
/// users/{uid}/notes, com o que é só dela (cor, marcadores, fixar, arquivar,
/// lembrete e ordem), que continua valendo sem internet, na busca e nos
/// widgets. [mirror] mantém a cópia em dia.
class SharedNotes {
  SharedNotes(this._account, [this._user]);

  final DocumentReference<Map<String, dynamic>> _account;
  final NoteUser? _user;

  static const maxPeople = 20;

  static const _contentKeys = {
    'title',
    'text',
    'styles',
    'isList',
    'items',
    'images',
    'drawings',
    'thumb',
    'hasAudio',
  };

  String get uid => _account.id;
  NoteUser? get me => _user ?? NoteUser.current;

  late final _shared = _account.firestore.collection('sharedNotes');
  late final _notes = _account.collection('notes');

  DocumentReference<Map<String, dynamic>> doc(String id) => _shared.doc(id);

  /// Só o que é de todos.
  static Map<String, dynamic> contentOf(Map<String, dynamic> data) => {
    for (final MapEntry(:key, :value) in data.entries)
      if (_contentKeys.contains(key)) key: value,
  };

  NoteUser get _requireMe {
    final user = me;
    if (user == null) throw const NoteShareError('Entre na sua conta.');
    return user;
  }

  static String _nameOf(Object? card) {
    final name = card is Map ? '${card['name'] ?? ''}'.trim() : '';
    return name.isEmpty ? 'Sem nome' : name;
  }

  Map<String, dynamic> get _myCard => {
    'name': _requireMe.name,
    'email': _requireMe.email,
  };

  // ---------- Ler ----------

  Stream<NoteShare?> watchShare(String id) => doc(id).snapshots().map((doc) {
    final data = doc.data();
    if (data == null) return null;
    final people = data['people'] as Map? ?? const {};
    return (
      owner: data['owner'] as String,
      people: [
        for (final uid in (data['uids'] as List).cast<String>())
          (
            uid: uid,
            name: _nameOf(people[uid]),
            email: '${(people[uid] as Map?)?['email'] ?? ''}',
          ),
      ],
      invites: (data['invites'] as List? ?? const []).cast<String>(),
    );
  });

  /// Conteúdo confirmado pelo servidor; null = a nota não existe mais.
  /// Erro de permissão = a pessoa saiu ou foi tirada.
  Stream<Map<String, dynamic>?> watchContent(String id) => doc(id)
      .snapshots(includeMetadataChanges: true)
      .where(
        (doc) =>
            !doc.metadata.hasPendingWrites &&
            (doc.exists || !doc.metadata.isFromCache),
      )
      .map((doc) => doc.data());

  Future<Map<String, dynamic>?> readContent(String id) async {
    final snapshot = await doc(id).get();
    return snapshot.metadata.hasPendingWrites ? null : snapshot.data();
  }

  Stream<List<NoteInvite>> watchInvites() {
    final user = me;
    if (user == null || !user.verified) return Stream.value(const []);
    return _shared
        .where('invites', arrayContains: user.email)
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              (
                id: doc.id,
                title: '${doc.data()['title'] ?? ''}'.trim(),
                from:
                    '${((doc.data()['people'] as Map?)?[doc.data()['owner']] as Map?)?['name'] ?? 'Alguém'}',
              ),
          ],
        );
  }

  // ---------- Convidar ----------

  /// Convida [email]; na primeira vez, a nota passa a ser compartilhada.
  Future<void> invite(
    String id,
    String email, {
    required bool shared,
    NoteShare? share,
  }) async {
    final address = email.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(address)) {
      throw const NoteShareError('Informe um e-mail válido.');
    }
    if (address == _requireMe.email) {
      throw const NoteShareError('Este é o seu próprio e-mail.');
    }
    if (share != null) {
      if (share.people.any((person) => person.email == address)) {
        throw const NoteShareError('Esta pessoa já participa da nota.');
      }
      if (share.people.length + share.invites.length >= maxPeople) {
        throw const NoteShareError('Uma nota aceita até $maxPeople pessoas.');
      }
    }
    if (!shared) await _start(id);
    await doc(id).update({
      'invites': FieldValue.arrayUnion([address]),
    });
  }

  /// Leva a nota para sharedNotes. Precisa de internet: a transação falha sem
  /// ela, em vez de deixar metade para depois. Se parar no meio, a nota
  /// continua só na conta e dá para tentar de novo.
  Future<void> _start(String id) async {
    final own = _notes.doc(id);
    final target = doc(id);
    final firestore = _account.firestore;
    await firestore.runTransaction((transaction) async {
      final data = (await transaction.get(own)).data();
      if (data == null) throw const NoteShareError('A nota não existe mais.');
      transaction.set(target, {
        ...contentOf(data),
        'owner': uid,
        'uids': [uid],
        'people': {uid: _myCard},
        'invites': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
    final media = (await own.collection('media').get()).docs;
    for (final item in media) {
      await target.collection('media').doc(item.id).set(item.data());
    }
    await own.update({'shared': true, 'sharedOwner': uid});
    for (final item in media) {
      await item.reference.delete().orQueued();
    }
  }

  Future<void> cancelInvite(String id, String email) => doc(id).update({
    'invites': FieldValue.arrayRemove([email]),
  }).orQueued();

  Future<void> removePerson(String id, String person) => doc(id).update({
    'uids': FieldValue.arrayRemove([person]),
    'people.$person': FieldValue.delete(),
  }).orQueued();

  // ---------- Responder ----------

  Future<void> accept(String id) async {
    final user = _requireMe;
    final source = doc(id);
    final own = _notes.doc(id);
    await _account.firestore.runTransaction((transaction) async {
      final data = (await transaction.get(source)).data();
      if (data == null) throw const NoteShareError('O convite foi cancelado.');
      Note.fromData(id, data); // Malformada não pode entrar na lista.
      transaction
        ..update(source, {
          'uids': FieldValue.arrayUnion([uid]),
          'invites': FieldValue.arrayRemove([user.email]),
          'people.$uid': _myCard,
        })
        ..set(own, {
          ...contentOf(data),
          'shared': true,
          'sharedOwner': data['owner'],
          'color': '',
          'background': '',
          'labels': <String>[],
          'pinned': false,
          'archived': false,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
    });
  }

  Future<void> decline(String id) => doc(id).update({
    'invites': FieldValue.arrayRemove([_requireMe.email]),
  }).orQueued();

  // ---------- Sair ----------

  /// O dono volta a ter a nota só para ele; some para os outros.
  Future<void> stop(String id) async {
    final own = _notes.doc(id);
    final source = doc(id);
    const server = GetOptions(source: Source.server);
    // Do servidor: apagar sem ter copiado tudo perderia as imagens.
    final content = (await source.get(server)).data();
    final media = (await source.collection('media').get(server)).docs;
    for (final item in media) {
      await own.collection('media').doc(item.id).set(item.data());
    }
    await own.update({
      ...contentOf(content ?? const {}),
      'shared': FieldValue.delete(),
      'sharedOwner': FieldValue.delete(),
    });
    await _destroy(source);
  }

  /// Tira [id] do lado compartilhado: apaga para todos se for do dono, ou só
  /// sai da nota.
  Future<void> forget(String id, {required bool isOwner}) async {
    try {
      if (isOwner) {
        await _destroy(doc(id));
      } else {
        await removePerson(id, uid);
      }
    } on FirebaseException catch (error) {
      // Já foi apagada, ou a pessoa já tinha sido tirada.
      if (!const {'permission-denied', 'not-found'}.contains(error.code)) {
        rethrow;
      }
    }
  }

  static Future<void> _destroy(
    DocumentReference<Map<String, dynamic>> note,
  ) async {
    // A mídia primeiro: sem a nota, as regras não deixam mais mexer nela.
    for (final item in (await note.collection('media').get()).docs) {
      await item.reference.delete().orQueued();
    }
    await note.delete().orQueued();
  }

  /// A conta vai ser excluída.
  Future<void> forgetAll() async {
    try {
      final all = await _shared
          .where('uids', arrayContains: uid)
          .get(const GetOptions(source: Source.server));
      for (final doc in all.docs) {
        await forget(doc.id, isOwner: doc.data()['owner'] == uid);
      }
    } on FirebaseException catch (error) {
      // Regras antigas no Firebase: não há nota compartilhada para apagar.
      if (error.code != 'permission-denied') rethrow;
    }
  }

  // ---------- Cópia de cada pessoa ----------

  /// Traz para a conta o que os outros mudaram, enquanto o app está aberto.
  StreamSubscription<void> mirror() => _shared
      .where('uids', arrayContains: uid)
      .snapshots(includeMetadataChanges: true)
      .asyncMap((snapshot) async {
        try {
          await _apply(snapshot);
        } catch (error) {
          debugPrint('Falha ao atualizar as notas compartilhadas: $error');
        }
      })
      .listen(
        (_) {},
        onError: (Object error) =>
            debugPrint('Notas compartilhadas indisponíveis: $error'),
      );

  Future<void> _apply(QuerySnapshot<Map<String, dynamic>> snapshot) async {
    for (final doc in snapshot.docs) {
      // O que saiu deste aparelho já foi gravado nos dois lugares.
      if (doc.metadata.hasPendingWrites) continue;
      final data = doc.data();
      final known = _seen[doc.id];
      final updatedAt = data['updatedAt'];
      if (known != null && known == updatedAt) continue;
      try {
        Note.fromData(doc.id, data);
      } catch (error) {
        debugPrint('Nota compartilhada inválida: $error');
        continue;
      }
      final own = (await _notes.doc(doc.id).get()).data();
      if (own == null || own['shared'] != true) continue;
      final content = contentOf(data);
      final changes = {
        for (final key in _contentKeys)
          if (jsonEncode(content[key]) != jsonEncode(own[key]))
            key: content[key] ?? FieldValue.delete(),
      };
      if (changes.isNotEmpty) {
        await _notes.doc(doc.id).update({
          ...changes,
          'updatedAt': ?updatedAt,
        }).orQueued();
      }
      _seen[doc.id] = updatedAt;
    }
    if (snapshot.metadata.isFromCache) return;
    final present = {for (final doc in snapshot.docs) doc.id};
    if (setEquals(present, _present)) return;
    final copies = await _notes.where('shared', isEqualTo: true).get();
    for (final copy in copies.docs) {
      if (present.contains(copy.id) || await _stillIn(copy.id)) continue;
      await _drop(copy);
    }
    _present = present;
  }

  /// Última versão já copiada de cada nota.
  final _seen = <String, Object?>{};
  Set<String>? _present;

  Future<bool> _stillIn(String id) async {
    try {
      final data = (await doc(
        id,
      ).get(const GetOptions(source: Source.server))).data();
      return data != null && (data['uids'] as List).contains(uid);
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') return false;
      rethrow;
    }
  }

  Future<void> _drop(DocumentSnapshot<Map<String, dynamic>> copy) async {
    final data = copy.data()!;
    if (data['sharedOwner'] == uid) {
      // A nota é desta conta: nunca some, só deixa de ser compartilhada.
      await copy.reference.update({
        'shared': FieldValue.delete(),
        'sharedOwner': FieldValue.delete(),
      }).orQueued();
      return;
    }
    if (data['reminderId'] case final int reminder) {
      await TaskReminders.cancel(reminder);
    }
    await copy.reference.delete().orQueued();
  }
}

/// Problema que a pessoa pode resolver; o texto vai para a tela.
class NoteShareError implements Exception {
  const NoteShareError(this.message);
  final String message;

  static String describe(Object error) => switch (error) {
    NoteShareError(:final message) => message,
    FirebaseException(code: 'permission-denied') =>
      'O Firebase recusou. Publique as regras novas do Firestore '
          '(arquivo firestore.rules).',
    FirebaseException(code: 'unavailable') => 'Precisa de internet para isso.',
    _ => 'Não foi possível concluir: $error',
  };

  @override
  String toString() => message;
}
