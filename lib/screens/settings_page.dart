import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../launcher/launcher_bridge.dart';
import '../rpg/rpg_models.dart';
import '../services/update_service.dart';
import '../services/user_preferences.dart';
import '../theme/app_colors.dart';
import '../widgets/update_dialog.dart';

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
                _SettingSwitch(
                  icon: Icons.hourglass_bottom_rounded,
                  title: 'Timer',
                  value: UserPreferences.value(data, 'showTimers'),
                  onChanged: (value) =>
                      UserPreferences.set('showTimers', value),
                ),
                _SettingSwitch(
                  icon: Icons.style_rounded,
                  title: 'Flashcards',
                  value: UserPreferences.value(data, 'showFlashcards'),
                  onChanged: (value) =>
                      UserPreferences.set('showFlashcards', value),
                ),
                _SettingSwitch(
                  icon: Icons.timer_rounded,
                  title: 'Foco',
                  value: UserPreferences.value(data, 'showFocus'),
                  onChanged: (value) => UserPreferences.set('showFocus', value),
                ),
                _SettingSwitch(
                  icon: Icons.account_balance_wallet_rounded,
                  title: 'Gastos',
                  value: UserPreferences.value(data, 'showExpenses'),
                  onChanged: (value) =>
                      UserPreferences.set('showExpenses', value),
                ),
                if (LauncherBridge.isSupported)
                  _SettingSwitch(
                    icon: Icons.home_rounded,
                    title: 'Launcher',
                    value: UserPreferences.value(data, 'showLauncher'),
                    onChanged: (value) =>
                        UserPreferences.set('showLauncher', value),
                  ),
                if (LauncherBridge.isSupported)
                  _SettingSwitch(
                    icon: Icons.keyboard_rounded,
                    title: 'Teclado',
                    value: UserPreferences.value(data, 'showKeyboard'),
                    onChanged: (value) =>
                        UserPreferences.set('showKeyboard', value),
                  ),
                if (RpgAccess.isMaster(FirebaseAuth.instance.currentUser))
                  _SettingSwitch(
                    icon: Icons.auto_stories_rounded,
                    title: 'Grimório',
                    value: UserPreferences.value(data, 'showRpg'),
                    onChanged: (value) => UserPreferences.set('showRpg', value),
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
                if (UpdateService.isSupported) ...[
                  const SizedBox(height: 26),
                  const _SectionTitle('Sobre o app'),
                  const SizedBox(height: 8),
                  const _UpdateTile(),
                ],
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

class _UpdateTile extends StatefulWidget {
  const _UpdateTile();

  @override
  State<_UpdateTile> createState() => _UpdateTileState();
}

class _UpdateTileState extends State<_UpdateTile> {
  String _version = '…';
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    UpdateService.installedVersion().then((value) {
      if (mounted) setState(() => _version = value.name);
    });
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    await UpdatePrompt.checkManually(context);
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.softCream,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.sand),
      ),
      leading: const Icon(Icons.system_update_rounded, color: AppColors.purple),
      title: const Text('Procurar atualizações'),
      subtitle: Text('Versão instalada: $_version'),
      trailing: _checking
          ? const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            )
          : const Icon(Icons.chevron_right_rounded),
      onTap: _checking ? null : _check,
    ),
  );
}
