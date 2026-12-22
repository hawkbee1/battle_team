import 'package:battle_team/battle/world/diagonal_ground.dart';
import 'package:flutter_test/flutter_test.dart';

const _names = {'.': 'grass', '#': 'road', '~': 'river', 'L': 'lake'};

/// The cells drawn in [rows], a character a cell ([_names]).
List<List<String>> _cells(List<String> rows) => [
  for (final row in rows) [for (final c in row.split('')) _names[c]!],
];

/// The points of [cells] at [perCell] × [perCell] sample centres a cell.
Iterable<(double, double)> _samples(
  List<List<String>> cells, {
  int perCell = 16,
}) sync* {
  for (var j = 0; j < cells.length * perCell; j++) {
    for (var i = 0; i < cells.first.length * perCell; i++) {
      yield ((i + 0.5) / perCell, (j + 0.5) / perCell);
    }
  }
}

/// How many separate patches of [terrain] [cells] draw: sample points
/// 1/16 of a cell apart, joined to their four neighbours.
int _patches(List<List<String>> cells, String terrain) {
  const perCell = 16;
  final width = cells.first.length * perCell;
  final depth = cells.length * perCell;
  final drawn = [
    for (final (x, y) in _samples(cells)) groundTerrainAt(cells, x, y),
  ];
  final seen = List.filled(drawn.length, false);
  var patches = 0;
  for (var start = 0; start < drawn.length; start++) {
    if (seen[start] || drawn[start] != terrain) continue;
    patches++;
    final todo = [start];
    seen[start] = true;
    while (todo.isNotEmpty) {
      final at = todo.removeLast();
      final (x, y) = (at % width, at ~/ width);
      for (final (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]) {
        if (nx < 0 || ny < 0 || nx >= width || ny >= depth) continue;
        final next = ny * width + nx;
        if (seen[next] || drawn[next] != terrain) continue;
        seen[next] = true;
        todo.add(next);
      }
    }
  }
  return patches;
}

void main() {
  test('terrainDrawOrder draws water, then roads, then town streets', () {
    expect(terrainDrawOrder('river'), terrainDrawOrder('lake'));
    expect(terrainDrawOrder('lake'), greaterThan(terrainDrawOrder('road')));
    expect(
      terrainDrawOrder('road'),
      greaterThan(terrainDrawOrder('town_street')),
    );
    expect(
      terrainDrawOrder('town_street'),
      greaterThan(terrainDrawOrder('grass')),
    );
    expect(terrainDrawOrder('forest_floor'), terrainDrawOrder('grass'));
  });

  group('groundTerrainAt', () {
    test("keeps a cell's terrain away from its corners", () {
      final cells = _cells(['.#', '#.']);

      expect(groundTerrainAt(cells, 0.5, 0.5), 'grass');
      expect(groundTerrainAt(cells, 1.5, 0.5), 'road');
      // Just outside the corner's triangle.
      expect(groundTerrainAt(cells, 0.76, 0.76), 'grass');
    });

    test('a 45° road three cells wide has straight edges', () {
      // Road where |x - y| <= 1.
      final cells = _cells([
        '##......',
        '###.....',
        '.###....',
        '..###...',
        '...###..',
        '....###.',
        '.....###',
        '......##',
      ]);

      // The edges are the lines through the middles of the steps' sides.
      for (final (x, y) in _samples(cells)) {
        if (x < 1 || y < 1 || x > 7 || y > 7) continue;
        final off = (x - y).abs();
        if ((off - 1.5).abs() < 0.01) continue;
        expect(
          groundTerrainAt(cells, x, y),
          off < 1.5 ? 'road' : 'grass',
          reason: '($x, $y)',
        );
      }
    });

    test('a one-cell diagonal road is one band of straight edges', () {
      final cells = _cells([
        '#.....',
        '.#....',
        '..#...',
        '...#..',
        '....#.',
        '.....#',
      ]);

      expect(_patches(cells, 'road'), 1);
      for (final (x, y) in _samples(cells)) {
        if (x < 1 || y < 1 || x > 5 || y > 5) continue;
        final off = (x - y).abs();
        if ((off - 0.5).abs() < 0.01) continue;
        expect(
          groundTerrainAt(cells, x, y),
          off < 0.5 ? 'road' : 'grass',
          reason: '($x, $y)',
        );
      }
    });

    test('a 2:1 road is one band with the corners of its steps cut', () {
      final cells = _cells([
        '........',
        '###.....',
        '..##....',
        '....##..',
        '......##',
        '........',
      ]);

      expect(_patches(cells, 'road'), 1);
      // The outer corner of a step goes to the grass, its notch to the road.
      expect(groundTerrainAt(cells, 3.95, 2.05), 'grass');
      expect(groundTerrainAt(cells, 3.95, 2.95), 'road');
      expect(groundTerrainAt(cells, 4.05, 2.95), 'road');
    });

    test('a river with a bridge stays one band across the road', () {
      // The bridge's cell (3, 3) is river; the road reaches it from both
      // banks.
      final cells = _cells([
        '~......',
        '.~.....',
        '..~....',
        '###~###',
        '....~..',
        '.....~.',
        '......~',
      ]);

      expect(_patches(cells, 'river'), 1);
      // Where the river turns past the road, it is drawn over it.
      expect(groundTerrainAt(cells, 2.95, 3.05), 'river');
      expect(groundTerrainAt(cells, 4.05, 3.95), 'river');
      expect(_patches(cells, 'road'), 2);
    });

    test('a lake shore is straight on the diagonal, square at its corner', () {
      final cells = _cells([
        '..........',
        '.LLLLLL...',
        '.LLLLLLL..',
        '.LLLLLLLL.',
        '.LLLLLLLL.',
        '..........',
      ]);

      // The diagonal shore, from (7, 1) to (9, 3).
      for (final (x, y) in _samples(cells)) {
        if (x < 7 || x > 9 || y < 1 || y > 3) continue;
        final off = x - y - 5.5;
        if (off.abs() < 0.01) continue;
        expect(
          groundTerrainAt(cells, x, y),
          off < 0 ? 'lake' : 'grass',
          reason: '($x, $y)',
        );
      }
      // The lake's south-west and north-west corners stay square.
      expect(groundTerrainAt(cells, 1.02, 4.98), 'lake');
      expect(groundTerrainAt(cells, 1.02, 1.02), 'lake');
      expect(groundTerrainAt(cells, 0.98, 0.98), 'grass');
    });

    test('a crossroads keeps its square corners', () {
      final cells = _cells(['..#..', '..#..', '#####', '..#..', '..#..']);

      for (final (x, y) in [(1.98, 1.98), (3.02, 1.98), (1.98, 3.02)]) {
        expect(groundTerrainAt(cells, x, y), 'grass', reason: '($x, $y)');
      }
      for (final (x, y) in [(2.02, 2.02), (2.98, 2.98), (2.02, 1.98)]) {
        expect(groundTerrainAt(cells, x, y), 'road', reason: '($x, $y)');
      }
      // A road that turns at a right angle keeps both its corners.
      final turn = _cells(['..#..', '..#..', '..###', '.....']);
      expect(groundTerrainAt(turn, 3.02, 1.98), 'grass');
      expect(groundTerrainAt(turn, 2.02, 2.98), 'road');
    });
  });
}
