import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/user_preferences.dart';
import '../theme/app_colors.dart';
import '../services/offline_write.dart';
import '../widgets/dispose_after_close.dart';

/// Formata centavos como "R$ 1.234,56".
String formatCents(int cents) {
  final negative = cents < 0;
  final value = cents.abs();
  final reais = (value ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  final rest = (value % 100).toString().padLeft(2, '0');
  return '${negative ? '-' : ''}R\$ $reais,$rest';
}

/// Lê "12,50", "12.50", "1.234,56" ou "R$ 7" em centavos.
int? parseCents(String input) {
  var text = input.replaceAll(RegExp(r'[^0-9,.]'), '');
  if (text.isEmpty) return null;
  if (text.contains(',')) {
    text = text.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'\.\d{3}$').hasMatch(text)) {
    text = text.replaceAll('.', '');
  }
  final value = double.tryParse(text);
  if (value == null || value <= 0) return null;
  return (value * 100).round();
}

class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});

  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  static const _categories = <String, IconData>{
    'Mercado': Icons.shopping_cart_rounded,
    'Comida': Icons.restaurant_rounded,
    'Transporte': Icons.directions_bus_rounded,
    'Casa': Icons.home_rounded,
    'Saúde': Icons.favorite_rounded,
    'Lazer': Icons.celebration_rounded,
    'Compras': Icons.shopping_bag_rounded,
    'Contas': Icons.receipt_long_rounded,
    'Outros': Icons.more_horiz_rounded,
  };
  static const _months = [
    'Janeiro',
    'Fevereiro',
    'Março',
    'Abril',
    'Maio',
    'Junho',
    'Julho',
    'Agosto',
    'Setembro',
    'Outubro',
    'Novembro',
    'Dezembro',
  ];

  late final _expenses = FirebaseFirestore.instance
      .collection('users')
      .doc(FirebaseAuth.instance.currentUser!.uid)
      .collection('expenses');
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _edit([QueryDocumentSnapshot<Map<String, dynamic>>? doc]) async {
    final data = doc?.data();
    final amount = TextEditingController(
      text: data == null
          ? ''
          : formatCents(
              (data['amount'] as num).toInt(),
            ).replaceFirst('R\$ ', ''),
    );
    final description = TextEditingController(
      text: data?['description'] as String? ?? '',
    );
    var category = data?['category'] as String? ?? 'Mercado';
    var date = (data?['date'] as Timestamp?)?.toDate() ?? DateTime.now();

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.softCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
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
                Text(
                  doc == null ? 'Novo gasto' : 'Editar gasto',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: amount,
                  autofocus: doc == null,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Valor',
                    prefixText: 'R\$ ',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: description,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Descrição (opcional)',
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final entry in _categories.entries)
                      ChoiceChip(
                        avatar: Icon(entry.value, size: 18),
                        label: Text(entry.key),
                        selected: category == entry.key,
                        onSelected: (_) =>
                            setSheetState(() => category = entry.key),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: date,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(DateTime.now().year + 1),
                    );
                    if (picked != null) setSheetState(() => date = picked);
                  },
                  icon: const Icon(Icons.calendar_month_rounded),
                  label: Text(
                    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}',
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.orange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () {
                    if (parseCents(amount.text) == null) {
                      _message('Informe um valor válido.');
                      return;
                    }
                    Navigator.pop(sheetContext, true);
                  },
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Salvar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final cents = parseCents(amount.text);
    final text = description.text.trim();
    amount.disposeAfterClose();
    description.disposeAfterClose();
    if (ok != true || cents == null) return;
    final values = {
      'amount': cents,
      'description': text,
      'category': category,
      'date': Timestamp.fromDate(DateTime(date.year, date.month, date.day)),
    };
    try {
      if (doc == null) {
        await _expenses.add({
          ...values,
          'createdAt': FieldValue.serverTimestamp(),
        }).orQueued();
        setState(() => _month = DateTime(date.year, date.month));
      } else {
        await doc.reference.update(values).orQueued();
      }
    } catch (error) {
      _message('Não foi possível salvar: $error');
    }
  }

  Future<void> _delete(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    try {
      if (!await UserPreferences.confirmDelete(context, 'gasto')) return;
      await doc.reference.delete().orQueued();
    } catch (error) {
      _message('Não foi possível excluir: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final start = _month;
    final end = DateTime(_month.year, _month.month + 1);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gastos'),
        backgroundColor: Colors.transparent,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        backgroundColor: AppColors.orange,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Novo gasto'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Mês anterior',
                    onPressed: () => setState(
                      () => _month = DateTime(_month.year, _month.month - 1),
                    ),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Text(
                    '${_months[_month.month - 1]} ${_month.year}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Próximo mês',
                    onPressed: () => setState(
                      () => _month = DateTime(_month.year, _month.month + 1),
                    ),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _expenses
                      .where(
                        'date',
                        isGreaterThanOrEqualTo: Timestamp.fromDate(start),
                      )
                      .where('date', isLessThan: Timestamp.fromDate(end))
                      .orderBy('date', descending: true)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(child: Text('Erro: ${snapshot.error}'));
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final docs = snapshot.data!.docs;
                    if (docs.isEmpty) {
                      return const Center(
                        child: Text(
                          'Nenhum gasto neste mês.',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      );
                    }
                    final byCategory = <String, int>{};
                    var total = 0;
                    for (final doc in docs) {
                      final cents = (doc.data()['amount'] as num).toInt();
                      total += cents;
                      final category =
                          doc.data()['category'] as String? ?? 'Outros';
                      byCategory[category] =
                          (byCategory[category] ?? 0) + cents;
                    }
                    final ranking = byCategory.entries.toList()
                      ..sort((a, b) => b.value.compareTo(a.value));
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(22, 4, 22, 110),
                      children: [
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: AppColors.orange,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Total do mês',
                                style: TextStyle(color: Colors.white70),
                              ),
                              Text(
                                formatCents(total),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 10),
                              for (final entry in ranking)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _categories[entry.key] ??
                                            Icons.more_horiz_rounded,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      SizedBox(
                                        width: 92,
                                        child: Text(
                                          entry.key,
                                          style: const TextStyle(
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            99,
                                          ),
                                          child: LinearProgressIndicator(
                                            value: entry.value / total,
                                            minHeight: 8,
                                            color: Colors.white,
                                            backgroundColor: Colors.white24,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        formatCents(entry.value),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        for (final doc in docs) _tile(doc),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final category = data['category'] as String? ?? 'Outros';
    final date = (data['date'] as Timestamp?)?.toDate();
    final description = data['description'] as String? ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.softCream,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.sand),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            onTap: () => _edit(doc),
            leading: CircleAvatar(
              backgroundColor: AppColors.orange.withValues(alpha: .14),
              foregroundColor: AppColors.orange,
              child: Icon(_categories[category] ?? Icons.more_horiz_rounded),
            ),
            title: Text(
              description.isEmpty ? category : description,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${date == null ? '' : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')} · '}$category',
            ),
            trailing: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  formatCents((data['amount'] as num).toInt()),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                IconButton(
                  tooltip: 'Excluir gasto',
                  color: Colors.redAccent,
                  onPressed: () => _delete(doc),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
