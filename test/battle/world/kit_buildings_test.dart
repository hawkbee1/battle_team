import 'dart:math' as math;

import 'package:battle_team/battle/world/building_mesh.dart';
import 'package:battle_team/battle/world/kit_buildings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';

const KitModel structure = (name: 'structure', sizeX: 8, sizeZ: 4.5);
const KitModel container = (name: 'container', sizeX: 4.4, sizeZ: 2.1);
const KitModel tank = (name: 'tank', sizeX: 1.6, sizeZ: 2.4);
const KitModel pipes = (name: 'pipes', sizeX: 1, sizeZ: 4.2);
const KitModel twin = (name: 'twin', sizeX: 8.5, sizeZ: 4.5);
const KitModel turned = (name: 'turned', sizeX: 4.5, sizeZ: 8);

OrientedBounds outline({
  required double length,
  required double width,
  (double, double) centre = (10, 20),
  (double, double) direction = (1, 0),
}) => (centre: centre, direction: direction, length: length, width: width);

/// Where [transform] puts [point] of the model, seen in [bounds]: along
/// its direction and across it from its centre, and its height.
(double along, double across, double up) inOutline(
  Matrix4 transform,
  OrientedBounds bounds,
  Vector3 point,
) {
  final world = transform.transform3(point.clone());
  final east = world.x - bounds.centre.$1;
  final south = world.z - bounds.centre.$2;
  final (dx, dz) = bounds.direction;
  return (east * dx + south * dz, south * dx - east * dz, world.y);
}

/// The corners of [model]'s footprint, on y = 0.
List<Vector3> footprint(KitModel model) => [
  for (final x in [-model.sizeX / 2, model.sizeX / 2])
    for (final z in [-model.sizeZ / 2, model.sizeZ / 2]) Vector3(x, 0, z),
];

/// The cells of a block of [columns] × [rows] cells from ([x], [y]).
List<(int, int)> block(int x, int y, int columns, int rows) => [
  for (var row = y; row < y + rows; row++)
    for (var column = x; column < x + columns; column++) (column, row),
];

/// A cell ([x], from [y] down) whose building seed is a multiple of three
/// or not, as [roofPiece] asks.
(int, int) cellWithSeed(int x, int y, {required bool roofPiece}) {
  for (var row = y; ; row++) {
    if ((buildingSeed(x, row) % 3 == 0) == roofPiece) return (x, row);
  }
}

