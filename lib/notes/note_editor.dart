import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../services/media_codec.dart';
import '../services/system_bridge.dart';
import '../services/task_reminders.dart';
import '../theme/app_colors.dart';
import '../widgets/dispose_after_close.dart';
import '../widgets/notice.dart';
import '../widgets/undo.dart';
import '../widgets/voice_recorder_card.dart';
import 'drawing_page.dart';
import 'note.dart';
import 'note_card.dart';
import 'note_people.dart';
import 'note_repository.dart';
import 'note_sheets.dart';
import 'note_style.dart';
import 'reminder_dialog.dart';
import 'rich_text.dart';

/// Como uma nota nova começa.
enum NoteStart { text, list, drawing, image, audio }

class _Item {
  _Item(String text, {this.done = false, this.indent = false})
    : text = TextEditingController(text: text);

  final TextEditingController text;
  final focus = FocusNode();
  bool done;
  bool indent;

  void release() {
    text.disposeAfterClose();
    focus.dispose();
  }
}

/// Edita uma nota. Salva sozinho enquanto você escreve e ao sair.
class NoteEditor extends StatefulWidget {
  const NoteEditor({
    super.key,
    required this.repo,
    this.note,
    this.start = NoteStart.text,
    this.initialText = '',
    this.initialLabel,
  });

  final NoteRepository repo;

  /// null = nota nova.
  final Note? note;
  final NoteStart start;
  final String initialText;
  final String? initialLabel;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late final String _id = widget.note?.id ?? widget.repo.newId();
  late bool _created = widget.note != null;
  late final bool _readOnly = widget.note?.trashed ?? false;

  late final _title = TextEditingController(text: widget.note?.title);
  late RichTextController _text = RichTextController(
    text: widget.note?.text ?? widget.initialText,
    runs: widget.note?.styles ?? const [],
  );
  final _textFocus = FocusNode();
  late List<_Item> _items = [
    for (final item in widget.note?.items ?? const <NoteItem>[])
      _Item(item.text, done: item.done, indent: item.indent),
  ];
  late bool _isList = widget.note?.isList ?? widget.start == NoteStart.list;
  late String _color = widget.note?.color ?? '';
  late String _background = widget.note?.background ?? '';
  late Set<String> _labels = {...?widget.note?.labels, ?widget.initialLabel};
  late bool _pinned = widget.note?.pinned ?? false;
  late bool _archived = widget.note?.archived ?? false;
  late TaskReminder? _reminder = widget.note?.reminder;
  late int? _reminderId = widget.note?.reminderId;
  late bool _hasAudio = widget.note?.hasAudio ?? false;
  late bool _showAudio = _hasAudio || widget.start == NoteStart.audio;
  bool _showDone = true;
  bool _showFormat = false;

  /// Foi para a lixeira ou apagada: não salva mais.
  bool _gone = false;

  Stream<List<NoteMedia>> _watchMedia() =>
      widget.repo.watchMedia(_id).map((media) => _media = media);
  late Stream<List<NoteMedia>> _mediaStream;
  List<NoteMedia> _media = const [];

  Timer? _saveTimer;

  /// Cada campo como foi salvo (ou recebido) da última vez.
  late Map<String, String> _saved;

  // Colaboradores: o que os outros mudam entra aqui na hora.
  StreamSubscription<Map<String, dynamic>?>? _remote;
  int _writing = 0;
  bool _missedRemote = false;
  bool _adopting = false;
  Future<void> _saving = Future.value();
  late final AppLifecycleListener _lifecycle;

  // Desfazer: conteúdos anteriores, do mais antigo para o atual.
  late final List<String> _history;
  int _historyAt = 0;
  Timer? _historyTimer;

