import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../widgets/emoji_picker.dart';
import '../services/user_preferences.dart';
import '../services/offline_write.dart';

/// Mais recentes primeiro; no mesmo dia, o último escrito vem antes.
List<T> sortJournalEntries<T>(
  List<T> entries,
  Map<String, dynamic> Function(T entry) dataOf,
) {
  int compare(Object? a, Object? b) {
    // Sem data = acabou de ser gravado e o servidor ainda não confirmou.
    if (a is! Timestamp) return b is! Timestamp ? 0 : -1;
    if (b is! Timestamp) return 1;
    return b.compareTo(a);
  }

  return [...entries]..sort((a, b) {
    final dataA = dataOf(a);
    final dataB = dataOf(b);
    final byDay = compare(dataA['entryDate'], dataB['entryDate']);
    return byDay != 0 ? byDay : compare(dataA['createdAt'], dataB['createdAt']);
  });
}

class JournalPage extends StatefulWidget {
  const JournalPage({super.key, this.account});

  /// Documento users/{uid}; só muda nos testes.
  final DocumentReference<Map<String, dynamic>>? account;

  @override
  State<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends State<JournalPage> {
  late final CollectionReference<Map<String, dynamic>> _entries;
  late final CollectionReference<Map<String, dynamic>> _moods;

  @override
  void initState() {
    super.initState();
    final user =
        widget.account ??
        FirebaseFirestore.instance
            .collection('users')
            .doc(FirebaseAuth.instance.currentUser!.uid);
    _entries = user.collection('journalEntries');
    _moods = user.collection('moods');
  }

  DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);

  String _formattedDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${(date.year % 100).toString().padLeft(2, '0')}';

