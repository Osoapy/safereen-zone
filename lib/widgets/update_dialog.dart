import 'dart:io';

import 'package:flutter/material.dart';

import '../services/update_service.dart';
import '../theme/app_colors.dart';

/// Diálogo "Nova versão disponível", no visual creme/laranja do app.
abstract final class UpdatePrompt {
  static bool _checkedThisSession = false;

  /// Chamado ao abrir o app. Silencioso se não houver novidade ou se falhar.
  static Future<void> checkOnLaunch(BuildContext context) async {
    if (_checkedThisSession || !UpdateService.isSupported) return;
    _checkedThisSession = true;
    try {
      final release = await UpdateService.checkForUpdate();
      if (release != null && context.mounted) await show(context, release);
    } catch (_) {
      // Sem internet ou GitHub fora do ar: tenta na próxima abertura.
    }
  }

  /// Verificação manual (Configurações), com feedback.
  static Future<void> checkManually(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final release = await UpdateService.checkForUpdate();
      if (!context.mounted) return;
      if (release == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Você já está na versão mais recente.')),
        );
      } else {
        await show(context, release);
      }
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Não foi possível verificar: $error')),
      );
    }
  }

  static Future<void> show(BuildContext context, AppRelease release) async {
    final installed = await UpdateService.installedVersion();
    if (!context.mounted) return;
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar',
      barrierColor: Colors.black.withValues(alpha: .45),
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (_, _, _) =>
          _UpdateDialog(release: release, installedName: installed.name),
      transitionBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeIn,
        );
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: .9, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.release, required this.installedName});
  final AppRelease release;
  final String installedName;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog>
    with WidgetsBindingObserver {
  double? _progress;
  String? _error;
  File? _downloaded;
  bool _needsPermission = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Voltou da tela "Instalar apps desconhecidos": tenta instalar de novo.
    if (state == AppLifecycleState.resumed &&
        _needsPermission &&
        _downloaded != null) {
      _install();
    }
  }

  Future<void> _start() async {
    setState(() {
      _progress = 0;
      _error = null;
    });
    try {
      _downloaded ??= await UpdateService.download(
        widget.release,
        onProgress: (value) {
          if (mounted) setState(() => _progress = value);
        },
      );
      await _install();
    } catch (error) {
      if (mounted) {
        setState(() {
          _progress = null;
          _error = '$error';
        });
      }
    }
  }

  Future<void> _install() async {
    if (!await UpdateService.canInstall()) {
      setState(() => _needsPermission = true);
      await UpdateService.openInstallPermissionSettings();
      return;
    }
    setState(() => _needsPermission = false);
    await UpdateService.install(_downloaded!);
  }

  @override
  Widget build(BuildContext context) {
    final busy = _progress != null && _downloaded == null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 620),
          child: Material(
            color: AppColors.softCream,
            borderRadius: BorderRadius.circular(30),
            clipBehavior: Clip.antiAlias,
            elevation: 12,
            shadowColor: AppColors.orange.withValues(alpha: .35),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(
                  from: widget.installedName,
                  to: widget.release.versionName,
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'O que há de novo',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _ReleaseNotes(widget.release.notes),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 22),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: _footer(busy),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _footer(bool busy) {
    if (busy) {
      return Column(
        key: const ValueKey('progress'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: _progress == 0 ? null : _progress,
              minHeight: 10,
              backgroundColor: AppColors.sand,
              color: AppColors.orange,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Baixando… ${((_progress ?? 0) * 100).round()}%',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted),
          ),
        ],
      );
    }
    return Column(
      key: const ValueKey('actions'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.redAccent),
            ),
          ),
        if (_needsPermission)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'Permita "Instalar apps desconhecidos" para o Safereen Zone e volte aqui.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted),
            ),
          ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.orange,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          onPressed: _downloaded != null ? _install : _start,
          icon: Icon(
            _downloaded != null
                ? Icons.install_mobile_rounded
                : Icons.download_rounded,
          ),
          label: Text(
            _downloaded != null ? 'Instalar' : 'Atualizar agora',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: AppColors.muted),
          child: const Text('Agora não'),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.from, required this.to});
  final String from;
  final String to;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.orange, AppColors.yellow],
      ),
    ),
    child: Column(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.elasticOut,
          builder: (context, value, child) =>
              Transform.scale(scale: value, child: child),
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .22),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: .6)),
            ),
            child: const Icon(
              Icons.rocket_launch_rounded,
              color: Colors.white,
              size: 36,
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Nova versão disponível',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            'v$from  →  v$to',
            style: const TextStyle(
              color: AppColors.orange,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Renderiza as notas da release (markdown simples: títulos e listas).
class _ReleaseNotes extends StatelessWidget {
  const _ReleaseNotes(this.notes);
  final String notes;

  @override
  Widget build(BuildContext context) {
    final lines = notes
        .split('\n')
        .map((line) => line.trimRight())
        .where((line) => line.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) {
      return const Text(
        'Melhorias e correções.',
        style: TextStyle(color: AppColors.muted),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final raw in lines) _line(raw.replaceAll('**', '').trim()),
      ],
    );
  }

  Widget _line(String line) {
    if (line.startsWith('#')) {
      return Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: Text(
          line.replaceFirst(RegExp(r'^#+\s*'), ''),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.purple,
          ),
        ),
      );
    }
    final bullet = RegExp(r'^[-*•]\s+').hasMatch(line);
    final text = line.replaceFirst(RegExp(r'^[-*•]\s+'), '');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (bullet)
            Container(
              margin: const EdgeInsets.only(top: 7, right: 10),
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                color: AppColors.orange,
                shape: BoxShape.circle,
              ),
            ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: AppColors.ink, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
