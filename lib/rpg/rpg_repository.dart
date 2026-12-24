import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../services/media_codec.dart';
import 'rpg_models.dart';
import '../services/offline_write.dart';

/// Acesso ao Firestore do módulo de RPG.
///
/// Estrutura (coberta pela regra `match /rpg/{uid}/{document=**}`):
///   rpg/{uid}/campaigns/{campaignId}
///     categories/{categoryId}
///     entries/{entryId}               (com miniatura JPEG, em base64)
///       media/image                   (imagem inteira, em base64)
///       media/voice                   (áudio AAC, em base64)
///
/// A lista de fichas só baixa as miniaturas; a imagem inteira e a voz vêm
/// ao abrir a ficha.
///
/// Sem Firebase Storage (exige plano pago); por isso os limites de tamanho.
/// O cache offline do Firestore mantém tudo disponível sem internet.
class RpgRepository {
  /// [db] e [uid] só mudam nos testes.
  RpgRepository({FirebaseFirestore? db, String? uid})
    : _db = db ?? FirebaseFirestore.instance,
      _uid = uid ?? FirebaseAuth.instance.currentUser!.uid;

  final String _uid;
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _campaigns =>
      _db.collection('rpg').doc(_uid).collection('campaigns');

  CollectionReference<Map<String, dynamic>> _categories(String campaignId) =>
      _campaigns.doc(campaignId).collection('categories');

  CollectionReference<Map<String, dynamic>> _entries(String campaignId) =>
      _campaigns.doc(campaignId).collection('entries');

  DocumentReference<Map<String, dynamic>> _voice(
    String campaignId,
    String entryId,
  ) => _entries(campaignId).doc(entryId).collection('media').doc('voice');

  DocumentReference<Map<String, dynamic>> _image(
    String campaignId,
    String entryId,
  ) => _entries(campaignId).doc(entryId).collection('media').doc('image');

  // ---------- Campanhas ----------

  Stream<List<Campaign>> watchCampaigns() => _campaigns
      .orderBy('updatedAt', descending: true)
      .snapshots()
      .map((snap) => snap.docs.map(Campaign.fromDoc).toList());

  Stream<Campaign?> watchCampaign(String id) => _campaigns
      .doc(id)
      .snapshots()
      .map((doc) => doc.exists ? Campaign.fromDoc(doc) : null);

