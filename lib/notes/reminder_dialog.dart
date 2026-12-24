import 'package:flutter/material.dart';

import '../services/task_reminders.dart';
import '../theme/app_colors.dart';
import '../widgets/notice.dart';

/// Escolhe o lembrete de uma nota. null = cancelou; `reminder` nulo = tirar.
Future<({TaskReminder? reminder})?> askReminder(
  BuildContext context,
  TaskReminder? current,
) => showDialog<({TaskReminder? reminder})>(
  context: context,
  builder: (_) => _ReminderDialog(current: current),
);

class _ReminderDialog extends StatefulWidget {
  const _ReminderDialog({required this.current});

  final TaskReminder? current;

  @override
  State<_ReminderDialog> createState() => _ReminderDialogState();
}

class _ReminderDialogState extends State<_ReminderDialog> {
  late DateTime? _at = widget.current?.at;
  late final Set<int> _days = {...?widget.current?.days};

  /// Atalhos como os do Keep; "Hoje" só enquanto ainda dá tempo.
  static List<({String label, DateTime at})> _shortcuts() {
    final now = DateTime.now();
    final tonight = DateTime(now.year, now.month, now.day, 18);
    return [
      if (tonight.isAfter(now)) (label: 'Hoje às 18:00', at: tonight),
      (
        label: 'Amanhã às 8:00',
        at: DateTime(now.year, now.month, now.day + 1, 8),
      ),
      (
        label: 'Segunda às 8:00',
        at: DateTime(now.year, now.month, now.day + 8 - now.weekday, 8),
      ),
    ];
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final start = _at ?? now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: start.isBefore(now) ? now : start,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(start),
    );
    if (time == null || !mounted) return;
    setState(
      () => _at = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ),
    );
  }

  void _save() {
    final at = _at;
    if (at == null) return;
    final reminder = TaskReminder(at: at, days: _days.toList()..sort());
    if (!reminder.isActive) {
      showNotice(context, 'Escolha um horário futuro para o lembrete.');
      return;
    }
    Navigator.pop(context, (reminder: reminder));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Lembrete'),
    content: SizedBox(
      width: 380,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final option in _shortcuts())
                  ActionChip(
                    label: Text(option.label),
                    onPressed: () => setState(() => _at = option.at),
                  ),
              ],
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule_rounded),
              title: Text(
                _at == null
                    ? 'Escolher data e hora'
                    : TaskReminder(
                        at: _at!,
                        days: _days.toList()..sort(),
                      ).describe(),
              ),
              onTap: _pick,
            ),
            const Text('Repetir'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (var day = 1; day <= 7; day++)
                  FilterChip(
                    label: Text(TaskReminder.weekdayLabel(day)),
                    selected: _days.contains(day),
                    onSelected: (on) =>
                        setState(() => on ? _days.add(day) : _days.remove(day)),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _days.isEmpty ? 'Uma vez' : 'Toda semana nos dias escolhidos',
              style: TextStyle(color: AppColors.muted),
            ),
          ],
        ),
      ),
    ),
    actions: [
      if (widget.current != null)
        TextButton(
          onPressed: () => Navigator.pop(context, (reminder: null)),
          child: const Text('Remover'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _at == null ? null : _save,
        child: const Text('Salvar'),
      ),
    ],
  );
}
