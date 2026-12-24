import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../services/user_preferences.dart';
import '../services/offline_write.dart';
import '../widgets/dispose_after_close.dart';
import '../widgets/notice.dart';

class CounterPage extends StatefulWidget {
  const CounterPage({super.key, this.account});

  /// Documento users/{uid}; só muda nos testes.
  final DocumentReference<Map<String, dynamic>>? account;

  @override
  State<CounterPage> createState() => _CounterPageState();
}

class _CounterPageState extends State<CounterPage> {
  late final CollectionReference<Map<String, dynamic>> _counters;
  int _quickValue = 0;
  bool _showQuick = true;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _settingsSubscription;

  @override
  void initState() {
    super.initState();
    final account =
        widget.account ??
        FirebaseFirestore.instance
            .collection('users')
            .doc(FirebaseAuth.instance.currentUser!.uid);
    _counters = account.collection('counters');
    final settings = account.collection('settings').doc('preferences');
    _settingsSubscription = settings.snapshots().listen((snapshot) {
      final visible = UserPreferences.value(
        snapshot.data(),
        'showQuickCounter',
      );
      if (mounted && visible != _showQuick) {
        setState(() => _showQuick = visible);
      }
    });
  }

  @override
  void dispose() {
    _settingsSubscription?.cancel();
    super.dispose();
  }

  Future<String?> _askName(String title) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Nome do contador'),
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
    controller.disposeAfterClose();
    return name;
  }

  Future<void> _saveCounter({int value = 0, bool resetQuick = false}) async {
    final name = await _askName(
      value == 0 ? 'Novo contador' : 'Salvar contador rápido',
    );
    if (name == null || name.isEmpty) return;
    await _counters.add({
      'name': name,
      'value': value,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }).orQueued();
    if (resetQuick && mounted) setState(() => _quickValue = 0);
  }

  /// `increment` em vez de transação: transações falham sem internet.
  Future<void> _change(
    DocumentReference<Map<String, dynamic>> ref,
    int amount,
  ) async {
    try {
      await ref.update({
        'value': FieldValue.increment(amount),
        'updatedAt': FieldValue.serverTimestamp(),
      }).orQueued();
    } catch (error) {
      if (mounted) showNotice(context, 'Não foi possível atualizar: $error');
    }
  }

  /// Bloqueado, o contador só mostra o número até ser desbloqueado.
  Future<void> _setLocked(
    DocumentReference<Map<String, dynamic>> ref,
    bool locked,
  ) async {
    try {
      await ref.update({'locked': locked}).orQueued();
    } catch (error) {
      if (mounted) showNotice(context, 'Não foi possível atualizar: $error');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Contadores'),
      backgroundColor: Colors.transparent,
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _saveCounter,
      backgroundColor: AppColors.orange,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add_rounded),
      label: const Text('Novo contador'),
    ),
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _counters.orderBy('createdAt', descending: true).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Não foi possível carregar seus contadores.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = snapshot.data!.docs;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 110),
              children: [
                if (_showQuick) ...[
                  _QuickCounter(
                    value: _quickValue,
                    onMinus: _quickValue > 0
                        ? () => setState(() => _quickValue--)
                        : null,
                    onPlus: () => setState(() => _quickValue++),
                    onReset: _quickValue > 0
                        ? () => setState(() => _quickValue = 0)
                        : null,
                    onSave: () =>
                        _saveCounter(value: _quickValue, resetQuick: true),
                  ),
                  const SizedBox(height: 30),
                ],
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Contadores salvos',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '${docs.length}',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (docs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Text(
                      'Você ainda não salvou nenhum contador.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                  )
                else
                  ...docs.map(
                    (doc) => Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _savedCounter(doc),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _savedCounter(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final value = (data['value'] as num?)?.toInt() ?? 0;
    final locked = data['locked'] == true;
    final number = Text(
      '$value',
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 10, 12),
      decoration: BoxDecoration(
        color: AppColors.softCream,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.sand),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  data['name'] as String? ?? 'Sem nome',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (locked) ...[const SizedBox(width: 12), number],
              IconButton(
                tooltip: locked ? 'Desbloquear contador' : 'Bloquear contador',
                color: locked ? AppColors.orange : AppColors.muted,
                onPressed: () => _setLocked(doc.reference, !locked),
                icon: Icon(
                  locked ? Icons.lock_rounded : Icons.lock_open_rounded,
                ),
              ),
              if (!locked)
                IconButton(
                  tooltip: 'Excluir contador',
                  color: Colors.redAccent,
                  onPressed: () async {
                    if (await UserPreferences.confirmDelete(
                      context,
                      'contador',
                    )) {
                      await doc.reference.delete().orQueued();
                    }
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
            ],
          ),
          if (!locked)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filledTonal(
                  tooltip: 'Diminuir',
                  onPressed: value > 0
                      ? () => _change(doc.reference, -1)
                      : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 84),
                  child: number,
                ),
                IconButton.filled(
                  tooltip: 'Aumentar',
                  onPressed: () => _change(doc.reference, 1),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.orange,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _QuickCounter extends StatelessWidget {
  const _QuickCounter({
    required this.value,
    required this.onMinus,
    required this.onPlus,
    required this.onReset,
    required this.onSave,
  });
  final int value;
  final VoidCallback? onMinus;
  final VoidCallback onPlus;
  final VoidCallback? onReset;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
    decoration: BoxDecoration(
      color: AppColors.softCream,
      borderRadius: BorderRadius.circular(34),
      border: Border.all(color: AppColors.sand),
      boxShadow: const [
        BoxShadow(
          color: Color(0x10000000),
          blurRadius: 28,
          offset: Offset(0, 14),
        ),
      ],
    ),
    child: Column(
      children: [
        const Text(
          'CONTADOR RÁPIDO',
          style: TextStyle(
            color: AppColors.green,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 22),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Text(
            '$value',
            key: ValueKey(value),
            style: const TextStyle(
              fontSize: 82,
              height: 1,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ),
        const SizedBox(height: 30),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _BigButton(
              icon: Icons.remove_rounded,
              onPressed: onMinus,
              background: AppColors.sand,
              foreground: AppColors.ink,
            ),
            const SizedBox(width: 18),
            _BigButton(
              icon: Icons.add_rounded,
              onPressed: onPlus,
              background: AppColors.orange,
              foreground: Colors.white,
              large: true,
            ),
          ],
        ),
        const SizedBox(height: 20),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: onReset,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Zerar'),
            ),
            FilledButton.tonalIcon(
              onPressed: onSave,
              icon: const Icon(Icons.bookmark_add_outlined),
              label: const Text('Salvar com nome'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.icon,
    required this.onPressed,
    required this.background,
    required this.foreground,
    this.large = false,
  });
  final IconData icon;
  final VoidCallback? onPressed;
  final Color background;
  final Color foreground;
  final bool large;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: large ? 76 : 62,
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      child: Icon(icon, size: large ? 34 : 28),
    ),
  );
}
