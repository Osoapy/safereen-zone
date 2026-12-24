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
import '../widgets/motion.dart';
import '../services/day_key.dart';
import '../services/focus_timer.dart';
import '../widgets/week_bars.dart';

/// Timer Pomodoro. O estado fica gravado no aparelho (FocusTimer) e uma
/// notificação avisa no fim mesmo com o app fechado.
class FocusPage extends StatefulWidget {
  const FocusPage({super.key, this.account});

  /// Documento users/{uid}; só muda nos testes.
  final DocumentReference<Map<String, dynamic>>? account;

  @override
  State<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends State<FocusPage> {
  static const _notificationId = 0x7ffffffe;
  static const _presets = [(focus: 25, rest: 5), (focus: 50, rest: 10)];

  Timer? _ticker;
  late final _account =
      widget.account ??
      FirebaseFirestore.instance
          .collection('users')
          .doc(FirebaseAuth.instance.currentUser!.uid);
  late FocusState _state = FocusTimer.read(_account.id);

  late final List<DateTime> _days = () {
    final now = DateTime.now();
    return [
      for (var back = 6; back >= 0; back--)
        DateTime(now.year, now.month, now.day - back),
    ];
  }();
  late final _week = _account
      .collection('focus')
      .where(FieldPath.documentId, isGreaterThanOrEqualTo: dayKey(_days.first))
      .snapshots();

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _settle(alert: false);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _tick() {
    if (_state.finished(DateTime.now())) {
      _settle(alert: true);
    } else if (_state.running && mounted) {
      setState(() {});
    }
  }

  /// Conta a sessão que terminou, com a tela aberta ou não.
  Future<void> _settle({required bool alert}) async {
    try {
      final settling = FocusTimer.settle(_account);
      _state = FocusTimer.read(_account.id);
      final finished = await settling;
      if (finished != null && alert) {
        HapticFeedback.heavyImpact();
        SystemSound.play(SystemSoundType.alert);
      }
    } catch (error) {
      debugPrint('Falha ao contar a sessão de foco: $error');
    }
    if (mounted) setState(() {});
  }

  Future<void> _change(FocusState next) async {
    setState(() => _state = next);
    await FocusTimer.save(next);
    if (next.running) {
      await _scheduleNotification(next.endsAt!);
    } else {
      await _cancelNotification();
    }
  }

  Future<void> _customize() async {
    var focus = _state.focusMinutes;
    var rest = _state.restMinutes;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Duração'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Foco: $focus min'),
              Slider(
                value: focus.toDouble(),
                min: 1,
                max: 180,
                divisions: 179,
                label: '$focus',
                onChanged: (value) =>
                    setDialogState(() => focus = value.round()),
              ),
              Text('Pausa: $rest min'),
              Slider(
                value: rest.toDouble(),
                min: 1,
                max: 60,
                divisions: 59,
                label: '$rest',
                onChanged: (value) =>
                    setDialogState(() => rest = value.round()),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Usar'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && !_state.running) {
      await _change(_state.withLengths(focus, rest));
    }
  }

  Future<void> _scheduleNotification(DateTime at) async {
    if (kIsWeb) return;
    try {
      await AlarmService.initialize();
      await AlarmService.notifications.zonedSchedule(
        id: _notificationId,
        title: _state.phase == FocusPhase.focus
            ? 'Foco concluído'
            : 'Pausa encerrada',
        body: _state.phase == FocusPhase.focus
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
    final now = DateTime.now();
    final left = _state.left(now);
    final progress = 1 - left.inMilliseconds / _state.length.inMilliseconds;
    final color = _state.phase == FocusPhase.focus
        ? AppColors.orange
        : AppColors.green;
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
              SegmentedButton<FocusPhase>(
                segments: const [
                  ButtonSegment(
                    value: FocusPhase.focus,
                    label: Text('Foco'),
                    icon: Icon(Icons.psychology_rounded),
                  ),
                  ButtonSegment(
                    value: FocusPhase.rest,
                    label: Text('Pausa'),
                    icon: Icon(Icons.local_cafe_rounded),
                  ),
                ],
                selected: {_state.phase},
                onSelectionChanged: _state.running
                    ? null
                    : (value) => _change(_state.switchTo(value.first)),
              ),
              const SizedBox(height: 28),
              Center(
                child: SizedBox.square(
                  dimension: 240,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      TweenAnimationBuilder<Color?>(
                        tween: ColorTween(end: color),
                        duration: Motion.slow,
                        builder: (context, color, _) =>
                            TweenAnimationBuilder<double>(
                              tween: Tween(
                                end: progress.clamp(0, 1).toDouble(),
                              ),
                              duration: const Duration(milliseconds: 450),
                              curve: Curves.easeOutCubic,
                              builder: (context, value, _) =>
                                  CircularProgressIndicator(
                                    value: value,
                                    strokeWidth: 12,
                                    color: color,
                                    backgroundColor: AppColors.sand,
                                    strokeCap: StrokeCap.round,
                                  ),
                            ),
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
                              _state.phase == FocusPhase.focus
                                  ? 'foco'
                                  : 'pausa',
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
                      onPressed: () => _change(_state.reset()),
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
                      onPressed: () => _change(
                        _state.running
                            ? _state.pause(DateTime.now())
                            : _state.start(DateTime.now()),
                      ),
                      icon: SwapIcon(
                        _state.running
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                      label: Text(_state.running ? 'Pausar' : 'Começar'),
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
                  for (final preset in _presets)
                    ChoiceChip(
                      label: Text(
                        '${preset.focus} min foco · ${preset.rest} min pausa',
                      ),
                      selected: _isPreset(preset),
                      onSelected: _state.running
                          ? null
                          : (_) => _change(
                              _state.withLengths(preset.focus, preset.rest),
                            ),
                    ),
                  ChoiceChip(
                    avatar: const Icon(Icons.tune_rounded, size: 18),
                    label: Text(
                      _presets.any(_isPreset)
                          ? 'Outra'
                          : '${_state.focusMinutes} min foco · '
                                '${_state.restMinutes} min pausa',
                    ),
                    selected: !_presets.any(_isPreset),
                    onSelected: _state.running ? null : (_) => _customize(),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _week,
                builder: (context, snapshot) => _summary(snapshot.data),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _isPreset(({int focus, int rest}) preset) =>
      preset.focus == _state.focusMinutes && preset.rest == _state.restMinutes;

  Widget _summary(QuerySnapshot<Map<String, dynamic>>? week) {
    final byDay = {
      for (final doc in week?.docs ?? const []) doc.id: doc.data(),
    };
    int read(DateTime day, String field) =>
        (byDay[dayKey(day)]?[field] as num?)?.toInt() ?? 0;
    final sessions = read(_days.last, 'sessions');
    final today = read(_days.last, 'minutes');
    final minutes = [for (final day in _days) read(day, 'minutes')];
    final total = minutes.fold(0, (a, b) => a + b);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.softCream,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.sand),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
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
                      : 'Hoje: $sessions ${sessions == 1 ? 'sessão' : 'sessões'} · $today min de foco',
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
          if (total > 0) ...[
            const SizedBox(height: 16),
            Text(
              'Minutos de foco nos últimos 7 dias',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 6),
            WeekBars(days: _days, minutes: minutes),
          ],
        ],
      ),
    );
  }
}
