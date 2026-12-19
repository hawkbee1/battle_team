import 'dart:math' as math;
import 'dart:typed_data';

import 'package:battle_map/battle_map.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/data/map_assets.dart';
import 'package:battle_team/battle/world/battle_space.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MapData map;
  late TerrainSurface surface;

  setUpAll(() async {
    map = await loadMapAsset(rootBundle, 'saint_lo_1km');
    surface = TerrainSurface(map);
  });

  group('worldOf', () {
    test('puts east on +X, up on +Y and south on +Z', () {
      expect(worldOf(const Position(1000, 2000, 300)), Vector3(10, 3, 20));
      expect(positionOf(Vector3(10, 3, 20)), const Position(1000, 2000, 300));
    });
  });

  group('directionOf', () {
    test(
      'COMBAT-14 turns a look in the world into a direction of the battle',
      () {
        // East stays east, north is toward smaller y, up stays up.
        expect(directionOf(Vector3(1, 0, 0)), Direction.of(1, 0, 0));
        expect(directionOf(Vector3(0, 0, -1)), Direction.of(0, -1, 0));
        expect(directionOf(Vector3(0, 1, 0)), Direction.of(0, 0, 1));
      },
    );

    test(
      'COMBAT-14 is the direction between two positions, as the world sees it',
      () {
        const from = Position(1000, 2000, 300);
        const to = Position(1000, 1000, 300);
        final look = worldOf(to) - worldOf(from);

        final aim = directionOf(look.normalized());

        expect(aim.x, closeTo(0, 1e-6));
        expect(aim.y, closeTo(-1, 1e-6));
        expect(aim.z, closeTo(0, 1e-6));
      },
    );
  });

  group('rayEntersBox', () {
    final min = Vector3(-5, 0, -5);
    final max = Vector3(5, 12, 5);

    test('gives how far a ray goes before it enters the box', () {
      expect(rayEntersBox(Vector3(-20, 6, 0), Vector3(1, 0, 0), min, max), 15);
    });

    test('is 0 from inside the box', () {
      expect(rayEntersBox(Vector3(0, 6, 0), Vector3(0, 0, 1), min, max), 0);
    });

    test('is null for a ray that passes by or points away', () {
      expect(
        rayEntersBox(Vector3(-20, 6, 8), Vector3(1, 0, 0), min, max),
        isNull,
      );
      expect(
        rayEntersBox(Vector3(-20, 6, 0), Vector3(-1, 0, 0), min, max),
        isNull,
      );
      // Over the roof, looking down at an angle that lands past it.
      expect(
        rayEntersBox(
          Vector3(-20, 30, 0),
          Vector3(1, -0.2, 0)..normalize(),
          min,
          max,
        ),
        isNull,
      );
    });
  });

  group('fanOut', () {
    test('spreads units on one spot around it, and leaves the others', () {
      final placed = {
        'b': Vector3(0, 0, 0),
        'a': Vector3(0.5, 0, 0),
        'c': Vector3(50, 0, 0),
      };

      final drawn = fanOut(placed);

      expect(drawn['c'], Vector3(50, 0, 0));
      expect((drawn['a']! - drawn['b']!).length, closeTo(14.5, 1e-5));
      expect(drawn['a']!.x, closeTo(7.5, 1e-5));
    });

    test('keeps a building on its spot and spreads the others around it', () {
      final placed = {
        'hq': Vector3(0, 0, 0),
        'b': Vector3(0, 0, 0),
        'a': Vector3(0.5, 0, 0),
      };

      final drawn = fanOut(placed, keep: {'hq', 'gone'});

      expect(drawn['hq'], equals(Vector3(0, 0, 0)));
      expect(drawn.keys, unorderedEquals(['hq', 'a', 'b']));
      expect((drawn['a']! - drawn['b']!).length, closeTo(14.5, 1e-5));
    });
  });

  group(UnitRing, () {
    test("leaves the ring as it is round a unit inside it, a soldier's", () {
      expect(selectionRing.scaleFor(0.5), equals(1));
      expect(targetRing.scaleFor(0.5), equals(1));
    });

    test("widens it round the HQ's 10 m square, 7.07 m from its middle", () {
      final reach = math.sqrt(50);

      expect(
        selectionRing.scaleFor(reach) * selectionRing.innerM,
        closeTo(reach + 0.5, 1e-9),
      );
      expect(
        targetRing.scaleFor(reach) * targetRing.innerM,
        closeTo(reach + 1.6, 1e-9),
      );
    });

    test('puts the target ring outside the selection mark', () {
      for (final reach in [0.0, 2.0, math.sqrt(50)]) {
        expect(
          targetRing.scaleFor(reach) * targetRing.innerM,
          greaterThan(selectionRing.scaleFor(reach) * selectionRing.innerM),
        );
      }
    });
  });

  group(TerrainSurface, () {
    test('has the size of the 1 km map', () {
      expect(surface.widthM, 1000);
      expect(surface.depthM, 1000);
    });

    test('gives the height of a cell at its centre, and between cells', () {
      final h0 = map.heightM(0);
      final h1 = map.heightM(1);
      // Cells of 2 m, heights in steps of 0.1 m.
      expect(h0, closeTo(map.heights[0] / 10, 1e-9));
      expect(surface.heightAt(1, 1), h0);
      expect(surface.heightAt(2, 1), closeTo((h0 + h1) / 2, 1e-9));
      // Beyond the map, the nearest edge's.
      expect(surface.heightAt(-50, -50), h0);
    });

    test('finds where a ray from above meets the ground', () {
      final hit = surface.hit(Vector3(505, 500, 55), Vector3(0, -1, 0))!;

      expect(hit.x, closeTo(505, 1e-6));
      expect(hit.y, closeTo(surface.heightAt(505, 55), 0.5));
    });

    test('finds nothing off the map or looking up', () {
      expect(surface.hit(Vector3(505, 500, 55), Vector3(0, 1, 0)), isNull);
      expect(surface.hit(Vector3(-200, 500, 55), Vector3(-0.1, -1, 0)), isNull);
    });
  });

  group('bridgeDecks', () {
    test("puts each bridge's cells under one deck, a metre above the highest "
        'ground at and around them', () {
      // The 1 km map's bridges: one of 19 cells, one of 15.
      final decks = bridgeDecks(map);
      final bridge = map.features.features.firstWhere(
        (feature) => feature.type == 'bridge',
      );

      expect(decks, hasLength(34));
      expect(bridge.cells, hasLength(19));
      final first = {
        for (final cell in bridge.cells) decks[cell.y * map.width + cell.x],
      };
      expect(first, hasLength(1));
      var highest = double.negativeInfinity;
      for (final cell in bridge.cells) {
        for (var y = cell.y - 1; y <= cell.y + 1; y++) {
          for (var x = cell.x - 1; x <= cell.x + 1; x++) {
            if (map.heightM(y * map.width + x) > highest) {
              highest = map.heightM(y * map.width + x);
            }
          }
        }
      }
      expect(first.single, highest + bridgeDeckRiseM);
    });

    test('units stand on the deck over a bridge, on the ground beside '
        'it', () {
      // Cell (153, 75), of the first bridge; (153, 78) beside it.
      final deck = surface.decks[75 * map.width + 153]!;

      expect(surface.heightAt(307, 151), deck);
      expect(
        surface.heightAt(307, 151),
        greaterThan(surface.groundAt(307, 151)),
      );
      expect(surface.heightAt(307, 157), surface.groundAt(307, 157));
      // Off the map, the nearest edge's ground.
      expect(surface.heightAt(-5, 151), surface.groundAt(-5, 151));
    });
  });

  group('terrainArrays', () {
    test('has a coloured vertex per cell and two triangles per square', () {
      final arrays = terrainArrays(map);

      expect(arrays.positions.length, 500 * 500 * 3);
      expect(arrays.colors.length, 500 * 500 * 4);
      expect(arrays.indices.length, 499 * 499 * 6);
      expect(arrays.positions[0], 1);
      expect(arrays.positions[1], closeTo(map.heightM(0), 1e-4));
      expect(arrays.positions[2], 1);
      expect(arrays.colors[3], 1);
    });

    test('draws an unknown terrain grey', () {
      final spec = MapSpec.parse('''
version: 1
name: test
cell_size_m: 10
tile_size: 256
width: 2
depth: 2
terrain_index: [lava]
teams:
  2: [[0, 0], [1, 1]]
relics: []
''');
      final flat = MapData(
        spec: spec,
        width: 2,
        depth: 2,
        heights: Uint16List(4),
        terrain: Uint8List(4),
        features: const MapFeatures(),
      );

      final colors = terrainArrays(flat).colors;

      expect(colors[0], closeTo(colors[1], 1e-9));
      expect(colors[0], closeTo(colors[2], 1e-9));
    });
  });
}
