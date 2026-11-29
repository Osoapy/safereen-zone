import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'rpg_models.dart';

/// Card no mesmo estilo das listas do app (creme com borda areia).
class RpgCard extends StatelessWidget {
  const RpgCard({super.key, required this.child, this.onTap, this.onLongPress});
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.softCream,
    borderRadius: BorderRadius.circular(22),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.sand),
        ),
        child: child,
      ),
    ),
  );
}

/// Texto de estado vazio, como nas outras telas.
class RpgEmpty extends StatelessWidget {
  const RpgEmpty(this.text, {super.key, this.actionLabel, this.onAction});
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 16),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.orange,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.add_rounded),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Imagem da ficha ou ícone da categoria.
class RpgPortrait extends StatelessWidget {
  const RpgPortrait({
    super.key,
    required this.entry,
    required this.fallbackIcon,
    this.iconSize = 44,
  });

  final RpgEntry entry;
  final IconData fallbackIcon;
  final double iconSize;

  @override
  Widget build(BuildContext context) => entry.image != null
      ? Image.memory(
          entry.image!,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          width: double.infinity,
          height: double.infinity,
        )
      : ColoredBox(
          color: AppColors.purple.withValues(alpha: .12),
          child: Center(
            child: Icon(fallbackIcon, size: iconSize, color: AppColors.purple),
          ),
        );
}

Future<({String name, String description})?> showCampaignDialog(
  BuildContext context, {
  Campaign? campaign,
}) {
  final name = TextEditingController(text: campaign?.name);
  final description = TextEditingController(text: campaign?.description);
  return showDialog<({String name, String description})>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(campaign == null ? 'Nova campanha' : 'Editar campanha'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: campaign == null,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nome'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: description,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Descrição (opcional)',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (name.text.trim().isEmpty) return;
            Navigator.pop(context, (
              name: name.text.trim(),
              description: description.text.trim(),
            ));
          },
          child: Text(campaign == null ? 'Criar' : 'Salvar'),
        ),
      ],
    ),
  ).whenComplete(() {
    name.dispose();
    description.dispose();
  });
}

/// Nome + ícone da categoria.
Future<({String name, String icon})?> showCategoryDialog(
  BuildContext context, {
  String initialName = '',
  String initialIcon = 'person',
  bool editing = false,
}) {
  final name = TextEditingController(text: initialName);
  var icon = initialIcon;
  return showDialog<({String name, String icon})>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(editing ? 'Editar categoria' : 'Nova categoria'),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  autofocus: !editing,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Nome'),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final entry in RpgIcons.all.entries)
                      IconButton(
                        isSelected: icon == entry.key,
                        style: IconButton.styleFrom(
                          backgroundColor: icon == entry.key
                              ? AppColors.orange
                              : AppColors.sand.withValues(alpha: .5),
                          foregroundColor: icon == entry.key
                              ? Colors.white
                              : AppColors.ink,
                        ),
                        onPressed: () => setState(() => icon = entry.key),
                        icon: Icon(entry.value),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final value = name.text.trim();
              if (value.isEmpty) return;
              Navigator.pop(context, (name: value, icon: icon));
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    ),
  ).whenComplete(name.dispose);
}
