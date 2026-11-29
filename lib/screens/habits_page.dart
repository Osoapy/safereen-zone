import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/user_preferences.dart';
import '../theme/app_colors.dart';

/// Chave de dia no formato yyyy-mm-dd (hora local).
String dayKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Dias seguidos concluídos até hoje (ou até ontem, se hoje ainda não).
int habitStreak(Set<String> done, [DateTime? today]) {
  var day = today ?? DateTime.now();
  day = DateTime(day.year, day.month, day.day);
  if (!done.contains(dayKey(day))) {
    day = DateTime(day.year, day.month, day.day - 1);
  }
  var streak = 0;
  while (done.contains(dayKey(day))) {
    streak++;
    day = DateTime(day.year, day.month, day.day - 1);
  }
  return streak;
}

class HabitsPage extends StatefulWidget {
  const HabitsPage({super.key});

  @override
  State<HabitsPage> createState() => _HabitsPageState();
}

class _HabitsPageState extends State<HabitsPage> {
  static const _weekdays = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];
  late final _habits = FirebaseFirestore.instance
      .collection('users')
      .doc(FirebaseAuth.instance.currentUser!.uid)
      .collection('habits');

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _edit([
    QueryDocumentSnapshot<Map<String, dynamic>>? habit,
  ]) async {
    final controller = TextEditingController(
      text: habit?.data()['name'] as String? ?? '',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(habit == null ? 'Novo hábito' : 'Editar hábito'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Ex.: beber 2 L de água, ler 10 páginas',
          ),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    try {
      if (habit == null) {
        await _habits.add({
          'name': name,
          'done': <String>[],
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else {
        await habit.reference.update({'name': name});
      }
    } catch (error) {
      _message('Não foi possível salvar: $error');
    }
  }

  Future<void> _toggle(
    QueryDocumentSnapshot<Map<String, dynamic>> habit,
    String key,
    bool done,
  ) async {
    try {
      await habit.reference.update({
        'done': done
            ? FieldValue.arrayUnion([key])
            : FieldValue.arrayRemove([key]),
      });
    } catch (error) {
      _message('Não foi possível atualizar: $error');
    }
  }

  Future<void> _delete(
    QueryDocumentSnapshot<Map<String, dynamic>> habit,
  ) async {
    try {
      if (!await UserPreferences.confirmDelete(context, 'hábito')) return;
      await habit.reference.delete();
    } catch (error) {
      _message('Não foi possível excluir: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final week = [
      for (var offset = 6; offset >= 0; offset--)
        DateTime(today.year, today.month, today.day - offset),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hábitos'),
        backgroundColor: Colors.transparent,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        backgroundColor: AppColors.green,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Novo hábito'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _habits.orderBy('createdAt').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Erro: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final habits = snapshot.data!.docs;
          if (habits.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Nenhum hábito ainda. Crie o primeiro e marque todo dia!',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
            );
          }
          final doneToday = habits
              .where(
                (h) => (h.data()['done'] as List<dynamic>? ?? const [])
                    .contains(dayKey(today)),
              )
              .length;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 110),
                children: [
                  Text(
                    'Hoje: $doneToday de ${habits.length}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: doneToday / habits.length,
                      minHeight: 10,
                      color: AppColors.green,
                      backgroundColor: AppColors.sand,
                    ),
                  ),
                  const SizedBox(height: 18),
                  for (final habit in habits) _habitCard(habit, week, today),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _habitCard(
    QueryDocumentSnapshot<Map<String, dynamic>> habit,
    List<DateTime> week,
    DateTime today,
  ) {
    final data = habit.data();
    final done = {
      ...(data['done'] as List<dynamic>? ?? const []).cast<String>(),
    };
    final todayDone = done.contains(dayKey(today));
    final streak = habitStreak(done, today);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
        decoration: BoxDecoration(
          color: AppColors.softCream,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.sand),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _edit(habit),
                    child: Text(
                      data['name'] as String? ?? 'Hábito',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                  ),
                ),
                if (streak > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(
                      '🔥 $streak',
                      style: const TextStyle(
                        color: AppColors.orange,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                Checkbox(
                  value: todayDone,
                  activeColor: AppColors.green,
                  onChanged: (value) =>
                      _toggle(habit, dayKey(today), value ?? false),
                ),
                IconButton(
                  tooltip: 'Excluir hábito',
                  color: Colors.redAccent,
                  onPressed: () => _delete(habit),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                for (final day in week)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(99),
                      onTap: () => _toggle(
                        habit,
                        dayKey(day),
                        !done.contains(dayKey(day)),
                      ),
                      child: CircleAvatar(
                        radius: 15,
                        backgroundColor: done.contains(dayKey(day))
                            ? AppColors.green
                            : AppColors.sand.withValues(alpha: .6),
                        child: Text(
                          _weekdays[day.weekday - 1],
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: done.contains(dayKey(day))
                                ? Colors.white
                                : AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
