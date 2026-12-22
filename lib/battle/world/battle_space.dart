import 'dart:math' as math;
import 'dart:typed_data';

import 'package:battle_map/battle_map.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:vector_math/vector_math.dart';

/// Where a battle [position] is in the 3D world.
///
/// flutter_scene is right-handed with +Y up, and a camera looks along -Z
/// with +X on its right. The world puts east on +X, up on +Y and south on
/// +Z, so that a camera looking north sees east on its right. A battle
/// position counts metres east, south and up of the map's north-west corner,
/// so it maps to the world as it is: (x, z, y).
Vector3 worldOf(Position position) =>
    Vector3(position.x, position.z, position.y);

/// The battle position of the world point [world].
Position positionOf(Vector3 world) =>
    Position.metres(world.x, world.z, world.y);

/// The battle direction of the world vector [world], the way [positionOf]
/// turns a point: what a first-person shot is aimed along.
Direction directionOf(Vector3 world) => Direction.of(world.x, world.z, world.y);

/// How far along the ray from [origin] in the unit [direction] it enters the
/// upright box from [min] to [max], in metres; 0 when [origin] is inside it,
/// null when the ray misses it. What a tap or the crosshair on an HQ meets.
double? rayEntersBox(
  Vector3 origin,
  Vector3 direction,
  Vector3 min,
  Vector3 max,
) {
  var enter = 0.0;
  var leave = double.infinity;
  for (var axis = 0; axis < 3; axis++) {
    final from = origin[axis];
    final along = direction[axis];
    if (along.abs() < 1e-12) {
      if (from < min[axis] || from > max[axis]) return null;
      continue;
    }
    final a = (min[axis] - from) / along;
    final b = (max[axis] - from) / along;
    enter = math.max(enter, math.min(a, b));
    leave = math.min(leave, math.max(a, b));
  }
  return enter <= leave ? enter : null;
}

/// Where to draw units that stand on the same spot: [placed] by ID, those
/// within [near] metres of each other on a ring of [radius] metres around
/// their middle, in ID order, so that each shows and can be tapped. Those
/// to [keep] (a building, the HQ, whose own spot the others deploy on)
/// stay where they are and spread nothing. Only the drawing moves; the
/// battle keeps them where they are.
Map<String, Vector3> fanOut(
  Map<String, Vector3> placed, {
  Set<String> keep = const {},
  double near = 1,
  double radius = 7,
}) {
  final groups = <List<String>>[];
  for (final id in placed.keys.toList()..sort()) {
    if (keep.contains(id)) continue;
    final at = placed[id]!;
    final group = groups.where(
      (group) => (placed[group.first]! - at).length < near,
    );
    if (group.isEmpty) {
      groups.add([id]);
    } else {
      group.first.add(id);
    }
  }
  return {
    for (final id in keep)
      if (placed[id] case final at?) id: at.clone(),
    for (final group in groups)
      for (final (index, id) in group.indexed)
        id: group.length == 1
            ? placed[id]!.clone()
            : placed[id]! +
                  Vector3(
                    radius * math.cos(2 * math.pi * index / group.length),
                    0,
                    radius * math.sin(2 * math.pi * index / group.length),
                  ),
  };
}

/// {@template unit_ring}
/// A ring drawn round a unit: its inner radius, [innerM] metres, and how
/// far beyond the unit's reach it goes, [marginM] metres.
/// {@endtemplate}
final class UnitRing {
  /// {@macro unit_ring}
  const new({required this.innerM, required this.marginM});

  /// Its inner radius, in metres.
  final double innerM;

  /// How far beyond the unit's reach it goes, in metres.
  final double marginM;

  /// How much to widen the ring round a unit that reaches [reachM] metres
  /// from its middle (`UnitBodies.reachOf`): 1 for a unit inside the ring,
  /// more for one bigger than it (the HQ's 10 m square).
  double scaleFor(double reachM) =>
      math.max(1, (reachM + marginM) / innerM).toDouble();
}

