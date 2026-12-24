import 'package:flutter/material.dart';

import '../services/user_preferences.dart';
import '../theme/app_colors.dart';
import 'entry_detail_page.dart';
import 'entry_editor_page.dart';
import 'rpg_models.dart';
import 'rpg_repository.dart';
import 'rpg_widgets.dart';

/// Uma campanha: busca por nome, filtro por categoria e grade de fichas.
class CampaignPage extends StatefulWidget {
  const CampaignPage({super.key, required this.campaignId});
  final String campaignId;

  @override
  State<CampaignPage> createState() => _CampaignPageState();
}

class _CampaignPageState extends State<CampaignPage> {
  final _repo = RpgRepository();
  final _search = TextEditingController();
  String _query = '';
  String? _categoryId; // null = todas

  late final _campaign = _repo.watchCampaign(widget.campaignId);
  late final _categories = _repo.watchCategories(widget.campaignId);
  late final _entries = _repo.watchEntries(widget.campaignId);

  @override
  void initState() {
    super.initState();
    _repo.migrateImages(widget.campaignId).catchError((Object error) {
      // Sem rede: as fichas antigas continuam funcionando; tenta de novo
      // na próxima vez que a campanha abrir.
      debugPrint('Miniaturas adiadas: $error');
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _addCategory(int nextOrder) async {
    final result = await showCategoryDialog(context);
    if (result == null) return;
    try {
      await _repo.saveCategory(
        widget.campaignId,
        name: result.name,
        icon: result.icon,
        order: nextOrder,
      );
    } catch (error) {
      _message('Não foi possível criar: $error');
    }
  }

  Future<void> _manageCategory(RpgCategory category) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.softCream,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: Text('Editar "${category.name}"'),
              onTap: () => Navigator.pop(context, 'edit'),
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.redAccent,
              ),
              title: const Text('Excluir categoria'),
              subtitle: const Text('As fichas dela não são apagadas.'),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    try {
      if (action == 'edit') {
        final result = await showCategoryDialog(
          context,
          initialName: category.name,
          initialIcon: category.icon,
          editing: true,
        );
        if (result == null) return;
        await _repo.saveCategory(
          widget.campaignId,
          id: category.id,
          name: result.name,
          icon: result.icon,
        );
      } else {
        if (!await UserPreferences.confirmDelete(context, 'categoria')) return;
        if (_categoryId == category.id) setState(() => _categoryId = null);
        await _repo.deleteCategory(widget.campaignId, category.id);
      }
    } catch (error) {
      _message('Não foi possível salvar: $error');
    }
  }

  Future<void> _newEntry(List<RpgCategory> categories) async {
    final id = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => EntryEditorPage(
          campaignId: widget.campaignId,
          categories: categories,
          initialCategoryId:
              _categoryId ?? (categories.isEmpty ? null : categories.first.id),
        ),
      ),
    );
    if (id == null || !mounted) return;
    // Abre a ficha recém-criada para já gravar a voz.
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            EntryDetailPage(campaignId: widget.campaignId, entryId: id),
      ),
    );
  }

  Future<void> _campaignMenu(String action, Campaign campaign) async {
    if (action == 'edit') {
      final result = await showCampaignDialog(context, campaign: campaign);
      if (result == null) return;
      await _repo.updateCampaign(campaign.id, result.name, result.description);
    } else {
      if (!await UserPreferences.confirmDelete(context, 'campanha')) return;
      if (!mounted) return;
      Navigator.pop(context);
      await _repo.deleteCampaign(campaign.id);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<Campaign?>(
    stream: _campaign,
    builder: (context, campaignSnap) {
      final campaign = campaignSnap.data;
      return StreamBuilder<List<RpgCategory>>(
        stream: _categories,
        builder: (context, categorySnap) {
          final categories = categorySnap.data ?? const <RpgCategory>[];
          final byId = {for (final c in categories) c.id: c};
          return PopScope(
            canPop: _query.isEmpty,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              _search.clear();
              FocusScope.of(context).unfocus();
              setState(() => _query = '');
            },
            child: Scaffold(
              appBar: AppBar(
                title: Text(campaign?.name ?? ''),
                backgroundColor: Colors.transparent,
                actions: [
                  if (campaign != null)
                    RpgMenuButton(
                      editLabel: 'Editar campanha',
                      deleteLabel: 'Excluir campanha',
                      onEdit: () => _campaignMenu('edit', campaign),
                      onDelete: () => _campaignMenu('delete', campaign),
                    ),
                ],
              ),
              floatingActionButton: FloatingActionButton.extended(
                onPressed: () => _newEntry(categories),
                backgroundColor: AppColors.orange,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: const Text('Nova ficha'),
              ),
              body: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 4, 22, 8),
                    child: TextField(
                      controller: _search,
                      onChanged: (value) => setState(() => _query = value),
                      decoration: InputDecoration(
                        hintText: 'Buscar pelo nome',
                        prefixIcon: const Icon(Icons.search_rounded),
                        isDense: true,
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Limpar pesquisa',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () {
                                  _search.clear();
                                  setState(() => _query = '');
                                },
                              ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 48,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: FilterChip(
                            label: const Text('Todas'),
                            selected: _categoryId == null,
                            onSelected: (_) =>
                                setState(() => _categoryId = null),
                          ),
                        ),
                        for (final category in categories)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: GestureDetector(
                              onLongPress: () => _manageCategory(category),
                              child: FilterChip(
                                avatar: Icon(category.iconData, size: 18),
                                label: Text(category.name),
                                selected: _categoryId == category.id,
                                onSelected: (_) =>
                                    setState(() => _categoryId = category.id),
                              ),
                            ),
                          ),
                        IconButton(
                          tooltip: 'Nova categoria',
                          onPressed: () => _addCategory(
                            categories.isEmpty ? 0 : categories.last.order + 1,
                          ),
                          icon: const Icon(Icons.add_rounded),
                        ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Text(
                      'Segure uma categoria para editar ou excluir.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ),
                  Expanded(
                    child: StreamBuilder<List<RpgEntry>>(
                      stream: _entries,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return RpgEmpty(
                            'Não foi possível carregar: ${snapshot.error}',
                          );
                        }
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final query = rpgFold(_query);
                        final entries = snapshot.data!
                            .where(
                              (e) =>
                                  _categoryId == null ||
                                  e.categoryId == _categoryId,
                            )
                            .where(
                              (e) =>
                                  query.isEmpty ||
                                  rpgFold(e.name).contains(query),
                            )
                            .toList();
                        if (entries.isEmpty) {
                          if (_query.isNotEmpty) {
                            return const RpgEmpty(
                              'Nenhuma ficha com esse nome.',
                            );
                          }
                          final category = byId[_categoryId];
                          return RpgEmpty(
                            category == null
                                ? 'Nenhum NPC ainda, crie o primeiro.'
                                : 'Nada em ${category.name} ainda, crie o primeiro.',
                            actionLabel: 'Nova ficha',
                            onAction: () => _newEntry(categories),
                          );
                        }
                        return GridView.builder(
                          padding: const EdgeInsets.fromLTRB(22, 8, 22, 110),
                          gridDelegate:
                              const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 220,
                                mainAxisSpacing: 14,
                                crossAxisSpacing: 14,
                                childAspectRatio: .72,
                              ),
                          itemCount: entries.length,
                          itemBuilder: (context, index) => _EntryCard(
                            campaignId: widget.campaignId,
                            entry: entries[index],
                            category: byId[entries[index].categoryId],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.campaignId,
    required this.entry,
    required this.category,
  });

  final String campaignId;
  final RpgEntry entry;
  final RpgCategory? category;

  @override
  Widget build(BuildContext context) => RpgCard(
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            EntryDetailPage(campaignId: campaignId, entryId: entry.id),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: RpgPortrait(
            image: entry.thumb,
            fallbackIcon: category?.iconData ?? Icons.person_rounded,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      entry.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  if (entry.hasVoice)
                    const Icon(
                      Icons.graphic_eq_rounded,
                      size: 18,
                      color: AppColors.purple,
                    ),
                ],
              ),
              Text(
                [
                  if (category != null) category!.name,
                  if (entry.age.isNotEmpty) entry.age,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
