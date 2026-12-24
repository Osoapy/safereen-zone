import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../services/alarm_service.dart';
import '../theme/app_colors.dart';
import '../services/day_key.dart';
import '../services/offline_write.dart';

enum _Phase { focus, rest }

/// Timer Pomodoro. O estado fica estático para continuar contando se você
/// sair da tela, e uma notificação avisa no fim mesmo com o app fechado.
class FocusPage extends StatefulWidget {
  const FocusPage({super.key});

  @override
  State<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends State<FocusPage> {
  static const _notificationId = 0x7ffffffe;
  static const _presets = [(focus: 25, rest: 5), (focus: 50, rest: 10)];

  static int _preset = 0;
  static _Phase _phase = _Phase.focus;
  static DateTime? _endsAt; // rodando
  static Duration? _pausedLeft; // pausado

  Timer? _ticker;
  late final _focusDocs = FirebaseFirestore.instance
      .collection('users')
      .doc(FirebaseAuth.instance.currentUser!.uid)
      .collection('focus');

  Duration get _phaseLength => Duration(
    minutes: _phase == _Phase.focus
        ? _presets[_preset].focus
        : _presets[_preset].rest,
  );

  Duration get _left {
    if (_endsAt != null) {
      final left = _endsAt!.difference(DateTime.now());
      return left.isNegative ? Duration.zero : left;
    }
    return _pausedLeft ?? _phaseLength;
  }

  bool get _running => _endsAt != null;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _tick();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _tick() {
    if (_running && _left == Duration.zero) {
      _finishPhase();
    } else if (mounted) {
      setState(() {});
    }
  }

  Future<void> _finishPhase() async {
    final finished = _phase;
    final minutes = _phaseLength.inMinutes;
    setState(() {
      _endsAt = null;
      _pausedLeft = null;
      _phase = finished == _Phase.focus ? _Phase.rest : _Phase.focus;
    });
    HapticFeedback.heavyImpact();
    SystemSound.play(SystemSoundType.alert);
    if (finished == _Phase.focus) {
      try {
        await _focusDocs.doc(dayKey(DateTime.now())).set({
          'sessions': FieldValue.increment(1),
          'minutes': FieldValue.increment(minutes),
        }, SetOptions(merge: true)).orQueued();
      } catch (_) {}
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            finished == _Phase.focus
                ? 'Sessão concluída! Hora da pausa.'
                : 'Pausa acabou. Bora focar!',
          ),
        ),
      );
    }
  }

  Future<void> _start() async {
    final left = _left;
    setState(() {
      _endsAt = DateTime.now().add(left);
      _pausedLeft = null;
    });
    await _scheduleNotification(_endsAt!);
  }

  Future<void> _pause() async {
    setState(() {
      _pausedLeft = _left;
      _endsAt = null;
    });
    await _cancelNotification();
  }

  Future<void> _reset() async {
    setState(() {
      _endsAt = null;
      _pausedLeft = null;
    });
    await _cancelNotification();
  }

  void _switchPhase(_Phase phase) {
    if (_running) return;
    setState(() {
      _phase = phase;
      _pausedLeft = null;
    });
  }

  Future<void> _scheduleNotification(DateTime at) async {
    if (kIsWeb) return;
    try {
      await AlarmService.initialize();
      await AlarmService.notifications.zonedSchedule(
        id: _notificationId,
        title: _phase == _Phase.focus ? 'Foco concluído' : 'Pausa encerrada',
        body: _phase == _Phase.focus
            ? 'Hora de uma pausa.'
            : 'Hora de voltar ao foco.',
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'safereen_task_reminders',
            'Lembretes de tarefas',
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
          ),
          iOS: DarwinNotificationDetails(presentSound: true),
          macOS: DarwinNotificationDetails(presentSound: true),
          windows: WindowsNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      );
    } catch (_) {
      // Sem permissão: o timer na tela continua funcionando.
    }
  }

  Future<void> _cancelNotification() async {
    if (kIsWeb) return;
    try {
      await AlarmService.notifications.cancel(id: _notificationId);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final left = _left;
    final progress = 1 - left.inMilliseconds / _phaseLength.inMilliseconds;
    final color = _phase == _Phase.focus ? AppColors.orange : AppColors.green;
    final minutes = left.inMinutes.toString().padLeft(2, '0');
    final seconds = (left.inSeconds % 60).toString().padLeft(2, '0');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Foco'),
        backgroundColor: Colors.transparent,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 32),
            children: [
              SegmentedButton<_Phase>(
                segments: const [
                  ButtonSegment(
                    value: _Phase.focus,
                    label: Text('Foco'),
                    icon: Icon(Icons.psychology_rounded),
                  ),
                  ButtonSegment(
                    value: _Phase.rest,
                    label: Text('Pausa'),
                    icon: Icon(Icons.local_cafe_rounded),
                  ),
                ],
                selected: {_phase},
                onSelectionChanged: _running
                    ? null
                    : (value) => _switchPhase(value.first),
              ),
              const SizedBox(height: 28),
              Center(
                child: SizedBox.square(
                  dimension: 240,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: progress.clamp(0, 1),
                        strokeWidth: 12,
                        color: color,
                        backgroundColor: AppColors.sand,
                        strokeCap: StrokeCap.round,
                      ),
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$minutes:$seconds',
                              style: const TextStyle(
                                fontSize: 56,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            Text(
                              _phase == _Phase.focus ? 'foco' : 'pausa',
                              style: TextStyle(color: color, fontSize: 18),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _reset,
                      icon: const Icon(Icons.restart_alt_rounded),
                      label: const Text('Zerar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: color,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      onPressed: _running ? _pause : _start,
                      icon: Icon(
                        _running
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                      label: Text(_running ? 'Pausar' : 'Começar'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const Text(
                'Duração',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (var index = 0; index < _presets.length; index++)
                    ChoiceChip(
                      label: Text(
                        '${_presets[index].focus} min foco · '
                        '${_presets[index].rest} min pausa',
                      ),
                      selected: _preset == index,
                      onSelected: _running
                          ? null
                          : (_) => setState(() {
                              _preset = index;
                              _pausedLeft = null;
                            }),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: _focusDocs.doc(dayKey(DateTime.now())).snapshots(),
                builder: (context, snapshot) {
                  final data = snapshot.data?.data();
                  final sessions = (data?['sessions'] as num?)?.toInt() ?? 0;
                  final total = (data?['minutes'] as num?)?.toInt() ?? 0;
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.softCream,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: AppColors.sand),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.emoji_events_rounded,
                          color: AppColors.yellow,
                          size: 32,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            sessions == 0
                                ? 'Nenhuma sessão hoje ainda.'
                                : 'Hoje: $sessions ${sessions == 1 ? 'sessão' : 'sessões'} · $total min de foco',
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
