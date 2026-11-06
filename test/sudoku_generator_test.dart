import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:safereen_zone/games/sudoku_generator.dart';

void main() {
  for (final difficulty in SudokuDifficulty.values) {
    test('generates a unique ${difficulty.label} puzzle', () {
      final game = SudokuGenerator.generate(difficulty, random: Random(12));
      final clues = game.puzzle
          .expand((row) => row)
          .where((value) => value != 0)
          .length;
      final puzzleToSolve = game.puzzle.map((row) => [...row]).toList();

      expect(game.puzzle, hasLength(9));
      expect(game.puzzle.every((row) => row.length == 9), isTrue);
      expect(clues, difficulty.clueCount);
      expect(SudokuGenerator.countSolutions(puzzleToSolve), 1);
      for (var row = 0; row < 9; row++) {
        for (var column = 0; column < 9; column++) {
          if (game.puzzle[row][column] != 0) {
            expect(game.puzzle[row][column], game.solution[row][column]);
          }
        }
      }
    });
  }
}
