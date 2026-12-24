import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/task_reminders.dart';
import '../services/user_preferences.dart';
import '../theme/app_colors.dart';
import '../services/offline_write.dart';
import '../widgets/dispose_after_close.dart';
import '../widgets/motion.dart';
import '../widgets/notice.dart';
import '../widgets/undo.dart';

typedef _Task = QueryDocumentSnapshot<Map<String, dynamic>>;

/// Subtarefas gravadas dentro da tarefa.
List<({String title, bool done})> subtasksOf(Map<String, dynamic> data) => [
  for (final item in data['subtasks'] as List<dynamic>? ?? const [])
    if (item is Map)
      (title: item['title'] as String? ?? '', done: item['done'] == true),
];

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
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _stream;
  List<String>? _orderOverride;

  /// Mudança de ordem mais nova: só ela solta [_orderOverride].
  int _orderTurn = 0;

  /// Renumerando a lista inteira: até acabar, nada mais pode mudar.
  bool _savingChanges = false;

  /// Sendo excluídas: somem da lista antes de o servidor confirmar.
  final _deleting = <String>{};
  bool _showDone = false;

  static bool _isDone(_Task task) => task.data()['done'] == true;

  @override
  void initState() {
    super.initState();
    final account =
        widget.account ??
        FirebaseFirestore.instance
            .collection('users')
            .doc(FirebaseAuth.instance.currentUser!.uid);
    _tasks = account.collection('tasks');
    _stream = _tasks.snapshots();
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
    if (mounted) showNotice(context, '$message: $error');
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
            style: TextStyle(color: AppColors.muted, fontSize: 13),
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
    final subtasks = [
      for (final item in subtasksOf(data))
        (text: TextEditingController(text: item.title), done: item.done),
    ];
    final removed = <TextEditingController>[];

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
                  for (final item in subtasks)
                    Padding(
                      key: ObjectKey(item.text),
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Icon(
                            Icons.subdirectory_arrow_right_rounded,
                            color: AppColors.muted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextField(
                              controller: item.text,
                              autofocus: item.text.text.isEmpty,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                hintText: 'Subtarefa',
                                isDense: true,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remover subtarefa',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => setDialogState(() {
                              subtasks.remove(item);
                              removed.add(item.text);
                            }),
                          ),
                        ],
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setDialogState(
                        () => subtasks.add((
                          text: TextEditingController(),
                          done: false,
                        )),
                      ),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Subtarefa'),
                    ),
                  ),
                  if (TaskReminders.supported) ...[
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
                        style: TextStyle(color: AppColors.muted),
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
                  showNotice(
                    dialogContext,
                    'Escolha um horário futuro pro lembrete.',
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
    final newSubtasks = [
      for (final item in subtasks)
        if (item.text.text.trim().isNotEmpty)
          {'title': item.text.text.trim(), 'done': item.done},
    ];
    for (final field in [...subtasks.map((item) => item.text), ...removed]) {
      field.disposeAfterClose();
    }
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
          'subtasks': newSubtasks,
          'updatedAt': FieldValue.serverTimestamp(),
        }).orQueued();
      } else {
        reference = _tasks.doc();
        final current = [..._currentTasks];
        final turn = ++_orderTurn;
        setState(() {
          _savingChanges = !_allPositioned(current);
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
            if (newSubtasks.isNotEmpty) 'subtasks': newSubtasks,
            'done': false,
            'position': _allPositioned(current)
                ? positionBetween(last, null)
                : current.length,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          }).orQueued();
        } finally {
          _releaseOrder(turn);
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
      _showError('Não foi possível salvar a tarefa', error);
    }
  }

  void _releaseOrder(int turn) {
    if (!mounted || turn != _orderTurn) return;
    setState(() {
      _savingChanges = false;
      _orderOverride = null;
    });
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
      if (!mounted) return;
      setState(() => _deleting.add(task.id));
      try {
        final reminderId = task.data()['reminderId'] as int?;
        if (reminderId != null) await TaskReminders.cancel(reminderId);
        if (!mounted) return;
        await deleteWithUndo(
          context,
          [task],
          'Tarefa excluída',
          onUndo: () => _restoreReminders([task]),
        );
      } finally {
        if (mounted) setState(() => _deleting.remove(task.id));
      }
    } catch (error) {
      _showError('Não foi possível excluir a tarefa', error);
    }
  }

  Future<void> _restoreReminders(List<_Task> tasks) => TaskReminders.syncAll([
    for (final task in tasks)
      {
        ...task.data(),
        'reminderAt': (task.data()['reminderAt'] as Timestamp?)?.toDate(),
      },
  ]);

  Future<void> _clearDone(List<_Task> done) async {
    try {
      for (final task in done) {
        final id = task.data()['reminderId'] as int?;
        if (id != null) await TaskReminders.cancel(id);
      }
      if (!mounted) return;
      await deleteWithUndo(
        context,
        done,
        done.length == 1
            ? '1 tarefa concluída apagada'
            : '${done.length} tarefas concluídas apagadas',
        onUndo: () => _restoreReminders(done),
      );
    } catch (error) {
      _showError('Não foi possível limpar as concluídas', error);
    }
  }

  Future<void> _toggleSubtask(_Task task, int index, bool done) async {
    final items = subtasksOf(task.data());
    try {
      await task.reference.update({
        'subtasks': [
          for (final (position, item) in items.indexed)
            {'title': item.title, 'done': position == index ? done : item.done},
        ],
        'updatedAt': FieldValue.serverTimestamp(),
      }).orQueued();
    } catch (error) {
      _showError('Não foi possível atualizar a subtarefa', error);
    }
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    if (_savingChanges) return;
    final current = _currentTasks.where((task) => !_deleting.contains(task.id));
    final done = current.where(_isDone).toList();
    final reordered = current.where((task) => !_isDone(task)).toList();
    final task = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, task);
    final position = _allPositioned(reordered)
        ? positionBetween(
            newIndex == 0 ? null : _positionOf(reordered[newIndex - 1]),
            newIndex == reordered.length - 1
                ? null
                : _positionOf(reordered[newIndex + 1]),
          )
        : null;

    final turn = ++_orderTurn;
    setState(() {
      _savingChanges = position == null;
      _orderOverride = [
        ...reordered.map((item) => item.id),
        ...done.map((item) => item.id),
      ];
    });
    try {
      if (position == null) {
        await _renumber([
          for (final item in [...reordered, ...done]) item.reference,
        ]);
      } else {
        await task.reference.update({
          'position': position,
          'updatedAt': FieldValue.serverTimestamp(),
        }).orQueued();
      }
    } catch (error) {
      _showError('Não foi possível salvar a nova ordem', error);
    } finally {
      _releaseOrder(turn);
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
    body: FadeStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _stream,
      stateOf: (data) => data.docs.isEmpty,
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
          return Center(
            child: Text(
              'Sua lista está vazia. Adicione a primeira tarefa!',
              style: TextStyle(color: AppColors.muted),
            ),
          );
        }

        final shown = tasks.where((task) => !_deleting.contains(task.id));
        final active = shown.where((task) => !_isDone(task)).toList();
        final done = shown.where(_isDone).toList();
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            // A barra fica por cima: não empurra a lista.
            child: Stack(
              children: [
                Presence<_Task>(
                  items: active,
                  id: (task) => task.id,
                  hold: true,
                  builder: (context, items) => ReorderableListView.builder(
                    buildDefaultDragHandles: false,
                    padding: const EdgeInsets.fromLTRB(22, 24, 22, 110),
                    itemCount: items.length,
                    onReorderItem: (from, to) {
                      if (items[from].leaving) return;
                      final move = presentMove(items, from, to);
                      _reorder(move.from, move.to);
                    },
                    itemBuilder: (context, index) => KeyedSubtree(
                      key: ValueKey(items[index].id),
                      child: items[index].wrap(
                        _tile(
                          items[index].item,
                          index: index,
                          number: items
                              .take(index)
                              .where((entry) => !entry.leaving)
                              .length,
                          leaving: items[index].leaving,
                        ),
                      ),
                    ),
                    footer: Collapsible(
                      open: done.isNotEmpty,
                      child: _doneSection(done),
                    ),
                  ),
                ),
                if (_savingChanges)
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );

  /// Arrastar o número muda a posição; as concluídas não têm posição.
  Widget _handle(int? index, Widget child, {required bool enabled}) =>
      index == null
      ? child
      : ReorderableDelayedDragStartListener(
          index: index,
          enabled: enabled,
          child: child,
        );

  Widget? _details(_Task task) {
    final reminder = _reminderLine(task.data());
    final items = subtasksOf(task.data());
    if (reminder == null && items.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?reminder,
        for (final (index, item) in items.indexed)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _toggleSubtask(task, index, !item.done),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SwapIcon(
                    item.done
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 20,
                    color: item.done ? AppColors.green : AppColors.muted,
                    semanticLabel: item.done ? 'Feita' : 'A fazer',
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: _TaskText(item.title, done: item.done)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _doneSection(List<_Task> done) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _showDone = !_showDone),
                icon: AnimatedRotation(
                  turns: _showDone ? .5 : 0,
                  duration: Motion.medium,
                  curve: Curves.easeOutCubic,
                  child: const Icon(Icons.expand_more_rounded),
                ),
                label: Text('Concluídas (${done.length})'),
              ),
            ),
          ),
          TextButton(
            onPressed: _savingChanges ? null : () => _clearDone(done),
            child: const Text('Limpar concluídas'),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Collapsible(
        open: _showDone,
        child: Presence<_Task>(
          items: done,
          id: (task) => task.id,
          hold: true,
          builder: (context, items) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final entry in items)
                KeyedSubtree(
                  key: ValueKey(entry.id),
                  child: entry.wrap(_tile(entry.item, leaving: entry.leaving)),
                ),
            ],
          ),
        ),
      ),
    ],
  );

  /// [index] é a posição na lista de pendentes (null = concluída) e [number],
  /// quantas vêm antes. Saindo ([leaving]), já mostra o estado novo.
  Widget _tile(_Task task, {int? index, int number = 0, bool leaving = false}) {
    final data = task.data();
    final done =
        _isDone(task) !=
        (leaving &&
            _currentTasks.any(
              (other) => other.id == task.id && _isDone(other) != _isDone(task),
            ));
    return Padding(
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
            contentPadding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            leading: _handle(
              index,
              CircleAvatar(
                backgroundColor: AppColors.green.withValues(alpha: .16),
                foregroundColor: AppColors.ink,
                child: AnimatedSwitcher(
                  duration: Motion.fast,
                  child: done
                      ? const Icon(Icons.check_rounded, key: ValueKey('done'))
                      : Text(
                          '${number + 1}',
                          key: ValueKey(number),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                ),
              ),
              enabled: !leaving,
            ),
            title: _TaskText(
              data['title'] as String? ?? 'Tarefa',
              done: done,
              weight: FontWeight.w600,
            ),
            subtitle: _details(task),
            onTap: _savingChanges ? null : () => _openEditor(task: task),
            trailing: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Checkbox(
                  value: done,
                  onChanged: _savingChanges
                      ? null
                      : (value) => _toggle(task, value ?? false),
                ),
                IconButton(
                  tooltip: 'Excluir tarefa',
                  onPressed: _savingChanges ? null : () => _delete(task),
                  color: Colors.redAccent,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Texto que vai ficando apagado e riscado ao concluir.
class _TaskText extends StatelessWidget {
  const _TaskText(this.text, {required this.done, this.weight});

  final String text;
  final bool done;
  final FontWeight? weight;

  @override
  Widget build(BuildContext context) => AnimatedDefaultTextStyle(
    duration: Motion.fast,
    style: DefaultTextStyle.of(context).style.copyWith(
      fontWeight: weight,
      color: done ? AppColors.muted : AppColors.ink,
      decoration: done ? TextDecoration.lineThrough : TextDecoration.none,
    ),
    child: Text(text),
  );
}
