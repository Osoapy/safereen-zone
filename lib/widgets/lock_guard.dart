import 'package:flutter/material.dart';

import '../services/device_lock.dart';
import '../theme/app_colors.dart';

/// Esconde [child] até o desbloqueio, e de novo sempre que o app sai da tela.
/// A cobertura fica por cima de tudo, inclusive de janelas abertas pela tela.
class LockGuard extends StatefulWidget {
  const LockGuard({
    super.key,
    required this.locked,
    required this.reason,
    required this.child,
  });

  final bool locked;
  final String reason;
  final Widget child;

  @override
  State<LockGuard> createState() => _LockGuardState();
}

class _LockGuardState extends State<LockGuard> {
  AppLifecycleListener? _lifecycle;
  OverlayEntry? _cover;
  late bool _opened = !widget.locked;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _hide, onResume: _resume);
    if (widget.locked) DeviceLock.hideFromRecents(true);
    if (!_opened) WidgetsBinding.instance.addPostFrameCallback((_) => _ask());
  }

  @override
  void didUpdateWidget(LockGuard old) {
    super.didUpdateWidget(old);
    if (old.locked != widget.locked) DeviceLock.hideFromRecents(widget.locked);
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _removeCover();
    if (widget.locked) DeviceLock.hideFromRecents(false);
    super.dispose();
  }

  void _removeCover() {
    _cover?.remove();
    _cover?.dispose();
    _cover = null;
  }

  void _hide() {
    // O próprio pedido de senha do Android também esconde o app.
    if (!widget.locked || _asking || _cover != null || !_opened) return;
    final cover = OverlayEntry(builder: (_) => _LockedScreen(onUnlock: _ask));
    _cover = cover;
    Overlay.of(context, rootOverlay: true).insert(cover);
  }

  void _resume() {
    if (_cover != null) _ask();
  }

  Future<void> _ask() async {
    if (_asking) return;
    _asking = true;
    final ok = await DeviceLock.authenticate(widget.reason);
    if (mounted && ok) {
      _removeCover();
      setState(() => _opened = true);
    }
    // Só depois de o app voltar à frente, para o retorno não pedir de novo.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    _asking = false;
  }

  @override
  Widget build(BuildContext context) =>
      _opened ? widget.child : _LockedScreen(onUnlock: _ask);
}

class _LockedScreen extends StatelessWidget {
  const _LockedScreen({required this.onUnlock});

  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_rounded, size: 56, color: AppColors.purple),
          const SizedBox(height: 16),
          const Text(
            'Bloqueado',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onUnlock,
            icon: const Icon(Icons.fingerprint_rounded),
            label: const Text('Desbloquear'),
          ),
        ],
      ),
    ),
  );
}
