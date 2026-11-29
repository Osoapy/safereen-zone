import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'alarm_service.dart';

/// Lembrete de uma tarefa: horário e, se repetir, dias da semana (1 = seg).
class TaskReminder {
  const TaskReminder({required this.at, this.days = const []});

  final DateTime at;
  final List<int> days;

  bool get repeats => days.isNotEmpty;

  /// Ainda vai tocar? (único no futuro ou repetitivo).
  bool get isActive => repeats || at.isAfter(DateTime.now());

  static String weekdayLabel(int day) =>
      const ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'][day - 1];

  String describe() {
    String two(int value) => value.toString().padLeft(2, '0');
    final time = '${two(at.hour)}:${two(at.minute)}';
    if (repeats) {
      final which = days.length == 7
          ? 'todo dia'
          : days.map(weekdayLabel).join(', ');
      return '$time · $which';
    }
    return '${two(at.day)}/${two(at.month)} às $time';
  }
}

/// Notificações de lembrete das tarefas, com o toque padrão do aparelho.
abstract final class TaskReminders {
  static FlutterLocalNotificationsPlugin get _plugin =>
      AlarmService.notifications;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'safereen_task_reminders',
      'Lembretes de tarefas',
      channelDescription: 'Avisos no horário marcado em cada tarefa.',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      // Sem som próprio: usa o toque de notificação padrão do aparelho.
      playSound: true,
      enableVibration: true,
    ),
    iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
    macOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
    windows: WindowsNotificationDetails(),
  );

  static bool get supported => !kIsWeb;

  static int newId() => Random.secure().nextInt(0x7ffffff6) + 1;

  static Future<bool> requestPermission() => AlarmService.requestPermissions();

  static Future<void> schedule({
    required int id,
    required String title,
    required TaskReminder reminder,
  }) async {
    if (!supported) return;
    await AlarmService.initialize();
    await cancel(id);
    if (!reminder.isActive) return;
    if (!reminder.repeats) {
      await _one(id, title, reminder.at, null);
      return;
    }
    for (final day in reminder.days) {
      await _one(
        id + day,
        title,
        AlarmService.nextOccurrence(reminder.at, day),
        DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  static Future<void> _one(
    int id,
    String title,
    DateTime at,
    DateTimeComponents? repeat,
  ) => _plugin.zonedSchedule(
    id: id,
    title: title,
    body: 'Lembrete da sua lista de tarefas',
    scheduledDate: tz.TZDateTime.from(at, tz.local),
    notificationDetails: _details,
    androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    matchDateTimeComponents: repeat,
    payload: 'task:$id',
  );

  /// Cancela o lembrete único e todas as repetições possíveis.
  static Future<void> cancel(int id) async {
    if (!supported) return;
    await AlarmService.initialize();
    for (var offset = 0; offset <= 7; offset++) {
      await _plugin.cancel(id: id + offset);
    }
  }

  static TaskReminder? fromData(Map<String, dynamic> data) {
    final at = data['reminderAt'];
    if (at is! DateTime) return null;
    return TaskReminder(
      at: at,
      days: (data['reminderDays'] as List<dynamic>? ?? const []).cast<int>(),
    );
  }

  /// Reagenda os lembretes da conta neste aparelho (celular novo etc.).
  static Future<void> syncAll(Iterable<Map<String, dynamic>> tasks) async {
    if (!supported) return;
    for (final data in tasks) {
      final id = data['reminderId'] as int?;
      final reminder = fromData(data);
      if (id == null || reminder == null) continue;
      final done = data['done'] as bool? ?? false;
      try {
        if (done && !reminder.repeats) {
          await cancel(id);
        } else {
          await schedule(
            id: id,
            title: data['title'] as String? ?? 'Tarefa',
            reminder: reminder,
          );
        }
      } catch (_) {
        // Um lembrete inválido não impede os outros.
      }
    }
  }
}
