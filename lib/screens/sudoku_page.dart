import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../games/sudoku_generator.dart';
import '../theme/app_colors.dart';
import '../widgets/motion.dart';

/// Estado de uma partida. Fica guardado por dificuldade enquanto o app estiver
/// aberto, então alternar entre os níveis não reinicia o jogo.
/// Cor dos números que você digita.
Color get _userColor =>
    AppColors.dark ? const Color(0xFF8AB4F8) : const Color(0xFF2563EB);

class _SudokuGame {
  _SudokuGame(this.puzzle)
    : board = puzzle.puzzle.map((row) => [...row]).toList();

  final SudokuPuzzle puzzle;
  final List<List<int>> board;
  int mistakes = 0;
  bool revealed = false;

  /// Já contou no placar de concluídos?
  bool counted = false;

  bool isFixed(int row, int column) => puzzle.puzzle[row][column] != 0;

  bool isWrong(int row, int column) {
    final value = board[row][column];
    return value != 0 && value != puzzle.solution[row][column];
  }

  bool get completed {
    for (var row = 0; row < 9; row++) {
      for (var column = 0; column < 9; column++) {
        if (board[row][column] != puzzle.solution[row][column]) return false;
      }
    }
    return true;
  }

  /// Quantas vezes o número já está no lugar certo.
  int correctCount(int value) {
    var count = 0;
    for (var row = 0; row < 9; row++) {
      for (var column = 0; column < 9; column++) {
        if (board[row][column] == value &&
            puzzle.solution[row][column] == value) {
          count++;
        }
      }
    }
    return count;
  }
}

class SudokuPage extends StatefulWidget {
  const SudokuPage({super.key});

  @override
  State<SudokuPage> createState() => _SudokuPageState();
}

class _SudokuPageState extends State<SudokuPage> {
  static final Map<SudokuDifficulty, _SudokuGame> _games = {};
  static SudokuDifficulty _lastDifficulty = SudokuDifficulty.easy;

  late SudokuDifficulty _difficulty = _lastDifficulty;
  int? _selectedCell;
  int? _flashCell;

  /// Jogos concluídos por dificuldade. Nunca diminui.
  static final Map<String, int> _wins = {};

  DocumentReference<Map<String, dynamic>>? get _winsDoc {
    if (Firebase.apps.isEmpty) return null;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('settings')
        .doc('sudoku');
  }

  @override
  void initState() {
    super.initState();
    _winsDoc
        ?.get()
        .then((doc) {
          final data = doc.data() ?? const {};
          if (!mounted) return;
          setState(() {
            for (final difficulty in SudokuDifficulty.values) {
              _wins[difficulty.name] =
                  (data[difficulty.name] as num?)?.toInt() ?? 0;
            }
          });
        })
        .catchError((_) {});
  }

  /// Muda a cada vitória, para soltar o confete.
  int _celebrations = 0;

  void _countWin() {
    final game = _game;
    if (game.counted || game.revealed || !game.completed) return;
    game.counted = true;
    _celebrations++;
    HapticFeedback.heavyImpact();
    _wins[_difficulty.name] = (_wins[_difficulty.name] ?? 0) + 1;
    _winsDoc
        ?.set({
          _difficulty.name: FieldValue.increment(1),
        }, SetOptions(merge: true))
        .catchError((_) {});
  }

  _SudokuGame get _game => _games.putIfAbsent(
    _difficulty,
    () => _SudokuGame(SudokuGenerator.generate(_difficulty, random: Random())),
  );

  bool get _locked => _game.completed;

  void _selectDifficulty(SudokuDifficulty difficulty) => setState(() {
    _difficulty = difficulty;
    _lastDifficulty = difficulty;
    _selectedCell = null;
  });

  void _newGame() => setState(() {
    _games[_difficulty] = _SudokuGame(
      SudokuGenerator.generate(_difficulty, random: Random()),
    );
    _selectedCell = null;
  });

