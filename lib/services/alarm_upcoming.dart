import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'offline_write.dart';

/// Próximo alarme agendado no aparelho.
class UpcomingAlarm {
  const UpcomingAlarm({
    required this.nativeId,
    required this.title,
    required this.at,
  });

  final int nativeId;
  final String title;
  final DateTime at;

  Duration get remaining => at.difference(DateTime.now());

  /// Dentro da janela de aviso (2 h antes, como o relógio do Android).
  bool get isSoon =>
      remaining > Duration.zero && remaining <= AlarmUpcoming.lead;
}

/// Aviso de "alarme próximo" e o botão "Desativar" (pula só esta vez).
///
/// O nativo guarda as ocorrências puladas pela notificação até o app passar
/// isso para a conta: alarme único fica desligado, repetitivo ganha
/// `skipUntil` (o mesmo "pular a próxima" da tela de alarmes).
abstract final class AlarmUpcoming {
  static const lead = Duration(hours: 2);
  static const _native = MethodChannel('safereen/alarm');
  static final _changes = StreamController<void>.broadcast();
  static bool _listening = false;

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  /// Dispara quando o usuário pula um alarme pela notificação.
  static Stream<void> get changes {
    if (!_listening && isSupported) {
      _listening = true;
      _native.setMethodCallHandler((call) async {
        if (call.method == 'skipsChanged') {
          await reconcile();
          _changes.add(null);
        }
      });
    }
    return _changes.stream;
  }

  static Future<UpcomingAlarm?> next() async {
    if (!isSupported) return null;
    try {
      final data = await _native.invokeMapMethod<String, dynamic>('upcoming');
      if (data == null) return null;
      return UpcomingAlarm(
        nativeId: data['id'] as int,
        title: data['title'] as String? ?? 'Alarme',
        at: DateTime.fromMillisecondsSinceEpoch(
          (data['triggerAt'] as num).toInt(),
        ),
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Desativa só a próxima vez que [alarm] tocaria.
  static Future<void> skip(UpcomingAlarm alarm) async {
    await _native.invokeMethod('skipNext', {'id': alarm.nativeId});
    await reconcile();
    _changes.add(null);
  }

  /// Passa para a conta as ocorrências puladas no aparelho.
  static Future<void> reconcile() async {
    if (!isSupported) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final raw =
        await _native.invokeMapMethod<String, dynamic>('pendingSkips') ??
        const {};
    if (raw.isEmpty) return;
    final alarms = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('alarms')
        .get();
    final known = [
      for (final doc in alarms.docs)
        if (doc.data()['notificationId'] is int)
          (
            ref: doc.reference,
            id: doc.data()['notificationId'] as int,
            days: (doc.data()['repeatDays'] as List<dynamic>? ?? const [])
                .cast<int>(),
          ),
    ];
    for (final entry in raw.entries) {
      final nativeId = int.tryParse(entry.key);
      if (nativeId == null) continue;
      final at = DateTime.fromMillisecondsSinceEpoch(
        (entry.value as num).toInt(),
      );
      final match = matchSkip(nativeId, [
        for (final alarm in known) (id: alarm.id, days: alarm.days),
      ]);
      if (match != null) {
        final ref = known[match].ref;
        await ref
            .update(
              known[match].days.isEmpty
                  ? {'enabled': false, 'skipUntil': FieldValue.delete()}
                  : {'enabled': true, 'skipUntil': Timestamp.fromDate(at)},
            )
            .orQueued();
      }
      await _native.invokeMethod('clearSkip', {'id': nativeId});
    }
  }

  /// Índice do alarme da conta dono do id nativo: alarme único usa o próprio
  /// id; repetitivo agenda um id por dia da semana (id + dia, 1..7).
  @visibleForTesting
  static int? matchSkip(int nativeId, List<({int id, List<int> days})> alarms) {
    for (var i = 0; i < alarms.length; i++) {
      if (alarms[i].days.isEmpty && alarms[i].id == nativeId) return i;
    }
    for (var i = 0; i < alarms.length; i++) {
      final day = nativeId - alarms[i].id;
      if (alarms[i].days.contains(day)) return i;
    }
    return null;
  }

  /// "1 h 05 min", "12 min", "menos de 1 min".
  static String formatRemaining(Duration value) {
    final minutes = (value.inSeconds / 60).ceil();
    if (minutes < 1) return 'menos de 1 min';
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    return rest == 0
        ? '$hours h'
        : '$hours h ${rest.toString().padLeft(2, '0')} min';
  }
}
