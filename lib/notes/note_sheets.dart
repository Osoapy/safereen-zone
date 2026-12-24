import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../widgets/dispose_after_close.dart';
import '../widgets/notice.dart';
import 'note_repository.dart';
import 'note_style.dart';

/// Cores (e, se [onBackground], os fundos) de uma nota.
Future<void> showNoteColors(
  BuildContext context, {
  required String color,
  required ValueChanged<String> onColor,
  String background = '',
  ValueChanged<String>? onBackground,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.softCream,
  builder: (_) => StatefulBuilder(
    builder: (context, setSheetState) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Cor', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final MapEntry(:key, :value) in NoteStyle.colors.entries)
                  _Choice(
                    label: value.name,
                    selected: key == color,
                    color: NoteStyle.color(key),
                    onTap: () {
                      setSheetState(() => color = key);
                      onColor(key);
                    },
                  ),
              ],
            ),
            if (onBackground != null) ...[
              const SizedBox(height: 20),
              const Text(
                'Fundo',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final MapEntry(:key, :value)
                      in NoteStyle.backgrounds.entries)
                    _Choice(
                      label: value.name,
                      selected: key == background,
                      color: NoteStyle.color(color),
                      icon: value.icon,
                      onTap: () {
                        setSheetState(() => background = key);
                        onBackground(key);
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
  ),
);

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final Color color;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? AppColors.orange : AppColors.sand,
              width: selected ? 3 : 1,
            ),
          ),
          child: icon == null
              ? (selected ? const Icon(Icons.check_rounded) : null)
              : Icon(icon, size: 22),
        ),
      ),
    ),
  );
}

/// Marca e desmarca marcadores, e cria novos.
Future<void> showNoteLabels(
  BuildContext context, {
  required NoteRepository repo,
  required Set<String> selected,
  required void Function(String label, bool on) onChanged,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      _LabelsDialog(repo: repo, selected: {...selected}, onChanged: onChanged),
);

class _LabelsDialog extends StatefulWidget {
  const _LabelsDialog({
    required this.repo,
    required this.selected,
    required this.onChanged,
  });

  final NoteRepository repo;
  final Set<String> selected;
  final void Function(String label, bool on) onChanged;

  @override
  State<_LabelsDialog> createState() => _LabelsDialogState();
}

class _LabelsDialogState extends State<_LabelsDialog> {
  final _name = TextEditingController();
  late final _labels = widget.repo.watchLabels();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    _name.clear();
    setState(() => widget.selected.add(name));
    widget.onChanged(name, true);
    try {
      await widget.repo.addLabel(name);
    } catch (error) {
      if (mounted) showNotice(context, 'Não foi possível criar: $error');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Marcadores'),
    content: SizedBox(
      width: 360,
      child: SingleChildScrollView(
        child: StreamBuilder<List<String>>(
          stream: _labels,
          builder: (context, snapshot) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _create(),
                decoration: InputDecoration(
                  labelText: 'Novo marcador',
                  suffixIcon: IconButton(
                    tooltip: 'Criar',
                    onPressed: _create,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ),
              ),
              for (final label in {...?snapshot.data, ...widget.selected})
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(label),
                  value: widget.selected.contains(label),
                  onChanged: (on) {
                    setState(
                      () => on!
                          ? widget.selected.add(label)
                          : widget.selected.remove(label),
                    );
                    widget.onChanged(label, on!);
                  },
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Pronto'),
      ),
    ],
  );
}

/// Renomeia e apaga marcadores.
Future<void> showLabelManager(BuildContext context, NoteRepository repo) =>
    showDialog<void>(
      context: context,
      builder: (_) => _LabelManager(repo: repo),
    );

class _LabelManager extends StatefulWidget {
  const _LabelManager({required this.repo});

  final NoteRepository repo;

  @override
  State<_LabelManager> createState() => _LabelManagerState();
}

class _LabelManagerState extends State<_LabelManager> {
  late final _labels = widget.repo.watchLabels();

  Future<void> _change(String from, String? to) async {
    try {
      await widget.repo.changeLabel(from, to);
    } catch (error) {
      if (mounted) showNotice(context, 'Não foi possível mudar: $error');
    }
  }

  Future<void> _rename(String label) async {
    final controller = TextEditingController(text: label);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Renomear marcador'),
        content: TextField(controller: controller, autofocus: true),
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
    if (name != null && name.isNotEmpty && name != label) {
      await _change(label, name);
    }
  }

  Future<void> _delete(String label) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Apagar "$label"?'),
        content: const Text('As notas continuam, só perdem o marcador.'),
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
    if (ok == true) await _change(label, null);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Editar marcadores'),
    content: SizedBox(
      width: 360,
      child: SingleChildScrollView(
        child: StreamBuilder<List<String>>(
          stream: _labels,
          builder: (context, snapshot) {
            final labels = snapshot.data ?? const [];
            if (labels.isEmpty) {
              return const Text('Crie marcadores pelo menu de uma nota.');
            }
            return Column(
              children: [
                for (final label in labels)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(label),
                    onTap: () => _rename(label),
                    trailing: IconButton(
                      tooltip: 'Apagar marcador',
                      onPressed: () => _delete(label),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Fechar'),
      ),
    ],
  );
}
