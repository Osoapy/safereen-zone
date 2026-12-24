import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import 'flashcard_repository.dart';
import 'srs.dart';
import '../widgets/motion.dart';
import '../widgets/notice.dart';

/// Sessão de estudo: lê a frente, digita o que acha, a carta vira e você
/// avalia. Cartas erradas voltam ainda nesta sessão até você acertar.
class StudyPage extends StatefulWidget {
  const StudyPage({super.key, required this.deck, required this.cards});

  final Deck deck;
  final List<Flashcard> cards;

  @override
  State<StudyPage> createState() => _StudyPageState();
}

class _StudyPageState extends State<StudyPage> {
  final _repo = FlashcardRepository();
  final _answer = TextEditingController();
  final _focus = FocusNode();
  // No estudo invertido, só a frente e o verso trocam; o agendamento é o mesmo.
  late final List<Flashcard> _queue = [
    for (final card in widget.cards)
      if (widget.deck.reversed)
        Flashcard(
          id: card.id,
          deckId: card.deckId,
          front: prettyAnswer(card.back),
          back: card.front,
          schedule: card.schedule,
        )
      else
        card,
  ];
  final _initialIds = <String>{};

  /// Estado atualizado de cada carta durante a sessão.
  final _states = <String, CardSchedule>{};

  /// Cartas que ainda não foram respondidas nenhuma vez nesta sessão.
  final _unseen = <String>{};

  bool _revealed = false;
  bool _correct = false;
  bool _overridden = false;
  int _right = 0;
  int _wrong = 0;
  bool _saving = false;

  /// Muda a cada carta, para a próxima já começar de frente (sem spoiler).
  int _turn = 0;

  Flashcard? get _card => _queue.isEmpty ? null : _queue.first;
  CardSchedule get _schedule => _states[_card!.id] ?? _card!.schedule;

  @override
  void initState() {
    super.initState();
    for (final card in widget.cards) {
      _initialIds.add(card.id);
      _unseen.add(card.id);
    }
  }

