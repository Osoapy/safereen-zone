import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../services/alarm_service.dart';
import '../services/day_key.dart';
import '../services/deleted_tree.dart';
import '../services/user_preferences.dart';
import 'presets.dart';
import 'srs.dart';
import '../services/offline_write.dart';
import '../services/list_order.dart';

class Deck {
  const Deck({
    required this.id,
    required this.name,
    required this.cardCount,
    this.presetKey,
    this.position,
    this.dailyLimit = FlashcardRepository.dailyLimit,
    this.reversed = false,
    this.famousOnly = false,
  });

  factory Deck.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const {};
    return Deck(
      id: doc.id,
      name: data['name'] as String? ?? 'Deck',
      cardCount: (data['cardCount'] as num?)?.toInt() ?? 0,
      presetKey: data['presetKey'] as String?,
      position: data['position'] as num?,
      dailyLimit: FlashcardRepository.limitOf(data),
      reversed: data['reversed'] == true,
      famousOnly: data['famousOnly'] == true,
    );
  }

  final String id;
  final String name;
  final int cardCount;
  final String? presetKey;

  /// Lugar escolhido na lista (null = ainda não foi arrastado).
  final num? position;

  /// Cartas por dia, somando revisões e novas.
  final int dailyLimit;

  /// Estuda do verso para a frente.
  final bool reversed;

  /// Só as cartas mais famosas; as outras descansam em `resting`.
  final bool famousOnly;

  bool get hasFamousMode =>
      presetDecks.any((p) => p.key == presetKey && p.hasFamousMode);
}

class Flashcard {
  const Flashcard({
    required this.id,
    required this.deckId,
    required this.front,
    required this.back,
    required this.schedule,
  });

  factory Flashcard.fromDoc(
    String deckId,
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const {};
    return Flashcard(
      id: doc.id,
      deckId: deckId,
      front: data['front'] as String? ?? '',
      back: data['back'] as String? ?? '',
      schedule: CardSchedule(
        ease: (data['ease'] as num?)?.toDouble() ?? CardSchedule.defaultEase,
        interval: (data['interval'] as num?)?.toInt() ?? 0,
        reps: (data['reps'] as num?)?.toInt() ?? 0,
        lapses: (data['lapses'] as num?)?.toInt() ?? 0,
        due: (data['due'] as Timestamp?)?.toDate(),
      ),
    );
  }

  final String id;
  final String deckId;
  final String front;
  final String back;
  final CardSchedule schedule;
}

/// Decks e cartas em users/{uid}/decks/{deck}/cards/{card}.
class FlashcardRepository {
  /// [db] e [uid] só mudam nos testes.
  FlashcardRepository({FirebaseFirestore? db, String? uid})
    : _db = db ?? FirebaseFirestore.instance,
      _uid = uid ?? FirebaseAuth.instance.currentUser!.uid;

  /// Cartas por dia de um deck que não escolheu outro limite.
  static const dailyLimit = 20;

  static int limitOf(Map<String, dynamic>? deck) =>
      (deck?['dailyLimit'] as num?)?.toInt() ?? dailyLimit;

  final String _uid;
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _decks =>
      _db.collection('users').doc(_uid).collection('decks');

  CollectionReference<Map<String, dynamic>> _cards(String deckId) =>
      _decks.doc(deckId).collection('cards');

  /// Cartas fora do modo "Mais famosos", guardadas com o progresso. Ficam em
  /// outra coleção para as contagens e a fila do dia não precisarem de filtro.
  CollectionReference<Map<String, dynamic>> _resting(String deckId) =>
      _decks.doc(deckId).collection('resting');

  // ---------- Decks ----------

  Stream<List<Deck>> watchDecks() => _decks
      .orderBy('createdAt')
      .snapshots()
      .map(
        (snap) => applyOrder(
          snap.docs.map(Deck.fromDoc),
          id: (deck) => deck.id,
          position: (deck) => deck.position,
        ),
      );

