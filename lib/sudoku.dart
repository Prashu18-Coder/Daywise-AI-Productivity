import 'dart:math';

/// A 9x9 puzzle as 81 numbers, row by row; 0 is an empty cell.
class Sudoku {
  final List<int> puzzle, solution;
  Sudoku._(this.puzzle, this.solution);

  /// Removes up to [blanks] numbers while keeping exactly one solution.
  factory Sudoku.generate(int blanks, [Random? random]) {
    final rnd = random ?? Random();
    final solution = List<int>.filled(81, 0);
    _fill(solution, rnd);
    final puzzle = List<int>.of(solution);
    var removed = 0;
    for (final i in List.generate(81, (i) => i)..shuffle(rnd)) {
      if (removed == blanks) break;
      final keep = puzzle[i];
      puzzle[i] = 0;
      if (countSolutions(List.of(puzzle)) == 1) {
        removed++;
      } else {
        puzzle[i] = keep;
      }
    }
    return Sudoku._(puzzle, solution);
  }

  static bool allowed(List<int> g, int i, int v) {
    final r = i ~/ 9, c = i % 9;
    for (var k = 0; k < 9; k++) {
      final row = r * 9 + k, col = k * 9 + c;
      final box = (r ~/ 3 * 3 + k ~/ 3) * 9 + c ~/ 3 * 3 + k % 3;
      if ((row != i && g[row] == v) || (col != i && g[col] == v) || (box != i && g[box] == v)) return false;
    }
    return true;
  }

  /// The empty cell with the fewest candidates, or -1 when the grid is full.
  static (int, List<int>) _next(List<int> g) {
    var best = -1;
    var options = const <int>[];
    for (var i = 0; i < 81; i++) {
      if (g[i] != 0) continue;
      final o = [for (var v = 1; v <= 9; v++) if (allowed(g, i, v)) v];
      if (best == -1 || o.length < options.length) {
        best = i;
        options = o;
        if (o.length < 2) break;
      }
    }
    return (best, options);
  }

  static bool _fill(List<int> g, Random rnd) {
    final (i, options) = _next(g);
    if (i == -1) return true;
    for (final v in List.of(options)..shuffle(rnd)) {
      g[i] = v;
      if (_fill(g, rnd)) return true;
    }
    g[i] = 0;
    return false;
  }

  /// Counts solutions, stopping at [limit].
  static int countSolutions(List<int> g, [int limit = 2]) {
    final (i, options) = _next(g);
    if (i == -1) return 1;
    var n = 0;
    for (final v in options) {
      g[i] = v;
      n += countSolutions(g, limit - n);
      if (n >= limit) break;
    }
    g[i] = 0;
    return n;
  }
}
