import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/user_preferences.dart';
import '../theme/app_colors.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Configurações'),
      backgroundColor: Colors.transparent,
    ),
    body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: UserPreferences.stream,
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 40),
              children: [
                const _SectionTitle('Apps visíveis'),
                const SizedBox(height: 8),
                _SettingSwitch(
                  icon: Icons.add_chart_rounded,
                  title: 'Contadores',
                  value: UserPreferences.value(data, 'showCounters'),
                  onChanged: (value) =>
                      UserPreferences.set('showCounters', value),
                ),
                _SettingSwitch(
                  icon: Icons.format_list_numbered_rounded,
                  title: 'Lista de tarefas',
                  value: UserPreferences.value(data, 'showTasks'),
                  onChanged: (value) => UserPreferences.set('showTasks', value),
                ),
                _SettingSwitch(
                  icon: Icons.auto_stories_rounded,
                  title: 'Meu diário',
                  value: UserPreferences.value(data, 'showJournal'),
                  onChanged: (value) =>
                      UserPreferences.set('showJournal', value),
                ),
                _SettingSwitch(
                  icon: Icons.grid_on_rounded,
                  title: 'Sudoku',
                  value: UserPreferences.value(data, 'showSudoku'),
                  onChanged: (value) =>
                      UserPreferences.set('showSudoku', value),
                ),
                _SettingSwitch(
                  icon: Icons.alarm_rounded,
                  title: 'Alarmes',
                  value: UserPreferences.value(data, 'showAlarms'),
                  onChanged: (value) =>
                      UserPreferences.set('showAlarms', value),
                ),
                const SizedBox(height: 26),
                const _SectionTitle('Contadores'),
                const SizedBox(height: 8),
                _SettingSwitch(
                  icon: Icons.speed_rounded,
                  title: 'Mostrar contador rápido',
                  subtitle: 'Exibe o contador grande no topo.',
                  value: UserPreferences.value(data, 'showQuickCounter'),
                  onChanged: (value) =>
                      UserPreferences.set('showQuickCounter', value),
                ),
                const SizedBox(height: 26),
                const _SectionTitle('Confirmações'),
                const SizedBox(height: 8),
                _SettingSwitch(
                  icon: Icons.delete_outline_rounded,
                  title: 'Confirmar antes de excluir',
                  subtitle: 'Mostra um aviso antes de apagar itens.',
                  value: UserPreferences.value(data, 'confirmDelete'),
                  onChanged: (value) =>
                      UserPreferences.set('confirmDelete', value),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
  );
}

class _SettingSwitch extends StatelessWidget {
  const _SettingSwitch({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: AppColors.softCream,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: SwitchListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.sand),
        ),
        secondary: Icon(icon, color: AppColors.purple),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle!),
        value: value,
        onChanged: onChanged,
      ),
    ),
  );
}