  /// Grava a ordem dos decks, do primeiro ao último.
  Future<void> reorderDecks(List<String> ids) =>
      saveOrder([for (final id in ids) _decks.doc(id)]);

  Future<String> createDeck(String name) async {
    final doc = _decks.doc();
    await doc.set({
      'name': name,
      'cardCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
    }).orQueued();
    return doc.id;
  }

  Future<void> renameDeck(String id, String name) =>
      _decks.doc(id).update({'name': name}).orQueued();

  Future<void> setDeckOptions(
    String id, {
    required int dailyLimit,
    required bool reversed,
  }) => _decks.doc(id).update({
    'dailyLimit': dailyLimit,
    'reversed': reversed,
  }).orQueued();

  /// O deck com as cartas, para excluir e poder desfazer.
  Future<DeletedTree> captureDeck(String id) async =>
      DeletedTree.capture([await _decks.doc(id).get()]);

  /// Acrescenta várias cartas no fim do deck.
  Future<void> importCards(
    String deckId,
    List<({String front, String back})> cards,
  ) async {
    final first = DateTime.now().millisecondsSinceEpoch;
    for (var start = 0; start < cards.length; start += 400) {
      final part = cards.skip(start).take(400).toList();
      final batch = _db.batch();
      for (final (index, card) in part.indexed) {
        batch.set(_cards(deckId).doc(), {
          'front': card.front,
          'back': card.back,
          'order': first + start + index,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      batch.update(_decks.doc(deckId), {
        'cardCount': FieldValue.increment(part.length),
      });
      await batch.commit().orQueued();
    }
  }

  Future<void> deleteDeck(String id) async {
    final cards = await _cards(id).get();
    final resting = await _resting(id).get();
    final refs = [
      ...cards.docs.map((d) => d.reference),
      ...resting.docs.map((d) => d.reference),
      _decks.doc(id),
    ];
    for (var start = 0; start < refs.length; start += 400) {
      final batch = _db.batch();
      for (final ref in refs.skip(start).take(400)) {
        batch.delete(ref);
      }
      await batch.commit().orQueued();
    }
  }

  Future<String> addPreset(PresetDeck preset) async {
    final deck = _decks.doc();
    await deck.set({
      'name': preset.name,
      'presetKey': preset.key,
      'presetVersion': preset.version,
      'cardCount': preset.cards.length,
      'createdAt': FieldValue.serverTimestamp(),
    }).orQueued();
    for (var start = 0; start < preset.cards.length; start += 400) {
      final batch = _db.batch();
      for (final (index, card) in preset.cards.skip(start).take(400).indexed) {
        batch.set(_cards(deck.id).doc(), {
          'front': card.front,
          'back': card.back,
          'order': start + index,
          if (card.extra) 'extra': true,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit().orQueued();
    }
    return deck.id;
  }

  /// Põe nos decks prontos de versões antigas as cartas que faltavam, sem
  /// mexer nas que já existem nem no progresso.
  Future<void> upgradePresets() async {
    final decks = await _decks.get();
    for (final deck in decks.docs) {
      final data = deck.data();
      final version = (data['presetVersion'] as num?)?.toInt() ?? 1;
      final preset = presetDecks
          .where((p) => p.key == data['presetKey'] && p.version > version)
          .firstOrNull;
      if (preset == null) continue;
      final cards = await _cards(deck.id).get();
      // Sem internet o cache pode estar incompleto: tenta na próxima vez.
      if (cards.metadata.isFromCache) return;
      final fronts = {for (final card in cards.docs) card.data()['front']};
      final batch = _db.batch();
      var added = 0;
      for (final (index, card) in preset.cards.indexed) {
        // Uma famosa que falta foi excluída de propósito: não volta.
        if (!card.extra || fronts.contains(card.front)) continue;
        added++;
        batch.set(_cards(deck.id).doc('preset-$index'), {
          'front': card.front,
          'back': card.back,
          'order': index,
          'extra': true,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      batch.update(deck.reference, {
        'presetVersion': preset.version,
        'cardCount': FieldValue.increment(added),
      });
      await batch.commit().orQueued();
    }
  }

  /// Liga ou desliga o modo "Mais famosos". O progresso das cartas que saem
  /// fica guardado e volta com elas.
  Future<void> setFamousOnly(String deckId, bool value) async {
    final from = value ? _cards(deckId) : _resting(deckId);
    final to = value ? _resting(deckId) : _cards(deckId);
    final moving = await from.where('extra', isEqualTo: true).get();
    // Pelo cache poderia mudar só uma parte das cartas.
    if (moving.metadata.isFromCache) {
      throw const FamousModeOffline();
    }
    // Tudo num lote só (limite de 500): ou muda inteiro ou não muda nada.
    final batch = _db.batch();
    for (final card in moving.docs) {
      batch
        ..set(to.doc(card.id), card.data())
        ..delete(from.doc(card.id));
    }
    batch.update(_decks.doc(deckId), {
      'famousOnly': value,
      'cardCount': FieldValue.increment(
        value ? -moving.docs.length : moving.docs.length,
      ),
    });
    await batch.commit().orQueued();
  }

  /// Cria os decks padrão uma única vez por conta. Depois disso, os que o
  /// usuário excluir só voltam por "Adicionar deck pronto".
  Future<void> ensureDefaults() async {
    const flag = 'flashcardsDefaults';
    final settings = _db
        .collection('users')
        .doc(_uid)
        .collection('settings')
        .doc('preferences');
    final prefs = await settings.get();
    if (prefs.data()?[flag] == true) return;
    final existing = await _decks.get();
    // Sem internet o cache pode estar incompleto: tenta na próxima vez.
    if (prefs.metadata.isFromCache || existing.metadata.isFromCache) return;

    // Versões antigas criavam o Morse sozinhas. Sai se nunca foi usado.
    if (prefs.data()?['flashcardsSeeded'] == true) {
      for (final deck in existing.docs) {
        if (await _isUntouched(deck, morseDeck)) await deleteDeck(deck.id);
      }
    }
    final have = {for (final deck in existing.docs) deck.data()['presetKey']};
    for (final preset in defaultDecks) {
      if (!have.contains(preset.key)) await addPreset(preset);
    }
    await settings.set({flag: true}, SetOptions(merge: true)).orQueued();
  }

  /// O deck está igual ao pronto e nenhuma carta foi estudada?
  Future<bool> _isUntouched(
    DocumentSnapshot<Map<String, dynamic>> deck,
    PresetDeck preset,
  ) async {
    final data = deck.data();
    if (data?['presetKey'] != preset.key || data?['name'] != preset.name) {
      return false;
    }
    final cards = (await _cards(deck.id).get()).docs.map((d) => d.data());
    final original = {for (final c in preset.cards) (c.front, c.back)};
    return cards.length == original.length &&
        cards.every(
          (c) =>
              original.contains((c['front'], c['back'])) &&
              !c.containsKey('reviewedAt'),
        );
  }

  // ---------- Cartas ----------

  Stream<List<Flashcard>> watchCards(String deckId) => _cards(deckId)
      .orderBy('order')
      .snapshots()
      .map(
        (snap) => snap.docs.map((d) => Flashcard.fromDoc(deckId, d)).toList(),
      );

  Future<void> saveCard(
    String deckId, {
    String? id,
    required String front,
    required String back,
  }) async {
    if (id != null) {
      await _cards(
        deckId,
      ).doc(id).update({'front': front, 'back': back}).orQueued();
      return;
    }
    final batch = _db.batch()
      ..set(_cards(deckId).doc(), {
        'front': front,
        'back': back,
        'order': DateTime.now().millisecondsSinceEpoch,
        'createdAt': FieldValue.serverTimestamp(),
      })
      ..update(_decks.doc(deckId), {'cardCount': FieldValue.increment(1)});
    await batch.commit().orQueued();
  }

  /// Apaga a carta e devolve como trazê-la de volta.
  Future<Future<void> Function()> removeCard(String deckId, String id) async {
    final data = (await _cards(deckId).doc(id).get()).data();
    await deleteCard(deckId, id);
    return () async {
      if (data == null) return;
      final batch = _db.batch()
        ..set(_cards(deckId).doc(id), data)
        ..update(_decks.doc(deckId), {'cardCount': FieldValue.increment(1)});
      await batch.commit().orQueued();
    };
  }

  Future<void> deleteCard(String deckId, String id) async {
    final batch = _db.batch()
      ..delete(_cards(deckId).doc(id))
      ..update(_decks.doc(deckId), {'cardCount': FieldValue.increment(-1)});
    await batch.commit().orQueued();
  }

  /// Zera o progresso de um deck (todas as cartas voltam a ser novas).
  Future<void> resetProgress(String deckId) async {
    final cards = [
      ...(await _cards(deckId).get()).docs,
      ...(await _resting(deckId).get()).docs,
    ];
    for (var start = 0; start < cards.length; start += 400) {
      final batch = _db.batch();
      for (final doc in cards.skip(start).take(400)) {
        batch.update(doc.reference, {
          'ease': FieldValue.delete(),
          'interval': FieldValue.delete(),
          'reps': FieldValue.delete(),
          'lapses': FieldValue.delete(),
          'due': FieldValue.delete(),
        });
      }
      await batch.commit().orQueued();
    }
    await _decks.doc(deckId).update({
      'studyDay': FieldValue.delete(),
      'studyCount': FieldValue.delete(),
    }).orQueued();
  }

  // ---------- Estudo ----------

  Future<List<Flashcard>> _allCards(String deckId) async {
    final snap = await _cards(deckId).orderBy('order').get();
    return snap.docs.map((d) => Flashcard.fromDoc(deckId, d)).toList();
  }

  /// Quantas cartas ainda cabem hoje no limite do deck.
  static int _leftToday(Map<String, dynamic>? deck, DateTime today) {
    final limit = limitOf(deck);
    if (deck?['studyDay'] != dayKey(today)) return limit;
    final done = (deck?['studyCount'] as num?)?.toInt() ?? 0;
    return done >= limit ? 0 : limit - done;
  }

  /// Cartas de hoje: as vencidas primeiro, depois as novas, até completar
  /// o limite do deck. O que não couber fica para amanhã.
  Future<List<Flashcard>> todayQueue(String deckId, DateTime today) async {
    final cards = await _allCards(deckId);
    final due = cards.where((c) => c.schedule.isDue(today)).toList()
      ..sort((a, b) => a.schedule.due!.compareTo(b.schedule.due!));
    final left = _leftToday((await _decks.doc(deckId).get()).data(), today);
    final fresh = cards.where((c) => c.schedule.isNew);
    return [...due, ...fresh].take(left).toList();
  }

  /// Até [limit] cartas sorteadas do deck, para treinar além do dia.
  Future<List<Flashcard>> extraPractice(
    String deckId, [
    int limit = dailyLimit,
  ]) async {
    final cards = await _allCards(deckId);
    return (cards..shuffle()).take(limit).toList();
  }

  /// [firstToday] só na primeira vez que a carta aparece na sessão: a que
  /// volta por erro não gasta o limite do dia de novo.
  Future<void> saveReview(
    Flashcard card,
    CardSchedule next,
    DateTime today, {
    required bool firstToday,
  }) async {
    final batch = _db.batch()
      ..update(_cards(card.deckId).doc(card.id), {
        'ease': next.ease,
        'interval': next.interval,
        'reps': next.reps,
        'lapses': next.lapses,
        'due': Timestamp.fromDate(next.due!),
        'reviewedAt': FieldValue.serverTimestamp(),
      });
    if (firstToday) {
      final deck = _decks.doc(card.deckId);
      final data = (await deck.get()).data();
      final key = dayKey(today);
      final done = data?['studyDay'] == key
          ? (data?['studyCount'] as num?)?.toInt() ?? 0
          : 0;
      batch.update(deck, {'studyDay': key, 'studyCount': done + 1});
    }
    await batch.commit().orQueued();
  }

  /// Quantas cartas faltam hoje (por deck) e o próximo dia com revisão.
  ///
  /// Usa contagens do servidor (umas 4 leituras por deck) em vez de baixar
  /// todas as cartas a cada abertura do app.
  Future<StudySummary> summary(DateTime today) async {
    final day = dayOnly(today);
    // A contagem do servidor não enxerga o que ainda está na fila local.
    var synced = true;
    try {
      await _db.waitForPendingWrites().timeout(const Duration(seconds: 3));
    } catch (_) {
      synced = false;
    }
    final decks = (await _decks.get()).docs;
    final counts = await Future.wait([
      for (final deck in decks) deckCounts(deck.id, day, useServer: synced),
    ]);
    final pending = <String, int>{};
    DateTime? nextDue;
    for (final (index, deck) in decks.indexed) {
      final result = counts[index].plan(
        day,
        left: _leftToday(deck.data(), today),
      );
      if (result.pending > 0) pending[deck.id] = result.pending;
      final next = result.nextDue;
      if (next != null && (nextDue == null || next.isBefore(nextDue))) {
        nextDue = next;
      }
    }
    return (pending: pending, nextDue: nextDue);
  }

  @visibleForTesting
  Future<DeckCounts> deckCounts(
    String deckId,
    DateTime day, {
    required bool useServer,
  }) async {
    if (useServer) {
      try {
        final cards = _cards(deckId);
        final limit = Timestamp.fromDate(day);
        final later = cards.where('due', isGreaterThan: limit);
        final (total, due, scheduled, next) = await (
          cards.count().get(),
          cards.where('due', isLessThanOrEqualTo: limit).count().get(),
          later.count().get(),
          later.orderBy('due').limit(1).get(),
        ).wait.timeout(const Duration(seconds: 8));
        final dueCount = due.count!;
        return DeckCounts(
          due: dueCount,
          fresh: total.count! - dueCount - scheduled.count!,
          nextDue: (next.docs.firstOrNull?.data()['due'] as Timestamp?)
              ?.toDate(),
        );
      } catch (_) {
        // Sem internet não há contagem: conta pelas cartas do cache.
      }
    }
    return DeckCounts.fromSchedules([
      for (final card in await _allCards(deckId)) card.schedule,
    ], day);
  }
}

class FamousModeOffline implements Exception {
  const FamousModeOffline();

  @override
  String toString() => 'conecte-se à internet e tente de novo.';
}

typedef StudySummary = ({Map<String, int> pending, DateTime? nextDue});

/// Situação de um deck: vencidas, novas e quando vence a próxima.
class DeckCounts {
  const DeckCounts({required this.due, required this.fresh, this.nextDue});

  factory DeckCounts.fromSchedules(
    Iterable<CardSchedule> schedules,
    DateTime today,
  ) {
    var due = 0;
    var fresh = 0;
    DateTime? nextDue;
    for (final schedule in schedules) {
      if (schedule.isNew) {
        fresh++;
      } else if (schedule.isDue(today)) {
        due++;
      } else if (nextDue == null || schedule.due!.isBefore(nextDue)) {
        nextDue = schedule.due;
      }
    }
    return DeckCounts(due: due, fresh: fresh, nextDue: nextDue);
  }

  final int due;
  final int fresh;
  final DateTime? nextDue;

  /// Cartas para hoje, no máximo [left], e o próximo dia com algo para
  /// estudar (as que passam do limite ficam para amanhã).
  ({int pending, DateTime? nextDue}) plan(DateTime day, {required int left}) {
    final total = due + fresh;
    var next = nextDue;
    if (total > left) {
      final tomorrow = DateTime(day.year, day.month, day.day + 1);
      if (next == null || tomorrow.isBefore(next)) next = tomorrow;
    }
    return (pending: total < left ? total : left, nextDue: next);
  }
}

/// Intensidade dos avisos de flashcards pendentes.
enum ReminderIntensity { off, light, normal, intense }

extension ReminderIntensityInfo on ReminderIntensity {
  String get label => switch (this) {
    ReminderIntensity.off => 'Desligado',
    ReminderIntensity.light => 'Leve',
    ReminderIntensity.normal => 'Normal',
    ReminderIntensity.intense => 'Insistente',
  };

  String get description => switch (this) {
    ReminderIntensity.off => 'Nenhum aviso.',
    ReminderIntensity.light => '2 avisos à noite.',
    ReminderIntensity.normal =>
      '5 avisos do meio-dia à noite, ficando mais chamativos.',
    ReminderIntensity.intense =>
      '10 avisos desde a manhã; os últimos tocam até você abrir.',
  };

  ReminderIntensity get stepUp => switch (this) {
    ReminderIntensity.off => ReminderIntensity.off,
    ReminderIntensity.light => ReminderIntensity.normal,
    _ => ReminderIntensity.intense,
  };
}

/// 0 = discreto, 1 = chamativo (alta prioridade + vibração),
/// 2 = urgente (prioridade máxima, som insistente até abrir).
typedef ReminderSlot = ({int hour, int minute, int stage});

/// Horários de cada nível. Dentro do dia, cada aviso é mais chamativo que o
/// anterior e os intervalos encurtam no fim do dia.
List<ReminderSlot> reminderSlots(ReminderIntensity intensity) =>
    switch (intensity) {
      ReminderIntensity.off => const [],
      ReminderIntensity.light => const [
        (hour: 19, minute: 0, stage: 0),
        (hour: 21, minute: 30, stage: 1),
      ],
      ReminderIntensity.normal => const [
        (hour: 12, minute: 0, stage: 0),
        (hour: 17, minute: 0, stage: 0),
        (hour: 19, minute: 0, stage: 1),
        (hour: 20, minute: 30, stage: 1),
        (hour: 21, minute: 30, stage: 2),
      ],
      ReminderIntensity.intense => const [
        (hour: 9, minute: 0, stage: 0),
        (hour: 12, minute: 0, stage: 0),
        (hour: 15, minute: 0, stage: 1),
        (hour: 17, minute: 0, stage: 1),
        (hour: 18, minute: 30, stage: 1),
        (hour: 19, minute: 30, stage: 2),
        (hour: 20, minute: 30, stage: 2),
        (hour: 21, minute: 0, stage: 2),
        (hour: 21, minute: 30, stage: 2),
        (hour: 22, minute: 0, stage: 2),
      ],
    };

/// Avisos de flashcards pendentes, que escalam enquanto você não atende.
///
/// Notificações locais não consultam o banco na hora de tocar, então o app
/// reagenda tudo sempre que algo muda (abrir o app, terminar um estudo):
///  - hoje, se ainda há cartas: os horários restantes do nível escolhido;
///  - amanhã e depois, se as cartas continuarem lá: um nível acima a cada
///    dia sem estudar (Leve → Normal → Insistente);
///  - terminou tudo: cancela, e só agenda o próximo dia que tiver revisão.
abstract final class FlashcardReminder {
  static const _baseId = 0x7fff0000;
  static const _slotsPerDay = 16;
  static const _days = 3;
  static const _prefKey = 'flashcardsIntensity';

  static Future<ReminderIntensity> intensity() async {
    final value =
        (await UserPreferences.reference.get()).data()?[_prefKey] as String?;
    return ReminderIntensity.values.firstWhere(
      (i) => i.name == value,
      orElse: () => ReminderIntensity.normal,
    );
  }

  static Future<void> setIntensity(ReminderIntensity value) => UserPreferences
      .reference
      .set({_prefKey: value.name}, SetOptions(merge: true))
      .orQueued();

  static AndroidNotificationDetails _android(int stage) => switch (stage) {
    0 => const AndroidNotificationDetails(
      'flashcards_gentle',
      'Flashcards: lembretes',
      channelDescription: 'Primeiros avisos de cartas pendentes.',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      category: AndroidNotificationCategory.reminder,
    ),
    1 => AndroidNotificationDetails(
      'flashcards_strong',
      'Flashcards: insistindo',
      channelDescription: 'Avisos com vibração quando as cartas continuam lá.',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 400, 250, 400]),
    ),
    _ => AndroidNotificationDetails(
      'flashcards_urgent',
      'Flashcards: urgente',
      channelDescription: 'Últimos avisos do dia; o som repete até você abrir.',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.reminder,
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 700, 300, 700, 300, 700]),
      // FLAG_INSISTENT: repete o som até a notificação ser aberta.
      additionalFlags: Int32List.fromList([4]),
    ),
  };

  static String _body(int stage, int dayOffset, int pending) {
    final cards = pending == 1 ? '1 carta' : '$pending cartas';
    if (dayOffset > 0) {
      return stage == 2
          ? 'Faz dias que as cartas estão acumulando. Bora revisar! 🔥'
          : 'Você ainda tem flashcards esperando desde ontem.';
    }
    return switch (stage) {
      0 => 'Você tem $cards para revisar hoje.',
      1 => 'Ainda faltam $cards hoje. Leva só uns minutos!',
      _ => 'Últimas horas do dia: $cards pendentes! 🔥',
    };
  }

  static Future<void> _cancelAll() async {
    await AlarmService.notifications.cancel(id: 0x7ffffffd); // aviso antigo
    for (var i = 0; i < _slotsPerDay * _days; i++) {
      await AlarmService.notifications.cancel(id: _baseId + i);
    }
  }

  /// [summary] evita consultar de novo quando quem chama já tem o resumo.
  static Future<void> refresh({StudySummary? summary}) async {
    if (kIsWeb) return;
    try {
      await AlarmService.initialize();
      await _cancelAll();
      final level = await intensity();
      if (level == ReminderIntensity.off) return;
      final now = DateTime.now();
      final today = dayOnly(now);
      final plans = summary ?? await FlashcardRepository().summary(now);
      final pending = plans.pending.values.fold(0, (a, b) => a + b);

      // Quais dias agendar e com que nível.
      final plan = <(DateTime, ReminderIntensity, int)>[];
      if (pending > 0) {
        var dayLevel = level;
        for (var d = 0; d < _days; d++) {
          plan.add((
            DateTime(today.year, today.month, today.day + d),
            dayLevel,
            d,
          ));
          dayLevel = dayLevel.stepUp;
        }
      } else if (plans.nextDue != null) {
        plan.add((plans.nextDue!, level, 0));
      }

      for (final (day, dayLevel, offset) in plan) {
        final slots = reminderSlots(dayLevel);
        final dayIndex = day.difference(today).inDays.clamp(0, _days - 1);
        for (final (index, slot) in slots.indexed) {
          final when = DateTime(
            day.year,
            day.month,
            day.day,
            slot.hour,
            slot.minute,
          );
          if (!when.isAfter(now)) continue;
          await AlarmService.notifications.zonedSchedule(
            id: _baseId + dayIndex * _slotsPerDay + index,
            title: slot.stage == 2
                ? 'Flashcards pendentes!'
                : 'Hora dos flashcards',
            body: _body(slot.stage, offset, pending),
            scheduledDate: tz.TZDateTime.from(when, tz.local),
            notificationDetails: NotificationDetails(
              android: _android(slot.stage),
              iOS: const DarwinNotificationDetails(presentSound: true),
              macOS: const DarwinNotificationDetails(presentSound: true),
              windows: const WindowsNotificationDetails(),
            ),
            androidScheduleMode: slot.stage == 2
                ? AndroidScheduleMode.exactAllowWhileIdle
                : AndroidScheduleMode.inexactAllowWhileIdle,
          );
        }
      }
    } catch (_) {
      // Sem permissão ou sem rede: tenta de novo na próxima abertura.
    }
  }
}
