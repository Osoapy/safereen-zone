import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/offline_write.dart';
import '../theme/app_colors.dart';
import '../widgets/notice.dart';

/// Nome, meta, passo e histórico por dia de um contador.
Future<void> showCounterDetails(
  BuildContext context,
  QueryDocumentSnapshot<Map<String, dynamic>> counter,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.softCream,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => _CounterDetails(counter: counter),
);

class _CounterDetails extends StatefulWidget {
  const _CounterDetails({required this.counter});

  final QueryDocumentSnapshot<Map<String, dynamic>> counter;

  @override
  State<_CounterDetails> createState() => _CounterDetailsState();
}

class _CounterDetailsState extends State<_CounterDetails> {
  late final _data = widget.counter.data();
  late final _name = TextEditingController(text: _data['name'] as String?);
  late final _goal = TextEditingController(text: '${_data['goal'] ?? ''}');
  late final _step = TextEditingController(text: '${_data['step'] ?? 1}');
  late final _days = widget.counter.reference
      .collection('days')
      .orderBy('day', descending: true)
      .limit(60)
      .snapshots();

  @override
  void dispose() {
    _name.dispose();
    _goal.dispose();
    _step.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final step = int.tryParse(_step.text.trim()) ?? 0;
    final goal = int.tryParse(_goal.text.trim());
    if (name.isEmpty || step < 1) {
      showNotice(context, 'Informe um nome e um passo a partir de 1.');
      return;
    }
    try {
      await widget.counter.reference.update({
        'name': name,
        'step': step,
        'goal': goal == null || goal < 1 ? FieldValue.delete() : goal,
        'updatedAt': FieldValue.serverTimestamp(),
      }).orQueued();
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) showNotice(context, 'Não foi possível salvar: $error');
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      22,
      22,
      22,
      MediaQuery.viewInsetsOf(context).bottom + 24,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nome do contador'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _goal,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Meta (opcional)',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _step,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'De quanto em'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final step in const [1, 5, 10])
                ActionChip(
                  label: Text('+$step'),
                  onPressed: () => _step.text = '$step',
                ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _save, child: const Text('Salvar')),
          const SizedBox(height: 20),
          const Text(
            'Histórico',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _days,
            builder: (context, snapshot) {
              final days = snapshot.data?.docs ?? const [];
              if (days.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'As próximas mudanças aparecem aqui, dia a dia.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                );
              }
              return Column(
                children: [
                  for (final day in days)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(day.id.split('-').reversed.join('/')),
                          ),
                          Text(
                            _signed((day.data()['change'] as num?) ?? 0),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );

  static String _signed(num value) => value > 0 ? '+$value' : '$value';
}
