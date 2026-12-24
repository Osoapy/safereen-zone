import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'day_key.dart';
import 'local_store.dart';
import 'offline_write.dart';

enum FocusPhase { focus, rest }

/// Estado do Pomodoro. Fica gravado no aparelho com o horário previsto do fim:
/// se o Android fechar o app, a sessão é contada na próxima abertura, no dia
/// em que terminou.
@immutable
class FocusState {
  const FocusState({
    this.uid = '',
    this.phase = FocusPhase.focus,
    this.focusMinutes = 25,
    this.restMinutes = 5,
    this.endsAt,
    this.pausedLeft,
  });

  factory FocusState.fromJson(Map<String, dynamic> json) => FocusState(
    uid: json['uid'] as String? ?? '',
    phase: json['phase'] == 'rest' ? FocusPhase.rest : FocusPhase.focus,
    focusMinutes: (json['focus'] as num?)?.toInt() ?? 25,
    restMinutes: (json['rest'] as num?)?.toInt() ?? 5,
    endsAt: json['endsAt'] is int
        ? DateTime.fromMillisecondsSinceEpoch(json['endsAt'] as int)
        : null,
    pausedLeft: json['leftMs'] is int
        ? Duration(milliseconds: json['leftMs'] as int)
        : null,
  );

  final String uid;
  final FocusPhase phase;
  final int focusMinutes;
  final int restMinutes;

  /// Rodando: quando termina.
  final DateTime? endsAt;

  /// Pausado: quanto falta.
  final Duration? pausedLeft;

  bool get running => endsAt != null;

  Duration get length =>
      Duration(minutes: phase == FocusPhase.focus ? focusMinutes : restMinutes);

  Duration left(DateTime now) {
    final end = endsAt;
    if (end == null) return pausedLeft ?? length;
    final left = end.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  bool finished(DateTime now) => endsAt != null && !endsAt!.isAfter(now);

  Map<String, dynamic> toJson() => {
    'uid': uid,
    'phase': phase.name,
    'focus': focusMinutes,
    'rest': restMinutes,
    'endsAt': ?endsAt?.millisecondsSinceEpoch,
    'leftMs': ?pausedLeft?.inMilliseconds,
  };

  FocusState start(DateTime now) => _with(endsAt: now.add(left(now)));

  FocusState pause(DateTime now) => _with(pausedLeft: left(now));

  FocusState reset() => _with();

  FocusState switchTo(FocusPhase phase) => _with(phase: phase);

  FocusState withLengths(int focus, int rest) =>
      _with(focusMinutes: focus, restMinutes: rest);

  FocusState _with({
    FocusPhase? phase,
    int? focusMinutes,
    int? restMinutes,
    DateTime? endsAt,
    Duration? pausedLeft,
  }) => FocusState(
    uid: uid,
    phase: phase ?? this.phase,
    focusMinutes: focusMinutes ?? this.focusMinutes,
    restMinutes: restMinutes ?? this.restMinutes,
    endsAt: endsAt,
    pausedLeft: pausedLeft,
  );
}

abstract final class FocusTimer {
  static const _key = 'focus';

  static FocusState read(String uid) {
    final json = LocalStore.get<Map<String, dynamic>>(_key);
    final state = json == null ? null : FocusState.fromJson(json);
    return state != null && state.uid == uid ? state : FocusState(uid: uid);
  }

  static Future<void> save(FocusState state) =>
      LocalStore.set(_key, state.toJson());

  /// Conta a sessão se ela já terminou e passa para a próxima fase. Devolve a
  /// fase que acabou, ou null se ainda não acabou.
  static Future<FocusPhase?> settle(
    DocumentReference<Map<String, dynamic>> account, [
    DateTime? now,
  ]) async {
    final state = read(account.id);
    if (!state.finished(now ?? DateTime.now())) return null;
    // Troca de fase antes de esperar qualquer coisa: a tela e a abertura do
    // app podem chamar juntas, e a sessão só pode contar uma vez.
    final next = state.switchTo(
      state.phase == FocusPhase.focus ? FocusPhase.rest : FocusPhase.focus,
    );
    final saved = save(next);
    if (state.phase == FocusPhase.focus) {
      await account.collection('focus').doc(dayKey(state.endsAt!)).set({
        'sessions': FieldValue.increment(1),
        'minutes': FieldValue.increment(state.focusMinutes),
      }, SetOptions(merge: true)).orQueued();
    }
    await saved;
    return state.phase;
  }
}