  void _enterValue(int value) {
    final selected = _selectedCell;
    if (selected == null || _locked) return;
    final row = selected ~/ 9;
    final column = selected % 9;
    if (_game.isFixed(row, column)) return;
    setState(() {
      _game.board[row][column] = value;
      _countWin();
      if (value != 0 && value != _game.puzzle.solution[row][column]) {
        _game.mistakes++;
        _flashCell = selected;
        HapticFeedback.mediumImpact();
      }
    });
    if (_flashCell != null) {
      Future.delayed(const Duration(milliseconds: 450), () {
        if (mounted) setState(() => _flashCell = null);
      });
    }
  }

  void _showSolution() => setState(() {
    for (var row = 0; row < 9; row++) {
      _game.board[row].setAll(0, _game.puzzle.solution[row]);
    }
    _game.revealed = true;
    _selectedCell = null;
  });

  Color _cellColor(int index) {
    final row = index ~/ 9;
    final column = index % 9;
    final value = _game.board[row][column];
    final selected = _selectedCell;
    if (index == _flashCell) return Colors.redAccent.withValues(alpha: .45);
    if (index == selected) return AppColors.orange.withValues(alpha: .45);
    if (_game.isWrong(row, column)) return Colors.red.withValues(alpha: .14);
    if (selected != null) {
      final selectedValue = _game.board[selected ~/ 9][selected % 9];
      if (value != 0 && value == selectedValue) {
        return AppColors.orange.withValues(alpha: .22);
      }
      final sameUnit =
          row == selected ~/ 9 ||
          column == selected % 9 ||
          (row ~/ 3 == selected ~/ 9 ~/ 3 && column ~/ 3 == selected % 9 ~/ 3);
      if (sameUnit) return _userColor.withValues(alpha: .07);
    }
    return _game.isFixed(row, column)
        ? AppColors.sand.withValues(alpha: .35)
        : AppColors.softCream;
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    final completed = game.completed;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sudoku'),
        backgroundColor: Colors.transparent,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              SegmentedButton<SudokuDifficulty>(
                segments: [
                  for (final difficulty in SudokuDifficulty.values)
                    ButtonSegment(
                      value: difficulty,
                      label: Text(
                        (_wins[difficulty.name] ?? 0) > 0
                            ? '${difficulty.label} 🏆${_wins[difficulty.name]}'
                            : difficulty.label,
                      ),
                    ),
                ],
                selected: {_difficulty},
                onSelectionChanged: (selection) =>
                    _selectDifficulty(selection.first),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${game.puzzle.puzzle.expand((row) => row).where((value) => value != 0).length} números iniciais · uma solução',
                      style: TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: game.mistakes == 0
                          ? AppColors.green.withValues(alpha: .15)
                          : Colors.redAccent.withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      game.mistakes == 1 ? '1 erro' : '${game.mistakes} erros',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: game.mistakes == 0
                            ? AppColors.green
                            : Colors.redAccent,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Celebration(
                trigger: _celebrations,
                child: AspectRatio(
                  aspectRatio: 1,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        GridView.builder(
                          // Outro jogo entra pronto, sem animar as 81 casas.
                          key: ObjectKey(game),
                          physics: const NeverScrollableScrollPhysics(),
                          padding: EdgeInsets.zero,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 9,
                              ),
                          itemCount: 81,
                          itemBuilder: (context, index) {
                            final row = index ~/ 9;
                            final column = index % 9;
                            final value = game.board[row][column];
                            final fixed = game.isFixed(row, column);
                            final wrong = game.isWrong(row, column);
                            return GestureDetector(
                              onTap: completed
                                  ? null
                                  : () => setState(() => _selectedCell = index),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                color: _cellColor(index),
                                alignment: Alignment.center,
                                child: AnimatedSwitcher(
                                  duration: Motion.fast,
                                  transitionBuilder: (child, animation) =>
                                      ScaleTransition(
                                        scale: animation,
                                        child: child,
                                      ),
                                  child: value == 0
                                      ? null
                                      : FittedBox(
                                          key: ValueKey(value),
                                          child: Text(
                                            '$value',
                                            style: TextStyle(
                                              fontSize: 22,
                                              fontWeight: fixed
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                              color: wrong
                                                  ? Colors.red.shade700
                                                  : fixed
                                                  ? AppColors.ink
                                                  : _userColor,
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                            );
                          },
                        ),
                        IgnorePointer(
                          child: CustomPaint(
                            painter: SudokuGridPainter(
                              devicePixelRatio: MediaQuery.devicePixelRatioOf(
                                context,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 14,
                children: [
                  _Legend(color: AppColors.ink, label: 'número dado'),
                  _Legend(color: _userColor, label: 'seu número'),
                  const _Legend(color: Colors.red, label: 'errado'),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 8,
                children: [
                  for (var value = 1; value <= 9; value++)
                    _NumberKey(
                      value: value,
                      remaining: 9 - game.correctCount(value),
                      enabled: !completed,
                      onTap: () => _enterValue(value),
                    ),
                  SizedBox(
                    width: 42,
                    height: 52,
                    child: IconButton.filledTonal(
                      tooltip: 'Apagar casa selecionada',
                      onPressed: _selectedCell == null || completed
                          ? null
                          : () => _enterValue(0),
                      icon: const Icon(Icons.backspace_outlined),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Collapsible(
                open: completed,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    game.revealed
                        ? 'Solução revelada (não conta no placar).'
                        : '${game.mistakes == 0 ? 'Parabéns! Concluído sem erros.' : 'Parabéns! Sudoku concluído.'}'
                              '  ${_difficulty.label}: 🏆${_wins[_difficulty.name] ?? 1}',
                    style: const TextStyle(
                      color: AppColors.green,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: completed ? null : _showSolution,
                      icon: const Icon(Icons.lightbulb_outline_rounded),
                      label: const Text('Ver solução'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _newGame,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Novo jogo'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tecla de número: mostra quantos faltam e trava quando todos estão certos.
class _NumberKey extends StatelessWidget {
  const _NumberKey({
    required this.value,
    required this.remaining,
    required this.enabled,
    required this.onTap,
  });

  final int value;
  final int remaining;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final done = remaining <= 0;
    return SizedBox(
      width: 42,
      height: 52,
      child: FilledButton(
        onPressed: enabled && !done ? onTap : null,
        style: FilledButton.styleFrom(
          padding: EdgeInsets.zero,
          backgroundColor: AppColors.inkSurface,
          disabledBackgroundColor: done
              ? AppColors.green.withValues(alpha: .18)
              : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: done
            ? const Icon(Icons.check_rounded, color: AppColors.green)
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$value',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '$remaining',
                    style: const TextStyle(fontSize: 10, height: 1),
                  ),
                ],
              ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        '"5"',
        style: TextStyle(color: color, fontWeight: FontWeight.w800),
      ),
      const SizedBox(width: 4),
      Text(label, style: TextStyle(color: AppColors.muted, fontSize: 12)),
    ],
  );
}

class SudokuGridPainter extends CustomPainter {
  const SudokuGridPainter({required this.devicePixelRatio});

  final double devicePixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final thinPaint = Paint()
      ..color = AppColors.sand
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    final thickPaint = Paint()
      ..color = AppColors.ink
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke;

    double aligned(double coordinate) =>
        (coordinate * devicePixelRatio).round() / devicePixelRatio;

    for (final thick in [false, true]) {
      for (var index = 1; index < 9; index++) {
        if ((index % 3 == 0) != thick) continue;
        final paint = thick ? thickPaint : thinPaint;
        final x = aligned(size.width * index / 9);
        final y = aligned(size.height * index / 9);
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
    }
    // Moldura externa por cima das casas (antes ficava escondida por elas).
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(1.5),
        const Radius.circular(5),
      ),
      thickPaint..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(SudokuGridPainter oldDelegate) =>
      devicePixelRatio != oldDelegate.devicePixelRatio;
}
