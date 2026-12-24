import 'package:flutter/material.dart';

import '../launcher/launcher_bridge.dart';
import '../theme/app_colors.dart';

/// Modo banco: desliga o serviço de acessibilidade do Safereen enquanto o
/// usuário usa o app do banco, e religa depois.
class BankModeTile extends StatefulWidget {
  const BankModeTile({super.key, this.onChanged});

  final VoidCallback? onChanged;

  @override
  State<BankModeTile> createState() => _BankModeTileState();
}

class _BankModeTileState extends State<BankModeTile>
    with WidgetsBindingObserver {
  LauncherStatus? _status;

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
    final status = await LauncherBridge.status();
    if (mounted) setState(() => _status = status);
  }

  Future<void> _toggle(bool on) async {
    final done = await LauncherBridge.setBankMode(on);
    // Sem a permissão do ADB, só o usuário consegue religar o serviço.
    if (!done) await LauncherBridge.openAccessibilitySettings();
    await _refresh();
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    // Sem os gestos do Safereen não há o que desligar para usar o banco.
    if (status == null || !status.needsBankMode) return const SizedBox.shrink();
    return Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          SwitchListTile(
            secondary: const Icon(
              Icons.account_balance_rounded,
              color: AppColors.purple,
            ),
            title: const Text('Modo banco'),
            subtitle: Text(
              status.bankMode
                  ? 'Gestos e acessibilidade desligados.'
                  : 'Desliga os gestos e a acessibilidade para usar o banco.',
            ),
            value: status.bankMode,
            onChanged: _toggle,
          ),
          CheckboxListTile(
            secondary: const Icon(
              Icons.notifications_rounded,
              color: AppColors.purple,
            ),
            title: const Text('Notificação do modo banco'),
            subtitle: const Text(
              'Fica fixa no topo enquanto os gestos estão em uso.',
            ),
            value: status.bankNotification,
            onChanged: (value) async {
              await LauncherBridge.setBankNotification(value ?? false);
              await _refresh();
            },
          ),
        ],
      ),
    );
  }
}