  Future<void> _openEditor({
    DocumentSnapshot<Map<String, dynamic>>? entry,
  }) async {
    final data = entry?.data();
    var selectedDate = _day(
      (data?['entryDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
    final title = TextEditingController(text: data?['title'] as String? ?? '');
    final content = TextEditingController(
      text: data?['content'] as String? ?? '',
    );
    final moodName = TextEditingController(
      text: data?['moodName'] as String? ?? data?['mood'] as String? ?? '',
    );
    final moodEmoji = TextEditingController(
      text: data?['moodEmoji'] as String? ?? '',
    );
    var saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.softCream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            22,
            18,
            22,
            MediaQuery.viewInsetsOf(context).bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppColors.sand,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  entry == null ? 'Como foi o seu dia?' : 'Editar registro',
                  style: const TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 18),
                InkWell(
                  onTap: () async {
                    final chosen = await showDatePicker(
                      context: context,
                      initialDate: selectedDate,
                      firstDate: DateTime(1900),
                      lastDate: _day(DateTime.now()),
                    );
                    if (chosen != null) {
                      setSheetState(() => selectedDate = chosen);
                    }
                  },
                  borderRadius: BorderRadius.circular(18),
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Data',
                      prefixIcon: Icon(Icons.calendar_month_outlined),
                    ),
                    child: Text(_formattedDate(selectedDate)),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: title,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Título (opcional)',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: content,
                  autofocus: entry == null,
                  minLines: 6,
                  maxLines: 12,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Escreva livremente…',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Mood (opcional)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Escolha uma mood salva ou crie uma nova.',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 10),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _moods.orderBy('name').snapshots(),
                  builder: (context, snapshot) {
                    final moods = snapshot.data?.docs ?? [];
                    if (moods.isEmpty) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 7,
                        children: moods.map((mood) {
                          final moodData = mood.data();
                          final name = moodData['name'] as String? ?? '';
                          final emoji = moodData['emoji'] as String? ?? '';
                          final selected =
                              moodName.text == name && moodEmoji.text == emoji;
                          return ChoiceChip(
                            label: Text('$emoji $name'.trim()),
                            selected: selected,
                            onSelected: (_) => setSheetState(() {
                              moodName.text = name;
                              moodEmoji.text = emoji;
                            }),
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 90,
                      child: TextField(
                        controller: moodEmoji,
                        textAlign: TextAlign.center,
                        readOnly: true,
                        style: const TextStyle(fontSize: 22),
                        decoration: const InputDecoration(
                          labelText: 'Emoji',
                          hintText: '🙂',
                        ),
                        onTap: () async {
                          final emoji = await showEmojiPicker(context);
                          if (emoji != null) moodEmoji.text = emoji;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: moodName,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Nome da mood',
                          hintText: 'Ex.: Animado',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: saving
                      ? null
                      : () async {
                          if (content.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Escreva algo antes de salvar.'),
                              ),
                            );
                            return;
                          }
                          if ((moodName.text.trim().isEmpty) !=
                              (moodEmoji.text.trim().isEmpty)) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Para salvar uma mood, informe o nome e o emoji.',
                                ),
                              ),
                            );
                            return;
                          }
                          setSheetState(() => saving = true);
                          final name = moodName.text.trim();
                          final emoji = moodEmoji.text.trim();
                          final batch = _entries.firestore.batch();
                          // Cada registro tem id próprio: dois no mesmo dia (ou
                          // mudar a data) nunca sobrescrevem outro.
                          batch.set(
                            entry?.reference ?? _entries.doc(),
                            {
                              'title': title.text.trim(),
                              'content': content.text.trim(),
                              'moodName': name,
                              'moodEmoji': emoji,
                              'entryDate': Timestamp.fromDate(selectedDate),
                              'updatedAt': FieldValue.serverTimestamp(),
                              if (entry == null)
                                'createdAt': FieldValue.serverTimestamp(),
                            },
                            SetOptions(merge: true),
                          );
                          if (name.isNotEmpty) {
                            final moodId = Uri.encodeComponent(
                              name.toLowerCase(),
                            );
                            batch.set(_moods.doc(moodId), {
                              'name': name,
                              'emoji': emoji,
                              'updatedAt': FieldValue.serverTimestamp(),
                            }, SetOptions(merge: true));
                          }
                          try {
                            await batch.commit().orQueued();
                          } catch (error) {
                            if (sheetContext.mounted) {
                              setSheetState(() => saving = false);
                            }
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Não foi possível salvar: $error',
                                  ),
                                ),
                              );
                            }
                            return;
                          }
                          if (sheetContext.mounted) Navigator.pop(sheetContext);
                        },
                  icon: saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cloud_done_outlined),
                  label: Text(saving ? 'Salvando…' : 'Salvar no diário'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.ink,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // No fechamento por arraste, a rota ainda desenha alguns frames de saída.
    await Future<void>.delayed(const Duration(milliseconds: 450));
    title.dispose();
    content.dispose();
    moodName.dispose();
    moodEmoji.dispose();
  }

  Future<void> _delete(DocumentSnapshot<Map<String, dynamic>> entry) async {
    if (await UserPreferences.confirmDelete(context, 'registro')) {
      await entry.reference.delete().orQueued();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Meu diário'),
      backgroundColor: Colors.transparent,
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _openEditor,
      backgroundColor: AppColors.orange,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.edit_rounded),
      label: const Text('Novo registro'),
    ),
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _entries.orderBy('entryDate', descending: true).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Não foi possível carregar o diário.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final entries = sortJournalEntries(
          snapshot.data!.docs,
          (doc) => doc.data(),
        );
        if (entries.isEmpty) {
          return const _EmptyJournal();
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 320),
          switchInCurve: Curves.easeOutCubic,
          child: Center(
            key: ValueKey(entries.length),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(22, 24, 22, 110),
                itemCount: entries.length,
                separatorBuilder: (_, _) => const SizedBox(height: 14),
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  final data = entry.data();
                  final date = (data['entryDate'] as Timestamp).toDate();
                  final emoji = data['moodEmoji'] as String? ?? '';
                  final mood =
                      data['moodName'] as String? ??
                      data['mood'] as String? ??
                      '';
                  return InkWell(
                    onTap: () => _openEditor(entry: entry),
                    borderRadius: BorderRadius.circular(24),
                    child: Container(
                      padding: const EdgeInsets.all(21),
                      decoration: BoxDecoration(
                        color: AppColors.softCream,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppColors.sand),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (emoji.isNotEmpty) ...[
                            Text(emoji, style: const TextStyle(fontSize: 25)),
                            const SizedBox(width: 14),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _formattedDate(date),
                                        style: const TextStyle(
                                          color: AppColors.purple,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if (mood.isNotEmpty)
                                      Text(
                                        mood,
                                        style: const TextStyle(
                                          color: AppColors.muted,
                                        ),
                                      ),
                                  ],
                                ),
                                if ((data['title'] as String? ?? '')
                                    .isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    data['title'] as String,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 7),
                                Text(
                                  data['content'] as String? ?? '',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Opções do registro',
                            icon: const Icon(Icons.more_vert_rounded),
                            onSelected: (action) {
                              if (action == 'edit') {
                                _openEditor(entry: entry);
                              } else {
                                _delete(entry);
                              }
                            },
                            itemBuilder: (context) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Text('Editar'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Excluir'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _EmptyJournal extends StatelessWidget {
  const _EmptyJournal();
  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(36),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.auto_stories_outlined, size: 52, color: AppColors.purple),
          SizedBox(height: 16),
          Text(
            'Seu primeiro registro começa aqui.',
            style: TextStyle(color: AppColors.muted),
          ),
        ],
      ),
    ),
  );
}
