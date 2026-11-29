import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../games/sudoku_generator.dart';
import '../theme/app_colors.dart';

/// Estado de uma partida. Fica guardado por dificuldade enquanto o app estiver
/// aberto, então alternar entre os níveis não reinicia o jogo.
class _SudokuGame {
  _SudokuGame(this.puzzle)
    : board = puzzle.puzzle.map((row) => [...row]).toList();

  final SudokuPuzzle puzzle;
  final List<List<int>> board;
  int mistakes = 0;
  bool revealed = false;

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
      if (sameUnit) return AppColors.purple.withValues(alpha: .1);
    }
    return _game.isFixed(row, column)
        ? AppColors.sand.withValues(alpha: .35)
        : Colors.white;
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
                      label: Text(difficulty.label),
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
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 13,
                      ),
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
              AspectRatio(
                aspectRatio: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.ink, width: 2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        GridView.builder(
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
                                child: value == 0
                                    ? null
                                    : FittedBox(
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
                                                : AppColors.purple,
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
              const Wrap(
                alignment: WrapAlignment.center,
                spacing: 14,
                children: [
                  _Legend(color: AppColors.ink, label: 'dado'),
                  _Legend(color: AppColors.purple, label: 'seu'),
                  _Legend(color: Colors.red, label: 'errado'),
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
                      enabled: _selectedCell != null && !completed,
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
              if (completed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    game.revealed
                        ? 'Solução revelada.'
                        : game.mistakes == 0
                        ? 'Parabéns! Concluído sem erros.'
                        : 'Parabéns! Sudoku concluído.',
                    style: const TextStyle(
                      color: AppColors.green,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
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
          backgroundColor: AppColors.purple,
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
        '5',
        style: TextStyle(color: color, fontWeight: FontWeight.w800),
      ),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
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
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    double pixelAligned(double coordinate) =>
        (coordinate * devicePixelRatio).round() / devicePixelRatio;

    for (var index = 1; index < 9; index++) {
      final paint = index % 3 == 0 ? thickPaint : thinPaint;
      final x = pixelAligned(size.width * index / 9);
      final y = pixelAligned(size.height * index / 9);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(SudokuGridPainter oldDelegate) =>
      devicePixelRatio != oldDelegate.devicePixelRatio;
}
