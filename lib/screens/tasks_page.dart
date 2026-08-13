import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/notification_service.dart';
import '../theme/app_colors.dart';
import '../services/user_preferences.dart';

class TasksPage extends StatefulWidget {
  const TasksPage({super.key});
  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  late final CollectionReference<Map<String, dynamic>> _tasks;

  @override
  void initState() {
    super.initState();
    _tasks = FirebaseFirestore.instance
        .collection('users')
        .doc(FirebaseAuth.instance.currentUser!.uid)
        .collection('tasks');
    _prepareNotifications();
  }

  Future<void> _prepareNotifications() async {
    final allowed = await NotificationService.requestPermissions();
    if (!allowed && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            kIsWeb
                ? 'O navegador não permite agendar alertas locais com o app fechado.'
                : 'Autorize notificações e alarmes exatos nas configurações do sistema.',
          ),
        ),
      );
    }
    if (!allowed) return;
    final snapshot = await _tasks.where('done', isEqualTo: false).get();
    for (final task in snapshot.docs) {
      final data = task.data();
      await NotificationService.scheduleTask(
        taskId: task.id,
        title: data['title'] as String? ?? 'Tarefa',
        reminders: _dates(data['reminders']),
      );
    }
  }

  List<DateTime> _dates(Object? raw) => (raw as List<dynamic>? ?? [])
      .whereType<Timestamp>()
      .map((value) => value.toDate())
      .toList();

  Future<void> _openEditor({
    QueryDocumentSnapshot<Map<String, dynamic>>? task,
  }) async {
    final data = task?.data();
    final title = TextEditingController(text: data?['title'] as String? ?? '');
    final notes = TextEditingController(text: data?['notes'] as String? ?? '');
    final reminders = _dates(data?['reminders']);
    var saving = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.softCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            22,
            18,
            22,
            MediaQuery.viewInsetsOf(context).bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppColors.sand,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  task == null ? 'Nova tarefa' : 'Editar tarefa',
                  style: const TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: title,
                  autofocus: task == null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'O que precisa ser feito?',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: notes,
                  minLines: 2,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Observações (opcional)',
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Notificações',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final now = DateTime.now();
                        final date = await showDatePicker(
                          context: context,
                          initialDate: now,
                          firstDate: DateTime(now.year, now.month, now.day),
                          lastDate: now.add(const Duration(days: 3650)),
                        );
                        if (date == null || !context.mounted) return;
                        final time = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay.now(),
                        );
                        if (time == null) return;
                        final reminder = DateTime(
                          date.year,
                          date.month,
                          date.day,
                          time.hour,
                          time.minute,
                        );
                        if (reminder.isAfter(DateTime.now())) {
                          setSheetState(() {
                            reminders.add(reminder);
                            reminders.sort();
                          });
                        }
                      },
                      icon: const Icon(Icons.add_alarm_rounded),
                      label: const Text('Adicionar'),
                    ),
                  ],
                ),
                if (reminders.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      'Adicione vários horários para a mesma tarefa.',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  )
                else
                  ...reminders.indexed.map(
                    (item) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.notifications_active_outlined,
                        color: AppColors.orange,
                      ),
                      title: Text(_format(item.$2)),
                      trailing: IconButton(
                        onPressed: () =>
                            setSheetState(() => reminders.removeAt(item.$1)),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                  ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: saving
                      ? null
                      : () async {
                          if (title.text.trim().isEmpty) return;
                          setSheetState(() => saving = true);
                          final reference = task?.reference ?? _tasks.doc();
                          await reference.set({
                            'title': title.text.trim(),
                            'notes': notes.text.trim(),
                            'done': data?['done'] as bool? ?? false,
                            'reminders': reminders
                                .map(Timestamp.fromDate)
                                .toList(),
                            'updatedAt': FieldValue.serverTimestamp(),
                            if (task == null)
                              'createdAt': FieldValue.serverTimestamp(),
                          }, SetOptions(merge: true));
                          await NotificationService.scheduleTask(
                            taskId: reference.id,
                            title: title.text.trim(),
                            reminders: reminders,
                          );
                          if (sheetContext.mounted) Navigator.pop(sheetContext);
                        },
                  icon: saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(saving ? 'Salvando…' : 'Salvar tarefa'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.ink,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 450));
    title.dispose();
    notes.dispose();
  }

  static String _format(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} às ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

  Future<void> _toggle(
    QueryDocumentSnapshot<Map<String, dynamic>> task,
    bool done,
  ) async {
    await task.reference.update({
      'done': done,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (done) {
      await NotificationService.cancelTask(task.id);
    } else {
      final data = task.data();
      await NotificationService.scheduleTask(
        taskId: task.id,
        title: data['title'] as String? ?? 'Tarefa',
        reminders: _dates(data['reminders']),
      );
    }
  }

  Future<void> _delete(QueryDocumentSnapshot<Map<String, dynamic>> task) async {
    if (!await UserPreferences.confirmDelete(context, 'tarefa')) return;
    await NotificationService.cancelTask(task.id);
    await task.reference.delete();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Tarefas'),
      backgroundColor: Colors.transparent,
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _openEditor,
      backgroundColor: AppColors.green,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add_task_rounded),
      label: const Text('Nova tarefa'),
    ),
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _tasks.orderBy('createdAt', descending: true).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Não foi possível carregar as tarefas.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final tasks = snapshot.data!.docs;
        if (tasks.isEmpty) {
          return const Center(
            child: Text(
              'Tudo em dia. Crie sua primeira tarefa!',
              style: TextStyle(color: AppColors.muted),
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 110),
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final task = tasks[index];
                final data = task.data();
                final done = data['done'] as bool? ?? false;
                final reminders = _dates(
                  data['reminders'],
                ).where((value) => value.isAfter(DateTime.now())).toList();
                return AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: done ? .55 : 1,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.softCream,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: AppColors.sand),
                    ),
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                      ),
                      hoverColor: AppColors.green.withValues(alpha: .10),
                      contentPadding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                      leading: Checkbox(
                        value: done,
                        onChanged: (value) => _toggle(task, value ?? false),
                      ),
                      title: Text(
                        data['title'] as String? ?? 'Tarefa',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          decoration: done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if ((data['notes'] as String? ?? '').isNotEmpty)
                            Text(
                              data['notes'] as String,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          if (reminders.isNotEmpty)
                            Text(
                              '${reminders.length} alerta(s) · próximo: ${_format(reminders.first)}',
                              style: const TextStyle(
                                color: AppColors.orange,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                      onTap: () => _openEditor(task: task),
                      trailing: IconButton(
                        tooltip: 'Excluir tarefa',
                        style: IconButton.styleFrom(
                          foregroundColor: Colors.redAccent,
                        ),
                        onPressed: () => _delete(task),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    ),
  );
}