  @override
  void initState() {
    super.initState();
    if (widget.note case final note?) widget.repo.remember(note);
    _mediaStream = _watchMedia();
    if (_isList && _items.isEmpty) _items.add(_Item(''));
    // Antes de qualquer mudança: é com isto que as próximas são comparadas.
    _saved = _state();
    _history = [_content()];
    _title.addListener(_edited);
    _text.addListener(_edited);
    for (final item in _items) {
      item.text.addListener(_edited);
    }
    _lifecycle = AppLifecycleListener(onHide: _save);
    if (widget.initialText.isNotEmpty) _scheduleSave();
    if (!_readOnly) _followOthers();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.note != null) return;
      switch (widget.start) {
        case NoteStart.text:
          _textFocus.requestFocus();
        case NoteStart.list:
          _items.first.focus.requestFocus();
        case NoteStart.drawing:
          _draw();
        case NoteStart.image:
          _addImage(ImageSource.gallery);
        case NoteStart.audio:
          break;
      }
    });
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _historyTimer?.cancel();
    _remote?.cancel();
    _lifecycle.dispose();
    _title.dispose();
    _text.dispose();
    _textFocus.dispose();
    for (final item in _items) {
      item.release();
    }
    super.dispose();
  }

  // ---------- Salvar ----------

  /// Título, texto e itens: o que o desfazer guarda.
  String _content() => jsonEncode({
    'title': _title.text,
    'text': _text.text,
    'styles': _text.runs,
    'isList': _isList,
    'items': [
      for (final item in _items)
        NoteItem(item.text.text, done: item.done, indent: item.indent),
    ],
  });

  Map<String, dynamic> _look() => {
    'color': _color,
    'background': _background,
    'labels': _labels.toList(),
    'pinned': _pinned,
    'archived': _archived,
  };

  Map<String, dynamic> _data() => {
    ...jsonDecode(_content()) as Map<String, dynamic>,
    ..._look(),
  };

  Map<String, String> _state() =>
      _data().map((key, value) => MapEntry(key, jsonEncode(value)));

  bool get _isEmpty =>
      _title.text.trim().isEmpty &&
      _text.text.trim().isEmpty &&
      _items.every((item) => item.text.text.trim().isEmpty) &&
      _media.isEmpty &&
      !_hasAudio &&
      _reminder == null;

  Note get _note => Note(
    id: _id,
    title: _title.text,
    text: _isList ? '' : _text.text,
    styles: _text.runs,
    isList: _isList,
    items: [
      for (final item in _items)
        NoteItem(item.text.text, done: item.done, indent: item.indent),
    ],
    color: _color,
    background: _background,
    labels: _labels.toList(),
    pinned: _pinned,
    archived: _archived,
    reminder: _reminder,
    reminderId: _reminderId,
    images: _media.where((item) => !item.isDrawing).length,
    drawings: _media.where((item) => item.isDrawing).length,
    hasAudio: _hasAudio,
    shared: widget.repo.isShared(_id),
    sharedOwner: _sharedOwner,
  );

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), _save);
  }

  /// Uma gravação por vez, só do que mudou desde a última.
  Future<void> _save({bool force = false}) {
    _saveTimer?.cancel();
    if (_gone || _readOnly) return Future.value();
    if (!_created && !force && _isEmpty) return Future.value();
    final state = _state();
    if (_created && mapEquals(state, _saved)) return _saving;
    final before = _saved;
    final create = !_created;
    // Só o que mudou: o resto pode ter sido editado por outra pessoa.
    final data = _data()
      ..removeWhere((key, _) => !create && state[key] == before[key]);
    _created = true;
    _saved = state;
    _writing++;
    return _saving = _saving.then((_) async {
      try {
        await widget.repo.save(_id, data, create: create);
      } catch (error) {
        // Tenta de novo na próxima mudança ou ao sair.
        for (final key in data.keys) {
          _saved[key] = before[key]!;
        }
        if (create) _created = false;
        if (mounted && !_gone) {
          showNotice(context, 'Não foi possível salvar: $error');
        }
      } finally {
        _writing--;
      }
      if (_writing == 0 && _missedRemote) await _catchUp();
    });
  }

  // ---------- Colaboradores ----------

  late String? _sharedOwner = widget.note?.sharedOwner;

  void _followOthers() {
    _remote?.cancel();
    _remote = null;
    if (!widget.repo.isShared(_id)) return;
    _remote = widget.repo.shared
        .watchContent(_id)
        .listen(_adopt, onError: (Object _) => _removed());
  }

  /// Perdeu alguma mudança enquanto gravava: lê o estado atual.
  Future<void> _catchUp() async {
    _missedRemote = false;
    if (_gone || !mounted || _remote == null) return;
    try {
      final data = await widget.repo.shared.readContent(_id);
      if (data != null) _adopt(data);
    } catch (error) {
      debugPrint('Falha ao ler a nota compartilhada: $error');
    }
  }

  /// Tirada da nota, ou a nota foi apagada, com ela aberta.
  Future<void> _removed() async {
    if (_gone || !mounted) return;
    _gone = true;
    _saveTimer?.cancel();
    await showNotice(
      context,
      'Esta nota não está mais compartilhada com você.',
    );
    if (mounted) Navigator.pop(context);
  }

  static const _bodyKeys = ['text', 'styles', 'isList', 'items'];

  /// Mostra o que outra pessoa mudou. O que está sendo escrito aqui e ainda
  /// não foi salvo vale mais.
  void _adopt(Map<String, dynamic>? data) {
    if (_gone || !mounted) return;
    if (data == null) {
      _removed();
      return;
    }
    if (_writing > 0) {
      _missedRemote = true;
      return;
    }
    final Note other;
    try {
      other = Note.fromData(_id, data);
    } catch (error) {
      debugPrint('Nota compartilhada inválida: $error');
      return;
    }
    final theirs = {
      'title': jsonEncode(other.title),
      'text': jsonEncode(other.text),
      'styles': jsonEncode(other.styles),
      'isList': jsonEncode(other.isList),
      'items': jsonEncode(other.items),
    };
    final mine = _state();
    bool take(List<String> keys) =>
        keys.any((key) => theirs[key] != _saved[key]) &&
        keys.every((key) => mine[key] == _saved[key]);
    final title = take(const ['title']);
    final body = take(_bodyKeys);
    final audio = other.hasAudio && !_showAudio;
    if (!title && !body && !audio) return;
    _adopting = true;
    setState(() {
      if (title) {
        final at = _title.selection;
        final end = other.title.length;
        _title.value = TextEditingValue(
          text: other.title,
          selection: !at.isValid
              ? at
              : TextSelection.collapsed(offset: at.end > end ? end : at.end),
        );
      }
      if (body) {
        _text.load(other.text, other.styles);
        _isList = other.isList;
        _adoptItems(other.items);
      }
      if (audio) _hasAudio = _showAudio = true;
    });
    _adopting = false;
    final now = _state();
    for (final key in [if (title) 'title', if (body) ..._bodyKeys]) {
      _saved[key] = now[key]!;
    }
    // Desfazer não pode apagar o que a outra pessoa escreveu.
    _historyTimer?.cancel();
    _history
      ..clear()
      ..add(_content());
    _historyAt = 0;
  }

  /// Reaproveita as linhas que já existem, para não perder o cursor.
  void _adoptItems(List<NoteItem> items) {
    final free = [..._items];
    final rows = List<_Item?>.filled(items.length, null);
    for (final (index, item) in items.indexed) {
      final same = free.indexWhere((row) => row.text.text == item.text);
      if (same >= 0) rows[index] = free.removeAt(same);
    }
    for (final (index, item) in items.indexed) {
      if (rows[index] != null) continue;
      final old = index < _items.length ? _items[index] : null;
      if (old != null && free.remove(old)) {
        old.text.text = item.text;
        rows[index] = old;
      } else {
        rows[index] = _Item(item.text)..text.addListener(_edited);
      }
    }
    for (final (index, item) in items.indexed) {
      rows[index]!
        ..done = item.done
        ..indent = item.indent;
    }
    _items = rows.cast<_Item>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final row in free) {
        row.release();
      }
    });
  }

  Future<void> _openPeople() => _run('abrir os colaboradores', () async {
    await _save(force: true);
    if (!mounted) return;
    final before = widget.repo.isShared(_id);
    // Parar de compartilhar apaga o lado comum: não é ter sido tirada da nota.
    await _remote?.cancel();
    if (!mounted) return;
    final left = await showNotePeople(context, repo: widget.repo, note: _note);
    if (!mounted) return;
    if (left) {
      _gone = true;
      Navigator.pop(context);
      return;
    }
    if (before != widget.repo.isShared(_id)) {
      setState(() {
        _sharedOwner = before ? null : widget.repo.shared.uid;
        _mediaStream = _watchMedia();
      });
    }
    _followOthers();
  });

  /// Ao sair: descarta a nota nova vazia e atualiza o texto do lembrete.
  Future<void> _leave() async {
    if (_gone || _readOnly) return;
    if (widget.note == null && _isEmpty) {
      _gone = true;
      _saveTimer?.cancel();
      if (_created) {
        await _saving;
        await widget.repo.deleteForever([_note]);
      }
      return;
    }
    final note = _note;
    await _save();
    final reminder = note.reminder;
    if (reminder != null &&
        reminder.isActive &&
        note.headline != widget.note?.headline) {
      await widget.repo.setReminder(note, reminder);
    }
  }

  Future<void> _run(String what, Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (mounted) showNotice(context, 'Não foi possível $what: $error');
    }
  }

  // ---------- Desfazer e refazer ----------

  void _edited() {
    if (!mounted || _adopting) return;
    _scheduleSave();
    _historyTimer?.cancel();
    _historyTimer = Timer(const Duration(milliseconds: 450), _remember);
    // Links e botões dependem do texto.
    setState(() {});
  }

  void _remember() {
    _historyTimer?.cancel();
    final now = _content();
    if (now == _history[_historyAt]) return;
    setState(() {
      _history
        ..removeRange(_historyAt + 1, _history.length)
        ..add(now);
      if (_history.length > 100) _history.removeAt(0);
      _historyAt = _history.length - 1;
    });
  }

  void _travel(int step) {
    _remember();
    final to = _historyAt + step;
    if (to < 0 || to >= _history.length) return;
    _historyAt = to;
    final data = jsonDecode(_history[to]) as Map<String, dynamic>;
    final old = Note.fromData(_id, data);
    final oldText = _text;
    final oldItems = _items;
    setState(() {
      _title.text = old.title;
      _text = RichTextController(text: old.text, runs: old.styles)
        ..addListener(_edited);
      _isList = old.isList;
      _items = [
        for (final item in old.items)
          _Item(item.text, done: item.done, indent: item.indent)
            ..text.addListener(_edited),
      ];
    });
    oldText.disposeAfterClose();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final item in oldItems) {
        item.release();
      }
    });
    _scheduleSave();
  }

  // ---------- Lista ----------

  void _change(VoidCallback change) {
    setState(change);
    _edited();
  }

  _Item _insert(int index, String text, {bool indent = false}) {
    final item = _Item(text, indent: indent)..text.addListener(_edited);
    _change(() => _items.insert(index, item));
    return item;
  }

  void _focus(_Item item) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _items.contains(item)) item.focus.requestFocus();
  });

  void _addAfter(_Item item) =>
      _focus(_insert(_items.indexOf(item) + 1, '', indent: item.indent));

  void _addLast() {
    final last = _items.lastIndexWhere((item) => !item.done);
    _focus(_insert(last + 1, ''));
  }

  void _removeItem(_Item item) {
    final index = _items.indexOf(item);
    _change(() => _items.remove(item));
    WidgetsBinding.instance.addPostFrameCallback((_) => item.release());
    final previous = _items.take(index).where((other) => !other.done);
    if (previous.isNotEmpty) _focus(previous.last);
  }

  /// Colar várias linhas cria um item por linha.
  void _splitLines(_Item item, String value) {
    if (!value.contains('\n')) return;
    final lines = value.split('\n');
    item.text.text = lines.first;
    var index = _items.indexOf(item) + 1;
    _Item? last;
    for (final line in lines.skip(1)) {
      if (line.trim().isEmpty && lines.length > 2) continue;
      last = _insert(index++, line, indent: item.indent);
    }
    if (last != null) _focus(last);
  }

  /// Os itens recuados logo abaixo de [item].
  Iterable<_Item> _children(_Item item) => item.indent
      ? const []
      : _items
            .skip(_items.indexOf(item) + 1)
            .takeWhile((other) => other.indent);

  void _check(_Item item, bool done) {
    final children = _children(item).toList();
    _change(() {
      item.done = done;
      // Marcar o de cima marca os de dentro.
      if (done) {
        for (final child in children) {
          child.done = true;
        }
      }
    });
  }

  void _reorder(int from, int to) {
    final open = _items.where((item) => !item.done).toList();
    final item = open[from];
    final children = _children(item).where((child) => !child.done).toList();
    final target = [...open]..removeAt(from);
    final before = to < target.length ? target[to] : null;
    if (children.contains(before)) return;
    _change(() {
      _items.removeWhere((other) => other == item || children.contains(other));
      final at = before == null ? _items.length : _items.indexOf(before);
      _items.insertAll(at, [item, ...children]);
      if (_items.first.indent) _items.first.indent = false;
    });
  }

  void _toList() {
    final lines = _text.text.split('\n').where((line) => line.isNotEmpty);
    _remember();
    final items = [
      for (final line in lines) _Item(line)..text.addListener(_edited),
    ];
    setState(() {
      if (items.isEmpty) items.add(_Item('')..text.addListener(_edited));
      _items = items;
      _isList = true;
      _text.clear();
    });
    _edited();
  }

  void _toText() {
    _remember();
    final old = _items;
    setState(() {
      _isList = false;
      _items = [];
      _text.text = [
        for (final item in old)
          if (item.text.text.isNotEmpty) item.text.text,
      ].join('\n');
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final item in old) {
        item.release();
      }
    });
    _edited();
  }

  void _uncheckAll() => _change(() {
    for (final item in _items) {
      item.done = false;
    }
  });

  void _deleteDone() {
    final done = _items.where((item) => item.done).toList();
    _change(() => _items.removeWhere((item) => item.done));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final item in done) {
        item.release();
      }
    });
  }

  // ---------- Imagens, desenho e áudio ----------

  Future<void> _addImage(ImageSource source) =>
      _run('adicionar a imagem', () async {
        final picked = MediaCodec.decode(await MediaCodec.pickImage(source));
        if (picked == null) return;
        await _save(force: true);
        await widget.repo.putMedia(_id, picked);
      });

  Future<void> _draw([NoteMedia? drawing]) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => DrawingPage(
        strokes: drawing?.strokes,
        onSave: (image, strokes) async {
          await _save(force: true);
          await widget.repo.putMedia(
            _id,
            image,
            mediaId: drawing?.id,
            strokes: strokes,
          );
        },
      ),
    ),
  );

  Future<void> _removeMedia(NoteMedia media) => _run('apagar', () async {
    final messenger = ScaffoldMessenger.of(context);
    final restore = await widget.repo.removeMedia(_id, media.id);
    showUndo(
      messenger,
      media.isDrawing ? 'Desenho apagado' : 'Imagem apagada',
      restore,
    );
  });

  void _openMedia(NoteMedia media) {
    if (media.isDrawing && !_readOnly) {
      _draw(media);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
          ),
          body: InteractiveViewer(
            maxScale: 6,
            child: Center(child: Image.memory(media.bytes)),
          ),
        ),
      ),
    );
  }

  // ---------- Ações da nota ----------

  Future<void> _editReminder() async {
    final picked = await askReminder(context, _reminder);
    if (picked == null || !mounted) return;
    await _run('salvar o lembrete', () async {
      await _save(force: true);
      _reminderId ??= picked.reminder == null ? null : TaskReminders.newId();
      final allowed = await widget.repo.setReminder(_note, picked.reminder);
      if (!mounted) return;
      setState(() {
        _reminder = picked.reminder;
        if (picked.reminder == null) _reminderId = null;
      });
      if (!allowed) {
        showNotice(
          context,
          'O lembrete ficou salvo, mas falta permitir as notificações do app.',
        );
      }
    });
  }

  void _togglePin() {
    setState(() {
      _pinned = !_pinned;
      if (_pinned) _archived = false;
    });
    _save();
  }

  Future<void> _archive() async {
    final messenger = ScaffoldMessenger.of(context);
    final before = _note;
    setState(() {
      _archived = !_archived;
      if (_archived) _pinned = false;
    });
    await _save();
    _gone = true;
    if (mounted) Navigator.pop(context);
    showUndo(
      messenger,
      _archived ? 'Nota arquivada' : 'Nota desarquivada',
      () => widget.repo.putBack([before]),
    );
  }

  Future<void> _trash() => _run('excluir', () async {
    final messenger = ScaffoldMessenger.of(context);
    await _save();
    final before = _note;
    _gone = true;
    if (_created) await widget.repo.trash([before]);
    if (mounted) Navigator.pop(context);
    if (_created) {
      showUndo(
        messenger,
        'Nota na lixeira',
        () => widget.repo.putBack([before]),
      );
    }
  });

  Future<void> _copy() => _run('copiar', () async {
    await _save(force: true);
    final id = await widget.repo.copy(_note);
    final copy = await widget.repo.read(id);
    if (copy == null || !mounted) return;
    await _leave();
    if (!mounted) return;
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(
        builder: (_) => NoteEditor(repo: widget.repo, note: copy),
      ),
    );
  });

  Future<void> _share() => _run('compartilhar', () async {
    final note = _note;
    if (note.plain.isEmpty) return;
    final shared = await SystemBridge.share(note.plain, title: note.title);
    if (!shared && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Texto da nota copiado.')));
    }
  });

  // ---------- Tela ----------

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _leave();
    },
    child: NoteSurface(
      color: _color,
      background: _background,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          actions: _readOnly ? _trashActions() : _actions(),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: _body(),
                  ),
                ),
              ),
              if (!_readOnly) _toolbar(),
            ],
          ),
        ),
      ),
    ),
  );

  List<Widget> _trashActions() => [
    TextButton(
      onPressed: () => _run('restaurar', () async {
        await widget.repo.restore([widget.note!]);
        if (mounted) Navigator.pop(context);
      }),
      child: const Text('Restaurar'),
    ),
  ];

  List<Widget> _actions() => [
    IconButton(
      tooltip: _pinned ? 'Desafixar' : 'Fixar',
      onPressed: _togglePin,
      icon: Icon(_pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined),
    ),
    IconButton(
      tooltip: 'Lembrete',
      onPressed: _editReminder,
      icon: Icon(
        _reminder == null
            ? Icons.notification_add_outlined
            : Icons.notifications_active_rounded,
      ),
    ),
    IconButton(
      tooltip: _archived ? 'Desarquivar' : 'Arquivar',
      onPressed: _archive,
      icon: Icon(_archived ? Icons.unarchive_outlined : Icons.archive_outlined),
    ),
    PopupMenuButton<VoidCallback>(
      tooltip: 'Mais opções',
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => showNoteLabels(
            context,
            repo: widget.repo,
            selected: _labels,
            onChanged: (label, on) {
              setState(
                () => _labels = on
                    ? {..._labels, label}
                    : ({..._labels}..remove(label)),
              );
              _scheduleSave();
            },
          ),
          child: const Text('Marcadores'),
        ),
        PopupMenuItem(
          value: _isList ? _toText : _toList,
          child: Text(
            _isList ? 'Transformar em texto' : 'Transformar em lista',
          ),
        ),
        if (_isList && _items.any((item) => item.done)) ...[
          PopupMenuItem(
            value: _uncheckAll,
            child: const Text('Desmarcar todos'),
          ),
          PopupMenuItem(
            value: _deleteDone,
            child: const Text('Apagar os marcados'),
          ),
        ],
        PopupMenuItem(value: _openPeople, child: const Text('Colaboradores')),
        PopupMenuItem(value: _share, child: const Text('Enviar texto')),
        PopupMenuItem(value: _copy, child: const Text('Fazer uma cópia')),
        PopupMenuItem(value: _trash, child: const Text('Excluir')),
      ],
    ),
  ];

  static const _plain = InputDecoration(
    filled: false,
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    disabledBorder: InputBorder.none,
    contentPadding: EdgeInsets.symmetric(vertical: 8),
    isDense: true,
  );

  Widget _body() {
    final note = _note;
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 40),
      children: [
        StreamBuilder<List<NoteMedia>>(
          stream: _mediaStream,
          builder: (context, snapshot) => Column(
            children: [
              for (final media in snapshot.data ?? const <NoteMedia>[])
                _mediaTile(media),
            ],
          ),
        ),
        TextField(
          controller: _title,
          readOnly: _readOnly,
          maxLines: null,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _isList
              ? _items.firstOrNull?.focus.requestFocus()
              : _textFocus.requestFocus(),
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
          decoration: _plain.copyWith(hintText: 'Título'),
        ),
        if (_isList)
          ..._list()
        else
          TextField(
            key: ObjectKey(_text),
            controller: _text,
            focusNode: _textFocus,
            readOnly: _readOnly,
            maxLines: null,
            minLines: 6,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 16.5, height: 1.4),
            decoration: _plain.copyWith(hintText: 'Nota'),
          ),
        if (_showAudio) ...[
          const SizedBox(height: 12),
          VoiceRecorderCard(
            load: () async =>
                _hasAudio ? await widget.repo.loadAudio(_id) : null,
            onSave: (audio, _) async {
              await _save(force: true);
              await widget.repo.saveAudio(_id, audio);
              if (mounted) setState(() => _hasAudio = true);
            },
            onDelete: () async {
              await widget.repo.saveAudio(_id, null);
              if (mounted) setState(() => _hasAudio = false);
            },
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (widget.repo.isShared(_id))
              NoteTag(
                'Compartilhada',
                icon: Icons.group_rounded,
                onTap: _readOnly ? null : _openPeople,
              ),
            if (_reminder case final reminder?)
              NoteTag(
                reminder.describe(),
                icon: Icons.notifications_rounded,
                faded: !reminder.isActive,
                onTap: _readOnly ? null : _editReminder,
              ),
            for (final label in _labels) NoteTag(label),
            for (final link in note.links)
              NoteTag(
                link,
                icon: Icons.open_in_new_rounded,
                onTap: () =>
                    _run('abrir o link', () => SystemBridge.openLink(link)),
              ),
          ],
        ),
        if (widget.note?.updatedAt case final edited?) ...[
          const SizedBox(height: 16),
          Text(
            'Editada em ${_date(edited)}',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        ],
      ],
    );
  }

  static String _date(DateTime at) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(at.day)}/${two(at.month)}/${at.year} às '
        '${two(at.hour)}:${two(at.minute)}';
  }

  Widget _mediaTile(NoteMedia media) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Stack(
      alignment: Alignment.topRight,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: () => _openMedia(media),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: Image.memory(media.bytes, gaplessPlayback: true),
            ),
          ),
        ),
        if (!_readOnly)
          Padding(
            padding: const EdgeInsets.all(6),
            child: IconButton.filled(
              tooltip: media.isDrawing ? 'Apagar desenho' : 'Apagar imagem',
              style: IconButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
              ),
              onPressed: () => _removeMedia(media),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ),
      ],
    ),
  );

  List<Widget> _list() {
    final open = _items.where((item) => !item.done).toList();
    final done = _items.where((item) => item.done).toList();
    return [
      ReorderableListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        itemCount: open.length,
        onReorderItem: _reorder,
        itemBuilder: (_, index) => _itemRow(open[index], index),
      ),
      if (!_readOnly)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _addLast,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Item da lista'),
          ),
        ),
      if (done.isNotEmpty) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _showDone = !_showDone),
            icon: Icon(
              _showDone ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            ),
            label: Text(
              done.length == 1
                  ? '1 item marcado'
                  : '${done.length} itens marcados',
            ),
          ),
        ),
        if (_showDone)
          for (final item in done) _itemRow(item, null),
      ],
    ];
  }

  /// [index] é a posição entre os não marcados (null = marcado).
  Widget _itemRow(_Item item, int? index) => Padding(
    key: ObjectKey(item),
    padding: EdgeInsets.only(left: item.indent ? 28 : 0),
    child: Row(
      children: [
        if (index != null && !_readOnly)
          ReorderableDragStartListener(
            index: index,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Icon(
                Icons.drag_indicator_rounded,
                color: AppColors.muted,
                semanticLabel: 'Arrastar item',
              ),
            ),
          ),
        Checkbox(
          value: item.done,
          onChanged: _readOnly ? null : (value) => _check(item, value!),
        ),
        Expanded(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (_) => setState(() {}),
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.backspace &&
                  item.text.text.isEmpty &&
                  _items.length > 1) {
                _removeItem(item);
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TextField(
              controller: item.text,
              focusNode: item.focus,
              readOnly: _readOnly,
              maxLines: null,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (value) => _splitLines(item, value),
              onEditingComplete: () {},
              onSubmitted: (_) => _addAfter(item),
              style: TextStyle(
                fontSize: 16.5,
                color: item.done ? AppColors.muted : AppColors.ink,
                decoration: item.done ? TextDecoration.lineThrough : null,
              ),
              decoration: _plain,
            ),
          ),
        ),
        if (!_readOnly && item.focus.hasFocus) ...[
          if (item.indent || (index ?? 0) > 0)
            IconButton(
              tooltip: item.indent ? 'Tirar o recuo' : 'Recuar',
              onPressed: () => _change(() => item.indent = !item.indent),
              icon: Icon(
                item.indent
                    ? Icons.format_indent_decrease_rounded
                    : Icons.format_indent_increase_rounded,
              ),
            ),
          IconButton(
            tooltip: 'Apagar item',
            onPressed: () => _removeItem(item),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ],
    ),
  );

  Widget _toolbar() {
    final mobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_showFormat && !_isList) _formatBar(),
        Row(
          children: [
            PopupMenuButton<VoidCallback>(
              tooltip: 'Adicionar',
              icon: const Icon(Icons.add_box_outlined),
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                if (mobile)
                  PopupMenuItem(
                    value: () => _addImage(ImageSource.camera),
                    child: const Text('Tirar foto'),
                  ),
                PopupMenuItem(
                  value: () => _addImage(ImageSource.gallery),
                  child: const Text('Adicionar imagem'),
                ),
                PopupMenuItem(value: _draw, child: const Text('Desenho')),
                if (!_showAudio)
                  PopupMenuItem(
                    value: () => setState(() => _showAudio = true),
                    child: const Text('Gravação'),
                  ),
              ],
            ),
            IconButton(
              tooltip: 'Cor e fundo',
              onPressed: () => showNoteColors(
                context,
                color: _color,
                background: _background,
                onColor: (value) {
                  setState(() => _color = value);
                  _scheduleSave();
                },
                onBackground: (value) {
                  setState(() => _background = value);
                  _scheduleSave();
                },
              ),
              icon: const Icon(Icons.palette_outlined),
            ),
            if (!_isList)
              IconButton(
                tooltip: 'Formatar texto',
                isSelected: _showFormat,
                onPressed: () => setState(() => _showFormat = !_showFormat),
                icon: const Icon(Icons.text_format_rounded),
              ),
            const Spacer(),
            IconButton(
              tooltip: 'Desfazer',
              onPressed: _historyAt > 0 || _content() != _history[_historyAt]
                  ? () => _travel(-1)
                  : null,
              icon: const Icon(Icons.undo_rounded),
            ),
            IconButton(
              tooltip: 'Refazer',
              onPressed: _historyAt < _history.length - 1
                  ? () => _travel(1)
                  : null,
              icon: const Icon(Icons.redo_rounded),
            ),
          ],
        ),
      ],
    );
  }

  Widget _formatBar() {
    final current = _text.current;
    Widget button(int bit, IconData icon, String label) => IconButton(
      tooltip: label,
      isSelected: current & bit != 0,
      style: current & bit != 0
          ? IconButton.styleFrom(
              backgroundColor: AppColors.ink.withValues(alpha: .14),
            )
          : null,
      onPressed: () => _text.toggle(bit),
      icon: Icon(icon),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          button(TextFormat.heading1, Icons.title_rounded, 'Título grande'),
          button(TextFormat.heading2, Icons.text_fields_rounded, 'Subtítulo'),
          button(TextFormat.bold, Icons.format_bold_rounded, 'Negrito'),
          button(TextFormat.italic, Icons.format_italic_rounded, 'Itálico'),
          button(
            TextFormat.underline,
            Icons.format_underlined_rounded,
            'Sublinhado',
          ),
          button(
            TextFormat.strike,
            Icons.format_strikethrough_rounded,
            'Riscado',
          ),
          IconButton(
            tooltip: 'Limpar formato',
            onPressed: _text.clearFormat,
            icon: const Icon(Icons.format_clear_rounded),
          ),
        ],
      ),
    );
  }
}
