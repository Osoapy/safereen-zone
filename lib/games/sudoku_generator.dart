import 'dart:math';

enum SudokuDifficulty {
  easy('Fácil', 40),
  intermediate('Intermediário', 34),
  hard('Difícil', 28);

  const SudokuDifficulty(this.label, this.clueCount);

  final String label;
  final int clueCount;
}

class SudokuPuzzle {
  const SudokuPuzzle({required this.puzzle, required this.solution});

  final List<List<int>> puzzle;
  final List<List<int>> solution;
}

abstract final class SudokuGenerator {
  static const _side = 9;
  static const _boxSide = 3;

  static SudokuPuzzle generate(SudokuDifficulty difficulty, {Random? random}) {
    final rng = random ?? Random();
    SudokuPuzzle? best;

    for (var attempt = 0; attempt < 8; attempt++) {
      final solution = _makeSolution(rng);
      final puzzle = solution.map((row) => [...row]).toList();
      final solver = _Solver(puzzle);
      final cells = List<int>.generate(_side * _side, (index) => index)
        ..shuffle(rng);
      var clueCount = _side * _side;

      for (final cell in cells) {
        if (clueCount <= difficulty.clueCount) break;
        final row = cell ~/ _side;
        final column = cell % _side;
        final value = puzzle[row][column];
        solver.clear(cell);
        if (solver.count(2) == 1) {
          puzzle[row][column] = 0;
          clueCount--;
        } else {
          solver.place(cell, 1 << value);
        }
      }

      final candidate = SudokuPuzzle(puzzle: puzzle, solution: solution);
      if (best == null || _countClues(puzzle) < _countClues(best.puzzle)) {
        best = candidate;
      }
      if (clueCount <= difficulty.clueCount) return candidate;
    }

    return best!;
  }

  static List<List<int>> _makeSolution(Random random) {
    List<int> shuffledGroups() {
      final groups = List<int>.generate(_boxSide, (index) => index)
        ..shuffle(random);
      return [
        for (final group in groups)
          ...(List<int>.generate(
            _boxSide,
            (index) => index,
          )..shuffle(random)).map((index) => group * _boxSide + index),
      ];
    }

    final rows = shuffledGroups();
    final columns = shuffledGroups();
    final numbers = List<int>.generate(_side, (index) => index + 1)
      ..shuffle(random);

    return [
      for (final row in rows)
        [
          for (final column in columns)
            numbers[(_boxSide * (row % _boxSide) + row ~/ _boxSide + column) %
                _side],
        ],
    ];
  }

  static int _countClues(List<List<int>> grid) => grid.fold(
    0,
    (count, row) => count + row.where((cell) => cell != 0).length,
  );

  static int countSolutions(List<List<int>> grid, {int limit = 2}) {
    if (grid.length != _side || grid.any((row) => row.length != _side)) {
      throw ArgumentError('O tabuleiro precisa ter 9 linhas e 9 colunas.');
    }
    if (limit < 1) throw ArgumentError.value(limit, 'limit');
    return _Solver(grid).count(limit);
  }
}

/// Conta soluções guardando os números usados em cada linha, coluna e bloco
/// como bits: a geração roda na thread da interface e não pode engasgar.
class _Solver {
  _Solver(List<List<int>> grid) {
    for (var cell = 0; cell < 81; cell++) {
      final value = grid[cell ~/ 9][cell % 9];
      if (value != 0) place(cell, 1 << value);
    }
  }

  static const _allValues = 0x3FE; // bits 1 a 9

  /// Bit do número em cada casa (0 = vazia).
  final _cells = List<int>.filled(81, 0);
  final _rows = List<int>.filled(9, 0);
  final _columns = List<int>.filled(9, 0);
  final _boxes = List<int>.filled(9, 0);

  static int _boxOf(int cell) => cell ~/ 27 * 3 + cell % 9 ~/ 3;

  void place(int cell, int bit) {
    _cells[cell] = bit;
    _rows[cell ~/ 9] |= bit;
    _columns[cell % 9] |= bit;
    _boxes[_boxOf(cell)] |= bit;
  }

  void clear(int cell) {
    final keep = ~_cells[cell];
    _cells[cell] = 0;
    _rows[cell ~/ 9] &= keep;
    _columns[cell % 9] &= keep;
    _boxes[_boxOf(cell)] &= keep;
  }

  /// Quantas soluções existem, parando ao chegar em [limit].
  int count(int limit) {
    var bestCell = -1;
    var bestCandidates = 0;
    var bestSize = 10;
    for (var cell = 0; cell < 81; cell++) {
      if (_cells[cell] != 0) continue;
      final candidates =
          _allValues &
          ~(_rows[cell ~/ 9] | _columns[cell % 9] | _boxes[_boxOf(cell)]);
      if (candidates == 0) return 0;
      var size = 0;
      for (var rest = candidates; rest != 0; rest &= rest - 1) {
        size++;
      }
      if (size < bestSize) {
        bestCell = cell;
        bestCandidates = candidates;
        bestSize = size;
        if (size == 1) break;
      }
    }
    if (bestCell < 0) return 1;

    var solutions = 0;
    for (var rest = bestCandidates; rest != 0; rest &= rest - 1) {
      place(bestCell, rest & -rest);
      solutions += count(limit - solutions);
      clear(bestCell);
      if (solutions >= limit) return solutions;
    }
    return solutions;
  }
}
