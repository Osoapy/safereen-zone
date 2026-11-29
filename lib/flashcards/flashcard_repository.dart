import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../services/alarm_service.dart';
import '../services/day_key.dart';
import '../services/user_preferences.dart';
import 'presets.dart';
import 'srs.dart';

class Deck {
  const Deck({
    required this.id,
    required this.name,
    required this.cardCount,
    this.presetKey,
  });

  factory Deck.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const {};
    return Deck(
      id: doc.id,
      name: data['name'] as String? ?? 'Deck',
      cardCount: (data['cardCount'] as num?)?.toInt() ?? 0,
      presetKey: data['presetKey'] as String?,
    );
  }

  final String id;
  final String name;
  final int cardCount;
  final String? presetKey;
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
  FlashcardRepository() : _uid = FirebaseAuth.instance.currentUser!.uid;

  /// Cartas novas por deck por dia (o Anki também usa 20 por padrão).
  static const newPerDay = 20;

  final String _uid;
  final _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _decks =>
      _db.collection('users').doc(_uid).collection('decks');

  CollectionReference<Map<String, dynamic>> _cards(String deckId) =>
      _decks.doc(deckId).collection('cards');

  // ---------- Decks ----------

  Stream<List<Deck>> watchDecks() => _decks
      .orderBy('createdAt')
      .snapshots()
      .map((snap) => snap.docs.map(Deck.fromDoc).toList());

  Future<String> createDeck(String name) async {
    final doc = _decks.doc();
    await doc.set({
      'name': name,
      'cardCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  Future<void> renameDeck(String id, String name) =>
      _decks.doc(id).update({'name': name});

  Future<void> deleteDeck(String id) async {
    final cards = await _cards(id).get();
    final refs = [...cards.docs.map((d) => d.reference), _decks.doc(id)];
    for (var start = 0; start < refs.length; start += 400) {
      final batch = _db.batch();
      for (final ref in refs.skip(start).take(400)) {
        batch.delete(ref);
      }
      await batch.commit();
    }
  }

  Future<String> addPreset(PresetDeck preset) async {
    final deck = _decks.doc();
    await deck.set({
      'name': preset.name,
      'presetKey': preset.key,
      'cardCount': preset.cards.length,
      'createdAt': FieldValue.serverTimestamp(),
    });
    for (var start = 0; start < preset.cards.length; start += 400) {
      final batch = _db.batch();
      for (final (index, card) in preset.cards.skip(start).take(400).indexed) {
        batch.set(_cards(deck.id).doc(), {
          'front': card.front,
          'back': card.back,
          'order': start + index,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
    return deck.id;
  }

  /// Cria o deck de Morse uma única vez por conta.
  Future<void> ensureMorse() async {
    final prefs = await UserPreferences.reference.get();
    if (prefs.data()?['flashcardsSeeded'] == true) return;
    await UserPreferences.set('flashcardsSeeded', true);
    final existing = await _decks
        .where('presetKey', isEqualTo: morseDeck.key)
        .limit(1)
        .get();
    if (existing.docs.isEmpty) await addPreset(morseDeck);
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
      await _cards(deckId).doc(id).update({'front': front, 'back': back});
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
    await batch.commit();
  }

  Future<void> deleteCard(String deckId, String id) async {
    final batch = _db.batch()
      ..delete(_cards(deckId).doc(id))
      ..update(_decks.doc(deckId), {'cardCount': FieldValue.increment(-1)});
    await batch.commit();
  }

  /// Zera o progresso de um deck (todas as cartas voltam a ser novas).
  Future<void> resetProgress(String deckId) async {
    final cards = await _cards(deckId).get();
    for (var start = 0; start < cards.docs.length; start += 400) {
      final batch = _db.batch();
      for (final doc in cards.docs.skip(start).take(400)) {
        batch.update(doc.reference, {
          'ease': FieldValue.delete(),
          'interval': FieldValue.delete(),
          'reps': FieldValue.delete(),
          'lapses': FieldValue.delete(),
          'due': FieldValue.delete(),
        });
      }
      await batch.commit();
    }
    await _decks.doc(deckId).update({
      'newDay': FieldValue.delete(),
      'newCount': FieldValue.delete(),
    });
  }

  // ---------- Estudo ----------

  Future<List<Flashcard>> _allCards(String deckId) async {
    final snap = await _cards(deckId).orderBy('order').get();
    return snap.docs.map((d) => Flashcard.fromDoc(deckId, d)).toList();
  }

  Future<int> _newSeenToday(String deckId, DateTime today) async {
    final deck = (await _decks.doc(deckId).get()).data();
    if (deck?['newDay'] != dayKey(today)) return 0;
    return (deck?['newCount'] as num?)?.toInt() ?? 0;
  }

  /// Cartas de hoje: todas as vencidas + até [newPerDay] novas.
  Future<List<Flashcard>> todayQueue(String deckId, DateTime today) async {
    final cards = await _allCards(deckId);
    final due = cards.where((c) => c.schedule.isDue(today)).toList()
      ..sort((a, b) => a.schedule.due!.compareTo(b.schedule.due!));
    final newLeft = newPerDay - await _newSeenToday(deckId, today);
    final fresh = cards
        .where((c) => c.schedule.isNew)
        .take(newLeft < 0 ? 0 : newLeft);
    return [...due, ...fresh];
  }

  /// Todas as cartas do deck (para "estudar mesmo assim").
  Future<List<Flashcard>> everything(String deckId) => _allCards(deckId);

  Future<void> saveReview(
    Flashcard card,
    CardSchedule next,
    DateTime today, {
    required bool wasNew,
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
    if (wasNew) {
      final key = dayKey(today);
      final seen = await _newSeenToday(card.deckId, today);
      batch.update(_decks.doc(card.deckId), {
        'newDay': key,
        'newCount': seen + 1,
      });
    }
    await batch.commit();
  }

  /// Quantas cartas faltam hoje (por deck) e o próximo dia com revisão.
  Future<({Map<String, int> pending, DateTime? nextDue})> summary(
    DateTime today,
  ) async {
    final pending = <String, int>{};
    DateTime? nextDue;
    final day = dayOnly(today);
    for (final deck in (await _decks.get()).docs) {
      final cards = await _allCards(deck.id);
      final due = cards.where((c) => c.schedule.isDue(today)).length;
      final newLeft = newPerDay - await _newSeenToday(deck.id, today);
      final fresh = cards.where((c) => c.schedule.isNew).length;
      final count =
          due + (newLeft > 0 ? (fresh < newLeft ? fresh : newLeft) : 0);
      if (count > 0) pending[deck.id] = count;
      for (final card in cards) {
        final cardDue = card.schedule.due;
        if (cardDue != null &&
            cardDue.isAfter(day) &&
            (nextDue == null || cardDue.isBefore(nextDue))) {
          nextDue = cardDue;
        }
      }
      // Cartas novas que passaram do limite de hoje voltam amanhã.
      if (fresh > newLeft && newLeft >= 0) {
        final tomorrow = DateTime(day.year, day.month, day.day + 1);
        if (nextDue == null || tomorrow.isBefore(nextDue)) nextDue = tomorrow;
      }
    }
    return (pending: pending, nextDue: nextDue);
  }
}

/// Notificação diária "você tem flashcards para revisar".
///
/// Notificações locais não conseguem consultar o banco na hora de tocar, então
/// o app reagenda sempre que muda algo (abrir o app, terminar um estudo):
///  - ainda há cartas hoje → avisa hoje no horário escolhido (ou amanhã, se o
///    horário já passou);
///  - tudo feito hoje → avisa no próximo dia que tiver revisão.
abstract final class FlashcardReminder {
  static const _id = 0x7ffffffd;
  static const _prefKey = 'flashcardsReminderMinutes';
  static const defaultMinutes = 20 * 60;

  static Future<int> minutes() async =>
      ((await UserPreferences.reference.get()).data()?[_prefKey] as num?)
          ?.toInt() ??
      defaultMinutes;

  static Future<void> setMinutes(int value) =>
      UserPreferences.reference.set({_prefKey: value}, SetOptions(merge: true));

  static Future<void> refresh() async {
    if (kIsWeb) return;
    try {
      await AlarmService.initialize();
      await AlarmService.notifications.cancel(id: _id);
      final now = DateTime.now();
      final summary = await FlashcardRepository().summary(now);
      final total = summary.pending.values.fold(0, (a, b) => a + b);
      final at = await minutes();
      DateTime when;
      String body;
      if (total > 0) {
        when = DateTime(now.year, now.month, now.day, at ~/ 60, at % 60);
        if (!when.isAfter(now)) when = when.add(const Duration(days: 1));
        body = total == 1
            ? 'Você tem 1 flashcard para revisar hoje.'
            : 'Você tem $total flashcards para revisar hoje.';
      } else if (summary.nextDue != null) {
        final d = summary.nextDue!;
        when = DateTime(d.year, d.month, d.day, at ~/ 60, at % 60);
        body = 'Seus flashcards de hoje estão esperando.';
      } else {
        return;
      }
      await AlarmService.notifications.zonedSchedule(
        id: _id,
        title: 'Hora dos flashcards',
        body: body,
        scheduledDate: tz.TZDateTime.from(when, tz.local),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'safereen_task_reminders',
            'Lembretes de tarefas',
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
          ),
          iOS: DarwinNotificationDetails(presentSound: true),
          macOS: DarwinNotificationDetails(presentSound: true),
          windows: WindowsNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (_) {
      // Sem permissão ou sem rede: tenta de novo na próxima abertura.
    }
  }
}
