import 'package:flutter/material.dart';

import '../services/user_preferences.dart';
import '../theme/app_colors.dart';
import '../widgets/dispose_after_close.dart';
import 'flashcard_repository.dart';
import 'presets.dart';
import 'srs.dart';
import 'study_page.dart';
import '../widgets/notice.dart';
import '../services/list_order.dart';

/// Lista de decks com quantas cartas faltam hoje.
class FlashcardsPage extends StatefulWidget {
  const FlashcardsPage({super.key, this.repository});

  /// Só muda nos testes.
  final FlashcardRepository? repository;

  @override
  State<FlashcardsPage> createState() => _FlashcardsPageState();
}

class _FlashcardsPageState extends State<FlashcardsPage> {
  late final _repo = widget.repository ?? FlashcardRepository();

  /// Ordem recém-arrastada, enquanto ela é gravada.
  List<String>? _order;
  late final _decks = _repo.watchDecks();
  Map<String, int> _pending = const {};

  @override
  void initState() {
    super.initState();
    _repo.ensureDefaults().catchError((_) {}).whenComplete(_refresh);
  }

  Future<void> _refresh() async {
    StudySummary? summary;
    try {
      summary = await _repo.summary(DateTime.now());
      if (mounted) setState(() => _pending = summary!.pending);
    } catch (_) {}
    await FlashcardReminder.refresh(summary: summary);
  }

  void _message(String text) {
    if (mounted) showNotice(context, text);
  }

  Future<void> _newDeck() async {
    final name = await _askText(context, 'Novo deck', 'Nome do deck');
    if (name == null) return;
    final id = await _repo.createDeck(name);
    if (!mounted) return;
    await _openDeck(Deck(id: id, name: name, cardCount: 0));
  }

