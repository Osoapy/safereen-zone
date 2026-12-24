import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/task_reminders.dart';
import '../services/user_preferences.dart';
import '../theme/app_colors.dart';
import '../services/offline_write.dart';
import '../widgets/dispose_after_close.dart';

/// Posição entre duas vizinhas (null = ponta da lista), para mover uma tarefa
/// gravando só ela. Devolve null se não cabe mais nada no meio: aí é preciso
/// renumerar a lista.
double? positionBetween(double? before, double? after) {
  if (before == null && after == null) return 0;
  if (before == null) return after! - 1;
  if (after == null) return before + 1;
  if (after - before < 1e-6) return null;
  return before + (after - before) / 2;
}

class TasksPage extends StatefulWidget {
  const TasksPage({super.key, this.account});

  /// Documento users/{uid}; só muda nos testes.
  final DocumentReference<Map<String, dynamic>>? account;

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  late final CollectionReference<Map<String, dynamic>> _tasks;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _currentTasks = [];
  List<String>? _orderOverride;
  bool _savingChanges = false;

  @override
  void initState() {
    super.initState();
    final account =
        widget.account ??
        FirebaseFirestore.instance
            .collection('users')
            .doc(FirebaseAuth.instance.currentUser!.uid);
    _tasks = account.collection('tasks');
  }

  static double? _positionOf(
    QueryDocumentSnapshot<Map<String, dynamic>> task,
  ) => (task.data()['position'] as num?)?.toDouble();

  /// Listas antigas podem ter tarefas sem posição.
  static bool _allPositioned(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> tasks,
  ) => tasks.every((task) => _positionOf(task) != null);

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _orderedTasks(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> tasks,
  ) {
    final ordered = [...tasks];
    if (_allPositioned(ordered)) {
      ordered.sort((a, b) {
        final positionA = _positionOf(a)!;
        final positionB = _positionOf(b)!;
        final byPosition = positionA.compareTo(positionB);
        return byPosition != 0 ? byPosition : a.id.compareTo(b.id);
      });
    } else {
      ordered.sort((a, b) {
        final createdA = a.data()['createdAt'];
        final createdB = b.data()['createdAt'];
        if (createdA is Timestamp && createdB is Timestamp) {
          final byDate = createdB.compareTo(createdA);
          if (byDate != 0) return byDate;
        }
        return a.id.compareTo(b.id);
      });
    }

    final override = _orderOverride;
    if (override == null) return ordered;
    final byId = {for (final task in ordered) task.id: task};
    final reordered = [
      for (final id in override)
        if (byId.containsKey(id)) byId.remove(id)!,
      ...byId.values,
    ];
    return reordered;
  }