  Future<String> createCampaign(String name, String description) async {
    final doc = _campaigns.doc();
    final batch = _db.batch()
      ..set(doc, {
        'name': name,
        'description': description,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    for (final (index, category) in RpgCategory.defaults.indexed) {
      batch.set(_categories(doc.id).doc(), {
        'name': category.name,
        'icon': category.icon,
        'order': index,
      });
    }
    await batch.commit().orQueued();
    return doc.id;
  }

  Future<void> updateCampaign(String id, String name, String description) =>
      _campaigns.doc(id).update({
        'name': name,
        'description': description,
        'updatedAt': FieldValue.serverTimestamp(),
      }).orQueued();

  Future<void> deleteCampaign(String id) async {
    final refs = <DocumentReference>[];
    for (final entry in (await _entries(id).get()).docs) {
      refs.add(_voice(id, entry.id));
      refs.add(_image(id, entry.id));
      refs.add(entry.reference);
    }
    refs.addAll((await _categories(id).get()).docs.map((d) => d.reference));
    refs.add(_campaigns.doc(id));
    await _deleteAll(refs);
  }

  void _touch(String campaignId) => _campaigns.doc(campaignId).update({
    'updatedAt': FieldValue.serverTimestamp(),
  }).ignore();

  // ---------- Categorias ----------

  Stream<List<RpgCategory>> watchCategories(String campaignId) =>
      _categories(campaignId)
          .orderBy('order')
          .snapshots()
          .map((snap) => snap.docs.map(RpgCategory.fromDoc).toList());

  Future<void> saveCategory(
    String campaignId, {
    String? id,
    required String name,
    required String icon,
    int? order,
  }) async {
    final ref = id == null
        ? _categories(campaignId).doc()
        : _categories(campaignId).doc(id);
    await ref.set({
      'name': name,
      'icon': icon,
      'order': ?order,
    }, SetOptions(merge: true)).orQueued();
    _touch(campaignId);
  }

  /// Apaga a categoria; as fichas dela ficam "sem categoria".
  Future<void> deleteCategory(String campaignId, String categoryId) async {
    final orphans = await _entries(
      campaignId,
    ).where('categoryId', isEqualTo: categoryId).get();
    final batch = _db.batch();
    for (final doc in orphans.docs) {
      batch.update(doc.reference, {'categoryId': null});
    }
    batch.delete(_categories(campaignId).doc(categoryId));
    await batch.commit().orQueued();
  }

  // ---------- Fichas ----------

  Stream<List<RpgEntry>> watchEntries(String campaignId) => _entries(campaignId)
      .orderBy('nameFolded')
      .snapshots()
      .map((snap) => snap.docs.map(RpgEntry.fromDoc).toList());

  Stream<RpgEntry?> watchEntry(String campaignId, String entryId) =>
      _entries(campaignId)
          .doc(entryId)
          .snapshots()
          .map((doc) => doc.exists ? RpgEntry.fromDoc(doc) : null);

  /// Cria ou atualiza. `image` (base64): null mantém, vazio remove.
  /// `voice`: null mantém, bytes vazios removem.
  Future<String> saveEntry(
    String campaignId, {
    String? id,
    required String name,
    required String description,
    required String age,
    required String? categoryId,
    String? image,
    Uint8List? voice,
    int voiceMs = 0,
  }) async {
    final ref = id == null
        ? _entries(campaignId).doc()
        : _entries(campaignId).doc(id);
    final data = <String, dynamic>{
      'name': name,
      'nameFolded': rpgFold(name),
      'description': description,
      'age': age,
      'categoryId': categoryId,
      'updatedAt': FieldValue.serverTimestamp(),
      if (id == null) 'createdAt': FieldValue.serverTimestamp(),
      if (id == null && voice == null) 'hasVoice': false,
    };
    final batch = _db.batch();
    if (image != null) {
      final bytes = MediaCodec.decode(image);
      data['image'] = FieldValue.delete(); // formato antigo
      if (bytes == null) {
        data['thumb'] = FieldValue.delete();
        batch.delete(_image(campaignId, ref.id));
      } else {
        data['thumb'] = MediaCodec.encode(await MediaCodec.thumbnail(bytes));
        batch.set(_image(campaignId, ref.id), {'image': image});
      }
    }
    batch.set(ref, data, SetOptions(merge: true));
    await batch.commit().orQueued();
    if (voice != null) await saveVoice(campaignId, ref.id, voice, voiceMs);
    _touch(campaignId);
    return ref.id;
  }

  Future<void> deleteEntry(String campaignId, String entryId) async {
    await _deleteAll([
      _voice(campaignId, entryId),
      _image(campaignId, entryId),
      _entries(campaignId).doc(entryId),
    ]);
    _touch(campaignId);
  }

  /// Imagem inteira da ficha, ou null se não tem (ou é do formato antigo).
  Stream<Uint8List?> watchImage(String campaignId, String entryId) => _image(
    campaignId,
    entryId,
  ).snapshots().map((doc) => MediaCodec.decode(doc.data()?['image']));

  /// Passa as fichas antigas, com a imagem inteira dentro delas, para
  /// miniatura + media/image. Cada ficha muda de uma vez só (transação), e só
  /// se a imagem ainda for a mesma. Depois da primeira vez não acha nada.
  Future<void> migrateImages(String campaignId) async {
    while (true) {
      final page = await _entries(
        campaignId,
      ).where('image', isNull: false).limit(20).get();
      var moved = 0;
      for (final doc in page.docs) {
        final old = doc.data()['image'];
        final bytes = MediaCodec.decode(old);
        if (bytes == null) continue;
        final thumb = MediaCodec.encode(await MediaCodec.thumbnail(bytes));
        await _db.runTransaction((transaction) async {
          final now = await transaction.get(doc.reference);
          if (now.data()?['image'] != old) return;
          transaction.set(_image(campaignId, doc.id), {
            'image': MediaCodec.encode(bytes),
          });
          transaction.update(doc.reference, {
            'thumb': thumb,
            'image': FieldValue.delete(),
          });
        });
        moved++;
      }
      if (moved == 0) return;
    }
  }

  Future<Uint8List?> loadVoice(String campaignId, String entryId) async {
    final doc = await _voice(campaignId, entryId).get();
    return MediaCodec.decode(doc.data()?['audio']);
  }

  /// Bytes vazios apagam a voz.
  Future<void> saveVoice(
    String campaignId,
    String entryId,
    Uint8List audio,
    int durationMs,
  ) async {
    final entry = _entries(campaignId).doc(entryId);
    final batch = _db.batch();
    if (audio.isEmpty) {
      batch.delete(_voice(campaignId, entryId));
      batch.update(entry, {'hasVoice': false, 'voiceMs': 0});
    } else {
      batch.set(_voice(campaignId, entryId), {
        'audio': MediaCodec.encode(audio),
        'mime': 'audio/mp4',
        'durationMs': durationMs,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.update(entry, {'hasVoice': true, 'voiceMs': durationMs});
    }
    await batch.commit().orQueued();
  }

  Future<void> _deleteAll(List<DocumentReference> refs) async {
    for (var start = 0; start < refs.length; start += 400) {
      final batch = _db.batch();
      for (final ref in refs.skip(start).take(400)) {
        batch.delete(ref);
      }
      await batch.commit().orQueued();
    }
  }
}