  Future<void> _openDeck(Deck deck) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DeckPage(deck: deck)),
    );
    await _refresh();
  }

  Future<void> _deleteDeck(Deck deck) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Excluir "${deck.name}"?'),
        content: Text(
          deck.presetKey == null
              ? 'As cartas e o progresso serão perdidos. Não dá para desfazer.'
              : 'O progresso será perdido. Para ter o deck de volta, use '
                    '"Adicionar deck pronto".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _repo.deleteDeck(deck.id);
      await _refresh();
    } catch (error) {
      _message('Não foi possível excluir: $error');
    }
  }

  Future<void> _reorder(List<Deck> decks, int from, int to) async {
    final order = [for (final deck in decks) deck.id];
    order.insert(to, order.removeAt(from));
    setState(() => _order = order);
    try {
      await _repo.reorderDecks(order);
    } catch (error) {
      _message('Não foi possível salvar a ordem: $error');
    }
    // Se arrastou de novo nesse meio tempo, vale a ordem mais nova.
    if (mounted && identical(_order, order)) setState(() => _order = null);
  }

  Future<void> _addPreset(List<Deck> current) async {
    final have = current.map((d) => d.presetKey).toSet();
    final preset = await showModalBottomSheet<PresetDeck>(
      context: context,
      backgroundColor: AppColors.softCream,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(22, 18, 22, 6),
              child: Text(
                'Adicionar deck pronto',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
            for (final preset in presetDecks)
              ListTile(
                leading: const Icon(
                  Icons.style_rounded,
                  color: AppColors.purple,
                ),
                title: Text(preset.name),
                subtitle: Text(
                  '${preset.cards.length} cartas · ${preset.description}',
                ),
                trailing: have.contains(preset.key)
                    ? const Icon(Icons.check_rounded, color: AppColors.green)
                    : const Icon(Icons.add_rounded),
                enabled: !have.contains(preset.key),
                onTap: () => Navigator.pop(context, preset),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (preset == null) return;
    try {
      await _repo.addPreset(preset);
      await _refresh();
    } catch (error) {
      _message('Não foi possível adicionar: $error');
    }
  }

  Future<void> _pickIntensity() async {
    final current = await FlashcardReminder.intensity();
    if (!mounted) return;
    final chosen = await showModalBottomSheet<ReminderIntensity>(
      context: context,
      backgroundColor: AppColors.softCream,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(22, 18, 22, 4),
              child: Text(
                'Intensidade dos avisos',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(22, 0, 22, 8),
              child: Text(
                'Só avisa quando há cartas pendentes. Quanto mais você ignora, '
                'mais frequentes e chamativos ficam; no dia seguinte sobe um nível.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
            ),
            for (final level in ReminderIntensity.values)
              ListTile(
                leading: Icon(
                  switch (level) {
                    ReminderIntensity.off => Icons.notifications_off_outlined,
                    ReminderIntensity.light => Icons.notifications_none_rounded,
                    ReminderIntensity.normal => Icons.notifications_rounded,
                    ReminderIntensity.intense =>
                      Icons.notifications_active_rounded,
                  },
                  color: level == current ? AppColors.orange : AppColors.muted,
                ),
                title: Text(level.label),
                subtitle: Text(level.description),
                trailing: level == current
                    ? const Icon(Icons.check_rounded, color: AppColors.orange)
                    : null,
                onTap: () => Navigator.pop(context, level),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (chosen == null) return;
    await FlashcardReminder.setIntensity(chosen);
    await FlashcardReminder.refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Flashcards'),
      backgroundColor: Colors.transparent,
      actions: [
        IconButton(
          tooltip: 'Como funciona',
          onPressed: () => showHowItWorks(context),
          icon: const Icon(Icons.help_outline_rounded),
        ),
        IconButton(
          tooltip: 'Intensidade dos avisos',
          onPressed: _pickIntensity,
          icon: const Icon(Icons.notifications_active_outlined),
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _newDeck,
      backgroundColor: AppColors.purple,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add_rounded),
      label: const Text('Novo deck'),
    ),
    body: StreamBuilder<List<Deck>>(
      stream: _decks,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Erro: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final decks = applyOrder(
          snapshot.data!,
          id: (deck) => deck.id,
          position: (deck) => deck.position,
          override: _order,
        );
        final totalToday = _pending.values.fold(0, (a, b) => a + b);
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 110),
              itemCount: decks.length,
              onReorderItem: (from, to) => _reorder(decks, from, to),
              proxyDecorator: (child, _, _) =>
                  Material(type: MaterialType.transparency, child: child),
              itemBuilder: (context, index) => Padding(
                key: ValueKey(decks[index].id),
                padding: const EdgeInsets.only(bottom: 12),
                child: _deckTile(decks[index], index),
              ),
              header: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  totalToday == 0
                      ? 'Nada para revisar hoje. 🎉'
                      : '$totalToday ${totalToday == 1 ? 'carta' : 'cartas'} para hoje',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              footer: OutlinedButton.icon(
                onPressed: () => _addPreset(decks),
                icon: const Icon(Icons.library_add_rounded),
                label: const Text('Adicionar deck pronto'),
              ),
            ),
          ),
        );
      },
    ),
  );

  /// Toque abre, segurar exclui e a alça da direita muda a posição.
  Widget _deckTile(Deck deck, int index) {
    final pending = _pending[deck.id] ?? 0;
    return Material(
      color: AppColors.softCream,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: AppColors.sand),
        ),
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
        onTap: () => _openDeck(deck),
        onLongPress: () => _deleteDeck(deck),
        leading: CircleAvatar(
          backgroundColor: AppColors.purple.withValues(alpha: .14),
          foregroundColor: AppColors.purple,
          child: const Icon(Icons.style_rounded),
        ),
        title: Text(
          deck.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text('${deck.cardCount} cartas'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            pending == 0
                ? const Icon(Icons.check_circle_rounded, color: AppColors.green)
                : Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.orange,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      '$pending hoje',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
            ReorderableDragStartListener(
              index: index,
              child: const Tooltip(
                message: 'Arraste para mudar a ordem',
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(
                    Icons.drag_indicator_rounded,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cartas de um deck + botão de estudar.
class DeckPage extends StatefulWidget {
  const DeckPage({super.key, required this.deck});
  final Deck deck;

  @override
  State<DeckPage> createState() => _DeckPageState();
}

class _DeckPageState extends State<DeckPage> {
  final _repo = FlashcardRepository();
  late final _cards = _repo.watchCards(widget.deck.id);
  late String _name = widget.deck.name;
  bool _loading = false;

  void _message(String text) {
    if (mounted) showNotice(context, text);
  }

  Future<void> _study() async {
    setState(() => _loading = true);
    try {
      final today = DateTime.now();
      var cards = await _repo.todayQueue(widget.deck.id, today);
      if (!mounted) return;
      if (cards.isEmpty) {
        final extra = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Nada para hoje neste deck'),
            content: const Text(
              'As próximas cartas ficam para outro dia. Quer treinar até '
              '${FlashcardRepository.dailyLimit} mesmo assim? (Conta como '
              'revisão e reagenda as cartas.)',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Não'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Treinar'),
              ),
            ],
          ),
        );
        if (extra != true) return;
        cards = await _repo.extraPractice(widget.deck.id);
      }
      cards.shuffle();
      if (!mounted || cards.isEmpty) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => StudyPage(
            deck: Deck(
              id: widget.deck.id,
              name: _name,
              cardCount: widget.deck.cardCount,
            ),
            cards: cards,
          ),
        ),
      );
      await FlashcardReminder.refresh();
    } catch (error) {
      _message('Não foi possível começar: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editCard([Flashcard? card]) async {
    final front = TextEditingController(text: card?.front);
    final back = TextEditingController(text: card?.back);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(card == null ? 'Nova carta' : 'Editar carta'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: front,
                autofocus: card == null,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Frente (pergunta)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: back,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Verso (resposta)',
                  helperText: 'Várias respostas aceitas? Separe com |',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (front.text.trim().isEmpty || back.text.trim().isEmpty) return;
              Navigator.pop(context, true);
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    final f = front.text.trim();
    final b = back.text.trim();
    front.disposeAfterClose();
    back.disposeAfterClose();
    if (ok != true) return;
    try {
      await _repo.saveCard(widget.deck.id, id: card?.id, front: f, back: b);
    } catch (error) {
      _message('Não foi possível salvar: $error');
    }
  }

  Future<void> _deleteCard(Flashcard card) async {
    try {
      if (!await UserPreferences.confirmDelete(context, 'carta')) return;
      await _repo.deleteCard(widget.deck.id, card.id);
    } catch (error) {
      _message('Não foi possível excluir: $error');
    }
  }

  Future<void> _menu(String action) async {
    switch (action) {
      case 'rename':
        final name = await _askText(
          context,
          'Renomear deck',
          'Nome do deck',
          initial: _name,
        );
        if (name == null) return;
        await _repo.renameDeck(widget.deck.id, name);
        setState(() => _name = name);
      case 'reset':
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Recomeçar o deck?'),
            content: const Text(
              'Todas as cartas voltam a ser novas e o progresso é perdido.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Recomeçar'),
              ),
            ],
          ),
        );
        if (ok == true) await _repo.resetProgress(widget.deck.id);
      case 'delete':
        if (!await UserPreferences.confirmDelete(context, 'deck')) return;
        if (!mounted) return;
        Navigator.pop(context);
        await _repo.deleteDeck(widget.deck.id);
    }
  }

  String _status(CardSchedule s) {
    if (s.isNew) return 'nova';
    final days = s.due!.difference(dayOnly(DateTime.now())).inDays;
    if (days <= 0) return 'revisar hoje';
    if (days == 1) return 'volta amanhã';
    return 'volta em $days dias';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_name),
      backgroundColor: Colors.transparent,
      actions: [
        PopupMenuButton<String>(
          color: AppColors.softCream,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AppColors.sand),
          ),
          onSelected: _menu,
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'rename', child: Text('Renomear')),
            PopupMenuItem(value: 'reset', child: Text('Recomeçar progresso')),
            PopupMenuItem(
              value: 'delete',
              child: Text(
                'Excluir deck',
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
          ],
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _editCard(),
      backgroundColor: AppColors.orange,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add_rounded),
      label: const Text('Nova carta'),
    ),
    body: StreamBuilder<List<Flashcard>>(
      stream: _cards,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final cards = snapshot.data!;
        final today = DateTime.now();
        final due = cards.where((c) => c.schedule.isDue(today)).length;
        final fresh = cards.where((c) => c.schedule.isNew).length;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 110),
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.purple,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: _loading || cards.isEmpty ? null : _study,
                  icon: _loading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.school_rounded),
                  label: const Text('Estudar', style: TextStyle(fontSize: 16)),
                ),
                const SizedBox(height: 4),
                Text(
                  '$due para revisar, $fresh novas · até '
                  '${FlashcardRepository.dailyLimit} cartas por dia',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
                const SizedBox(height: 14),
                if (cards.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Deck vazio. Crie a primeira carta!',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
                for (final card in cards)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: AppColors.softCream,
                      borderRadius: BorderRadius.circular(20),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: const BorderSide(color: AppColors.sand),
                        ),
                        onTap: () => _editCard(card),
                        title: Text(
                          card.front,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${prettyAnswer(card.back)}  ·  ${_status(card.schedule)}',
                        ),
                        trailing: IconButton(
                          tooltip: 'Excluir carta',
                          color: Colors.redAccent,
                          onPressed: () => _deleteCard(card),
                          icon: const Icon(Icons.delete_outline_rounded),
                        ),
                      ),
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

