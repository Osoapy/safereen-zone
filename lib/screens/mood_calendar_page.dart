import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

const monthNames = [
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

/// Um mês do diário, com o emoji do humor em cada dia.
class MoodCalendarPage extends StatefulWidget {
  const MoodCalendarPage({
    super.key,
    required this.entries,
    required this.onOpen,
  });

  final CollectionReference<Map<String, dynamic>> entries;
  final void Function(QueryDocumentSnapshot<Map<String, dynamic>> entry) onOpen;

  @override
  State<MoodCalendarPage> createState() => _MoodCalendarPageState();
}

class _MoodCalendarPageState extends State<MoodCalendarPage> {
  late DateTime _month;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _stream;
  int? _day;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _show(DateTime(now.year, now.month));
    _day = now.day;
  }

  void _show(DateTime month) {
    _month = month;
    _day = null;
    _stream = widget.entries
        .where('entryDate', isGreaterThanOrEqualTo: Timestamp.fromDate(month))
        .where(
          'entryDate',
          isLessThan: Timestamp.fromDate(DateTime(month.year, month.month + 1)),
        )
        .snapshots();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Calendário de humor'),
      backgroundColor: Colors.transparent,
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          key: ValueKey(_month),
          stream: _stream,
          builder: (context, snapshot) {
            final byDay =
                <int, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
            for (final doc in snapshot.data?.docs ?? const []) {
              final date = (doc.data()['entryDate'] as Timestamp).toDate();
              (byDay[date.day] ??= []).add(doc);
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 40),
              children: [
                if (snapshot.hasError)
                  const Text('Não foi possível carregar este mês.'),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Mês anterior',
                      onPressed: () => setState(
                        () => _show(DateTime(_month.year, _month.month - 1)),
                      ),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      child: Text(
                        '${monthNames[_month.month - 1]} ${_month.year}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Próximo mês',
                      onPressed: () => setState(
                        () => _show(DateTime(_month.year, _month.month + 1)),
                      ),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _grid(byDay),
                const SizedBox(height: 20),
                for (final entry in byDay[_day] ?? const [])
                  ListTile(
                    leading: Text(
                      entry.data()['moodEmoji'] as String? ?? '',
                      style: const TextStyle(fontSize: 24),
                    ),
                    title: Text(
                      (entry.data()['title'] as String? ?? '').isEmpty
                          ? entry.data()['content'] as String? ?? ''
                          : entry.data()['title'] as String,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => widget.onOpen(entry),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _grid(
    Map<int, List<QueryDocumentSnapshot<Map<String, dynamic>>>> byDay,
  ) {
    final offset = _month.weekday - 1;
    final length = DateTime(_month.year, _month.month + 1, 0).day;
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 4,
      crossAxisSpacing: 4,
      childAspectRatio: .85,
      children: [
        for (final name in const ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'])
          Center(
            child: Text(name, style: TextStyle(color: AppColors.muted)),
          ),
        for (var i = 0; i < offset; i++) const SizedBox.shrink(),
        for (var day = 1; day <= length; day++) _cell(day, byDay[day]),
      ],
    );
  }

  Widget _cell(
    int day,
    List<QueryDocumentSnapshot<Map<String, dynamic>>>? entries,
  ) {
    final emoji = entries
        ?.map((entry) => entry.data()['moodEmoji'] as String? ?? '')
        .where((value) => value.isNotEmpty)
        .firstOrNull;
    return Material(
      color: entries == null
          ? Colors.transparent
          : AppColors.purple.withValues(alpha: .13),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: day == _day ? AppColors.orange : Colors.transparent,
          width: 2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _day = day),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              children: [
                Text(
                  '$day',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                Text(
                  emoji ?? (entries == null ? ' ' : '•'),
                  style: const TextStyle(fontSize: 22),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