  @override
  void dispose() {
    _answer.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _check() {
    final card = _card;
    if (card == null || _revealed) return;
    final ok = answerMatches(_answer.text, card.back);
    HapticFeedback.lightImpact();
    setState(() {
      _revealed = true;
      _correct = ok;
      _overridden = false;
    });
  }

  Future<void> _grade(Grade grade) async {
    final card = _card;
    if (card == null || _saving) return;
    setState(() => _saving = true);
    final today = DateTime.now();
    final next = _schedule.review(grade, today);
    try {
      await _repo.saveReview(
        card,
        next,
        today,
        firstToday: _unseen.remove(card.id),
      );
    } catch (error) {
      if (mounted) showNotice(context, 'Não foi possível salvar: $error');
    }
    if (!mounted) return;
    setState(() {
      _states[card.id] = next;
      _queue.removeAt(0);
      if (grade == Grade.again) {
        _wrong++;
        // Volta daqui a pouco nesta mesma sessão.
        _queue.insert(math.min(3, _queue.length), card);
      } else {
        _right++;
      }
      _answer.clear();
      _revealed = false;
      _saving = false;
      _turn++;
    });
    if (_queue.isNotEmpty) {
      _focus.requestFocus();
    } else {
      HapticFeedback.mediumImpact();
    }
  }

  void _insert(String symbol) {
    final text = _answer.text;
    _answer.value = TextEditingValue(
      text: text + symbol,
      selection: TextSelection.collapsed(offset: text.length + symbol.length),
    );
  }

  void _backspace() {
    final text = _answer.text;
    if (text.isEmpty) return;
    _answer.value = TextEditingValue(
      text: text.substring(0, text.length - 1),
      selection: TextSelection.collapsed(offset: text.length - 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    final card = _card;
    final total = _initialIds.length;
    final done =
        total - _queue.where((c) => _initialIds.contains(c.id)).toSet().length;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.deck.name),
        backgroundColor: Colors.transparent,
      ),
      body: FadeSwitch(
        state: card == null,
        child: card == null
            ? _finished()
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(22, 4, 22, 32),
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: SmoothProgress(
                              value: total == 0 ? 0 : done / total,
                              color: AppColors.purple,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            '${_queue.length} restantes',
                            style: TextStyle(color: AppColors.muted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      // A carta respondida sai pela esquerda e a próxima entra
                      // pela direita.
                      AnimatedSwitcher(
                        duration: Motion.slow,
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween(
                              begin: Offset(
                                child.key == ValueKey(_turn) ? .35 : -.35,
                                0,
                              ),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        ),
                        child: _FlipCard(
                          key: ValueKey(_turn),
                          revealed: _revealed,
                          front: _face(
                            label: _schedule.isNew ? 'NOVA' : 'REVISÃO',
                            text: card.front,
                            color: AppColors.softCream,
                            textColor: AppColors.ink,
                          ),
                          back: _face(
                            label: _correct || _overridden
                                ? 'ACERTOU'
                                : 'RESPOSTA',
                            text: prettyAnswer(card.back),
                            color: _correct || _overridden
                                ? AppColors.green
                                : AppColors.violet,
                            textColor: Colors.white,
                            subtitle: card.front,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Appear(
                        key: ValueKey((_turn, _revealed, _overridden)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: _revealed
                              ? _gradeButtons()
                              : _answerInput(card),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _face({
    required String label,
    required String text,
    required Color color,
    required Color textColor,
    String? subtitle,
  }) => Container(
    height: 230,
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: AppColors.sand),
      boxShadow: [
        BoxShadow(
          color: AppColors.ink.withValues(alpha: .08),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ],
    ),
    child: Column(
      children: [
        Text(
          label,
          style: TextStyle(
            color: textColor.withValues(alpha: .6),
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            fontSize: 12,
          ),
        ),
        Expanded(
          child: Center(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: textColor,
                fontSize: text.length > 40 ? 22 : 30,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        if (subtitle != null)
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(color: textColor.withValues(alpha: .75)),
          ),
      ],
    ),
  );

  List<Widget> _answerInput(Flashcard card) {
    final morse = isMorse(card.back);
    return [
      TextField(
        controller: _answer,
        focusNode: _focus,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _check(),
        style: TextStyle(
          fontSize: 22,
          letterSpacing: morse ? 4 : null,
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          labelText: 'Sua resposta',
          hintText: morse ? 'use · e − abaixo' : 'digite o que você acha',
        ),
      ),
      if (morse) ...[
        const SizedBox(height: 10),
        Row(
          children: [
            for (final (symbol, label) in [('.', '·'), ('-', '−')])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilledButton.tonal(
                    onPressed: () => _insert(symbol),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            IconButton.filledTonal(
              tooltip: 'Apagar',
              onPressed: _backspace,
              icon: const Icon(Icons.backspace_outlined),
            ),
          ],
        ),
      ],
      const SizedBox(height: 14),
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.violet,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
        onPressed: _check,
        icon: const Icon(Icons.flip_rounded),
        label: const Text('Virar carta', style: TextStyle(fontSize: 16)),
      ),
      TextButton(
        onPressed: () {
          _answer.clear();
          _check();
        },
        child: const Text('Não sei, mostrar resposta'),
      ),
    ];
  }

  List<Widget> _gradeButtons() {
    final today = DateTime.now();
    String days(Grade g) {
      final d = _schedule.previewDays(g, today);
      return d <= 1 ? 'amanhã' : '$d dias';
    }

    if (!_correct && !_overridden) {
      return [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.redAccent.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              const Icon(Icons.close_rounded, color: Colors.redAccent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _answer.text.trim().isEmpty
                      ? 'Sem resposta.'
                      : 'Você respondeu: ${_answer.text.trim()}',
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.redAccent,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
          onPressed: _saving ? null : () => _grade(Grade.again),
          icon: const Icon(Icons.replay_rounded),
          label: const Text('Errei (volta já e amanhã)'),
        ),
        TextButton(
          onPressed: () => setState(() => _overridden = true),
          child: const Text('Na verdade eu acertei'),
        ),
      ];
    }
    return [
      const Text(
        'Acertou! Quão difícil foi lembrar?',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          for (final (grade, color) in [
            (Grade.hard, AppColors.orange),
            (Grade.good, AppColors.violet),
            (Grade.easy, AppColors.green),
          ])
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: _saving ? null : () => _grade(grade),
                  child: Column(
                    children: [
                      Text(
                        grade.label,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'volta em ${days(grade)}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ];
  }

  Widget _finished() => Celebration(
    atStart: true,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: .3, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (context, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: const Icon(
                Icons.emoji_events_rounded,
                size: 72,
                color: AppColors.yellow,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Flashcards de hoje concluídos!',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              '$_right acertos · $_wrong erros',
              style: TextStyle(color: AppColors.muted, fontSize: 16),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Voltar'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Carta que gira no eixo Y para mostrar o verso.
class _FlipCard extends StatelessWidget {
  const _FlipCard({
    super.key,
    required this.revealed,
    required this.front,
    required this.back,
  });

  final bool revealed;
  final Widget front;
  final Widget back;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: revealed ? math.pi : 0),
    duration: const Duration(milliseconds: 450),
    curve: Curves.easeInOutCubic,
    builder: (context, angle, _) {
      final showBack = angle > math.pi / 2;
      return Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, .0012)
          ..rotateY(angle),
        child: showBack
            ? Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()..rotateY(math.pi),
                child: back,
              )
            : front,
      );
    },
  );
}