  /// Renumera a lista inteira. Só para listas antigas, sem posição, ou quando
  /// acaba o espaço entre duas vizinhas.
  Future<void> _renumber(
    List<DocumentReference<Map<String, dynamic>>> references,
  ) async {
    for (var start = 0; start < references.length; start += 450) {
      final batch = _tasks.firestore.batch();
      for (final (offset, reference)
          in references.skip(start).take(450).indexed) {
        batch.update(reference, {
          'position': start + offset,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit().orQueued();
    }
  }

  void _showError(String message, Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$message: $error')));
  }

  static TaskReminder? _reminderOf(Map<String, dynamic> data) =>
      TaskReminders.fromData({
        ...data,
        'reminderAt': (data['reminderAt'] as Timestamp?)?.toDate(),
      });

  Widget? _reminderLine(Map<String, dynamic> data) {
    final reminder = _reminderOf(data);
    if (reminder == null) return null;
    return Row(
      children: [
        Icon(
          Icons.notifications_active_rounded,
          size: 15,
          color: reminder.isActive ? AppColors.green : AppColors.muted,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            reminder.describe(),
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        ),
      ],
    );
  }

  Future<void> _openEditor({
    QueryDocumentSnapshot<Map<String, dynamic>>? task,
  }) async {
    final data = task?.data() ?? const <String, dynamic>{};
    final controller = TextEditingController(
      text: data['title'] as String? ?? '',
    );
    final oldReminder = _reminderOf(data);
    DateTime? at = oldReminder?.at;
    final days = <int>{...?oldReminder?.days};

    Future<void> pickTime(
      BuildContext context,
      void Function(void Function()) setDialogState,
    ) async {
      final now = DateTime.now();
      var base = at ?? now.add(const Duration(hours: 1));
      if (days.isEmpty) {
        final date = await showDatePicker(
          context: context,
          initialDate: base.isBefore(now) ? now : base,
          firstDate: DateTime(now.year, now.month, now.day),
          lastDate: DateTime(now.year + 5),
        );
        if (date == null || !context.mounted) return;
        base = DateTime(
          date.year,
          date.month,
          date.day,
          base.hour,
          base.minute,
        );
      }
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(base),
      );
      if (time == null) return;
      setDialogState(
        () => at = DateTime(
          base.year,
          base.month,
          base.day,
          time.hour,
          time.minute,
        ),
      );
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(task == null ? 'Nova tarefa' : 'Editar tarefa'),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: controller,
                    autofocus: task == null,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'O que precisa fazer?',
                    ),
                  ),
                  if (TaskReminders.supported) ...[
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        at == null
                            ? Icons.notifications_none_rounded
                            : Icons.notifications_active_rounded,
                        color: AppColors.green,
                      ),
                      title: const Text('Lembrete'),
                      subtitle: Text(
                        at == null
                            ? 'Nenhum (toque para marcar um horário)'
                            : TaskReminder(
                                at: at!,
                                days: days.toList()..sort(),
                              ).describe(),
                      ),
                      trailing: at == null
                          ? null
                          : IconButton(
                              tooltip: 'Remover lembrete',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () => setDialogState(() {
                                at = null;
                                days.clear();
                              }),
                            ),
                      onTap: () => pickTime(context, setDialogState),
                    ),
                    if (at != null) ...[
                      const Text('Repetir'),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (var day = 1; day <= 7; day++)
                            FilterChip(
                              label: Text(TaskReminder.weekdayLabel(day)),
                              selected: days.contains(day),
                              onSelected: (selected) => setDialogState(() {
                                if (selected) {
                                  days.add(day);
                                } else {
                                  days.remove(day);
                                }
                              }),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        days.isEmpty
                            ? 'Uma vez'
                            : days.length == 7
                            ? 'Todos os dias'
                            : 'Toda semana nos dias escolhidos',
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                if (controller.text.trim().isEmpty) return;
                if (at != null &&
                    days.isEmpty &&
                    !at!.isAfter(DateTime.now())) {
                  ScaffoldMessenger.of(this.context).showSnackBar(
                    const SnackBar(
                      content: Text('Escolha um horário futuro pro lembrete.'),
                    ),
                  );
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    final title = controller.text.trim();
    controller.disposeAfterClose();
    if (saved != true || title.isEmpty) return;
    final reminder = at == null
        ? null
        : TaskReminder(at: at!, days: days.toList()..sort());

    try {
      final DocumentReference<Map<String, dynamic>> reference;
      if (task != null) {
        reference = task.reference;
        await reference.update({
          'title': title,
          'updatedAt': FieldValue.serverTimestamp(),
        }).orQueued();
      } else {
        reference = _tasks.doc();
        final current = [..._currentTasks];
        setState(() {
          _savingChanges = true;
          _orderOverride = [
            ..._currentTasks.map((item) => item.id),
            reference.id,
          ];
        });
        try {
          if (!_allPositioned(current)) {
            await _renumber([for (final item in current) item.reference]);
          }
          final last = current.isEmpty ? null : _positionOf(current.last);
          await reference.set({
            'title': title,
            'done': false,
            'position': _allPositioned(current)
                ? positionBetween(last, null)
                : current.length,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          }).orQueued();
        } finally {
          if (mounted) {
            setState(() {
              _savingChanges = false;
              _orderOverride = null;
            });
          }
        }
      }
      await _saveReminder(
        reference,
        title: title,
        oldId: data['reminderId'] as int?,
        reminder: reminder,
        done: data['done'] as bool? ?? false,
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _savingChanges = false;
          _orderOverride = null;
        });
      }
      _showError('Não foi possível salvar a tarefa', error);
    }
  }

  Future<void> _saveReminder(
    DocumentReference<Map<String, dynamic>> reference, {
    required String title,
    required int? oldId,
    required TaskReminder? reminder,
    required bool done,
  }) async {
    if (oldId != null) await TaskReminders.cancel(oldId);
    if (reminder == null) {
      if (oldId != null) {
        await reference.update({
          'reminderId': FieldValue.delete(),
          'reminderAt': FieldValue.delete(),
          'reminderDays': FieldValue.delete(),
        }).orQueued();
      }
      return;
    }
    final id = oldId ?? TaskReminders.newId();
    await reference.update({
      'reminderId': id,
      'reminderAt': Timestamp.fromDate(reminder.at),
      'reminderDays': reminder.days,
    }).orQueued();
    if (!await TaskReminders.requestPermission()) {
      _showError(
        'Lembrete salvo, mas sem permissão',
        'permita notificações e alarmes exatos',
      );
      return;
    }
    if (!(done && !reminder.repeats)) {
      await TaskReminders.schedule(id: id, title: title, reminder: reminder);
    }
  }

  Future<void> _toggle(
    QueryDocumentSnapshot<Map<String, dynamic>> task,
    bool done,
  ) async {
    try {
      await task.reference.update({
        'done': done,
        'updatedAt': FieldValue.serverTimestamp(),
      }).orQueued();
      final data = task.data();
      final id = data['reminderId'] as int?;
      final reminder = _reminderOf(data);
      // Lembrete único some ao concluir; os repetitivos continuam.
      if (id != null && reminder != null && !reminder.repeats) {
        if (done) {
          await TaskReminders.cancel(id);
        } else {
          await TaskReminders.schedule(
            id: id,
            title: data['title'] as String? ?? 'Tarefa',
            reminder: reminder,
          );
        }
      }
    } catch (error) {
      _showError('Não foi possível atualizar a tarefa', error);
    }
  }

  Future<void> _delete(QueryDocumentSnapshot<Map<String, dynamic>> task) async {
    try {
      if (!await UserPreferences.confirmDelete(context, 'tarefa')) return;
      final remaining = _currentTasks
          .where((item) => item.id != task.id)
          .toList();
      setState(() {
        _savingChanges = true;
        _orderOverride = remaining.map((item) => item.id).toList();
      });
      try {
        final reminderId = task.data()['reminderId'] as int?;
        if (reminderId != null) await TaskReminders.cancel(reminderId);
        await task.reference.delete().orQueued();
      } finally {
        if (mounted) {
          setState(() {
            _savingChanges = false;
            _orderOverride = null;
          });
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _savingChanges = false;
          _orderOverride = null;
        });
      }
      _showError('Não foi possível excluir a tarefa', error);
    }
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    if (_savingChanges) return;
    final reordered = [..._currentTasks];
    final task = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, task);