/// The selection mark under the selected unit.
const selectionRing = UnitRing(innerM: 3.3, marginM: 0.5);

/// The target ring, just outside the selection mark.
const targetRing = UnitRing(innerM: 4.4, marginM: 1.6);

/// The colour each terrain type is drawn with, linear RGB (the sRGB it was
/// picked as in the comment); grey for any other. Saturated rather than
/// pastel (M7 Issue 34): the pairs that meet on a map stand further apart
/// than they did, in the open, under the fog and under each weather's haze,
/// and none comes within 15 (OKLab × 100) of a team's colour
/// (`terrain_contrast_test.dart` measures them).
const terrainColors = <String, (double, double, double)>{
  'grass': (0.114, 0.392, 0.027), // #5FA82E
  'forest_floor': (0.023, 0.144, 0.013), // #2A6A1E
  'sand': (0.694, 0.423, 0.122), // #D9AE62
  'mud': (0.156, 0.068, 0.023), // #6E4A2A
  'rock': (0.262, 0.258, 0.216), // #8C8B80
  'road': (0.048, 0.048, 0.058), // #3E3E44
  'town_street': (0.397, 0.323, 0.216), // #A99A80
  'mountain': (0.156, 0.091, 0.058), // #6E5544
  'river': (0.001, 0.061, 0.133), // #044666
  'lake': (0.012, 0.048, 0.223), // #1C3E82
};

/// How far a bridge's deck stands above the highest ground at and around
/// its cells, in metres.
const bridgeDeckRiseM = 1.0;

/// The height of the deck over each cell of [map]'s bridges (`y × width +
/// x`): one flat deck per bridge, [bridgeDeckRiseM] above the highest ground
/// at its cells and the eight around each, so it reaches over its banks.
Map<int, double> bridgeDecks(MapData map) {
  final decks = <int, double>{};
  for (final feature in map.features.features) {
    if (!bridgeTypes.contains(feature.type)) continue;
    var highest = double.negativeInfinity;
    for (final cell in feature.cells) {
      for (var y = cell.y - 1; y <= cell.y + 1; y++) {
        for (var x = cell.x - 1; x <= cell.x + 1; x++) {
          if (x < 0 || y < 0 || x >= map.width || y >= map.depth) continue;
          highest = math.max(highest, map.heightM(y * map.width + x));
        }
      }
    }
    for (final cell in feature.cells) {
      decks[cell.y * map.width + cell.x] = highest + bridgeDeckRiseM;
    }
  }
  return decks;
}

/// {@template terrain_surface}
/// What units stand on in a [map]: the ground, its height anywhere from the
/// heights of its cells' centres, and the decks of its bridges
/// ([bridgeDecks]) over the water; and where a ray first meets it.
/// {@endtemplate}
class TerrainSurface {
  /// {@macro terrain_surface}
  new(this.map) : cell = map.spec.cellSizeM;

  /// The map.
  final MapData map;

  /// The side of a cell, in metres.
  final double cell;

  /// The deck height of each bridge cell (`y × width + x`).
  late final Map<int, double> decks = bridgeDecks(map);

  /// The map's width east to west, in metres.
  double get widthM => map.width * cell;

  /// The map's depth north to south, in metres.
  double get depthM => map.depth * cell;

  /// The height units stand at, in metres, [east] and [south] metres from
  /// the map's north-west corner: a bridge's deck over its cells, elsewhere
  /// the ground between the four nearest cell centres, and the nearest
  /// edge's beyond the map.
  double heightAt(double east, double south) {
    if (decks.isNotEmpty) {
      final x = (east / cell).floor();
      final y = (south / cell).floor();
      if (x >= 0 && y >= 0 && x < map.width && y < map.depth) {
        if (decks[y * map.width + x] case final deck?) return deck;
      }
    }
    return groundAt(east, south);
  }

