import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../services/local_store.dart';
import '../services/text_fold.dart';
import '../theme/app_colors.dart';
import '../widgets/motion.dart';
import '../widgets/notice.dart';
import '../widgets/undo.dart';
import 'note.dart';
import 'note_card.dart';
import 'note_editor.dart';
import 'note_people.dart';
import 'note_repository.dart';
import 'note_sheets.dart';
import 'note_style.dart';
import 'shared_notes.dart';

enum _Section { notes, reminders, label, archive, trash }

enum _Sort {
  edited('Editadas por último'),
  created('Criadas por último'),
  title('Título'),
  manual('Minha ordem');

  const _Sort(this.label);
  final String label;
}

/// Notas no estilo do Google Keep.
class NotesPage extends StatefulWidget {
  const NotesPage({super.key, this.account});

  /// Documento users/{uid}; só muda nos testes.
  final DocumentReference<Map<String, dynamic>>? account;

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  late final _repo = NoteRepository(widget.account);
  late final _notes = _repo.watch();
  late final _labels = _repo.watchLabels();
  final _scaffold = GlobalKey<ScaffoldState>();
  final _search = TextEditingController();

  _Section _section = _Section.notes;
  String _label = '';
  bool _searching = false;
  NoteKind? _kind;
  String? _color;
  final _selected = <String>{};

  /// Deslizadas para o arquivo, enquanto a gravação não termina.
  final _swiped = <String>{};
  List<Note> _all = const [];

  bool _grid = LocalStore.get<bool>('notesGrid') ?? true;
  _Sort _sort = _Sort.values.firstWhere(
    (sort) => sort.name == LocalStore.get<String>('notesSort'),
    orElse: () => _Sort.edited,
  );

  @override
  void initState() {
    super.initState();
    _repo.purgeTrash(DateTime.now()).catchError((Object error) {
      debugPrint('Falha ao esvaziar a lixeira: $error');
    });
  }

  @override
  void dispose() {
    _scrollTimer?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  // ---------- Arrastar para reordenar ----------

  final _scroll = ScrollController();

  /// Muda quando os convites precisam ser lidos de novo.
  int _invitesTick = 0;
  Timer? _scrollTimer;

  /// Nota que está no dedo.
  String? _dragging;

  /// Ordem nova do grupo dela, enquanto arrasta e até terminar de salvar.
  List<String>? _order;
  DateTime _lastMove = DateTime(0);

  void _startDrag(Note note) => setState(() {
    _dragging = note.id;
    _order = null;
    // Soltar sem sair do lugar deixa a nota selecionada, como no Keep.
    _selected.add(note.id);
  });

  List<Note> _groupOf(Note note) => _visible()
      .where((other) => !other.archived && other.pinned == note.pinned)
      .toList();

  void _dragOver(String id, Note target) {
    if (id == target.id || _dragging != id) return;
    // Os cartões têm alturas diferentes e trocam de lugar sob o dedo: sem uma
    // pausa, dois deles ficariam trocando sem parar.
    final now = DateTime.now();
    if (now.difference(_lastMove) < const Duration(milliseconds: 220)) return;
    final order = [for (final note in _groupOf(target)) note.id];
    final to = order.indexOf(target.id);
    // Fixadas e outras não se misturam.
    if (!order.contains(id) || to < 0) return;
    _lastMove = now;
    setState(() {
      _order = order
        ..remove(id)
        ..insert(to, id);
      _selected.clear();
    });
  }

  Future<void> _endDrag() async {
    _scrollTimer?.cancel();
    _scrollTimer = null;
    final id = _dragging;
    if (!mounted || id == null) return;
    final order = _order;
    if (order == null) {
      setState(() => _dragging = null);
      return;
    }
    final byId = {for (final note in _all) note.id: note};
    final notes = [for (final id in order) ?byId[id]];
    // Saindo de outra ordenação, as posições antigas não valem mais.
    final fresh = _sort != _Sort.manual;
    setState(() {
      _dragging = null;
      _sort = _Sort.manual;
    });
    LocalStore.set('notesSort', _sort.name);
    await _run(() => _repo.place(notes, id, renumber: fresh));
    if (mounted && identical(_order, order)) setState(() => _order = null);
  }

  /// Perto do topo ou do fim, a lista anda sozinha.
  void _dragScroll(double y, double height) {
    if (_dragging == null) return;
    const edge = 80.0;
    final speed = y < edge
        ? (y - edge) / 6
        : y > height - edge
        ? (y - height + edge) / 6
        : 0.0;
    _scrollTimer?.cancel();
    _scrollTimer = null;
    if (speed == 0) return;
    _scrollTimer = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      if (_dragging == null || !_scroll.hasClients) {
        timer.cancel();
        return;
      }
      final position = _scroll.positions.last;
      position.jumpTo(
        (position.pixels + speed).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
    });
  }

