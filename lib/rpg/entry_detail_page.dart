import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/user_preferences.dart';
import '../theme/app_colors.dart';
import 'entry_editor_page.dart';
import 'rpg_models.dart';
import 'rpg_repository.dart';
import 'rpg_widgets.dart';
import 'voice_recorder_card.dart';

/// Ficha completa: imagem, dados e a voz gravada.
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
  late final _image = _repo.watchImage(widget.campaignId, widget.entryId);

  /// Última imagem inteira recebida, para o editor.
  Uint8List? _fullImage;
  late final _categories = _repo.watchCategories(widget.campaignId);

  Future<void> _edit(RpgEntry entry, List<RpgCategory> categories) =>
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EntryEditorPage(
            campaignId: widget.campaignId,
            categories: categories,
            entry: entry,
            image: entry.thumb == null ? null : _fullImage ?? entry.thumb,
          ),
        ),
      );

  Future<void> _delete(RpgEntry entry) async {
    if (!await UserPreferences.confirmDelete(context, 'ficha')) return;
    if (!mounted) return;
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
          appBar: AppBar(
            title: Text(entry?.name ?? ''),
            backgroundColor: Colors.transparent,
            actions: [
              if (entry != null) ...[
                IconButton(
                  tooltip: 'Editar',
                  onPressed: () => _edit(entry, categories),
                  icon: const Icon(Icons.edit_rounded),
                ),
                IconButton(
                  tooltip: 'Excluir',
                  color: Colors.redAccent,
                  onPressed: () => _delete(entry),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ],
          ),
          body: entry == null
              ? const Center(child: CircularProgressIndicator())
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(22, 8, 22, 40),
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(26),
                          child: AspectRatio(
                            aspectRatio: 1,
                            // A miniatura aparece na hora; a inteira entra
                            // por cima quando chega.
                            child: StreamBuilder<Uint8List?>(
                              stream: _image,
                              builder: (context, full) {
                                _fullImage = full.data;
                                return RpgPortrait(
                                  image: entry.thumb == null
                                      ? null
                                      : full.data ?? entry.thumb,
                                  fallbackIcon:
                                      category?.iconData ??
                                      Icons.person_rounded,
                                  iconSize: 80,
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          entry.name,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (category != null)
                              Chip(
                                avatar: Icon(category.iconData, size: 18),
                                label: Text(category.name),
                              ),
                            if (entry.age.isNotEmpty)
                              Chip(
                                avatar: const Icon(
                                  Icons.hourglass_bottom_rounded,
                                  size: 18,
                                ),
                                label: Text(entry.age),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        VoiceRecorderCard(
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
                        const SizedBox(height: 16),
                        RpgCard(
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Text(
                              entry.description.isEmpty
                                  ? 'Sem descrição.'
                                  : entry.description,
                              style: TextStyle(
                                fontSize: 16,
                                height: 1.4,
                                color: entry.description.isEmpty
                                    ? AppColors.muted
                                    : AppColors.ink,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    ),
  );
}
