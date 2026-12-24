import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../services/deleted_tree.dart';
import '../services/media_codec.dart';
import '../services/offline_write.dart';
import '../services/task_reminders.dart';
import 'note.dart';
import 'shared_notes.dart';

/// Imagem ou desenho de uma nota.
class NoteMedia {
  const NoteMedia({
    required this.id,
    required this.bytes,
    required this.isDrawing,
    this.strokes,
  });

  final String id;
  final Uint8List bytes;
  final bool isDrawing;

  /// Traços do desenho (JSON), para continuar desenhando.
  final String? strokes;
}

/// Notas em users/{uid}/notes/{nota}; imagens, desenhos e áudio inteiros ficam
/// em notes/{nota}/media, e a lista só baixa uma miniatura.
class NoteRepository {
  NoteRepository([DocumentReference<Map<String, dynamic>>? account, this._me])
    : _account =
          account ??
          FirebaseFirestore.instance
              .collection('users')
              .doc(FirebaseAuth.instance.currentUser!.uid);

  static const trashDays = 7;

  final DocumentReference<Map<String, dynamic>> _account;
  final NoteUser? _me;

  late final shared = SharedNotes(_account, _me);

  /// Notas com colaboradores: conteúdo e mídia vão para o lugar comum.
  final _sharedIds = <String>{};

  bool isShared(String id) => _sharedIds.contains(id);

  /// Uma nota lida por fora deste repositório.
  Note remember(Note note) {
    note.shared ? _sharedIds.add(note.id) : _sharedIds.remove(note.id);
    return note;
  }

  late final _notes = _account.collection('notes');
  late final _settings = _account.collection('settings').doc('notes');

  CollectionReference<Map<String, dynamic>> _media(String id) =>
      (isShared(id) ? shared.doc(id) : _notes.doc(id)).collection('media');

  String newId() => _notes.doc().id;

  Stream<List<Note>> watch() => _notes.snapshots().map(
    (snapshot) => [
      for (final doc in snapshot.docs) remember(Note.fromDoc(doc)),
    ],
  );

  Future<Note?> read(String id) async {
    final doc = await _notes.doc(id).get();
    return doc.exists ? remember(Note.fromDoc(doc)) : null;
  }

  // ---------- Conteúdo ----------

  /// [touch]: conta como edição (muda a data e a ordem da lista).
  Future<void> save(
    String id,
    Map<String, dynamic> data, {
    bool create = false,
    bool touch = true,
  }) async {
    final own = {
      ...data,
      if (touch || create) 'updatedAt': FieldValue.serverTimestamp(),
      if (create) 'createdAt': FieldValue.serverTimestamp(),
    };
    final content = SharedNotes.contentOf(data);
    if (!isShared(id) || content.isEmpty) {
      return _notes.doc(id).set(own, SetOptions(merge: true)).orQueued();
    }
    // Os dois lugares juntos: ou valem ambos, ou nenhum.
    final batch = _notes.firestore.batch()
      ..update(shared.doc(id), {
        ...content,
        'updatedAt': FieldValue.serverTimestamp(),
      })
      ..set(_notes.doc(id), own, SetOptions(merge: true));
    await batch.commit().orQueued();
  }

  // ---------- Colaboradores ----------

  Future<void> invite(String id, String email, {NoteShare? share}) async {
    try {
      await shared.invite(id, email, shared: isShared(id), share: share);
    } finally {
      // Pode ter passado a ser compartilhada mesmo que o convite falhe.
      await read(id);
    }
  }

  Future<void> stopSharing(String id) async {
    await shared.stop(id);
    _sharedIds.remove(id);
  }

  Future<void> leave(Note note) => deleteForever([note]);

  // ---------- Ordem ----------

  /// Guarda o lugar de [moved] dentro de [order], a lista já na ordem nova.
  /// Quase sempre muda só ela: fica no meio das vizinhas.
  ///
  /// [renumber]: dá um lugar novo para todas.
  Future<void> place(
    List<Note> order,
    String moved, {
    bool renumber = false,
  }) async {
    final index = order.indexWhere((note) => note.id == moved);
    if (index < 0) return;
    final before = index == 0 ? null : order[index - 1].position;
    final after = index == order.length - 1 ? null : order[index + 1].position;
    final others = order.where((note) => note.id != moved);
    final double? middle =
        renumber || others.any((note) => note.position == null)
        ? null
        : switch ((before, after)) {
            (final a?, final b?) when b - a > 1e-6 => (a + b) / 2,
            (null, final b?) => b - 1,
            (final a?, null) => a + 1,
            _ => null,
          };
    if (middle != null) {
      await _notes.doc(moved).update({'position': middle}).orQueued();
      return;
    }
    final places = {for (final (i, note) in order.indexed) note.id: i};
    await _each(order, (note) => {'position': places[note.id]!.toDouble()});
  }