void main() {
  group('kitModelFor', () {
    test('M7.36 a model fits when filling the outline changes it by a third '
        'at most on each side', () {
      expect(
        kitModelFor(outline(length: 8, width: 4.5), 0, const [structure]),
        structure,
      );
      expect(
        kitModelFor(outline(length: 8 * 4 / 3, width: 3), 0, const [structure]),
        structure,
      );
      expect(
        kitModelFor(outline(length: 8 * 2 / 3, width: 6), 0, const [structure]),
        structure,
      );
      expect(
        kitModelFor(outline(length: 11, width: 4.5), 0, const [structure]),
        isNull,
      );
      expect(
        kitModelFor(outline(length: 8, width: 2.9), 0, const [structure]),
        isNull,
      );
    });

    test('M7.36 the long side of the model goes along the long side of the '
        'outline, whichever axis each has it on', () {
      expect(
        kitModelFor(outline(length: 1.2, width: 4), 0, const [pipes]),
        pipes,
      );
      expect(
        kitModelFor(outline(length: 4.5, width: 8), 0, const [structure]),
        structure,
      );
    });

    test('M7.36 among the models that fit, the seed picks, the same seed '
        'the same', () {
      const models = [structure, container, twin];
      final bounds = outline(length: 8, width: 4.5);

      expect(kitModelFor(bounds, 0, models), structure);
      expect(kitModelFor(bounds, 1, models), twin);
      expect(kitModelFor(bounds, 7, models), twin);
      expect(kitModelFor(bounds, 7, models), kitModelFor(bounds, 7, models));
    });

    test('M7.36 no model fits a block', () {
      expect(
        kitModelFor(outline(length: 40, width: 30), 0, const [
          structure,
          container,
        ]),
        isNull,
      );
    });
  });

  group('kitFill', () {
    final bounds = outline(
      direction: (math.cos(0.5), math.sin(0.5)),
      length: 10,
      width: 5,
    );

    test('M7.36 a model long on X fills the outline, standing on the '
        'height given', () {
      final transform = kitFill(structure, bounds, 3);

      for (final corner in footprint(structure)) {
        final (along, across, up) = inOutline(transform, bounds, corner);
        expect(along.abs(), closeTo(5, 1e-6));
        expect(across.abs(), closeTo(2.5, 1e-6));
        expect(up, closeTo(3, 1e-6));
      }
      // Scaled by 10 / 8 and 5 / 4.5 across: by their mean in height.
      final (_, _, top) = inOutline(transform, bounds, Vector3(0, 1, 0));
      expect(top, closeTo(3 + math.sqrt(10 / 8 * 5 / 4.5), 1e-6));
    });

    test('M7.36 a model long on Z fills the outline along its long side', () {
      final transform = kitFill(turned, bounds, 0);

      final (along, across, _) = inOutline(transform, bounds, Vector3(0, 0, 4));
      expect(along.abs(), closeTo(5, 1e-6));
      expect(across, closeTo(0, 1e-6));
      for (final corner in footprint(turned)) {
        final (along, across, _) = inOutline(transform, bounds, corner);
        expect(along.abs(), closeTo(5, 1e-6));
        expect(across.abs(), closeTo(2.5, 1e-6));
      }
    });

    test(
      'M7.36 an outline wider than long takes the model along its width',
      () {
        final wide = outline(length: 5, width: 10);
        final transform = kitFill(structure, wide, 0);

        for (final corner in footprint(structure)) {
          final (along, across, _) = inOutline(transform, wide, corner);
          expect(along.abs(), closeTo(2.5, 1e-6));
          expect(across.abs(), closeTo(5, 1e-6));
        }
      },
    );
  });

  group('kitOnRoof', () {
    final roof = outline(length: 20, width: 10);

    test('M7.36 a roof piece stands at its size on the roof, centred where '
        'it is told, its long side along the building', () {
      final transform = kitOnRoof(pipes, roof, (12, 21), 9);

      final (along, across, up) = inOutline(
        transform,
        roof,
        Vector3(0, 0, 2.1),
      );
      expect(along, closeTo(2 + 2.1, 1e-6));
      expect(across, closeTo(1, 1e-6));
      expect(up, closeTo(9, 1e-6));
      final (_, _, top) = inOutline(transform, roof, Vector3(0, 1, 0));
      expect(top, closeTo(10, 1e-6));
    });

    test('M7.36 a roof piece too big for the roof is made smaller', () {
      final small = outline(length: 2, width: 2);
      final transform = kitOnRoof(pipes, small, (10, 20), 0);

      for (final corner in footprint(pipes)) {
        final (along, across, _) = inOutline(transform, small, corner);
        expect(along.abs(), lessThanOrEqualTo(1 + 1e-6));
        expect(across.abs(), lessThanOrEqualTo(1 + 1e-6));
      }
      final (along, _, _) = inOutline(transform, small, Vector3(0, 0, 2.1));
      expect(along.abs(), closeTo(1, 1e-6));
    });
  });

  group('middleCell', () {
    test('M7.36 is the cell nearest the middle, the first on a tie', () {
      expect(middleCell([(0, 0), (1, 0), (2, 0)]), (1, 0));
      expect(middleCell([(0, 0), (1, 0)]), (0, 0));
      expect(middleCell([(5, 5)]), (5, 5));
    });
  });

  group(KitTown, () {
    const width = 40;

    KitTown town(
      List<List<(int, int)>> buildings, {
      List<KitModel> models = const [structure, container],
      List<KitModel> roofPieces = const [tank, pipes],
    }) => KitTown(
      buildings: buildings,
      width: width,
      cellSizeM: 2,
      // The ground rises 1 m every 10 m to the south.
      heightAt: (east, south) => south / 10,
      models: models,
      roofPieces: roofPieces,
      chunkCells: 8,
    );

    test('M7.36 a building a kit model fits is drawn with it, by the chunk '
        'of its middle cell, on the lowest ground of its cells; it has no '
        'block', () {
      final shed = block(8, 2, 4, 2);
      final kit = town([shed]);

      expect(kit.tops, isEmpty);
      expect(kit.kitIn((x: 0, y: 0)), isEmpty);
      final [placed] = kit.kitIn((x: 1, y: 0));
      expect(placed.model, structure);
      final bounds = orientedBounds(shed, 2);
      expect(
        placed.transform.getTranslation(),
        Vector3(bounds.centre.$1, 0.5, bounds.centre.$2),
      );
    });

    test('M7.36 the same building gets the same model on every load', () {
      final shed = block(8, 2, 4, 2);

      final first = town([shed], models: const [structure, twin]);
      final again = town([shed], models: const [structure, twin]);

      expect(
        again.kitIn((x: 1, y: 0)).single.model,
        first.kitIn((x: 1, y: 0)).single.model,
      );
    });

    test("M7.36 a building no model fits is a block in the kit's colours", () {
      final square = block(0, 0, 10, 10);
      final kit = town([square], roofPieces: const []);

      expect(kit.tops.length, 100);
      final seed = buildingSeed(0, 0);
      expect(kit.tops[0]!.look, kitLooks[seed % kitLooks.length]);
      expect(kitLooks.map((look) => look.roof).toSet(), {kitGrey});
      expect(kitLooks.map((look) => look.walls).toSet(), hasLength(5));
      expect(kit.kitIn((x: 0, y: 0)), isEmpty);
    });

    test('M7.36 one roof in three carries a kit piece, on its middle cell, '
        'at the height of its roof', () {
      final (x, y) = cellWithSeed(20, 0, roofPiece: true);
      final (bx, by) = cellWithSeed(30, 0, roofPiece: false);
      final kit = town([
        [(x, y)],
        [(bx, by)],
      ]);

      final seed = buildingSeed(x, y);
      final [piece] = kit.kitIn((x: x ~/ 8, y: y ~/ 8));
      expect(piece.model, [tank, pipes][seed ~/ 3 % 2]);
      expect(
        piece.transform.getTranslation(),
        Vector3((x + 0.5) * 2, kit.tops[y * width + x]!.roof, (y + 0.5) * 2),
      );
      expect(kit.kitIn((x: bx ~/ 8, y: by ~/ 8)), isEmpty);
      expect(kit.tops[by * width + bx], isNotNull);
    });

    test('M7.36 without roof pieces no roof carries one', () {
      final (x, y) = cellWithSeed(20, 0, roofPiece: true);

      expect(
        town([
          [(x, y)],
        ], roofPieces: const []).kitIn((x: x ~/ 8, y: y ~/ 8)),
        isEmpty,
      );
    });

    test('M7.36 a building without cells is not drawn', () {
      final kit = town([[]]);

      expect(kit.tops, isEmpty);
      expect(kit.kitIn((x: 0, y: 0)), isEmpty);
    });

    test('MAP-09 a destroyed block is drawn no more, and the chunks of its '
        'cells and of the cells around them are made again', () {
      final square = block(6, 0, 3, 3);
      final neighbour = block(9, 0, 3, 3);
      final kit = town(
        [square, neighbour],
        models: const [],
        roofPieces: const [],
      );

      final changed = kit.destroy([(7, 1)]);

      expect(changed, {(x: 0, y: 0), (x: 1, y: 0)});
      for (final (x, y) in square) {
        expect(kit.tops[y * width + x], isNull);
      }
      for (final (x, y) in neighbour) {
        expect(kit.tops[y * width + x], isNotNull);
      }
    });

    test('MAP-09 a destroyed building loses its kit model and its roof '
        'piece', () {
      final shed = block(8, 2, 4, 2);
      final (x, y) = cellWithSeed(20, 0, roofPiece: true);
      final kit = town([
        shed,
        [(x, y)],
      ]);

      expect(kit.destroy([(9, 3)]), contains((x: 1, y: 0)));
      expect(kit.destroy([(x, y)]), contains((x: x ~/ 8, y: y ~/ 8)));

      expect(kit.kitIn((x: 1, y: 0)), isEmpty);
      expect(kit.kitIn((x: x ~/ 8, y: y ~/ 8)), isEmpty);
    });

    test('MAP-09 a cell with no building, or a building already destroyed, '
        'changes nothing', () {
      final kit = town([block(0, 0, 2, 2)], roofPieces: const []);

      expect(kit.destroy([(30, 30)]), isEmpty);
      expect(kit.destroy([(0, 0)]), {(x: 0, y: 0)});
      expect(kit.destroy([(1, 1)]), isEmpty);
    });
  });
}
