import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

abstract final class NotificationService {
  static final plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> initialize() async {
    if (_ready || kIsWeb) return;
    tz_data.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
    }
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
      macOS: DarwinInitializationSettings(),
      linux: LinuxInitializationSettings(defaultActionName: 'Abrir'),
      windows: WindowsInitializationSettings(
        appName: 'Safereen Zone',
        appUserModelId: 'Safereen.Zone',
        guid: '5be1953c-6e11-4de8-89cd-a3cf9a524c73',
      ),
    );
    await plugin.initialize(settings: settings);
    _ready = true;
  }

  static Future<bool> requestPermissions() async {
    if (kIsWeb) return false;
    await initialize();
    if (Platform.isAndroid) {
      final android = plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final notifications =
          await android?.requestNotificationsPermission() ?? true;
      final exact = await android?.requestExactAlarmsPermission() ?? true;
      return notifications && exact;
    }
    if (Platform.isIOS) {
      return await plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }
    if (Platform.isMacOS) {
      return await plugin
              .resolvePlatformSpecificImplementation<
                MacOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }
    return true;
  }

  static int notificationId(String taskId, int index) =>
      (taskId.hashCode.abs() % 1000000) * 100 + index;

  static Future<void> scheduleTask({
    required String taskId,
    required String title,
    required List<DateTime> reminders,
  }) async {
    if (kIsWeb) return;
    await initialize();
    await cancelTask(taskId, count: 100);
    for (var index = 0; index < reminders.length; index++) {
      final date = reminders[index];
      if (!date.isAfter(DateTime.now())) continue;
      await plugin.zonedSchedule(
        id: notificationId(taskId, index),
        title: 'Tarefa importante',
        body: title,
        scheduledDate: tz.TZDateTime.from(date, tz.local),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'urgent_tasks',
            'Tarefas urgentes',
            channelDescription: 'Lembretes importantes de tarefas agendadas',
            importance: Importance.max,
            priority: Priority.max,
            playSound: true,
            enableVibration: true,
            category: AndroidNotificationCategory.reminder,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            interruptionLevel: InterruptionLevel.timeSensitive,
          ),
          macOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
          windows: WindowsNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: taskId,
      );
    }
  }

  static Future<void> cancelTask(String taskId, {int count = 100}) async {
    if (kIsWeb) return;
    await initialize();
    for (var index = 0; index < count; index++) {
      await plugin.cancel(id: notificationId(taskId, index));
    }
  }
}
