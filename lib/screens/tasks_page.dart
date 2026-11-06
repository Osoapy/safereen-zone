import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/user_preferences.dart';
import '../theme/app_colors.dart';

class TasksPage extends StatefulWidget {
  const TasksPage({super.key});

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
    _tasks = FirebaseFirestore.instance
        .collection('users')
        .doc(FirebaseAuth.instance.currentUser!.uid)
        .collection('tasks');
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _orderedTasks(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> tasks,
  ) {
    final ordered = [...tasks];
    final hasPositions = ordered.every(
      (task) => task.data()['position'] is num,
    );
    if (hasPositions) {
      ordered.sort((a, b) {
        final positionA = (a.data()['position'] as num).toInt();
        final positionB = (b.data()['position'] as num).toInt();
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

  Future<void> _persistOrder(
    List<DocumentReference<Map<String, dynamic>>> references, {
    DocumentReference<Map<String, dynamic>>? newTask,
    String? newTaskTitle,
  }) async {
    for (var start = 0; start < references.length; start += 450) {
      final batch = FirebaseFirestore.instance.batch();
      final end = start + 450 < references.length
          ? start + 450
          : references.length;
      for (var index = start; index < end; index++) {
        final reference = references[index];
        batch.set(reference, {
          'position': index,
          'updatedAt': FieldValue.serverTimestamp(),
          if (reference == newTask) ...{
            'title': newTaskTitle,
            'done': false,
            'createdAt': FieldValue.serverTimestamp(),
          },
        }, SetOptions(merge: true));
      }
      await batch.commit();
    }
  }

  void _showError(String message, Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$message: $error')));
  }

  Future<void> _openEditor({
    QueryDocumentSnapshot<Map<String, dynamic>>? task,
  }) async {
    final controller = TextEditingController(
      text: task?.data()['title'] as String? ?? '',
    );
    final title = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(task == null ? 'Nova tarefa' : 'Editar tarefa'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'O que precisa fazer?'),
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (title == null || title.isEmpty) return;

    try {
      if (task != null) {
        await task.reference.update({
          'title': title,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return;
      }

      final newTask = _tasks.doc();
      final references = [
        ..._currentTasks.map((item) => item.reference),
        newTask,
      ];
      setState(() {
        _savingChanges = true;
        _orderOverride = [..._currentTasks.map((item) => item.id), newTask.id];
      });
      try {
        await _persistOrder(references, newTask: newTask, newTaskTitle: title);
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
      _showError('Não foi possível salvar a tarefa', error);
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
      });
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
        await task.reference.delete();
        await _persistOrder(remaining.map((item) => item.reference).toList());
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
      await _persistOrder(reordered.map((item) => item.reference).toList());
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