    setState(() {
      _savingChanges = true;
      _orderOverride = reordered.map((item) => item.id).toList();
    });
    try {
      final position = _allPositioned(reordered)
          ? positionBetween(
              newIndex == 0 ? null : _positionOf(reordered[newIndex - 1]),
              newIndex == reordered.length - 1
                  ? null
                  : _positionOf(reordered[newIndex + 1]),
            )
          : null;
      if (position == null) {
        await _renumber([for (final item in reordered) item.reference]);
      } else {
        await task.reference.update({
          'position': position,
          'updatedAt': FieldValue.serverTimestamp(),
        }).orQueued();
      }
    } catch (error) {
      _showError('Não foi possível salvar a nova ordem', error);
    } finally {
      if (mounted) {
        setState(() {
          _savingChanges = false;
          _orderOverride = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Lista de tarefas'),
      backgroundColor: Colors.transparent,
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _savingChanges ? null : () => _openEditor(),
      backgroundColor: AppColors.green,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add_task_rounded),
      label: const Text('Adicionar tarefa'),
    ),
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _tasks.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Não foi possível carregar as tarefas: ${snapshot.error}',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final tasks = _orderedTasks(snapshot.data!.docs);
        _currentTasks = tasks;
        if (tasks.isEmpty) {
          return const Center(
            child: Text(
              'Sua lista está vazia. Adicione a primeira tarefa!',
              style: TextStyle(color: AppColors.muted),
            ),
          );
        }

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                if (_savingChanges) const LinearProgressIndicator(),
                Expanded(
                  child: ReorderableListView.builder(
                    buildDefaultDragHandles: false,
                    padding: const EdgeInsets.fromLTRB(22, 24, 22, 110),
                    itemCount: tasks.length,
                    onReorderItem: _reorder,
                    itemBuilder: (context, index) {
                      final task = tasks[index];
                      final data = task.data();
                      final done = data['done'] as bool? ?? false;
                      return Padding(
                        key: ValueKey(task.id),
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.softCream,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: AppColors.sand),
                          ),
                          child: Material(
                            type: MaterialType.transparency,
                            child: ListTile(
                              contentPadding: const EdgeInsets.fromLTRB(
                                12,
                                4,
                                4,
                                4,
                              ),
                              leading: ReorderableDelayedDragStartListener(
                                index: index,
                                child: CircleAvatar(
                                  backgroundColor: AppColors.green.withValues(
                                    alpha: .16,
                                  ),
                                  foregroundColor: AppColors.ink,
                                  child: Text(
                                    '${index + 1}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              title: Text(
                                data['title'] as String? ?? 'Tarefa',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  decoration: done
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: done ? AppColors.muted : AppColors.ink,
                                ),
                              ),
                              subtitle: _reminderLine(data),
                              onTap: _savingChanges
                                  ? null
                                  : () => _openEditor(task: task),
                              trailing: Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Checkbox(
                                    value: done,
                                    onChanged: _savingChanges
                                        ? null
                                        : (value) =>
                                              _toggle(task, value ?? false),
                                  ),
                                  IconButton(
                                    tooltip: 'Excluir tarefa',
                                    onPressed: _savingChanges
                                        ? null
                                        : () => _delete(task),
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
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
