import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/user_preferences.dart';
import '../theme/app_colors.dart';
import 'campaign_page.dart';
import 'rpg_models.dart';
import 'rpg_repository.dart';
import 'rpg_widgets.dart';

/// Lista de campanhas. Só é aberta pelo card que aparece para a conta mestre,
/// e a tela também confere o e-mail.
class RpgHomePage extends StatefulWidget {
  const RpgHomePage({super.key});

  @override
  State<RpgHomePage> createState() => _RpgHomePageState();
}

class _RpgHomePageState extends State<RpgHomePage> {
  final _repo = RpgRepository();
  late final _campaigns = _repo.watchCampaigns();

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  void _open(String id) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => CampaignPage(campaignId: id)),
  );

  Future<void> _edit([Campaign? campaign]) async {
    final result = await showCampaignDialog(context, campaign: campaign);
    if (result == null) return;
    try {
      if (campaign == null) {
        _open(await _repo.createCampaign(result.name, result.description));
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
    try {
      if (!await UserPreferences.confirmDelete(context, 'campanha')) return;
      await _repo.deleteCampaign(campaign.id);
    } catch (error) {
      _message('Não foi possível excluir: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!RpgAccess.isMaster(FirebaseAuth.instance.currentUser)) {
      return const Scaffold(body: SizedBox.shrink());
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Grimório'),
        backgroundColor: Colors.transparent,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        backgroundColor: AppColors.orange,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nova campanha'),
      ),
      body: StreamBuilder<List<Campaign>>(
        stream: _campaigns,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return RpgEmpty('Não foi possível carregar: ${snapshot.error}');
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final campaigns = snapshot.data!;
          if (campaigns.isEmpty) {
            return RpgEmpty(
              'Nenhuma campanha ainda.',
              actionLabel: 'Criar a primeira',
              onAction: () => _edit(),
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 110),
                itemCount: campaigns.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final campaign = campaigns[index];
                  return RpgCard(
                    onTap: () => _open(campaign.id),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: AppColors.purple.withValues(
                          alpha: .14,
                        ),
                        foregroundColor: AppColors.purple,
                        child: const Icon(Icons.auto_stories_rounded),
                      ),
                      title: Text(
                        campaign.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: campaign.description.isEmpty
                          ? null
                          : Text(
                              campaign.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) => value == 'edit'
                            ? _edit(campaign)
                            : _delete(campaign),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Editar')),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Excluir'),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