  Future<void> _each(
    Iterable<Note> notes,
    Map<String, dynamic> Function(Note note) change,
  ) async {
    final list = notes.toList();
    for (var start = 0; start < list.length; start += 400) {
      final batch = _notes.firestore.batch();
      for (final note in list.skip(start).take(400)) {
        batch.update(_notes.doc(note.id), change(note));
      }
      await batch.commit().orQueued();
    }
  }

  Future<void> setPinned(Iterable<Note> notes, bool pinned) => _each(
    notes,
    // Fixar tira do arquivo, como no Keep.
    (_) => {'pinned': pinned, if (pinned) 'archived': false},
  );

  Future<void> setArchived(Iterable<Note> notes, bool archived) => _each(
    notes,
    (_) => {'archived': archived, if (archived) 'pinned': false},
  );

  Future<void> setColor(Iterable<Note> notes, String color) =>
      _each(notes, (_) => {'color': color});

  Future<void> toggleLabel(Iterable<Note> notes, String label, bool on) =>
      _each(
        notes,
        (_) => {
          'labels': on
              ? FieldValue.arrayUnion([label])
              : FieldValue.arrayRemove([label]),
        },
      );

  /// Desfaz [setArchived], [trash] e afins: volta aos valores de antes.
  Future<void> putBack(Iterable<Note> notes) async {
    await _each(
      notes,
      (note) => {
        'pinned': note.pinned,
        'archived': note.archived,
        'trashedAt': note.trashedAt == null
            ? FieldValue.delete()
            : Timestamp.fromDate(note.trashedAt!),
      },
    );
    await _syncReminders(notes.where((note) => !note.trashed));
  }

  Future<String> copy(Note note) async {
    final source = _notes.doc(note.id);
    final data = {...?(await source.get()).data()}
      ..remove('reminderId')
      ..remove('reminderAt')
      ..remove('reminderDays')
      ..remove('trashedAt')
      ..remove('shared')
      ..remove('sharedOwner')
      ..remove('position')
      ..addAll({
        'pinned': false,
        'archived': false,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    final target = _notes.doc();
    await target.set(data).orQueued();
    for (final item in (await _media(note.id).get()).docs) {
      await target.collection('media').doc(item.id).set(item.data()).orQueued();
    }
    return target.id;
  }

  // ---------- Lixeira ----------

  Future<void> trash(Iterable<Note> notes) async {
    for (final note in notes) {
      if (note.reminderId != null) await TaskReminders.cancel(note.reminderId!);
    }
    await _each(notes, (_) => {'trashedAt': Timestamp.now(), 'pinned': false});
  }

  Future<void> restore(Iterable<Note> notes) async {
    await _each(notes, (_) => {'trashedAt': FieldValue.delete()});
    await _syncReminders(notes);
  }

  Future<void> deleteForever(Iterable<Note> notes) async {
    for (final note in notes) {
      // Do dono, apaga para todos; dos outros, só sai da nota.
      if (note.shared) {
        await shared.forget(note.id, isOwner: note.sharedOwner == shared.uid);
        if (note.reminderId case final reminder?) {
          await TaskReminders.cancel(reminder);
        }
      }
      final doc = await _notes.doc(note.id).get();
      if (!doc.exists) continue;
      await (await DeletedTree.capture([doc])).delete();
    }
  }

  /// Apaga o que está há mais de [trashDays] dias na lixeira.
  Future<void> purgeTrash(DateTime now) async {
    final old = await _notes
        .where(
          'trashedAt',
          isLessThan: Timestamp.fromDate(
            now.subtract(const Duration(days: trashDays)),
          ),
        )
        .get();
    // Do cache as subcoleções podem vir incompletas: espera ter internet.
    if (old.metadata.isFromCache) return;
    await deleteForever(old.docs.map(Note.fromDoc));
  }

  // ---------- Marcadores ----------

  Stream<List<String>> watchLabels() => _settings.snapshots().map(
    (doc) =>
        (doc.data()?['labels'] as List<dynamic>? ?? const [])
            .cast<String>()
            .toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())),
  );

  Future<void> addLabel(String label) => _settings.set({
    'labels': FieldValue.arrayUnion([label]),
  }, SetOptions(merge: true)).orQueued();

