import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Como um alarme toca (só no Android).
class AlarmOptions {
  const AlarmOptions({
    this.gradual = false,
    this.snoozeMinutes = 10,
    this.challenge = false,
  });

  factory AlarmOptions.fromData(Map<String, dynamic>? data) => AlarmOptions(
    gradual: data?['gradual'] == true,
    snoozeMinutes: (data?['snoozeMinutes'] as num?)?.toInt() ?? 10,
    challenge: data?['challenge'] == true,
  );

  /// O volume sobe aos poucos.
  final bool gradual;

  /// 0 = sem soneca.
  final int snoozeMinutes;

  /// Só desliga depois de resolver contas.
  final bool challenge;

  AlarmOptions copyWith({bool? gradual, int? snoozeMinutes, bool? challenge}) =>
      AlarmOptions(
        gradual: gradual ?? this.gradual,
        snoozeMinutes: snoozeMinutes ?? this.snoozeMinutes,
        challenge: challenge ?? this.challenge,
      );

  Map<String, dynamic> toData() => {
    'gradual': gradual,
    'snoozeMinutes': snoozeMinutes,
    'challenge': challenge,
  };
}

/// Alarmes locais.
///
/// No Android o agendamento é nativo (canal `safereen/alarm`): usa
/// AlarmManager.setAlarmClock() e um serviço em primeiro plano que toca no
/// stream de ALARME (USAGE_ALARM), para funcionar no Não Perturbe
/// "somente alarmes", no modo silencioso e com o volume de mídia zerado.
/// Nas outras plataformas continua via flutter_local_notifications.
abstract final class AlarmService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static const _native = MethodChannel('safereen/alarm');
  static bool _initialized = false;

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  /// Plugin de notificações compartilhado (lembretes de tarefas também usam).
  static FlutterLocalNotificationsPlugin get notifications => _plugin;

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
      if (await canScheduleExactAlarms()) return true;
      await _native.invokeMethod('openExactAlarmSettings');
      return false;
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

  /// Alarmes que vieram da conta (celular novo, reinstalação) não passam pela
  /// tela que pede a permissão; sem ela, o aviso de alarme próximo não aparece.
  static Future<void> ensureNotifications() async {
    if (!_isAndroid) return;
    await initialize();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (await android?.areNotificationsEnabled() == false) {
      await android?.requestNotificationsPermission();
    }
  }

  static Future<bool> canScheduleExactAlarms() async =>
      !_isAndroid ||
      (await _native.invokeMethod<bool>('canScheduleExactAlarms') ?? false);

  /// Android 14+: abrir a tela do alarme por cima da tela de bloqueio exige
  /// a permissão "notificações em tela cheia".
  static Future<bool> canUseFullScreen() async =>
      !_isAndroid ||
      (await _native.invokeMethod<bool>('canUseFullScreenIntent') ?? true);

  /// A conta mestre usa a música do repositório; as outras, o som padrão.
  static Future<void> setMasterSound(bool master) async {
    if (!_isAndroid) return;
    await _native.invokeMethod('setMasterSound', {'master': master});
  }

  /// Nome do arquivo escolhido pelo usuário, ou null se usa o padrão.
  static Future<String?> customSoundName() async =>
      _isAndroid ? _native.invokeMethod<String>('getCustomSound') : null;

  /// Abre o seletor de arquivos e usa o áudio escolhido como alarme.
  /// Retorna o nome, ou null se cancelou.
  static Future<String?> pickCustomSound() async {
    final file = await FilePicker.pickFile(type: FileType.audio);
    if (file == null) return null;
    final size = await file.length();
    if (size != null && size > 30 * 1024 * 1024) {
      throw StateError('Arquivo grande demais (máx. 30 MB).');
    }
    await _native.invokeMethod('setCustomSound', {
      'bytes': await file.readAsBytes(),
      'name': file.name,
    });
    return file.name;
  }

  static Future<void> clearCustomSound() =>
      _native.invokeMethod('clearCustomSound');

  /// Permissão "Sobrepor a outros apps": deixa a tela do alarme abrir por
  /// cima do que você estiver usando, sem precisar abrir o app.
  static Future<bool> canDrawOverlays() async =>
      !_isAndroid ||
      (await _native.invokeMethod<bool>('canDrawOverlays') ?? true);

  static Future<void> openOverlaySettings() =>
      _native.invokeMethod('openOverlaySettings');

  static Future<void> openFullScreenSettings() =>
      _native.invokeMethod('openFullScreenIntentSettings');

  /// Ids agendados agora no aparelho (alarmes e timers, sem os adiamentos).
  static Future<Set<int>> scheduledIds() async {
    if (!_isAndroid) return const {};
    final ids = await _native.invokeListMethod<int>('scheduledIds');
    return {...?ids};
  }

  /// Ids que um alarme da conta deve ter agendados: um só, ou um por dia da
  /// semana se repetir. Vazio se está desligado ou já passou.
  static Set<int> expectedIds(Map<String, dynamic> data, DateTime now) {
    final id = data['notificationId'] as int?;
    final at = data['scheduledAt'] as DateTime?;
    if (id == null || at == null || data['enabled'] != true) return const {};
    final days = (data['repeatDays'] as List<dynamic>? ?? const []).cast<int>();
    if (days.isNotEmpty) return {for (final day in days) id + day};
    return at.isAfter(now) ? {id} : const {};
  }

  /// Cancela o que estava em [scheduled] e a conta não tem mais: alarmes
  /// desligados, editados ou excluídos em outro celular.
  static Future<void> cancelStale({
    required Set<int> scheduled,
    required Set<int> expected,
  }) async {
    for (final id in scheduled.difference(expected)) {
      await cancel(id);
    }
  }

  /// Tira do aparelho todos os alarmes, timers e lembretes. Usado ao sair da
  /// conta; nunca lança, para não impedir a saída.
  static Future<void> clearDevice() async {
    if (kIsWeb) return;
    try {
      if (_isAndroid) await _native.invokeMethod('cancelAll');
    } catch (error) {
      debugPrint('Falha ao cancelar os alarmes: $error');
    }
    try {
      await initialize();
      if (Platform.isWindows || Platform.isLinux) {
        await _plugin.cancelAll();
      } else {
        // Mantém os avisos já na tela (ex.: a notificação do modo banco).
        await _plugin.cancelAllPendingNotifications();
      }
    } catch (error) {
      debugPrint('Falha ao cancelar os lembretes: $error');
    }
  }

  /// Reagenda no aparelho os alarmes salvos na conta. Chamado ao abrir o app:
  /// cobre celular novo, reinstalação e a migração do agendamento antigo.
  static Future<void> syncAll(Iterable<Map<String, dynamic>> alarms) async {
    if (!_isAndroid) return;
    await initialize();
    final list = alarms.toList();
    // Versões antigas agendavam os alarmes pelo plugin (som de notificação).
    // Cancela só esses ids: o plugin agora também guarda os lembretes de
    // tarefas, que não podem ser apagados aqui.
    for (final data in list) {
      final id = data['notificationId'] as int?;
      if (id == null) continue;
      for (var offset = 0; offset <= 7; offset++) {
        await _plugin.cancel(id: id + offset);
      }
    }
    if (!await canScheduleExactAlarms()) return;
    for (final data in list) {
      final id = data['notificationId'] as int?;
      final dateTime = data['scheduledAt'] as DateTime?;
      final repeatDays = (data['repeatDays'] as List<dynamic>? ?? const [])
          .cast<int>();
      if (id == null || dateTime == null || data['enabled'] != true) continue;
      if (repeatDays.isEmpty && !dateTime.isAfter(DateTime.now())) continue;
      try {
        await schedule(
          id: id,
          title: data['title'] as String? ?? 'Alarme',
          dateTime: dateTime,
          repeatDays: repeatDays,
          skipUntil: data['skipUntil'] as DateTime?,
          options: AlarmOptions.fromData(data),
        );
      } catch (_) {
        // Um alarme com dados inválidos não impede os outros.
      }
    }
  }

  static Future<void> schedule({
    required int id,
    required String title,
    required DateTime dateTime,
    List<int> repeatDays = const [],
    DateTime? skipUntil,
    AlarmOptions options = const AlarmOptions(),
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
        // "Pular a próxima": ignora ocorrências até skipUntil (inclusive).
        final from = skipUntil != null && skipUntil.isAfter(DateTime.now())
            ? skipUntil
            : null;
        for (final day in repeatDays) {
          final next = nextOccurrence(dateTime, day, from);
          await _scheduleOne(
            id: id + day,
            title: title,
            dateTime: next,
            repeat: DateTimeComponents.dayOfWeekAndTime,
            options: options,
          );
        }
      } catch (_) {
        await cancel(id, repeatDays: repeatDays);
        rethrow;
      }
      return;
    }
    await _scheduleOne(
      id: id,
      title: title,
      dateTime: dateTime,
      options: options,
    );
  }

  /// Quando o alarme toca de novo, ou null se está desligado ou já passou.
  static DateTime? nextRing(Map<String, dynamic> data, DateTime now) {
    final at = data['scheduledAt'] as DateTime?;
    if (at == null || data['enabled'] != true) return null;
    final days = (data['repeatDays'] as List<dynamic>? ?? const []).cast<int>();
    if (days.isEmpty) return at.isAfter(now) ? at : null;
    final skip = data['skipUntil'] as DateTime?;
    return nextRepeat(at, days, skip != null && skip.isAfter(now) ? skip : now);
  }

  /// Ordem da lista: os que vão tocar (o mais próximo antes), depois os
  /// desligados e, no fim, os de uma vez só que já passaram.
  static int compareForList(
    Map<String, dynamic> a,
    Map<String, dynamic> b,
    DateTime now,
  ) {
    (int, DateTime) rank(Map<String, dynamic> data) {
      final ring = nextRing(data, now);
      if (ring != null) return (0, ring);
      final off = nextRing({...data, 'enabled': true}, now);
      if (off != null) return (1, off);
      return (2, data['scheduledAt'] as DateTime? ?? DateTime(0));
    }

    final (groupA, timeA) = rank(a);
    final (groupB, timeB) = rank(b);
    if (groupA != groupB) return groupA.compareTo(groupB);
    // Entre os que já passaram, o mais recente vem antes.
    return groupA == 2 ? timeB.compareTo(timeA) : timeA.compareTo(timeB);
  }

  /// Próxima vez que um alarme repetitivo tocaria.
  static DateTime nextRepeat(DateTime time, List<int> days, [DateTime? from]) =>
      days
          .map((day) => nextOccurrence(time, day, from))
          .reduce((a, b) => a.isBefore(b) ? a : b);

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
    AlarmOptions options = const AlarmOptions(),
  }) async {
    if (_isAndroid) {
      await _native.invokeMethod('schedule', {
        'id': id,
        'title': title,
        'triggerAt': dateTime.millisecondsSinceEpoch,
        'weekly': repeat != null,
        ...options.toData(),
      });
      return;
    }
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
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
          macOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
          windows: const WindowsNotificationDetails(),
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
    if (_isAndroid) {
      for (final target
          in repeatDays.isEmpty
              ? [id]
              : [for (final day in repeatDays) id + day]) {
        await _native.invokeMethod('cancel', {'id': target});
      }
      return;
    }
    if (repeatDays.isEmpty) {
      await _plugin.cancel(id: id);
    } else {
      for (final day in repeatDays) {
        await _plugin.cancel(id: id + day);
      }
    }
  }
}
