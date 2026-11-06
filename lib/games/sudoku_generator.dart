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
      final cells = List<int>.generate(_side * _side, (index) => index)
        ..shuffle(rng);
      var clueCount = _side * _side;

      for (final cell in cells) {
        if (clueCount <= difficulty.clueCount) break;
        final row = cell ~/ _side;
        final column = cell % _side;
        final value = puzzle[row][column];
        puzzle[row][column] = 0;
        if (_countSolutions(puzzle) == 1) {
          clueCount--;
        } else {
          puzzle[row][column] = value;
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
    return _countSolutions(grid, limit: limit);
  }

  static int _countSolutions(List<List<int>> grid, {int limit = 2}) {
    var bestRow = -1;
    var bestColumn = -1;
    Set<int>? bestCandidates;

    for (var row = 0; row < _side; row++) {
      for (var column = 0; column < _side; column++) {
        if (grid[row][column] != 0) continue;
        final candidates = <int>{
          for (var value = 1; value <= _side; value++)
            if (_isAvailable(grid, row, column, value)) value,
        };
        if (candidates.isEmpty) return 0;
        if (bestCandidates == null ||
            candidates.length < bestCandidates.length) {
          bestRow = row;
          bestColumn = column;
          bestCandidates = candidates;
          if (candidates.length == 1) break;
        }
      }
      if (bestCandidates?.length == 1) break;
    }

    if (bestCandidates == null) return 1;
    var solutions = 0;
    for (final value in bestCandidates) {
      grid[bestRow][bestColumn] = value;
      solutions += _countSolutions(grid, limit: limit - solutions);
      grid[bestRow][bestColumn] = 0;
      if (solutions >= limit) return solutions;
    }
    return solutions;
  }

  static bool _isAvailable(
    List<List<int>> grid,
    int row,
    int column,
    int value,
  ) {
    for (var index = 0; index < _side; index++) {
      if (grid[row][index] == value || grid[index][column] == value) {
        return false;
      }
    }
    final boxRow = row ~/ _boxSide * _boxSide;
    final boxColumn = column ~/ _boxSide * _boxSide;
    for (var boxR = boxRow; boxR < boxRow + _boxSide; boxR++) {
      for (var boxC = boxColumn; boxC < boxColumn + _boxSide; boxC++) {
        if (grid[boxR][boxC] == value) return false;
      }
    }
    return true;
  }
}
