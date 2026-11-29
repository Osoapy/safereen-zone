import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/alarm_service.dart';
import '../services/user_preferences.dart';
import '../theme/app_colors.dart';

class AlarmsPage extends StatefulWidget {
  const AlarmsPage({super.key});

  @override
  State<AlarmsPage> createState() => _AlarmsPageState();
}

class _AlarmsPageState extends State<AlarmsPage> {
  static const _weekdays = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
  late final CollectionReference<Map<String, dynamic>> _alarms;
  bool _saving = false;
  bool _fullScreenAllowed = true;
  AppLifecycleListener? _lifecycle;

  Future<void> _refreshFullScreen() async {
    final allowed = await AlarmService.canUseFullScreen();
    if (mounted) setState(() => _fullScreenAllowed = allowed);
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _alarms = FirebaseFirestore.instance
        .collection('users')
        .doc(FirebaseAuth.instance.currentUser!.uid)
        .collection('alarms');
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      await AlarmService.initialize();
      _lifecycle = AppLifecycleListener(onResume: _refreshFullScreen);
      if (!kIsWeb) await _refreshFullScreen();
    } catch (error) {
      _showMessage('Não foi possível inicializar os alarmes: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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

  Future<void> _createAlarm() async {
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

    final title = TextEditingController(text: 'Alarme');
    var scheduledAt = DateTime.now().add(const Duration(minutes: 5));
    var repeatDays = <int>{};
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
                  'Novo alarme',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: title,
                  autofocus: true,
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
                            final alarm = _alarms.doc();
                            final notificationId =
                                Random.secure().nextInt(0x7ffffff6) + 1;
                            final days = repeatDays.toList()..sort();
                            await AlarmService.schedule(
                              id: notificationId,
                              title: title.text.trim().isEmpty
                                  ? 'Alarme'
                                  : title.text.trim(),
                              dateTime: scheduledAt,
                              repeatDays: days,
                            );
                            try {
                              await alarm.set({
                                'title': title.text.trim().isEmpty
                                    ? 'Alarme'
                                    : title.text.trim(),
                                'scheduledAt': Timestamp.fromDate(scheduledAt),
                                'notificationId': notificationId,
                                'repeatDays': days,
                                'enabled': true,
                                'createdAt': FieldValue.serverTimestamp(),
                              });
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
                              'Não foi possível criar o alarme: $error',
                            );
                          }
                        },
                  icon: saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.alarm_add_rounded),
                  label: Text(saving ? 'Agendando…' : 'Agendar alarme'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    title.dispose();
  }

  Future<void> _setEnabled(
    QueryDocumentSnapshot<Map<String, dynamic>> alarm,
    bool enabled,
  ) async {
    final data = alarm.data();
    final notificationId = data['notificationId'] as int?;
    final scheduledAt = (data['scheduledAt'] as Timestamp?)?.toDate();
    final repeatDays = (data['repeatDays'] as List<dynamic>? ?? const [])
        .cast<int>();
    if (notificationId == null || scheduledAt == null) {
      _showMessage('Este alarme não contém os dados necessários.');
      return;
    }

    setState(() => _saving = true);
    try {
      if (enabled) {
        if (repeatDays.isEmpty && !scheduledAt.isAfter(DateTime.now())) {
          _showMessage('Esse horário já passou. Crie um novo alarme.');
          return;
        }
        final permitted = await AlarmService.requestPermissions();
        if (!permitted) {
          _showMessage(
            'Permita notificações e alarmes exatos nas configurações do Android.',
          );
          return;
        }
        await AlarmService.schedule(
          id: notificationId,
          title: data['title'] as String? ?? 'Alarme',
          dateTime: scheduledAt,
          repeatDays: repeatDays,
        );
      } else {
        await AlarmService.cancel(notificationId, repeatDays: repeatDays);
      }
      await alarm.reference.update({'enabled': enabled});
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
      await alarm.reference.delete();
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
      onPressed: _saving ? null : _createAlarm,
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
            style: const TextStyle(color: AppColors.muted),
            textAlign: TextAlign.center,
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
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _alarms.orderBy('scheduledAt').snapshots(),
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
              final alarms = snapshot.data!.docs;
              if (alarms.isEmpty) {
                return const Center(
                  child: Text(
                    'Nenhum alarme agendado.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                );
              }
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(22, 8, 22, 110),
                    itemCount: alarms.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final alarm = alarms[index];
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
                      return Container(
                        decoration: BoxDecoration(
                          color: AppColors.softCream,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: AppColors.sand),
                        ),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: AppColors.orange.withValues(
                              alpha: .14,
                            ),
                            foregroundColor: AppColors.orange,
                            child: const Icon(Icons.alarm_rounded),
                          ),
                          title: Text(
                            data['title'] as String? ?? 'Alarme',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            scheduledAt == null
                                ? 'Data indisponível'
                                : repeatDays.isEmpty
                                ? '${_formatDateTime(scheduledAt)}${isPast ? ' · horário passado' : ''}'
                                : '${_formatTime(scheduledAt)} · ${repeatDays.length == 7 ? 'Todos os dias' : repeatDays.map((day) => _weekdays[day - 1]).join(', ')}',
                          ),
                          trailing: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Switch(
                                value: enabled && !isPast,
                                onChanged: isPast || _saving
                                    ? null
                                    : (value) => _setEnabled(alarm, value),
                              ),
                              IconButton(
                                tooltip: 'Excluir alarme',
                                onPressed: _saving
                                    ? null
                                    : () => _delete(alarm),
                                color: Colors.redAccent,
                                icon: const Icon(Icons.delete_outline_rounded),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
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