  /// The ground's height, in metres, [east] and [south] metres from the
  /// map's north-west corner, bridges left out: between the four nearest
  /// cell centres, and the nearest edge's beyond the map.
  double groundAt(double east, double south) {
    final x = (east / cell - 0.5).clamp(0, map.width - 1).toDouble();
    final y = (south / cell - 0.5).clamp(0, map.depth - 1).toDouble();
    final x0 = x.floor();
    final y0 = y.floor();
    final x1 = math.min(x0 + 1, map.width - 1);
    final y1 = math.min(y0 + 1, map.depth - 1);
    final fx = x - x0;
    final fy = y - y0;
    double h(int cx, int cy) => map.heightM(cy * map.width + cx);
    final north = h(x0, y0) * (1 - fx) + h(x1, y0) * fx;
    final south_ = h(x0, y1) * (1 - fx) + h(x1, y1) * fx;
    return north * (1 - fy) + south_ * fy;
  }

  /// Where the ray from [origin] along [direction] first meets the ground
  /// inside the map, or null when it does not.
  Vector3? hit(Vector3 origin, Vector3 direction) {
    final step = direction.normalized() * (cell / 4);
    final reach = 4 * (widthM + depthM);
    var point = origin.clone();
    var above = point.y - heightAt(point.x, point.z);
    for (var travelled = 0.0; travelled < reach; travelled += cell / 4) {
      final next = point + step;
      final nextAbove = next.y - heightAt(next.x, next.z);
      if (above > 0 && nextAbove <= 0) {
        final t = above / (above - nextAbove);
        final ground = point + step * t;
        final inside =
            ground.x >= 0 &&
            ground.x <= widthM &&
            ground.z >= 0 &&
            ground.z <= depthM;
        return inside ? ground : null;
      }
      point = next;
      above = nextAbove;
    }
    return null;
  }
}

/// The vertex arrays of a map's ground mesh.
typedef TerrainArrays = ({
  Float32List positions,
  Float32List colors,
  List<int> indices,
});

/// The ground of [map] as one mesh: a vertex at each cell's centre, at its
/// height, coloured by its terrain and shaded by its slope towards a light
/// from the north-west, so the relief shows without lights.
TerrainArrays terrainArrays(MapData map) {
  final surface = TerrainSurface(map);
  final cell = surface.cell;
  final width = map.width;
  final depth = map.depth;
  final positions = Float32List(width * depth * 3);
  final colors = Float32List(width * depth * 4);
  final light = Vector3(-1, 2, -1)..normalize();
  for (var y = 0; y < depth; y++) {
    for (var x = 0; x < width; x++) {
      final i = y * width + x;
      final east = (x + 0.5) * cell;
      final south = (y + 0.5) * cell;
      final height = map.heightM(i);
      positions
        ..[i * 3] = east
        ..[i * 3 + 1] = height
        ..[i * 3 + 2] = south;
      // The slope from the neighbours: east and north rises.
      final dEast =
          surface.groundAt(east + cell, south) -
          surface.groundAt(east - cell, south);
      final dNorth =
          surface.groundAt(east, south - cell) -
          surface.groundAt(east, south + cell);
      final normal = Vector3(-dEast, 2 * cell, dNorth)..normalize();
      final shade = 0.55 + 0.45 * math.max(0, normal.dot(light));
      final name = map.spec.terrainIndex[map.terrain[i]];
      final (r, g, b) = terrainColors[name] ?? (0.5, 0.5, 0.5);
      colors
        ..[i * 4] = r * shade
        ..[i * 4 + 1] = g * shade
        ..[i * 4 + 2] = b * shade
        ..[i * 4 + 3] = 1;
    }
  }
  final indices = <int>[];
  for (var y = 0; y < depth - 1; y++) {
    for (var x = 0; x < width - 1; x++) {
      final a = y * width + x;
      final b = a + 1;
      final c = a + width;
      final d = c + 1;
      indices.addAll([a, c, b, b, c, d]);
    }
  }
  return (positions: positions, colors: colors, indices: indices);
}
