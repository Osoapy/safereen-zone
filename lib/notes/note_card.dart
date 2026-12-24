import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'note.dart';
import 'note_style.dart';
import 'rich_text.dart';

/// Resumo de uma nota na lista.
class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final Note note;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final open = note.items.where((item) => !item.done).toList();
    final done = note.items.length - open.length;
    final style = DefaultTextStyle.of(context).style.copyWith(fontSize: 15);
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: selected ? AppColors.orange : AppColors.sand,
          width: selected ? 3 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: NoteSurface(
          color: note.color,
          background: note.background,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (note.thumb != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: Image.memory(
                    note.thumb!,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (note.title.isNotEmpty)
                      Text(
                        note.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    if (note.title.isNotEmpty &&
                        (note.isList || note.text.isNotEmpty))
                      const SizedBox(height: 6),
                    if (note.isList) ...[
                      for (final item in open.take(8))
                        Padding(
                          padding: EdgeInsets.only(
                            left: item.indent ? 18 : 0,
                            bottom: 3,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.check_box_outline_blank_rounded,
                                size: 18,
                                color: AppColors.muted,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  item.text,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (open.length > 8)
                        Text('…', style: TextStyle(color: AppColors.muted)),
                      if (done > 0)
                        Text(
                          '+ $done ${done == 1 ? 'item marcado' : 'itens marcados'}',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 13,
                          ),
                        ),
                    ] else if (note.text.isNotEmpty)
                      Text.rich(
                        StyleRun.span(note.text, note.styles, style),
                        maxLines: 10,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (note.reminder != null ||
                        note.hasAudio ||
                        note.shared ||
                        note.labels.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (note.reminder case final reminder?)
                              NoteTag(
                                reminder.describe(),
                                icon: Icons.notifications_rounded,
                                faded: !reminder.isActive,
                              ),
                            if (note.shared)
                              const NoteTag(
                                'Compartilhada',
                                icon: Icons.group_rounded,
                              ),
                            if (note.hasAudio)
                              const NoteTag('Áudio', icon: Icons.mic_rounded),
                            for (final label in note.labels) NoteTag(label),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Marcador, lembrete ou áudio, em forma de etiqueta.
class NoteTag extends StatelessWidget {
  const NoteTag(
    this.text, {
    super.key,
    this.icon,
    this.faded = false,
    this.onTap,
  });

  final String text;
  final IconData? icon;
  final bool faded;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.ink.withValues(alpha: .08),
    borderRadius: BorderRadius.circular(99),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: AppColors.ink),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                text,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  decoration: faded ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