Future<String?> _askText(
  BuildContext context,
  String title,
  String label, {
  String initial = '',
}) async {
  final controller = TextEditingController(text: initial);
  final value = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: label),
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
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
  return value == null || value.isEmpty ? null : value;
}

/// Explicação do algoritmo, acessível pelo "?" da tela.
void showHowItWorks(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.softCream,
  builder: (context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: .75,
    builder: (context, controller) => ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 32),
      children: const [
        Text(
          'Como funciona a repetição espaçada',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        SizedBox(height: 12),
        Text(
          'A gente esquece rápido o que acabou de aprender (curva do '
          'esquecimento, Ebbinghaus, 1885). Revisar bem na hora em que você '
          'está quase esquecendo fixa a memória, e cada revisão faz ela durar '
          'mais — por isso os intervalos crescem.\n\n'
          'O app usa o algoritmo SM-2 (SuperMemo 2, Piotr Woźniak, 1987), o '
          'mesmo que serve de base para o Anki, com os ajustes do Anki nos '
          'botões Difícil e Fácil.',
        ),
        SizedBox(height: 16),
        Text(
          'Depois de virar a carta',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        SizedBox(height: 6),
        Text(
          '• Errou: a carta volta ainda nesta sessão até você acertar, e de '
          'novo amanhã. A "facilidade" dela cai.\n'
          '• Difícil: intervalo menor e a carta fica um pouco mais difícil.\n'
          '• Bom: intervalo normal.\n'
          '• Fácil: intervalo maior e a carta fica mais fácil.',
        ),
        SizedBox(height: 16),
        Text('Os intervalos', style: TextStyle(fontWeight: FontWeight.w700)),
        SizedBox(height: 6),
        Text(
          '1º acerto: 1 dia (Fácil: 4).\n'
          '2º acerto: 6 dias (Difícil: 4, Fácil: 8).\n'
          'Depois: intervalo anterior × facilidade (começa em 2,5). '
          'Difícil × 0,8 e Fácil × 1,3.\n\n'
          'Exemplo marcando sempre "Bom": 1 → 6 → 15 → 38 → 95 dias. '
          'Com uns 5 acertos seguidos a carta já fica meses sem aparecer.',
        ),
        SizedBox(height: 16),
        Text('Todo dia', style: TextStyle(fontWeight: FontWeight.w700)),
        SizedBox(height: 6),
        Text(
          'Cada deck mostra no máximo 20 cartas: primeiro as vencidas, depois '
          'as novas. O que não couber fica para amanhã. Se sobrar carta '
          'do dia, o app avisa — cada vez mais insistente se você ignorar. '
          'A intensidade fica no sino.',
        ),
      ],
    ),
  ),
);
