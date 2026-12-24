import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/alarm_service.dart';
import '../services/user_preferences.dart';
import '../theme/app_colors.dart';
import '../widgets/motion.dart';
import '../widgets/upcoming_alarm_banner.dart';
import '../services/offline_write.dart';
import '../widgets/dispose_after_close.dart';
import '../widgets/notice.dart';
import '../widgets/undo.dart';

class AlarmsPage extends StatefulWidget {
  const AlarmsPage({super.key});

  @override
  State<AlarmsPage> createState() => _AlarmsPageState();
}

class _AlarmsPageState extends State<AlarmsPage> {
  static const _weekdays = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
  late final CollectionReference<Map<String, dynamic>> _alarms;
  late final _stream = _alarms.orderBy('scheduledAt').snapshots();
  bool _saving = false;
  bool _fullScreenAllowed = true;
  bool _overlayAllowed = true;
  String? _customSound;
  AppLifecycleListener? _lifecycle;
  Timer? _ticker;

  Future<void> _refreshFullScreen() async {
    final allowed = await AlarmService.canUseFullScreen();
    final overlay = await AlarmService.canDrawOverlays();
    if (mounted) {
      setState(() {
        _fullScreenAllowed = allowed;
        _overlayAllowed = overlay;
      });
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _ticker?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _alarms = FirebaseFirestore.instance
        .collection('users')
        .doc(FirebaseAuth.instance.currentUser!.uid)
        .collection('alarms');
    // Um alarme que toca com a tela aberta muda de lugar na lista.
    _ticker = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await AlarmService.initialize();
      _lifecycle = AppLifecycleListener(onResume: _refreshFullScreen);
      if (!kIsWeb) {
        await _refreshFullScreen();
        final sound = await AlarmService.customSoundName();
        if (mounted) setState(() => _customSound = sound);
      }
    } catch (error) {
      _showMessage('Não foi possível inicializar os alarmes: $error');
    }
  }

