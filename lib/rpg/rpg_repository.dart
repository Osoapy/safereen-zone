import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'rpg_models.dart';

/// Acesso ao Firestore do módulo de RPG.
///
/// Estrutura (coberta pela regra `match /rpg/{uid}/{document=**}`):
///   rpg/{uid}/campaigns/{campaignId}
///     categories/{categoryId}
///     entries/{entryId}               (imagem como Blob, até ~900 KB)
///       media/voice                   (áudio AAC como Blob, até ~900 KB)
///
/// Sem Firebase Storage (exige plano pago); por isso os limites de tamanho.
/// O cache offline do Firestore mantém tudo disponível sem internet.
class RpgRepository {
  RpgRepository() : _uid = FirebaseAuth.instance.currentUser!.uid;

  static const maxBlobBytes = 900 * 1024;

  final String _uid;
  final _db = FirebaseFirestore.instance;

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
    await batch.commit();
    return doc.id;
  }

  Future<void> updateCampaign(String id, String name, String description) =>
      _campaigns.doc(id).update({
        'name': name,
        'description': description,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  Future<void> deleteCampaign(String id) async {
    final refs = <DocumentReference>[];
    for (final entry in (await _entries(id).get()).docs) {
      refs.add(_voice(id, entry.id));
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
    }, SetOptions(merge: true));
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
    await batch.commit();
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

  /// Cria ou atualiza. `image`: null mantém, bytes vazios removem.
  /// `voice`: null mantém, bytes vazios removem.
  Future<String> saveEntry(
    String campaignId, {
    String? id,
    required String name,
    required String description,
    required String age,
    required String? categoryId,
    Uint8List? image,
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
      if (image != null)
        'image': image.isEmpty ? FieldValue.delete() : Blob(image),
    };
    await ref.set(data, SetOptions(merge: true));
    if (voice != null) await saveVoice(campaignId, ref.id, voice, voiceMs);
    _touch(campaignId);
    return ref.id;
  }

  Future<void> deleteEntry(String campaignId, String entryId) async {
    await _deleteAll([
      _voice(campaignId, entryId),
      _entries(campaignId).doc(entryId),
    ]);
    _touch(campaignId);
  }

  Future<Uint8List?> loadVoice(String campaignId, String entryId) async {
    final doc = await _voice(campaignId, entryId).get();
    return (doc.data()?['audio'] as Blob?)?.bytes;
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
        'audio': Blob(audio),
        'mime': 'audio/mp4',
        'durationMs': durationMs,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.update(entry, {'hasVoice': true, 'voiceMs': durationMs});
    }
    await batch.commit();
  }

  Future<void> _deleteAll(List<DocumentReference> refs) async {
    for (var start = 0; start < refs.length; start += 400) {
      final batch = _db.batch();
      for (final ref in refs.skip(start).take(400)) {
        batch.delete(ref);
      }
      await batch.commit();
    }
  }
}
