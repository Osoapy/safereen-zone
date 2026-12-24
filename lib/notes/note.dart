import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../services/media_codec.dart';
import '../services/task_reminders.dart';
import '../services/text_fold.dart';
import 'rich_text.dart';

class NoteItem {
  const NoteItem(this.text, {this.done = false, this.indent = false});

  final String text;
  final bool done;

  /// Fica dentro do item de cima.
  final bool indent;

  Map<String, dynamic> toJson() => {
    'text': text,
    'done': done,
    'indent': indent,
  };
}

/// O que a busca pode filtrar.
enum NoteKind {
  list('Listas'),
  reminder('Lembretes'),
  image('Imagens'),
  drawing('Desenhos'),
  audio('Áudio'),
  link('Links');

  const NoteKind(this.label);
  final String label;
}

class Note {
  const Note({
    required this.id,
    this.title = '',
    this.text = '',
    this.styles = const [],
    this.isList = false,
    this.items = const [],
    this.color = '',
    this.background = '',
    this.labels = const [],
    this.pinned = false,
    this.archived = false,
    this.trashedAt,
    this.reminderId,
    this.reminder,
    this.createdAt,
    this.updatedAt,
    this.thumb,
    this.images = 0,
    this.drawings = 0,
    this.hasAudio = false,
    this.shared = false,
    this.sharedOwner,
    this.position,
  });

  factory Note.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) =>
      Note.fromData(doc.id, doc.data() ?? const {});

  factory Note.fromData(String id, Map<String, dynamic> data) {
    DateTime? date(String key) => (data[key] as Timestamp?)?.toDate();
    return Note(
      id: id,
      title: data['title'] as String? ?? '',
      text: data['text'] as String? ?? '',
      styles: StyleRun.listFrom(data['styles']),
      isList: data['isList'] == true,
      items: [
        for (final item in data['items'] as List<dynamic>? ?? const [])
          if (item is Map)
            NoteItem(
              item['text'] as String? ?? '',
              done: item['done'] == true,
              indent: item['indent'] == true,
            ),
      ],
      color: data['color'] as String? ?? '',
      background: data['background'] as String? ?? '',
      labels: (data['labels'] as List<dynamic>? ?? const []).cast<String>(),
      pinned: data['pinned'] == true,
      archived: data['archived'] == true,
      trashedAt: date('trashedAt'),
      reminderId: data['reminderId'] as int?,
      reminder: TaskReminders.fromData({
        ...data,
        'reminderAt': date('reminderAt'),
      }),
      createdAt: date('createdAt'),
      updatedAt: date('updatedAt'),
      thumb: MediaCodec.decode(data['thumb']),
      images: (data['images'] as num?)?.toInt() ?? 0,
      drawings: (data['drawings'] as num?)?.toInt() ?? 0,
      hasAudio: data['hasAudio'] == true,
      shared: data['shared'] == true,
      sharedOwner: data['sharedOwner'] as String?,
      position: (data['position'] as num?)?.toDouble(),
    );
  }

  final String id;
  final String title;
  final String text;
  final List<StyleRun> styles;
  final bool isList;
  final List<NoteItem> items;
  final String color;
  final String background;
  final List<String> labels;
  final bool pinned;
  final bool archived;
  final DateTime? trashedAt;
  final int? reminderId;
  final TaskReminder? reminder;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Miniatura da primeira imagem ou desenho.
  final Uint8List? thumb;
  final int images;
  final int drawings;
  final bool hasAudio;

  /// Tem colaboradores (ver SharedNotes).
  final bool shared;
  final String? sharedOwner;

  /// Lugar em "Minha ordem"; null = ainda não arrastada.
  final double? position;

  bool get trashed => trashedAt != null;

  static final linkPattern = RegExp(
    r'(?:https?://|www\.)[^\s<>"]+[^\s<>".,;:!?)\]]',
    caseSensitive: false,
  );

  /// Texto da nota inteira, para busca e compartilhamento.
  String get body => isList
      ? [
          for (final item in items)
            '${item.indent ? '  ' : ''}[${item.done ? 'x' : ' '}] ${item.text}',
        ].join('\n')
      : text;

  String get plain =>
      [if (title.isNotEmpty) title, if (body.isNotEmpty) body].join('\n\n');

  Set<String> get links => {
    for (final match in linkPattern.allMatches(plain)) match.group(0)!,
  };

  /// Nome curto, para avisos e resultados de busca.
  String get headline {
    if (title.trim().isNotEmpty) return title.trim();
    final first = (isList ? items.map((item) => item.text) : text.split('\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .firstOrNull;
    return first ?? 'Nota';
  }

  bool has(NoteKind kind) => switch (kind) {
    NoteKind.list => isList,
    NoteKind.reminder => reminder != null,
    NoteKind.image => images > 0,
    NoteKind.drawing => drawings > 0,
    NoteKind.audio => hasAudio,
    NoteKind.link => links.isNotEmpty,
  };

  bool matches(String foldedQuery) =>
      foldedQuery.isEmpty ||
      foldText('$plain ${labels.join(' ')}').contains(foldedQuery);

  /// No formato que TaskReminders agenda.
  Map<String, dynamic> get reminderData => {
    'title': headline,
    'body': 'Lembrete da sua nota',
    'reminderId': reminderId,
    'reminderAt': reminder?.at,
    'reminderDays': reminder?.days ?? const <int>[],
  };
}
