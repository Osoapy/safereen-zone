import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'campaign_page.dart';
import 'rpg_models.dart';
import 'rpg_repository.dart';
import 'rpg_theme.dart';
import 'rpg_widgets.dart';

/// Entrada do módulo secreto. Só é aberta a partir do card que aparece para a
/// conta mestre; a tela também confere o e-mail por segurança.
class RpgHomePage extends StatefulWidget {
  const RpgHomePage({super.key});

  static Route<void> route() => RpgRoute(const RpgHomePage());

  @override
  State<RpgHomePage> createState() => _RpgHomePageState();
}

class _RpgHomePageState extends State<RpgHomePage> {
  final _repo = RpgRepository();

  Future<void> _editCampaign([Campaign? campaign]) async {
    final result = await showCampaignDialog(context, campaign: campaign);
    if (result == null) return;
    try {
      if (campaign == null) {
        final id = await _repo.createCampaign(result.name, result.description);
        if (!mounted) return;
        await Navigator.push(context, RpgRoute(CampaignPage(campaignId: id)));
      } else {
        await _repo.updateCampaign(
          campaign.id,
          result.name,
          result.description,
        );
      }
    } catch (error) {
      _message('Não foi possível salvar: $error');
    }
  }

  Future<void> _delete(Campaign campaign) async {
    final ok = await rpgConfirm(
      context,
      title: 'Excluir "${campaign.name}"?',
      message:
          'Todas as categorias, fichas, imagens e vozes desta campanha serão apagadas para sempre.',
    );
    if (!ok) return;
    try {
      await _repo.deleteCampaign(campaign.id);
    } catch (error) {
      _message('Não foi possível excluir: $error');
    }
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!RpgAccess.isMaster(FirebaseAuth.instance.currentUser)) {
      return const Scaffold(body: SizedBox.shrink());
    }
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Grimório')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editCampaign(),
        icon: const Icon(Icons.auto_stories_rounded),
        label: Text(
          'Nova campanha',
          style: RpgText.title(size: 15, color: RpgColors.ink),
        ),
      ),
      body: RpgBackground(
        child: SafeArea(
          child: StreamBuilder<List<Campaign>>(
            stream: _repo.watchCampaigns(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return RpgEmptyState(
                  icon: Icons.lock_rounded,
                  title: 'O grimório está selado',
                  message: '${snapshot.error}',
                );
              }
              if (!snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(color: RpgColors.gold),
                );
              }
              final campaigns = snapshot.data!;
              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(child: _Header(count: campaigns.length)),
                  if (campaigns.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: RpgEmptyState(
                        icon: Icons.menu_book_rounded,
                        title: 'Nenhuma campanha ainda',
                        message:
                            'Toda lenda começa numa página em branco. Crie a primeira.',
                        actionLabel: 'Criar campanha',
                        onAction: () => _editCampaign(),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
                      sliver: SliverList.separated(
                        itemCount: campaigns.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 16),
                        itemBuilder: (context, index) {
                          final campaign = campaigns[index];
                          return RpgStaggered(
                            index: index,
                            child: _CampaignCard(
                              campaign: campaign,
                              onOpen: () => Navigator.push(
                                context,
                                RpgRoute(CampaignPage(campaignId: campaign.id)),
                              ),
                              onEdit: () => _editCampaign(campaign),
                              onDelete: () => _delete(campaign),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 56, 24, 18),
    child: Column(
      children: [
        ShaderMask(
          shaderCallback: (rect) => RpgColors.goldGradient.createShader(rect),
          child: Text(
            'Suas Crônicas',
            textAlign: TextAlign.center,
            style: RpgText.display(size: 34, color: Colors.white),
          ),
        ),
        const SizedBox(height: 10),
        const RpgDivider(width: 200),
        const SizedBox(height: 10),
        Text(
          count == 0
              ? 'Mundos esperando para nascer'
              : count == 1
              ? '1 campanha em andamento'
              : '$count campanhas em andamento',
          style: RpgText.body(
            color: RpgColors.parchmentDim,
            style: FontStyle.italic,
          ),
        ),
      ],
    ),
  );
}

class _CampaignCard extends StatelessWidget {
  const _CampaignCard({
    required this.campaign,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  final Campaign campaign;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => RpgFrame(
    onTap: onOpen,
    padding: const EdgeInsets.fromLTRB(18, 16, 6, 16),
    child: Row(
      children: [
        Hero(
          tag: 'campaign-${campaign.id}',
          child: Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(
                colors: [RpgColors.royal, RpgColors.plum],
              ),
              border: Border.all(color: RpgColors.gold, width: 1.4),
            ),
            child: Center(
              child: Text(
                campaign.name.characters.first.toUpperCase(),
                style: RpgText.display(size: 28),
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                campaign.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RpgText.title(size: 19),
              ),
              if (campaign.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  campaign.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: RpgText.body(size: 15, color: RpgColors.parchmentDim),
                ),
              ],
            ],
          ),
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded, color: RpgColors.gold),
          onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'edit', child: Text('Editar')),
            PopupMenuItem(value: 'delete', child: Text('Excluir')),
          ],
        ),
      ],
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
      icon: const Icon(Icons.auto_stories_rounded, color: RpgColors.gold),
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
              style: RpgText.body(),
              decoration: const InputDecoration(labelText: 'Nome da campanha'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: description,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              style: RpgText.body(),
              decoration: const InputDecoration(
                labelText: 'Descrição (opcional)',
              ),
            ),
            if (campaign == null) ...[
              const SizedBox(height: 12),
              Text(
                'Começa com as categorias NPCs, Locais, Cidades, Facções e Itens.',
                textAlign: TextAlign.center,
                style: RpgText.body(
                  size: 14,
                  color: RpgColors.parchmentDim,
                  style: FontStyle.italic,
                ),
              ),
            ],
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
