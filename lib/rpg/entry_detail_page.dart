import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'entry_editor_page.dart';
import 'rpg_models.dart';
import 'rpg_repository.dart';
import 'rpg_theme.dart';
import 'rpg_widgets.dart';
import 'voice_recorder_card.dart';

/// Ficha completa: retrato em destaque, dados e a voz gravada.
class EntryDetailPage extends StatefulWidget {
  const EntryDetailPage({
    super.key,
    required this.campaignId,
    required this.entryId,
  });

  final String campaignId;
  final String entryId;

  @override
  State<EntryDetailPage> createState() => _EntryDetailPageState();
}

class _EntryDetailPageState extends State<EntryDetailPage> {
  final _repo = RpgRepository();
  late final _entry = _repo.watchEntry(widget.campaignId, widget.entryId);
  late final _categories = _repo.watchCategories(widget.campaignId);

  Future<void> _edit(RpgEntry entry, List<RpgCategory> categories) =>
      Navigator.push(
        context,
        RpgRoute(
          EntryEditorPage(
            campaignId: widget.campaignId,
            categories: categories,
            entry: entry,
          ),
        ),
      );

  Future<void> _delete(RpgEntry entry) async {
    final ok = await rpgConfirm(
      context,
      title: 'Excluir "${entry.name}"?',
      message: 'O retrato e a voz também serão apagados.',
    );
    if (!ok || !mounted) return;
    Navigator.pop(context);
    try {
      await _repo.deleteEntry(widget.campaignId, entry.id);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<RpgCategory>>(
    stream: _categories,
    builder: (context, categorySnap) => StreamBuilder<RpgEntry?>(
      stream: _entry,
      builder: (context, snapshot) {
        final entry = snapshot.data;
        final categories = categorySnap.data ?? const <RpgCategory>[];
        final category = categories
            .where((c) => c.id == entry?.categoryId)
            .firstOrNull;
        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            actions: [
              if (entry != null) ...[
                IconButton(
                  tooltip: 'Editar',
                  onPressed: () => _edit(entry, categories),
                  icon: const Icon(Icons.edit_rounded),
                ),
                IconButton(
                  tooltip: 'Excluir',
                  onPressed: () => _delete(entry),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ],
          ),
          body: RpgBackground(
            child: entry == null
                ? const Center(
                    child: CircularProgressIndicator(color: RpgColors.gold),
                  )
                : CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: _Portrait(entry: entry, category: category),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(22, 0, 22, 48),
                        sliver: SliverList.list(
                          children: [
                            _Title(entry: entry, category: category),
                            const SizedBox(height: 22),
                            RpgStaggered(
                              index: 1,
                              child: VoiceRecorderCard(
                                load: () => _repo.loadVoice(
                                  widget.campaignId,
                                  widget.entryId,
                                ),
                                onSave: (audio, ms) => _repo.saveVoice(
                                  widget.campaignId,
                                  widget.entryId,
                                  audio,
                                  ms,
                                ),
                                onDelete: () => _repo.saveVoice(
                                  widget.campaignId,
                                  widget.entryId,
                                  Uint8List(0),
                                  0,
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),
                            RpgStaggered(
                              index: 2,
                              child: _Description(text: entry.description),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    ),
  );
}

class _Portrait extends StatelessWidget {
  const _Portrait({required this.entry, required this.category});
  final RpgEntry entry;
  final RpgCategory? category;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * .52;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Hero(
            tag: 'entry-image-${entry.id}',
            child: RpgPortrait(
              entry: entry,
              fallbackIcon: category?.iconData ?? Icons.person_rounded,
              iconSize: 96,
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, .25, .7, 1],
                colors: [
                  Color(0xAA0F0A18),
                  Colors.transparent,
                  Colors.transparent,
                  RpgColors.night,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.entry, required this.category});
  final RpgEntry entry;
  final RpgCategory? category;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (category != null)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            color: RpgColors.plum.withValues(alpha: .8),
            border: Border.all(color: RpgColors.gold.withValues(alpha: .5)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(category!.iconData, size: 15, color: RpgColors.gold),
              const SizedBox(width: 6),
              Text(
                category!.name.toUpperCase(),
                style: RpgText.title(size: 12, color: RpgColors.gold),
              ),
            ],
          ),
        ),
      const SizedBox(height: 12),
      ShaderMask(
        shaderCallback: (rect) => RpgColors.goldGradient.createShader(rect),
        child: Text(
          entry.name,
          textAlign: TextAlign.center,
          style: RpgText.display(size: 32, color: Colors.white),
        ),
      ),
      if (entry.age.isNotEmpty) ...[
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.hourglass_bottom_rounded,
              size: 16,
              color: RpgColors.parchmentDim,
            ),
            const SizedBox(width: 6),
            Text(
              entry.age,
              style: RpgText.body(
                size: 17,
                color: RpgColors.parchmentDim,
                style: FontStyle.italic,
              ),
            ),
          ],
        ),
      ],
      const SizedBox(height: 14),
      const RpgDivider(),
    ],
  );
}

/// Descrição num "pergaminho".
class _Description extends StatelessWidget {
  const _Description({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF3E7CB), RpgColors.parchment, Color(0xFFDCC89C)],
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .5),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.history_edu_rounded, color: RpgColors.goldDeep),
            const SizedBox(width: 8),
            Text(
              'Crônica',
              style: RpgText.title(size: 16, color: RpgColors.ink),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          text.isEmpty ? 'Nada foi escrito sobre esta figura… ainda.' : text,
          style: RpgText.body(
            size: 17,
            color: RpgColors.ink,
            style: text.isEmpty ? FontStyle.italic : null,
          ),
        ),
      ],
    ),
  );
}
