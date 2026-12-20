import 'package:flutter/material.dart';

import '../keyboard/keyboard_bridge.dart';
import '../keyboard/keyboard_settings_page.dart';
import '../theme/app_colors.dart';

/// Atalho para as configurações do Teclado Safereen.
class KeyboardTile extends StatefulWidget {
  const KeyboardTile({super.key});

  @override
  State<KeyboardTile> createState() => _KeyboardTileState();
}

class _KeyboardTileState extends State<KeyboardTile>
    with WidgetsBindingObserver {
  ({bool enabled, bool selected})? _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final status = await KeyboardBridge.status();
    if (mounted) setState(() => _status = status);
  }

  @override
  Widget build(BuildContext context) {
    final selected = _status?.selected == true;
    return Material(
      color: AppColors.softCream,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.sand),
        ),
        leading: Icon(
          selected ? Icons.check_circle_rounded : Icons.keyboard_rounded,
          color: selected ? AppColors.green : AppColors.purple,
        ),
        title: const Text('Teclado Safereen Zone'),
        subtitle: Text(
          selected
              ? 'Em uso. Idioma, vibração, som e mais.'
              : 'Ativar e configurar idioma, vibração e som.',
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const KeyboardSettingsPage(),
            ),
          );
          await _refresh();
        },
      ),
    );
  }
}
