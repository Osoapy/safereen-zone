import 'package:cloud_firestore/cloud_firestore.dart';

import '../notes/note.dart';
import 'alarm_service.dart';
import 'task_reminders.dart';

/// O que a conta diz que deve estar agendado no aparelho.
///
/// `expected` é null quando a resposta veio do cache: sem internet ele pode
/// estar incompleto, e só o servidor autoriza cancelar o que sobrou.
typedef AccountSchedule = ({
  List<Map<String, dynamic>> data,
  Set<int>? expected,
});

/// Lê da conta os alarmes, timers e lembretes, para sincronizar o aparelho.
class AccountSync {
  const AccountSync(this._account);

  /// Documento users/{uid}.
  final DocumentReference<Map<String, dynamic>> _account;

  Future<AccountSchedule> alarms(DateTime now) async {
    final alarms = await _account.collection('alarms').get();
    final timers = await _account.collection('timers').get();
    final data = [
      for (final doc in alarms.docs)
        {
          ...doc.data(),
          'scheduledAt': (doc.data()['scheduledAt'] as Timestamp?)?.toDate(),
          'skipUntil': (doc.data()['skipUntil'] as Timestamp?)?.toDate(),
        },
    ];
    if (alarms.metadata.isFromCache || timers.metadata.isFromCache) {
      return (data: data, expected: null);
    }
    return (
      data: data,
      expected: {
        for (final alarm in data) ...AlarmService.expectedIds(alarm, now),
        for (final doc in timers.docs)
          if ((doc.data()['endsAt'] as Timestamp?)?.toDate().isAfter(now) ??
              false)
            (doc.data()['alarmId'] as num).toInt(),
      },
    );
  }

  Future<AccountSchedule> reminders() async {
    final tasks = await _account
        .collection('tasks')
        .where('reminderId', isNull: false)
        .get();
    final notes = await _account
        .collection('notes')
        .where('reminderId', isNull: false)
        .get();
    final data = [
      for (final doc in notes.docs)
        // Nota na lixeira não avisa.
        if (doc.data()['trashedAt'] == null) Note.fromDoc(doc).reminderData,
      for (final doc in tasks.docs)
        {
          ...doc.data(),
          'reminderAt': (doc.data()['reminderAt'] as Timestamp?)?.toDate(),
        },
    ];
    return (
      data: data,
      expected: tasks.metadata.isFromCache || notes.metadata.isFromCache
          ? null
          : {for (final task in data) ...TaskReminders.expectedIds(task)},
    );
  }
}