  /// [to] nulo apaga o marcador; as notas ficam.
  Future<void> changeLabel(String from, String? to) async {
    final used = await _notes.where('labels', arrayContains: from).get();
    await _each(
      used.docs.map(Note.fromDoc),
      (note) => {
        'labels': {
          for (final label in note.labels)
            if (label != from) label else ?to,
        }.toList(),
      },
    );
    final labels =
        ((await _settings.get()).data()?['labels'] as List<dynamic>? ??
                const [])
            .cast<String>();
    await _settings.set({
      'labels': {
        for (final label in labels)
          if (label != from) label else ?to,
      }.toList(),
    }, SetOptions(merge: true)).orQueued();
  }

  // ---------- Lembretes ----------

  /// Agenda (ou tira, com null) o lembrete. Falso = faltou permissão.
  Future<bool> setReminder(Note note, TaskReminder? reminder) async {
    if (reminder == null) {
      if (note.reminderId != null) await TaskReminders.cancel(note.reminderId!);
      await _notes.doc(note.id).update({
        'reminderId': FieldValue.delete(),
        'reminderAt': FieldValue.delete(),
        'reminderDays': FieldValue.delete(),
      }).orQueued();
      return true;
    }
    final id = note.reminderId ?? TaskReminders.newId();
    await _notes.doc(note.id).update({
      'reminderId': id,
      'reminderAt': Timestamp.fromDate(reminder.at),
      'reminderDays': reminder.days,
    }).orQueued();
    if (!TaskReminders.supported) return true;
    if (!await TaskReminders.requestPermission()) return false;
    await TaskReminders.schedule(
      id: id,
      title: note.headline,
      reminder: reminder,
      body: 'Lembrete da sua nota',
    );
    return true;
  }

  Future<void> _syncReminders(Iterable<Note> notes) => TaskReminders.syncAll([
    for (final note in notes)
      if (note.reminder != null) note.reminderData,
  ]);

  // ---------- Imagens, desenhos e áudio ----------

  Stream<List<NoteMedia>> watchMedia(String id) => _media(id)
      .where('type', whereIn: ['image', 'drawing'])
      .snapshots()
      .map((snapshot) {
        final docs = snapshot.docs.toList()
          ..sort(
            (a, b) => ((a.data()['order'] as num?) ?? 0).compareTo(
              (b.data()['order'] as num?) ?? 0,
            ),
          );
        return [
          for (final doc in docs)
            if (MediaCodec.decode(doc.data()['data']) case final bytes?)
              NoteMedia(
                id: doc.id,
                bytes: bytes,
                isDrawing: doc.data()['type'] == 'drawing',
                strokes: doc.data()['strokes'] as String?,
              ),
        ];
      });

  /// [mediaId] troca um desenho que já existe.
  Future<void> putMedia(
    String noteId,
    Uint8List bytes, {
    String? mediaId,
    String? strokes,
  }) async {
    final encoded = MediaCodec.encode(bytes);
    if (encoded.length + (strokes?.length ?? 0) > MediaCodec.maxStringLength) {
      throw StateError('Grande demais para salvar.');
    }
    await _media(noteId).doc(mediaId).set({
      'type': strokes == null ? 'image' : 'drawing',
      'data': encoded,
      'strokes': ?strokes,
      if (mediaId == null) 'order': DateTime.now().millisecondsSinceEpoch,
    }, SetOptions(merge: true)).orQueued();
    await _refreshCover(noteId);
  }

  /// Apaga e devolve como trazer de volta.
  Future<Future<void> Function()> removeMedia(
    String noteId,
    String mediaId,
  ) async {
    final reference = _media(noteId).doc(mediaId);
    final data = (await reference.get()).data();
    await reference.delete().orQueued();
    await _refreshCover(noteId);
    return () async {
      if (data == null) return;
      await reference.set(data).orQueued();
      await _refreshCover(noteId);
    };
  }

  Future<void> _refreshCover(String noteId) async {
    final media = await watchMedia(noteId).first;
    final cover = media.firstOrNull;
    await save(noteId, {
      'images': media.where((item) => !item.isDrawing).length,
      'drawings': media.where((item) => item.isDrawing).length,
      'thumb': cover == null
          ? FieldValue.delete()
          : MediaCodec.encode(await MediaCodec.thumbnail(cover.bytes)),
    });
  }

  Future<Uint8List?> loadAudio(String noteId) async => MediaCodec.decode(
    (await _media(noteId).doc('audio').get()).data()?['data'],
  );

  /// null apaga o áudio.
  Future<void> saveAudio(String noteId, Uint8List? audio) async {
    final reference = _media(noteId).doc('audio');
    if (audio == null) {
      await reference.delete().orQueued();
    } else {
      await reference.set({
        'type': 'audio',
        'data': MediaCodec.encode(audio),
      }).orQueued();
    }
    await save(noteId, {'hasAudio': audio != null});
  }

  @visibleForTesting
  CollectionReference<Map<String, dynamic>> get collection => _notes;
}