  Future<void> _people(Note note) async {
    setState(_selected.clear);
    await showNotePeople(context, repo: _repo, note: note);
  }

  List<Note> get _chosen =>
      _all.where((note) => _selected.contains(note.id)).toList();

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (mounted) showNotice(context, 'Não foi possível concluir: $error');
    }
  }

  /// [from]: lugar do cartão tocado; a nota abre crescendo dele.
  Future<void> _open({
    Note? note,
    NoteStart start = NoteStart.text,
    Rect? from,
  }) => Navigator.push(
    context,
    openFrom<void>(
      context: context,
      from: from,
      color: NoteStyle.color(note?.color ?? ''),
      builder: (_) => NoteEditor(
        repo: _repo,
        note: note,
        start: start,
        initialLabel: note == null && _section == _Section.label
            ? _label
            : null,
      ),
    ),
  );

  void _go(_Section section, [String label = '']) {
    _scaffold.currentState?.closeEndDrawer();
    setState(() {
      _section = section;
      _label = label;
      _selected.clear();
    });
  }

  void _closeSearch() => setState(() {
    _searching = false;
    _search.clear();
    _kind = null;
    _color = null;
  });

  /// Muda várias notas e oferece desfazer.
  Future<void> _apply(
    List<Note> notes,
    String text,
    Future<void> Function(List<Note> notes) action,
  ) {
    final messenger = ScaffoldMessenger.of(context);
    setState(_selected.clear);
    return _run(() async {
      await action(notes);
      if (messenger.mounted) {
        showUndo(messenger, text, () => _repo.putBack(notes));
      }
    });
  }

  Future<void> _archive(List<Note> notes, bool archived) => _apply(
    notes,
    '${notes.length == 1 ? 'Nota' : '${notes.length} notas'} '
    '${archived ? 'no arquivo' : 'fora do arquivo'}',
    (notes) => _repo.setArchived(notes, archived),
  );

  /// O cartão já saiu da tela: some da lista na hora e volta se falhar.
  Future<void> _archiveSwiped(Note note) async {
    setState(() => _swiped.add(note.id));
    await Future.wait([
      _archive([note], true),
      // Até a lista terminar de tirar o cartão.
      Future<void>.delayed(const Duration(milliseconds: 400)),
    ]);
    if (mounted) setState(() => _swiped.remove(note.id));
  }

  Future<void> _deleteForever(List<Note> notes) async {
    if (notes.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          notes.length == 1
              ? 'Apagar esta nota para sempre?'
              : 'Apagar ${notes.length} notas para sempre?',
        ),
        content: Text(
          notes.any(
                (note) => note.shared && note.sharedOwner == _repo.shared.uid,
              )
              ? 'Notas suas com colaboradores também somem para eles. Não dá '
                    'para desfazer.'
              : 'Não dá para desfazer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(_selected.clear);
    await _run(() => _repo.deleteForever(notes));
  }

  List<Note> _visible() {
    final Iterable<Note> notes;
    if (_searching) {
      final query = foldText(_search.text);
      notes = _all.where(
        (note) =>
            !note.trashed &&
            note.matches(query) &&
            (_kind == null || note.has(_kind!)) &&
            (_color == null || note.color == _color),
      );
    } else {
      notes = _all.where(
        (note) => switch (_section) {
          _Section.notes =>
            !note.trashed && !note.archived && !_swiped.contains(note.id),
          _Section.reminders => !note.trashed && note.reminder != null,
          _Section.label => !note.trashed && note.labels.contains(_label),
          _Section.archive => !note.trashed && note.archived,
          _Section.trash => note.trashed,
        },
      );
    }
    // Sem data = acabou de ser gravada neste aparelho.
    int newest(DateTime? a, DateTime? b) {
      final now = DateTime.now();
      return (b ?? now).compareTo(a ?? now);
    }

    final sorted = notes.toList()
      ..sort(
        (a, b) => switch (_sort) {
          _Sort.edited => newest(a.updatedAt, b.updatedAt),
          _Sort.created => newest(a.createdAt, b.createdAt),
          _Sort.title => foldText(a.headline).compareTo(foldText(b.headline)),
          _Sort.manual => switch ((a.position, b.position)) {
            (final x?, final y?) => x.compareTo(y),
            // Notas novas, ainda sem lugar, ficam no topo.
            (null, null) => newest(a.createdAt, b.createdAt),
            (null, _) => -1,
            (_, null) => 1,
          },
        },
      );
    final order = _order;
    if (order == null) return sorted;
    // As do grupo arrastado ocupam os mesmos lugares, na ordem nova.
    final byId = {for (final note in sorted) note.id: note};
    final moved = order.where(byId.containsKey).toList();
    final inOrder = moved.toSet();
    var next = 0;
    return [
      for (final note in sorted)
        inOrder.contains(note.id) ? byId[moved[next++]]! : note,
    ];
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _selected.isEmpty && !_searching && _section == _Section.notes,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      if (_selected.isNotEmpty) {
        setState(_selected.clear);
      } else if (_searching) {
        _closeSearch();
      } else {
        _go(_Section.notes);
      }
    },
    child: Scaffold(
      key: _scaffold,
      endDrawer: _drawer(),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: FadeSwitch(
          state: (_selected.isNotEmpty, _searching),
          child: _selected.isEmpty ? _bar() : _selectionBar(),
        ),
      ),
      floatingActionButton: _section == _Section.trash || _searching
          ? null
          : FloatingActionButton(
              tooltip: 'Nova nota',
              onPressed: _open,
              backgroundColor: AppColors.orange,
              foregroundColor: Colors.white,
              child: const Icon(Icons.add_rounded),
            ),
      bottomNavigationBar: _section == _Section.trash || _searching
          ? null
          : BottomAppBar(
              color: AppColors.softCream,
              height: 58,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  for (final (start, icon, label) in const [
                    (NoteStart.list, Icons.check_box_outlined, 'Nova lista'),
                    (NoteStart.drawing, Icons.brush_outlined, 'Novo desenho'),
                    (NoteStart.audio, Icons.mic_none_rounded, 'Nova gravação'),
                    (NoteStart.image, Icons.image_outlined, 'Nova imagem'),
                  ])
                    IconButton(
                      tooltip: label,
                      onPressed: () => _open(start: start),
                      icon: Icon(icon),
                    ),
                ],
              ),
            ),
      body: FadeStreamBuilder<List<Note>>(
        stream: _notes,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Não foi possível carregar as notas.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          _all = snapshot.data!;
          return Column(
            children: [
              Collapsible(open: _searching, child: _filters()),
              if (_section == _Section.notes && !_searching)
                NoteInvites(key: ValueKey(_invitesTick), repo: _repo),
              Expanded(child: _animated(_visible())),
            ],
          );
        },
      ),
    ),
  );

  AppBar _bar() => AppBar(
    backgroundColor: Colors.transparent,
    title: _searching
        ? TextField(
            controller: _search,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Buscar nas notas',
              isDense: true,
            ),
          )
        : Text(switch (_section) {
            _Section.notes => 'Notas',
            _Section.reminders => 'Lembretes',
            _Section.label => _label,
            _Section.archive => 'Arquivo',
            _Section.trash => 'Lixeira',
          }),
    actions: [
      if (_searching)
        IconButton(
          tooltip: 'Fechar busca',
          onPressed: _closeSearch,
          icon: const Icon(Icons.close_rounded),
        )
      else ...[
        if (_section == _Section.trash)
          TextButton(
            onPressed: () => _deleteForever(_visible()),
            child: const Text('Esvaziar'),
          ),
        IconButton(
          tooltip: 'Buscar',
          onPressed: () => setState(() => _searching = true),
          icon: const Icon(Icons.search_rounded),
        ),
        IconButton(
          tooltip: _grid ? 'Ver em lista' : 'Ver em grade',
          onPressed: () {
            setState(() => _grid = !_grid);
            LocalStore.set('notesGrid', _grid);
          },
          icon: Icon(
            _grid ? Icons.view_agenda_outlined : Icons.grid_view_rounded,
          ),
        ),
        PopupMenuButton<_Sort>(
          tooltip: 'Ordenar',
          icon: const Icon(Icons.sort_rounded),
          initialValue: _sort,
          onSelected: (sort) {
            setState(() => _sort = sort);
            LocalStore.set('notesSort', sort.name);
          },
          itemBuilder: (_) => [
            for (final sort in _Sort.values)
              PopupMenuItem(value: sort, child: Text(sort.label)),
          ],
        ),
      ],
      IconButton(
        tooltip: 'Menu das notas',
        onPressed: () => _scaffold.currentState?.openEndDrawer(),
        icon: const Icon(Icons.menu_rounded),
      ),
    ],
  );

  AppBar _selectionBar() {
    final notes = _chosen;
    final trash = _section == _Section.trash;
    final pin = notes.any((note) => !note.pinned);
    final archive = notes.any((note) => !note.archived);
    return AppBar(
      backgroundColor: AppColors.softCream,
      leading: IconButton(
        tooltip: 'Cancelar seleção',
        onPressed: () => setState(_selected.clear),
        icon: const Icon(Icons.close_rounded),
      ),
      title: Text('${notes.length}'),
      actions: trash
          ? [
              IconButton(
                tooltip: 'Restaurar',
                onPressed: () {
                  setState(_selected.clear);
                  _run(() => _repo.restore(notes));
                },
                icon: const Icon(Icons.restore_from_trash_rounded),
              ),
              IconButton(
                tooltip: 'Apagar para sempre',
                onPressed: () => _deleteForever(notes),
                icon: const Icon(Icons.delete_forever_rounded),
              ),
            ]
          : [
              IconButton(
                tooltip: pin ? 'Fixar' : 'Desafixar',
                onPressed: () {
                  setState(_selected.clear);
                  _run(() => _repo.setPinned(notes, pin));
                },
                icon: Icon(
                  pin ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                ),
              ),
              IconButton(
                tooltip: 'Cor',
                onPressed: () => showNoteColors(
                  context,
                  color: notes.first.color,
                  onColor: (color) => _run(() => _repo.setColor(notes, color)),
                ),
                icon: const Icon(Icons.palette_outlined),
              ),
              IconButton(
                tooltip: 'Marcadores',
                onPressed: () => showNoteLabels(
                  context,
                  repo: _repo,
                  // Marcado = todas as notas escolhidas têm.
                  selected: notes
                      .map((note) => note.labels.toSet())
                      .reduce((a, b) => a.intersection(b)),
                  onChanged: (label, on) =>
                      _run(() => _repo.toggleLabel(notes, label, on)),
                ),
                icon: const Icon(Icons.label_outline_rounded),
              ),
              PopupMenuButton<VoidCallback>(
                tooltip: 'Mais opções',
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: () => _archive(notes, archive),
                    child: Text(archive ? 'Arquivar' : 'Desarquivar'),
                  ),
                  PopupMenuItem(
                    value: () => _apply(
                      notes,
                      notes.length == 1
                          ? 'Nota na lixeira'
                          : '${notes.length} notas na lixeira',
                      _repo.trash,
                    ),
                    child: const Text('Excluir'),
                  ),
                  if (notes.length == 1)
                    PopupMenuItem(
                      value: () => _people(notes.first),
                      child: const Text('Colaboradores'),
                    ),
                  if (notes.length == 1)
                    PopupMenuItem(
                      value: () {
                        setState(_selected.clear);
                        _run(() => _repo.copy(notes.first));
                      },
                      child: const Text('Fazer uma cópia'),
                    ),
                ],
              ),
            ],
    );
  }

  Widget _drawer() {
    Widget tile(_Section section, IconData icon, String text) => ListTile(
      leading: Icon(icon),
      title: Text(text),
      selected: _section == section,
      onTap: () => _go(section),
    );
    return Drawer(
      backgroundColor: AppColors.cream,
      child: SafeArea(
        child: StreamBuilder<List<String>>(
          stream: _labels,
          builder: (context, snapshot) => ListView(
            children: [
              tile(_Section.notes, Icons.lightbulb_outline_rounded, 'Notas'),
              tile(
                _Section.reminders,
                Icons.notifications_none_rounded,
                'Lembretes',
              ),
              const Divider(),
              for (final label in snapshot.data ?? const <String>[])
                ListTile(
                  leading: const Icon(Icons.label_outline_rounded),
                  title: Text(label),
                  selected: _section == _Section.label && _label == label,
                  onTap: () => _go(_Section.label, label),
                ),
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Editar marcadores'),
                onTap: () => showLabelManager(context, _repo),
              ),
              const Divider(),
              tile(_Section.archive, Icons.archive_outlined, 'Arquivo'),
              tile(_Section.trash, Icons.delete_outline_rounded, 'Lixeira'),
              if (NoteUser.current?.verified == false) ...[
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.mark_email_unread_outlined),
                  title: const Text('Receber notas compartilhadas'),
                  subtitle: const Text('Confirme o e-mail da sua conta.'),
                  onTap: () async {
                    if (await confirmNoteEmail(context) && mounted) {
                      _scaffold.currentState?.closeEndDrawer();
                      setState(() => _invitesTick++);
                    }
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _filters() {
    final colors = {
      for (final note in _all)
        if (!note.trashed) note.color,
    };
    return SizedBox(
      height: 50,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final kind in NoteKind.values)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                label: Text(kind.label),
                selected: _kind == kind,
                onSelected: (on) => setState(() => _kind = on ? kind : null),
              ),
            ),
          if (colors.length > 1)
            for (final color in colors)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Tooltip(
                  message: NoteStyle.colors[color]?.name ?? 'Padrão',
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () =>
                        setState(() => _color = _color == color ? null : color),
                    child: Container(
                      width: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: NoteStyle.color(color),
                        border: Border.all(
                          color: _color == color
                              ? AppColors.orange
                              : AppColors.sand,
                          width: _color == color ? 3 : 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  /// Trocar de seção, de grade para lista ou de vazio para cheio faz um fade.
  Widget _animated(List<Note> notes) => FadeSwitch(
    state: (_grid, _section, _label, _searching, notes.isEmpty),
    child: _content(notes),
  );

  Widget _content(List<Note> notes) {
    if (notes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            _searching
                ? 'Nenhuma nota encontrada.'
                : switch (_section) {
                    _Section.notes => 'Suas notas aparecem aqui.',
                    _Section.reminders => 'Nenhuma nota com lembrete.',
                    _Section.label => 'Nenhuma nota com este marcador.',
                    _Section.archive => 'Nenhuma nota arquivada.',
                    _Section.trash => 'A lixeira está vazia.',
                  },
            style: TextStyle(color: AppColors.muted, fontSize: 16),
          ),
        ),
      );
    }
    final trash = !_searching && _section == _Section.trash;
    final groups = trash
        ? [('', notes)]
        : [
            (
              'Fixadas',
              notes.where((note) => note.pinned && !note.archived).toList(),
            ),
            (
              'Outras',
              notes.where((note) => !note.pinned && !note.archived).toList(),
            ),
            ('Arquivadas', notes.where((note) => note.archived).toList()),
          ].where((group) => group.$2.isNotEmpty).toList();
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = _grid ? (constraints.maxWidth ~/ 190).clamp(2, 6) : 1;
        final side = _grid
            ? 14.0
            : ((constraints.maxWidth - 680) / 2).clamp(14.0, double.infinity);
        _cardWidth =
            (constraints.maxWidth - 2 * side - 10 * (columns - 1)) / columns;
        return Listener(
          onPointerMove: (event) =>
              _dragScroll(event.localPosition.dy, constraints.maxHeight),
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              if (trash)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      'As notas somem da lixeira depois de '
                      '${NoteRepository.trashDays} dias.',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
                ),
              for (final (name, group) in groups) ...[
                if (groups.length > 1)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side + 6, 14, 18, 0),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        name,
                        style: TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 10, side, 10),
                  sliver: Presence<Note>(
                    key: ValueKey(name),
                    items: group,
                    id: (note) => note.id,
                    builder: (context, items) => SliverMasonryGrid.count(
                      crossAxisCount: columns,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childCount: items.length,
                      itemBuilder: (_, index) => KeyedSubtree(
                        key: ValueKey(items[index].id),
                        child: items[index].wrap(_card(items[index].item)),
                      ),
                    ),
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 80)),
            ],
          ),
        );
      },
    );
  }

  double _cardWidth = 200;

  Widget _card(Note note) {
    if (_section == _Section.notes && _swiped.contains(note.id)) {
      return const SizedBox(width: double.infinity);
    }
    void toggle() => setState(
      () => _selected.contains(note.id)
          ? _selected.remove(note.id)
          : _selected.add(note.id),
    );
    final card = Builder(
      builder: (context) => NoteCard(
        note: note,
        selected: _selected.contains(note.id),
        onTap: _selected.isEmpty
            ? () => _open(note: note, from: rectOf(context))
            : toggle,
        onLongPress: toggle,
      ),
    );
    // Deslizar arquiva, como no Keep.
    if (_searching ||
        _section != _Section.notes ||
        (_selected.isNotEmpty && _dragging == null)) {
      return KeyedSubtree(key: ValueKey(note.id), child: card);
    }
    return DragTarget<String>(
      key: ValueKey(note.id),
      onMove: (details) => _dragOver(details.data, note),
      builder: (context, _, _) => LongPressDraggable<String>(
        data: note.id,
        maxSimultaneousDrags: _dragging == null || _dragging == note.id ? 1 : 0,
        // Antes do toque longo do cartão, que só seleciona.
        delay: const Duration(milliseconds: 350),
        onDragStarted: () => _startDrag(note),
        // Valem mesmo se o cartão for refeito ao mudar de lugar.
        onDragCompleted: _endDrag,
        onDraggableCanceled: (_, _) => _endDrag(),
        feedback: SizedBox(
          width: _cardWidth,
          child: Material(
            elevation: 10,
            borderRadius: BorderRadius.circular(18),
            child: NoteCard(
              note: note,
              selected: true,
              onTap: () {},
              onLongPress: () {},
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: .3, child: card),
        child: Dismissible(
          key: ValueKey(note.id),
          onDismissed: (_) => _archiveSwiped(note),
          child: card,
        ),
      ),
    );
  }
}
