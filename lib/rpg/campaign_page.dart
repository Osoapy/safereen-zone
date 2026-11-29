import 'package:flutter/material.dart';

import 'entry_detail_page.dart';
import 'entry_editor_page.dart';
import 'rpg_home_page.dart';
import 'rpg_models.dart';
import 'rpg_repository.dart';
import 'rpg_theme.dart';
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
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 14),
            Icon(category.iconData, color: RpgColors.gold, size: 32),
            const SizedBox(height: 6),
            Text(category.name, style: RpgText.title(size: 19)),
            const SizedBox(height: 10),
            ListTile(
              leading: const Icon(Icons.edit_rounded, color: RpgColors.gold),
              title: Text('Editar nome e ícone', style: RpgText.body()),
              onTap: () => Navigator.pop(context, 'edit'),
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: RpgColors.blood,
              ),
              title: Text('Excluir categoria', style: RpgText.body()),
              subtitle: Text(
                'As fichas dela não são apagadas.',
                style: RpgText.body(size: 14, color: RpgColors.parchmentDim),
              ),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
            const SizedBox(height: 10),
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
        final ok = await rpgConfirm(
          context,
          title: 'Excluir "${category.name}"?',
          message: 'As fichas desta categoria ficarão sem categoria.',
        );
        if (!ok) return;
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
      RpgRoute(
        EntryEditorPage(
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
      RpgRoute(EntryDetailPage(campaignId: widget.campaignId, entryId: id)),
    );
  }

  Future<void> _campaignMenu(String action, Campaign campaign) async {
    if (action == 'edit') {
      final result = await showCampaignDialog(context, campaign: campaign);
      if (result == null) return;
      await _repo.updateCampaign(campaign.id, result.name, result.description);
    } else {
      final ok = await rpgConfirm(
        context,
        title: 'Excluir "${campaign.name}"?',
        message: 'Todas as fichas, imagens e vozes serão apagadas para sempre.',
      );
      if (!ok || !mounted) return;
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
          return Scaffold(
            extendBodyBehindAppBar: true,
            appBar: AppBar(
              actions: [
                if (campaign != null)
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_rounded),
                    onSelected: (value) => _campaignMenu(value, campaign),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'edit',
                        child: Text('Editar campanha'),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('Excluir campanha'),
                      ),
                    ],
                  ),
              ],
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () => _newEntry(categories),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: Text(
                'Nova ficha',
                style: RpgText.title(size: 15, color: RpgColors.ink),
              ),
            ),
            body: RpgBackground(
              child: SafeArea(
                bottom: false,
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(child: _header(campaign)),
                    SliverToBoxAdapter(child: _searchField()),
                    SliverToBoxAdapter(child: _categoryChips(categories)),
                    StreamBuilder<List<RpgEntry>>(
                      stream: _entries,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return SliverFillRemaining(
                            hasScrollBody: false,
                            child: RpgEmptyState(
                              icon: Icons.lock_rounded,
                              title: 'Não foi possível ler as fichas',
                              message: '${snapshot.error}',
                            ),
                          );
                        }
                        if (!snapshot.hasData) {
                          return const SliverFillRemaining(
                            hasScrollBody: false,
                            child: Center(
                              child: CircularProgressIndicator(
                                color: RpgColors.gold,
                              ),
                            ),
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
                          return SliverFillRemaining(
                            hasScrollBody: false,
                            child: _empty(byId[_categoryId], categories),
                          );
                        }
                        return SliverPadding(
                          padding: const EdgeInsets.fromLTRB(18, 6, 18, 110),
                          sliver: SliverGrid.builder(
                            gridDelegate:
                                const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 230,
                                  mainAxisSpacing: 16,
                                  crossAxisSpacing: 14,
                                  childAspectRatio: .66,
                                ),
                            itemCount: entries.length,
                            itemBuilder: (context, index) {
                              final entry = entries[index];
                              return RpgStaggered(
                                key: ValueKey('${_categoryId}_${entry.id}'),
                                index: index,
                                child: _EntryCard(
                                  campaignId: widget.campaignId,
                                  entry: entry,
                                  category: byId[entry.categoryId],
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );

  Widget _header(Campaign? campaign) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 4, 24, 14),
    child: Column(
      children: [
        Hero(
          tag: 'campaign-${widget.campaignId}',
          child: Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(
                colors: [RpgColors.royal, RpgColors.plum],
              ),
              border: Border.all(color: RpgColors.gold, width: 1.4),
            ),
            child: Center(
              child: Text(
                (campaign?.name ?? ' ').characters.first.toUpperCase(),
                style: RpgText.display(size: 24),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        ShaderMask(
          shaderCallback: (rect) => RpgColors.goldGradient.createShader(rect),
          child: Text(
            campaign?.name ?? '',
            textAlign: TextAlign.center,
            style: RpgText.display(size: 28, color: Colors.white),
          ),
        ),
        if ((campaign?.description ?? '').isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            campaign!.description,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: RpgText.body(
              color: RpgColors.parchmentDim,
              style: FontStyle.italic,
            ),
          ),
        ],
        const SizedBox(height: 10),
        const RpgDivider(),
      ],
    ),
  );

  Widget _searchField() => Padding(
    padding: const EdgeInsets.fromLTRB(18, 4, 18, 10),
    child: TextField(
      controller: _search,
      style: RpgText.body(),
      onChanged: (value) => setState(() => _query = value),
      decoration: InputDecoration(
        hintText: 'Buscar pelo nome…',
        prefixIcon: const Icon(Icons.search_rounded),
        isDense: true,
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Limpar',
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  _search.clear();
                  setState(() => _query = '');
                },
              ),
      ),
    ),
  );

  Widget _categoryChips(List<RpgCategory> categories) => SizedBox(
    height: 54,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      children: [
        _chip(
          label: 'Todas',
          icon: Icons.auto_awesome_rounded,
          selected: _categoryId == null,
          onTap: () => setState(() => _categoryId = null),
        ),
        for (final category in categories)
          _chip(
            label: category.name,
            icon: category.iconData,
            selected: _categoryId == category.id,
            onTap: () => setState(() => _categoryId = category.id),
            onLongPress: () => _manageCategory(category),
          ),
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: IconButton.outlined(
            tooltip: 'Nova categoria',
            style: IconButton.styleFrom(
              foregroundColor: RpgColors.gold,
              side: BorderSide(color: RpgColors.gold.withValues(alpha: .5)),
            ),
            onPressed: () => _addCategory(
              categories.isEmpty ? 0 : categories.last.order + 1,
            ),
            icon: const Icon(Icons.add_rounded),
          ),
        ),
      ],
    ),
  );

  Widget _chip({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: GestureDetector(
      onLongPress: onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: selected ? RpgColors.goldGradient : null,
          color: selected ? null : RpgColors.plum.withValues(alpha: .6),
          border: Border.all(
            color: RpgColors.gold.withValues(alpha: selected ? 1 : .35),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: selected ? RpgColors.ink : RpgColors.gold,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: RpgText.title(
                    size: 14,
                    color: selected ? RpgColors.ink : RpgColors.parchment,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _empty(RpgCategory? category, List<RpgCategory> categories) {
    if (_query.isNotEmpty) {
      return RpgEmptyState(
        icon: Icons.travel_explore_rounded,
        title: 'Ninguém com esse nome',
        message: 'Nenhuma ficha corresponde a "$_query" nestas terras.',
      );
    }
    final name = category?.name ?? 'ficha';
    final isNpc = category == null || rpgFold(category.name) == 'npcs';
    return RpgEmptyState(
      icon: category?.iconData ?? Icons.person_search_rounded,
      title: isNpc ? 'Nenhum NPC ainda' : 'Nenhum registro em $name ainda',
      message: isNpc
          ? 'Crie o primeiro: dê um rosto, uma idade e uma voz a ele.'
          : 'Crie o primeiro e dê vida a este canto do mundo.',
      actionLabel: 'Criar o primeiro',
      onAction: () => _newEntry(categories),
    );
  }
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
  Widget build(BuildContext context) => RpgFrame(
    radius: 20,
    onTap: () => Navigator.push(
      context,
      RpgRoute(EntryDetailPage(campaignId: campaignId, entryId: entry.id)),
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        Hero(
          tag: 'entry-image-${entry.id}',
          child: RpgPortrait(
            entry: entry,
            fallbackIcon: category?.iconData ?? Icons.person_rounded,
          ),
        ),
        // Véu escuro para o texto ficar legível sobre a imagem.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [.45, 1],
              colors: [Colors.transparent, Color(0xF00F0A18)],
            ),
          ),
        ),
        if (entry.hasVoice)
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: RpgColors.night.withValues(alpha: .7),
                shape: BoxShape.circle,
                border: Border.all(color: RpgColors.gold.withValues(alpha: .6)),
              ),
              child: const Icon(
                Icons.graphic_eq_rounded,
                size: 16,
                color: RpgColors.gold,
              ),
            ),
          ),
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (category != null)
                Row(
                  children: [
                    Icon(category!.iconData, size: 13, color: RpgColors.gold),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        category!.name.toUpperCase(),
                        overflow: TextOverflow.ellipsis,
                        style: RpgText.title(size: 10.5, color: RpgColors.gold),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 4),
              Text(
                entry.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: RpgText.title(size: 17),
              ),
              if (entry.age.isNotEmpty)
                Text(
                  entry.age,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RpgText.body(
                    size: 14,
                    color: RpgColors.parchmentDim,
                    style: FontStyle.italic,
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