  Future<void> _chooseSound() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.softCream,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.folder_open_rounded),
              title: const Text('Escolher arquivo do celular'),
              subtitle: const Text('MP3, M4A, OGG, WAV…'),
              onTap: () => Navigator.pop(context, 'pick'),
            ),
            if (_customSound != null)
              ListTile(
                leading: const Icon(Icons.restore_rounded),
                title: const Text('Voltar ao som padrão'),
                onTap: () => Navigator.pop(context, 'default'),
              ),
          ],
        ),
      ),
    );
    if (action == null) return;
    try {
      if (action == 'pick') {
        final name = await AlarmService.pickCustomSound();
        if (name == null) return;
        if (mounted) setState(() => _customSound = name);
      } else {
        await AlarmService.clearCustomSound();
        if (mounted) setState(() => _customSound = null);
      }
    } catch (error) {
      _showMessage('Não foi possível usar esse arquivo: $error');
    }
  }

  void _showMessage(String message) {
    if (mounted) showNotice(context, message);
  }

  Future<DateTime?> _pickDateTime(
    BuildContext context,
    DateTime initialDateTime,
  ) async {
    final now = DateTime.now();
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDateTime.isBefore(now)
          ? DateTime(now.year, now.month, now.day)
          : DateTime(
              initialDateTime.year,
              initialDateTime.month,
              initialDateTime.day,
            ),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
    );
    if (pickedDate == null || !context.mounted) return null;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initialDateTime),
    );
    if (pickedTime == null) return null;
    return DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );
  }

  /// Próximo horário futuro com a mesma hora/minuto (hoje ou amanhã).
  static DateTime _nextAt(DateTime time) {
    final now = DateTime.now();
    var next = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    if (!next.isAfter(now)) {
      next = DateTime(now.year, now.month, now.day + 1, time.hour, time.minute);
    }
    return next;
  }

  /// Cria um alarme ou edita um existente (inclusive os que já passaram).
  Future<void> _openEditor([
    QueryDocumentSnapshot<Map<String, dynamic>>? existing,
  ]) async {
    if (kIsWeb) {
      _showMessage('Alarmes locais estão disponíveis no aplicativo Android.');
      return;
    }
    final permitted = await AlarmService.requestPermissions();
    if (!mounted) return;
    if (!permitted) {
      _showMessage(
        'Permita notificações e alarmes exatos nas configurações do Android.',
      );
      return;
    }

    final data = existing?.data();
    final oldId = data?['notificationId'] as int?;
    final oldDays = (data?['repeatDays'] as List<dynamic>? ?? const [])
        .cast<int>();
    final oldTime = (data?['scheduledAt'] as Timestamp?)?.toDate();
    final title = TextEditingController(
      text: data?['title'] as String? ?? 'Alarme',
    );
    var scheduledAt = oldTime == null
        ? DateTime.now().add(const Duration(minutes: 5))
        : oldDays.isEmpty && !oldTime.isAfter(DateTime.now())
        ? _nextAt(oldTime)
        : oldTime;
    var repeatDays = oldDays.toSet();
    var options = AlarmOptions.fromData(data);
    var saving = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.softCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            22,
            22,
            22,
            MediaQuery.viewInsetsOf(context).bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing == null ? 'Novo alarme' : 'Editar alarme',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: title,
                  autofocus: existing == null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Nome do alarme',
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () async {
                    if (repeatDays.isEmpty) {
                      final picked = await _pickDateTime(context, scheduledAt);
                      if (picked != null) {
                        setSheetState(() => scheduledAt = picked);
                      }
                    } else {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay.fromDateTime(scheduledAt),
                      );
                      if (picked != null) {
                        setSheetState(
                          () => scheduledAt = DateTime(
                            scheduledAt.year,
                            scheduledAt.month,
                            scheduledAt.day,
                            picked.hour,
                            picked.minute,
                          ),
                        );
                      }
                    }
                  },
                  icon: Icon(
                    repeatDays.isEmpty
                        ? Icons.calendar_month_rounded
                        : Icons.access_time_rounded,
                  ),
                  label: Text(
                    repeatDays.isEmpty
                        ? _formatDateTime(scheduledAt)
                        : _formatTime(scheduledAt),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Repetir', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var day = 1; day <= 7; day++)
                      FilterChip(
                        label: Text(_weekdays[day - 1]),
                        selected: repeatDays.contains(day),
                        onSelected: (selected) => setSheetState(() {
                          if (selected) {
                            repeatDays.add(day);
                          } else {
                            repeatDays.remove(day);
                          }
                        }),
                      ),
                  ],
                ),
                Text(
                  repeatDays.isEmpty
                      ? 'Uma vez'
                      : repeatDays.length == 7
                      ? 'Todos os dias'
                      : 'Toda semana nos dias escolhidos',
                ),
                if (defaultTargetPlatform == TargetPlatform.android) ...[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Volume gradual'),
                    subtitle: const Text('Começa baixinho e sobe em 30 s.'),
                    value: options.gradual,
                    onChanged: (value) => setSheetState(
                      () => options = options.copyWith(gradual: value),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Conta para desligar'),
                    subtitle: const Text('Resolva 2 contas para parar o som.'),
                    value: options.challenge,
                    onChanged: (value) => setSheetState(
                      () => options = options.copyWith(challenge: value),
                    ),
                  ),
                  DropdownButtonFormField<int>(
                    initialValue: options.snoozeMinutes,
                    decoration: const InputDecoration(labelText: 'Soneca'),
                    items: [
                      for (final minutes in {
                        0,
                        5,
                        10,
                        15,
                        20,
                        30,
                        options.snoozeMinutes,
                      })
                        DropdownMenuItem(
                          value: minutes,
                          child: Text(
                            minutes == 0 ? 'Sem soneca' : '$minutes minutos',
                          ),
                        ),
                    ],
                    onChanged: (value) => setSheetState(
                      () => options = options.copyWith(snoozeMinutes: value),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: saving
                      ? null
                      : () async {
                          if (repeatDays.isEmpty &&
                              !scheduledAt.isAfter(DateTime.now())) {
                            _showMessage('Escolha um horário futuro.');
                            return;
                          }
                          setSheetState(() => saving = true);
                          try {
                            final alarm = existing?.reference ?? _alarms.doc();
                            final notificationId =
                                oldId ??
                                Random.secure().nextInt(0x7ffffff6) + 1;
                            final days = repeatDays.toList()..sort();
                            if (oldId != null) {
                              await AlarmService.cancel(
                                oldId,
                                repeatDays: oldDays,
                              );
                            }
                            await AlarmService.schedule(
                              id: notificationId,
                              title: title.text.trim().isEmpty
                                  ? 'Alarme'
                                  : title.text.trim(),
                              dateTime: scheduledAt,
                              repeatDays: days,
                              options: options,
                            );
                            try {
                              await alarm.set({
                                'title': title.text.trim().isEmpty
                                    ? 'Alarme'
                                    : title.text.trim(),
                                'scheduledAt': Timestamp.fromDate(scheduledAt),
                                'notificationId': notificationId,
                                'repeatDays': days,
                                ...options.toData(),
                                'enabled': true,
                                'skipUntil': FieldValue.delete(),
                                'updatedAt': FieldValue.serverTimestamp(),
                                if (existing == null)
                                  'createdAt': FieldValue.serverTimestamp(),
                              }, SetOptions(merge: true)).orQueued();
                            } catch (_) {
                              await AlarmService.cancel(
                                notificationId,
                                repeatDays: days,
                              );
                              rethrow;
                            }
                            if (sheetContext.mounted) {
                              Navigator.pop(sheetContext);
                            }
                          } catch (error) {
                            if (sheetContext.mounted) {
                              setSheetState(() => saving = false);
                            }
                            _showMessage(
                              'Não foi possível salvar o alarme: $error',
                            );
                          }
                        },
                  icon: saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.alarm_add_rounded),
                  label: Text(
                    saving
                        ? 'Agendando…'
                        : existing == null
                        ? 'Agendar alarme'
                        : 'Salvar e ativar',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    title.disposeAfterClose();
  }

  static List<QueryDocumentSnapshot<Map<String, dynamic>>> _sorted(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final now = DateTime.now();
    final entries = [for (final doc in docs) (doc, _plain(doc.data()))]
      ..sort((a, b) => AlarmService.compareForList(a.$2, b.$2, now));
    return [for (final entry in entries) entry.$1];
  }

  static Map<String, dynamic> _plain(Map<String, dynamic> data) => {
    ...data,
    'scheduledAt': (data['scheduledAt'] as Timestamp?)?.toDate(),
    'skipUntil': (data['skipUntil'] as Timestamp?)?.toDate(),
  };

  static DateTime? _skipUntil(Map<String, dynamic> data) {
    final value = (data['skipUntil'] as Timestamp?)?.toDate();
    return value != null && value.isAfter(DateTime.now()) ? value : null;
  }

  /// Ao desligar um alarme que repete: só a próxima vez ou todas.
  Future<String?> _askRepeatingOff(
    DateTime next,
    bool skipping,
  ) => showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.softCream,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(22, 18, 22, 6),
            child: Text(
              'Este alarme se repete',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          if (skipping)
            ListTile(
              leading: const Icon(Icons.undo_rounded),
              title: const Text('Voltar a tocar na próxima'),
              subtitle: Text(
                '${_weekdays[next.weekday - 1]} ${_formatDateTime(next)}',
              ),
              onTap: () => Navigator.pop(context, 'unskip'),
            )
          else
            ListTile(
              leading: const Icon(Icons.skip_next_rounded),
              title: const Text('Desativar só a próxima vez'),
              subtitle: Text(
                'Pula ${_weekdays[next.weekday - 1]} ${_formatDateTime(next)}',
              ),
              onTap: () => Navigator.pop(context, 'skip'),
            ),
          ListTile(
            leading: const Icon(
              Icons.alarm_off_rounded,
              color: Colors.redAccent,
            ),
            title: const Text('Desativar todas'),
            subtitle: const Text('Fica desligado até você ligar de novo.'),
            onTap: () => Navigator.pop(context, 'all'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );

  Future<void> _setEnabled(
    QueryDocumentSnapshot<Map<String, dynamic>> alarm,
    bool enabled,
  ) async {
    final data = alarm.data();
    final notificationId = data['notificationId'] as int?;
    final scheduledAt = (data['scheduledAt'] as Timestamp?)?.toDate();
    final repeatDays = (data['repeatDays'] as List<dynamic>? ?? const [])
        .cast<int>();
    final title = data['title'] as String? ?? 'Alarme';
    if (notificationId == null || scheduledAt == null) {
      _showMessage('Este alarme não contém os dados necessários.');
      return;
    }

    var mode = enabled ? 'on' : 'all';
    final skipping = _skipUntil(data);
    if (!enabled && repeatDays.isNotEmpty) {
      final next = skipping ?? AlarmService.nextRepeat(scheduledAt, repeatDays);
      final choice = await _askRepeatingOff(next, skipping != null);
      if (choice == null) return;
      mode = choice;
    }

    setState(() => _saving = true);
    try {
      switch (mode) {
        case 'on' || 'unskip':
          if (repeatDays.isEmpty && !scheduledAt.isAfter(DateTime.now())) {
            _showMessage(
              'Esse horário já passou. Toque no alarme para reagendar.',
            );
            return;
          }
          if (!await AlarmService.requestPermissions()) {
            _showMessage(
              'Permita notificações e alarmes exatos nas configurações do Android.',
            );
            return;
          }
          await AlarmService.cancel(notificationId, repeatDays: repeatDays);
          await AlarmService.schedule(
            id: notificationId,
            title: title,
            dateTime: scheduledAt,
            repeatDays: repeatDays,
            options: AlarmOptions.fromData(data),
          );
          await alarm.reference.update({
            'enabled': true,
            'skipUntil': FieldValue.delete(),
          }).orQueued();
        case 'skip':
          final next = AlarmService.nextRepeat(scheduledAt, repeatDays);
          await AlarmService.cancel(notificationId, repeatDays: repeatDays);
          await AlarmService.schedule(
            id: notificationId,
            title: title,
            dateTime: scheduledAt,
            repeatDays: repeatDays,
            options: AlarmOptions.fromData(data),
            skipUntil: next,
          );
          await alarm.reference.update({
            'enabled': true,
            'skipUntil': Timestamp.fromDate(next),
          }).orQueued();
        default:
          await AlarmService.cancel(notificationId, repeatDays: repeatDays);
          await alarm.reference.update({
            'enabled': false,
            'skipUntil': FieldValue.delete(),
          }).orQueued();
      }
    } catch (error) {
      _showMessage('Não foi possível atualizar o alarme: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(
    QueryDocumentSnapshot<Map<String, dynamic>> alarm,
  ) async {
    try {
      if (!await UserPreferences.confirmDelete(context, 'alarme')) return;
      final notificationId = alarm.data()['notificationId'] as int?;
      if (notificationId != null) {
        final repeatDays =
            (alarm.data()['repeatDays'] as List<dynamic>? ?? const [])
                .cast<int>();
        await AlarmService.cancel(notificationId, repeatDays: repeatDays);
      }
      if (!mounted) return;
      await deleteWithUndo(
        context,
        [alarm],
        'Alarme excluído',
        onUndo: () => AlarmService.syncAll([_plain(alarm.data())]),
      );
    } catch (error) {
      _showMessage('Não foi possível excluir o alarme: $error');
    }
  }

  static String _formatDateTime(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${(value.year % 100).toString().padLeft(2, '0')} às ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  static String _formatTime(DateTime value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Alarmes'),
      backgroundColor: Colors.transparent,
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _saving ? null : () => _openEditor(),
      backgroundColor: AppColors.orange,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.alarm_add_rounded),
      label: const Text('Novo alarme'),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
          child: Text(
            'Os alarmes tocam pelo volume de ALARME do Android: funcionam no modo silencioso e no Não Perturbe "somente alarmes".',
            style: TextStyle(color: AppColors.muted),
            textAlign: TextAlign.center,
          ),
        ),
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
            child: Material(
              color: AppColors.softCream,
              borderRadius: BorderRadius.circular(20),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: AppColors.sand),
                ),
                leading: Icon(
                  Icons.music_note_rounded,
                  color: AppColors.purple,
                ),
                title: const Text('Som do alarme'),
                subtitle: Text(
                  _customSound ?? 'Padrão',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _chooseSound,
              ),
            ),
          ),
        if (!_overlayAllowed)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
            child: Material(
              color: AppColors.orange.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(20),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                leading: const Icon(
                  Icons.layers_rounded,
                  color: AppColors.orange,
                ),
                title: const Text('Permitir sobrepor outros apps'),
                subtitle: const Text(
                  'Para o alarme aparecer na tela mesmo com outro app aberto.',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: AlarmService.openOverlaySettings,
              ),
            ),
          ),
        if (!_fullScreenAllowed)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
            child: Material(
              color: AppColors.orange.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(20),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                leading: const Icon(
                  Icons.screen_lock_portrait_rounded,
                  color: AppColors.orange,
                ),
                title: const Text('Permitir tela cheia'),
                subtitle: const Text(
                  'Para o alarme abrir por cima da tela de bloqueio.',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  await AlarmService.openFullScreenSettings();
                },
              ),
            ),
          ),
        const UpcomingAlarmBanner(padding: EdgeInsets.fromLTRB(22, 0, 22, 12)),
        Expanded(
          child: FadeStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _stream,
            stateOf: (data) => data.docs.isEmpty,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Não foi possível carregar os alarmes: ${snapshot.error}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final alarms = _sorted(snapshot.data!.docs);
              if (alarms.isEmpty) {
                return Center(
                  child: Text(
                    'Nenhum alarme agendado.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                );
              }
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Presence<QueryDocumentSnapshot<Map<String, dynamic>>>(
                    items: alarms,
                    id: (alarm) => alarm.id,
                    builder: (context, items) => ListView.builder(
                      padding: const EdgeInsets.fromLTRB(22, 8, 22, 98),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final alarm = items[index].item;
                        final data = alarm.data();
                        final enabled = data['enabled'] as bool? ?? false;
                        final scheduledAt = (data['scheduledAt'] as Timestamp?)
                            ?.toDate();
                        final repeatDays =
                            (data['repeatDays'] as List<dynamic>? ?? const [])
                                .cast<int>();
                        final isPast =
                            repeatDays.isEmpty &&
                            scheduledAt != null &&
                            !scheduledAt.isAfter(DateTime.now());
                        final active = enabled && !isPast;
                        final skipUntil = _skipUntil(data);
                        return KeyedSubtree(
                          key: ValueKey(alarm.id),
                          child: items[index].wrap(
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                decoration: BoxDecoration(
                                  color: active
                                      ? AppColors.softCream
                                      : AppColors.disabled,
                                  borderRadius: BorderRadius.circular(22),
                                  border: Border.all(
                                    color: active
                                        ? AppColors.sand
                                        : AppColors.disabledBorder,
                                  ),
                                ),
                                child: Material(
                                  type: MaterialType.transparency,
                                  child: ListTile(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(22),
                                    ),
                                    onTap: _saving
                                        ? null
                                        : () => _openEditor(alarm),
                                    leading: CircleAvatar(
                                      backgroundColor: active
                                          ? AppColors.orange.withValues(
                                              alpha: .14,
                                            )
                                          : AppColors.muted.withValues(
                                              alpha: .14,
                                            ),
                                      foregroundColor: active
                                          ? AppColors.orange
                                          : AppColors.muted,
                                      child: Icon(
                                        active
                                            ? Icons.alarm_rounded
                                            : Icons.alarm_off_rounded,
                                      ),
                                    ),
                                    title: Text(
                                      data['title'] as String? ?? 'Alarme',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: active
                                            ? AppColors.ink
                                            : AppColors.muted,
                                      ),
                                    ),
                                    subtitle: Text(
                                      scheduledAt == null
                                          ? 'Data indisponível'
                                          : repeatDays.isEmpty
                                          ? '${_formatDateTime(scheduledAt)}${isPast ? ' · já passou, toque para reutilizar' : ''}'
                                          : '${_formatTime(scheduledAt)} · ${repeatDays.length == 7 ? 'Todos os dias' : repeatDays.map((day) => _weekdays[day - 1]).join(', ')}'
                                                '${!enabled
                                                    ? ' · desligado'
                                                    : skipUntil != null
                                                    ? ' · pulando ${_weekdays[skipUntil.weekday - 1]} ${_formatDateTime(skipUntil)}'
                                                    : ''}',
                                    ),
                                    trailing: Wrap(
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Switch(
                                          value: enabled && !isPast,
                                          onChanged: _saving
                                              ? null
                                              : isPast
                                              // Reativar um alarme que já passou =
                                              // escolher um novo horário.
                                              ? (_) => _openEditor(alarm)
                                              : (value) =>
                                                    _setEnabled(alarm, value),
                                        ),
                                        IconButton(
                                          tooltip: 'Excluir alarme',
                                          onPressed: _saving
                                              ? null
                                              : () => _delete(alarm),
                                          color: Colors.redAccent,
                                          icon: const Icon(
                                            Icons.delete_outline_rounded,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}
