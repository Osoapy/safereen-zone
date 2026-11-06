import 'dart:math';

import 'package:flutter/material.dart';

import '../games/sudoku_generator.dart';
import '../theme/app_colors.dart';

class SudokuPage extends StatefulWidget {
  const SudokuPage({super.key});

  @override
  State<SudokuPage> createState() => _SudokuPageState();
}

class _SudokuPageState extends State<SudokuPage> {
  SudokuDifficulty _difficulty = SudokuDifficulty.easy;
  late SudokuPuzzle _game;
  late List<List<int>> _board;
  int? _selectedCell;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _newGame();
  }

  void _newGame({SudokuDifficulty? difficulty}) {
    final nextDifficulty = difficulty ?? _difficulty;
    final game = SudokuGenerator.generate(nextDifficulty, random: Random());
    setState(() {
      _difficulty = nextDifficulty;
      _game = game;
      _board = game.puzzle.map((row) => [...row]).toList();
      _selectedCell = null;
      _completed = false;
    });
  }

  bool _isFixed(int row, int column) => _game.puzzle[row][column] != 0;

  bool _hasConflict(int row, int column) {
    final value = _board[row][column];
    if (value == 0) return false;
    for (var index = 0; index < 9; index++) {
      if (index != column && _board[row][index] == value) return true;
      if (index != row && _board[index][column] == value) return true;
    }
    final boxRow = row ~/ 3 * 3;
    final boxColumn = column ~/ 3 * 3;
    for (var boxR = boxRow; boxR < boxRow + 3; boxR++) {
      for (var boxC = boxColumn; boxC < boxColumn + 3; boxC++) {
        if ((boxR != row || boxC != column) && _board[boxR][boxC] == value) {
          return true;
        }
      }
    }
    return false;
  }

  void _enterValue(int value) {
    final selected = _selectedCell;
    if (selected == null || _completed) return;
    final row = selected ~/ 9;
    final column = selected % 9;
    if (_isFixed(row, column)) return;

    setState(() {
      _board[row][column] = value;
      _completed = List.generate(
        9,
        (row) => List.generate(
          9,
          (column) => _board[row][column] == _game.solution[row][column],
        ),
      ).every((row) => row.every((cell) => cell));
    });
  }

  void _showSolution() {
    setState(() {
      _board = _game.solution.map((row) => [...row]).toList();
      _completed = true;
      _selectedCell = null;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
            const Text(
              'Escolha o nível e complete o tabuleiro.',
              style: TextStyle(color: AppColors.muted, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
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
                  _newGame(difficulty: selection.first),
            ),
            const SizedBox(height: 8),
            Text(
              '${_game.puzzle.expand((row) => row).where((value) => value != 0).length} números iniciais · uma solução',
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            AspectRatio(
              aspectRatio: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.softCream,
                  border: Border.all(color: AppColors.ink, width: 2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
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
                            final value = _board[row][column];
                            final selected = index == _selectedCell;
                            final sameValue =
                                value != 0 &&
                                _selectedCell != null &&
                                _board[_selectedCell! ~/ 9][_selectedCell! %
                                        9] ==
                                    value;
                            final inSelectedUnit =
                                _selectedCell != null &&
                                (row == _selectedCell! ~/ 9 ||
                                    column == _selectedCell! % 9 ||
                                    (row ~/ 3 == _selectedCell! ~/ 9 ~/ 3 &&
                                        column ~/ 3 ==
                                            _selectedCell! % 9 ~/ 3));
                            final background = selected
                                ? AppColors.yellow.withValues(alpha: .55)
                                : sameValue
                                ? AppColors.green.withValues(alpha: .3)
                                : inSelectedUnit
                                ? AppColors.purple.withValues(alpha: .08)
                                : _isFixed(row, column)
                                ? AppColors.sand.withValues(alpha: .28)
                                : AppColors.softCream;
                            return GestureDetector(
                              onTap: _completed
                                  ? null
                                  : () => setState(() => _selectedCell = index),
                              child: Container(
                                color: background,
                                alignment: Alignment.center,
                                child: value == 0
                                    ? null
                                    : FittedBox(
                                        child: Text(
                                          '$value',
                                          style: TextStyle(
                                            fontSize: 22,
                                            fontWeight: _isFixed(row, column)
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: _hasConflict(row, column)
                                                ? Colors.redAccent
                                                : _isFixed(row, column)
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
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 8,
              children: [
                for (var value = 1; value <= 9; value++)
                  SizedBox(
                    width: 42,
                    height: 44,
                    child: FilledButton(
                      onPressed: _selectedCell == null || _completed
                          ? null
                          : () => _enterValue(value),
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.zero,
                        backgroundColor: AppColors.purple,
                      ),
                      child: Text('$value'),
                    ),
                  ),
                IconButton.filledTonal(
                  tooltip: 'Apagar casa selecionada',
                  onPressed: _selectedCell == null || _completed
                      ? null
                      : () => _enterValue(0),
                  icon: const Icon(Icons.backspace_outlined),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_completed)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Parabéns! Sudoku concluído.',
                  style: TextStyle(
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
                    onPressed: _showSolution,
                    icon: const Icon(Icons.lightbulb_outline_rounded),
                    label: const Text('Ver solução'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _newGame(),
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
