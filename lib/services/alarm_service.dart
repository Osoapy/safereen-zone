import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

abstract final class AlarmService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized || kIsWeb) return;

    tz_data.initializeTimeZones();
    final timezone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(timezone.identifier));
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
    await _plugin.initialize(settings: settings);
    _initialized = true;
  }

  static Future<bool> requestPermissions() async {
    if (kIsWeb) return false;
    await initialize();

    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return false;
      final notifications =
          await android.requestNotificationsPermission() ?? false;
      if (!notifications) return false;
      return await android.requestExactAlarmsPermission() ?? false;
    }

    if (Platform.isIOS) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }

    if (Platform.isMacOS) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                MacOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }

    return true;
  }

  static Future<void> schedule({
    required int id,
    required String title,
    required DateTime dateTime,
    List<int> repeatDays = const [],
  }) async {
    if (kIsWeb) {
      throw UnsupportedError('Alarmes locais não estão disponíveis na web.');
    }
    if (repeatDays.isEmpty && !dateTime.isAfter(DateTime.now())) {
      throw ArgumentError.value(dateTime, 'dateTime', 'Precisa ser no futuro.');
    }
    await initialize();
    if (repeatDays.any((day) => day < 1 || day > 7) ||
        repeatDays.toSet().length != repeatDays.length) {
      throw ArgumentError.value(repeatDays, 'repeatDays');
    }
    if (repeatDays.isNotEmpty) {
      try {
        for (final day in repeatDays) {
          final next = nextOccurrence(dateTime, day);
          await _scheduleOne(
            id: id + day,
            title: title,
            dateTime: next,
            repeat: DateTimeComponents.dayOfWeekAndTime,
          );
        }
      } catch (_) {
        await cancel(id, repeatDays: repeatDays);
        rethrow;
      }
      return;
    }
    await _scheduleOne(id: id, title: title, dateTime: dateTime);
  }

  static DateTime nextOccurrence(DateTime time, int weekday, [DateTime? from]) {
    final now = from ?? DateTime.now();
    var result = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    result = DateTime(
      now.year,
      now.month,
      now.day + (weekday - result.weekday) % 7,
      time.hour,
      time.minute,
    );
    if (!result.isAfter(now)) {
      result = DateTime(
        result.year,
        result.month,
        result.day + 7,
        time.hour,
        time.minute,
      );
    }
    return result;
  }

  static Future<void> _scheduleOne({
    required int id,
    required String title,
    required DateTime dateTime,
    DateTimeComponents? repeat,
    bool useCustomSound = true,
  }) async {
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: 'Seu alarme está tocando.',
        scheduledDate: tz.TZDateTime.from(dateTime, tz.local),
        notificationDetails: NotificationDetails(
          android: useCustomSound
              ? const AndroidNotificationDetails(
                  'safereen_alarm_channel_v2',
                  'Alarmes',
                  channelDescription:
                      'Alarmes com a música escolhida no aplicativo.',
                  importance: Importance.max,
                  priority: Priority.max,
                  category: AndroidNotificationCategory.alarm,
                  playSound: true,
                  sound: RawResourceAndroidNotificationSound(
                    'safereen_alarm_v2',
                  ),
                  audioAttributesUsage: AudioAttributesUsage.alarm,
                  enableVibration: true,
                )
              : const AndroidNotificationDetails(
                  'safereen_alarm_default_channel',
                  'Alarmes',
                  channelDescription: 'Alarmes com som padrão do Android.',
                  importance: Importance.max,
                  priority: Priority.max,
                  category: AndroidNotificationCategory.alarm,
                  playSound: true,
                  audioAttributesUsage: AudioAttributesUsage.alarm,
                  enableVibration: true,
                ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
          macOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
          windows: WindowsNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: repeat,
        payload: id.toString(),
      );
    } on PlatformException catch (error) {
      if (!Platform.isAndroid ||
          !useCustomSound ||
          error.code != 'invalid_sound') {
        rethrow;
      }
      await _scheduleOne(
        id: id,
        title: title,
        dateTime: dateTime,
        repeat: repeat,
        useCustomSound: false,
      );
    }
  }

  static Future<void> cancel(int id, {List<int> repeatDays = const []}) async {
    if (kIsWeb) return;
    await initialize();
    if (repeatDays.isEmpty) {
      await _plugin.cancel(id: id);
    } else {
      for (final day in repeatDays) {
        await _plugin.cancel(id: id + day);
      }
    }
  }
}
