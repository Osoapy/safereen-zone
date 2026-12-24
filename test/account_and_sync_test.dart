import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/screens/journal_page.dart';
import 'package:safereen_zone/services/account_data.dart';
import 'package:safereen_zone/services/alarm_service.dart';
import 'package:safereen_zone/services/offline_write.dart';
import 'package:safereen_zone/services/task_reminders.dart';

void main() {
  test('excluir a conta cobre todas as coleções usadas no código', () {
    final used = <String>{};
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      for (final match in RegExp(
        r"\.collection\(\s*'(\w+)'",
      ).allMatches(file.readAsStringSync())) {
        used.add(match.group(1)!);
      }
    }
    final covered = {
      'users',
      'rpg',
      'campaigns',
      'sharedNotes', // raízes, tratadas em AccountData.delete
      ...AccountData.collections,
      ...AccountData.children.values.expand((names) => names),
    };
    expect(used, contains('journalEntries'));
    expect(used.difference(covered), isEmpty);
  });

  group('orQueued', () {
    test('sem internet, segue em frente depois do prazo', () async {
      final never = Completer<void>().future;
      await never.orQueued(const Duration(milliseconds: 10));
    });

    test('funciona com Future que devolve valor', () async {
      final Future<void> never = Completer<int>().future;
      await never.orQueued(const Duration(milliseconds: 10));
    });

    test('repassa o erro do servidor', () {
      expect(
        Future<void>.error(StateError('negado')).orQueued(),
        throwsStateError,
      );
    });
  });

  test('ids esperados de alarmes ignoram desligados e passados', () {
    final now = DateTime(2026, 12, 24, 12);
    Map<String, dynamic> alarm(
      DateTime at, {
      bool enabled = true,
      List<int> days = const [],
    }) => {
      'notificationId': 100,
      'scheduledAt': at,
      'enabled': enabled,
      'repeatDays': days,
    };
    final future = DateTime(2026, 12, 25);
    final past = DateTime(2026, 12, 20);
    expect(AlarmService.expectedIds(alarm(future), now), {100});
    expect(AlarmService.expectedIds(alarm(past), now), isEmpty);
    expect(AlarmService.expectedIds(alarm(past, days: [1, 7]), now), {
      101,
      107,
    });
    expect(
      AlarmService.expectedIds(alarm(future, enabled: false), now),
      isEmpty,
    );
  });

  test('ids esperados de lembretes ignoram tarefas concluídas', () {
    final at = DateTime.now().add(const Duration(days: 1));
    final task = {'reminderId': 50, 'reminderAt': at};
    expect(TaskReminders.expectedIds(task), {50});
    expect(TaskReminders.expectedIds({...task, 'done': true}), isEmpty);
    expect(
      TaskReminders.expectedIds({
        ...task,
        'done': true,
        'reminderDays': [2],
      }),
      {52},
    );
  });

  test('diário mantém dois registros do mesmo dia, o mais novo antes', () {
    final day = Timestamp.fromDate(DateTime(2026, 12, 24));
    final before = Timestamp.fromDate(DateTime(2026, 12, 23));
    Timestamp hour(int h) => Timestamp.fromDate(DateTime(2026, 12, 24, h));
    final entries = <Map<String, dynamic>>[
      {'id': 'ontem', 'entryDate': before, 'createdAt': hour(20)},
      {'id': 'manhã', 'entryDate': day, 'createdAt': hour(8)},
      {'id': 'noite', 'entryDate': day, 'createdAt': hour(21)},
      {'id': 'agora', 'entryDate': day, 'createdAt': null},
    ];
    expect(sortJournalEntries(entries, (e) => e).map((e) => e['id']), [
      'agora',
      'noite',
      'manhã',
      'ontem',
    ]);
  });
}
