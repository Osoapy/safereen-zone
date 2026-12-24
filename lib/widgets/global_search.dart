import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../flashcards/flashcards_page.dart';
import '../notes/note.dart';
import '../notes/note_editor.dart';
import '../notes/note_repository.dart';
import '../screens/alarms_page.dart';
import '../screens/counter_page.dart';
import '../screens/journal_page.dart';
import '../screens/tasks_page.dart';
import '../services/device_lock.dart';
import '../services/text_fold.dart';
import '../theme/app_colors.dart';
import 'motion.dart';

typedef _Hit = ({
  String kind,
  IconData icon,
  Color color,
  String title,
  String text,
  String folded,
  Widget Function(String query) page,
});

/// Procura em tarefas, notas, diário, contadores, alarmes e decks. Lê a conta
/// uma vez, quando a busca começa.
class GlobalSearch extends StatefulWidget {
  const GlobalSearch({super.key, required this.account, required this.query});

  final DocumentReference<Map<String, dynamic>> account;
  final String query;

  @override
  State<GlobalSearch> createState() => _GlobalSearchState();
}

class _GlobalSearchState extends State<GlobalSearch> {
  List<_Hit>? _all;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final hits = await _read();
      if (mounted) setState(() => _all = hits);
    } catch (error) {
      debugPrint('Falha na busca: $error');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<List<_Hit>> _read() async {
    final names = [
      'tasks',
      'notes',
      // Diário bloqueado não aparece aqui.
      if (!DeviceLock.journalLocked) 'journalEntries',
      'counters',
      'alarms',
      'decks',
    ];
    final lists = await Future.wait([
      for (final name in names) widget.account.collection(name).get(),
    ]);
    return [
      for (final list in lists)
        for (final doc in list.docs) ?_hit(doc),
    ];
  }

  _Hit? _hit(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    String read(String key) => data[key] as String? ?? '';
    _Hit make(
      String kind,
      IconData icon,
      Color color,
      String title,
      String text,
      Widget Function(String query) page,
    ) => (
      kind: kind,
      icon: icon,
      color: color,
      title: title,
      text: text,
      folded: foldText('$title $text'),
      page: page,
    );

    switch (doc.reference.parent.id) {
      case 'tasks':
        return make(
          'Tarefa',
          Icons.check_circle_outline_rounded,
          AppColors.green,
          read('title'),
          subtasksOf(data).map((item) => item.title).join(', '),
          (_) => TasksPage(account: widget.account),
        );
      case 'notes':
        final note = Note.fromDoc(doc);
        if (note.trashed) return null;
        return make(
          'Nota',
          Icons.lightbulb_outline_rounded,
          AppColors.ochre,
          note.headline,
          '${note.body} ${note.labels.join(' ')}'.trim(),
          (_) => NoteEditor(repo: NoteRepository(widget.account), note: note),
        );
      case 'journalEntries':
        final date = (data['entryDate'] as Timestamp?)?.toDate();
        return make(
          date == null
              ? 'Diário'
              : 'Diário · ${date.day}/${date.month}/${date.year}',
          Icons.auto_stories_rounded,
          AppColors.violet,
          read('title').isEmpty ? read('moodName') : read('title'),
          read('content'),
          (query) => JournalPage(account: widget.account, search: query),
        );
      case 'counters':
        return make(
          'Contador',
          Icons.add_chart_rounded,
          AppColors.orange,
          read('name'),
          '${data['value'] ?? 0}',
          (_) => CounterPage(account: widget.account),
        );
      case 'alarms':
        return make(
          'Alarme',
          Icons.alarm_rounded,
          AppColors.coral,
          read('title'),
          '',
          (_) => const AlarmsPage(),
        );
      case 'decks':
        return make(
          'Deck',
          Icons.style_rounded,
          AppColors.pink,
          read('name'),
          '',
          (_) => const FlashcardsPage(),
        );
    }
    return null;
  }

  /// Trecho em volta do que foi procurado.
  static String _snippet(String text, String query) {
    final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final at = foldText(flat).indexOf(query);
    if (at < 40 || at > flat.length) return flat;
    return '…${flat.substring(at - 30)}';
  }

  @override
  Widget build(BuildContext context) => FadeSwitch(
    state: (_failed, _all == null),
    expand: false,
    child: _content(),
  );

  Widget _content() {
    if (_failed) return const Text('Não foi possível buscar agora.');
    final all = _all;
    if (all == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        ),
      );
    }
    final query = foldText(widget.query);
    final hits = all.where((hit) => hit.folded.contains(query)).toList();
    if (hits.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          'Nada encontrado nos seus itens.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final hit in hits.take(50))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: AppColors.softCream,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: Icon(hit.icon, color: hit.color),
                title: Text(
                  hit.title.isEmpty ? hit.kind : hit.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    hit.kind,
                    if (hit.text.isNotEmpty) _snippet(hit.text, query),
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => hit.page(widget.query),
                  ),
                ).then((_) => _load()),
              ),
            ),
          ),
        if (hits.length > 50)
          Text(
            'Mostrando 50 de ${hits.length}. Escreva mais para filtrar.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
      ],
    );
  }
}
