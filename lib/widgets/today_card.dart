import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../flashcards/flashcard_repository.dart';
import '../flashcards/flashcards_page.dart';
import '../screens/alarms_page.dart';
import '../screens/focus_page.dart';
import '../screens/tasks_page.dart';
import '../services/alarm_upcoming.dart';
import '../services/day_key.dart';
import '../services/user_preferences.dart';
import '../theme/app_colors.dart';

/// Resumo do dia: próximo alarme, tarefas, cartas e foco. Só mostra os apps
/// que estão visíveis.
class TodayCard extends StatefulWidget {
  const TodayCard({
    super.key,
    required this.account,
    required this.settings,
    required this.refresh,
  });

  final DocumentReference<Map<String, dynamic>> account;
  final Map<String, dynamic>? settings;

  /// Mudou = conferir de novo o alarme e as cartas.
  final int refresh;

  @override
  State<TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends State<TodayCard> {
  late final _tasks = widget.account
      .collection('tasks')
      .where('done', isEqualTo: false)
      .snapshots();
  late final _focus = widget.account
      .collection('focus')
      .doc(dayKey(DateTime.now()))
      .snapshots();
  UpcomingAlarm? _alarm;
  int? _cards;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(TodayCard old) {
    super.didUpdateWidget(old);
    if (old.refresh != widget.refresh) _load();
  }

  Future<void> _load() async {
    final alarm = await AlarmUpcoming.next();
    if (mounted) setState(() => _alarm = alarm);
    try {
      final summary = await FlashcardRepository(
        db: widget.account.firestore,
        uid: widget.account.id,
      ).summary(DateTime.now());
      if (!mounted) return;
      setState(
        () => _cards = summary.pending.values.fold<int>(0, (a, b) => a + b),
      );
    } catch (error) {
      debugPrint('Falha ao contar as cartas: $error');
    }
  }

  bool _shows(String key) => UserPreferences.value(widget.settings, key);

  void _open(Widget page) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => page),
  ).then((_) => _load());

  String _alarmText(UpcomingAlarm alarm) {
    final now = DateTime.now();
    final days = DateTime.utc(
      alarm.at.year,
      alarm.at.month,
      alarm.at.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    const names = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
    final day = switch (days) {
      0 => 'hoje',
      1 => 'amanhã',
      < 7 => names[alarm.at.weekday - 1],
      _ => '${alarm.at.day}/${alarm.at.month}',
    };
    return '${alarm.title} · $day às '
        '${TimeOfDay.fromDateTime(alarm.at).format(context)}';
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: BoxDecoration(
      color: AppColors.softCream,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: AppColors.sand),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(18, 6, 18, 4),
          child: Text(
            'Hoje',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        if (_shows('showAlarms') && AlarmUpcoming.isSupported)
          _Line(
            icon: Icons.alarm_rounded,
            color: AppColors.coral,
            text: _alarm == null ? 'Nenhum alarme ligado' : _alarmText(_alarm!),
            onTap: () => _open(const AlarmsPage()),
          ),
        if (_shows('showTasks'))
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _tasks,
            builder: (context, snapshot) {
              final count = snapshot.data?.docs.length;
              return _Line(
                icon: Icons.check_circle_outline_rounded,
                color: AppColors.green,
                text: switch (count) {
                  null => 'Tarefas',
                  0 => 'Nenhuma tarefa pendente',
                  1 => '1 tarefa pendente',
                  _ => '$count tarefas pendentes',
                },
                onTap: () => _open(const TasksPage()),
              );
            },
          ),
        if (_shows('showFlashcards'))
          _Line(
            icon: Icons.style_rounded,
            color: AppColors.pink,
            text: switch (_cards) {
              null => 'Flashcards',
              0 => 'Cartas em dia',
              1 => '1 carta para estudar',
              _ => '$_cards cartas para estudar',
            },
            onTap: () => _open(const FlashcardsPage()),
          ),
        if (_shows('showFocus'))
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _focus,
            builder: (context, snapshot) {
              final minutes =
                  (snapshot.data?.data()?['minutes'] as num?)?.toInt() ?? 0;
              return _Line(
                icon: Icons.timer_rounded,
                color: AppColors.ochre,
                text: minutes == 0
                    ? 'Nenhum foco ainda'
                    : '$minutes min de foco',
                onTap: () => _open(const FocusPage()),
              );
            },
          ),
      ],
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.color,
    required this.text,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15.5),
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 20),
        ],
      ),
    ),
  );
}
