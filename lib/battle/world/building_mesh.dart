// POC (branch poc/streamed-world): the buildings of a chunk as a few meshes
// made in code instead of an instanced box per cell. Batching by a count of
// vertices follows dashmap (https://github.com/bdero/dashmap, MIT, Copyright
// (c) 2026 Brandon DeRosier), which batches 24,000 vertices per mesh.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:battle_team/battle/world/ground_tiles.dart';
import 'package:vector_math/vector_math.dart';

/// The vertex arrays of a mesh of buildings: `positions` in the 3D world,
/// `normals`, `colors` (RGBA, the roofs in one colour and the walls in
/// another) and `indices`.
typedef BuildingArrays = ({
  Float32List positions,
  Float32List normals,
  Float32List colors,
  Uint16List indices,
});

/// How a building looks: the colours of its `roof` and of its `walls`.
typedef BuildingLook = ({
  (double, double, double) roof,
  (double, double, double) walls,
});

/// The grey of the Toon Shooter kit's metal, the roofs of the buildings no
/// kit model fits.
const kitGrey = (0.275, 0.287, 0.352);

/// The looks the buildings no kit model fits take in turn (M7.36): the
/// kit's grey roofs over walls in the colours of its containers and
/// structures, red, blue, green, yellow and teal, so a town drawn in code
/// sits beside the kit's models.
const kitLooks = <BuildingLook>[
  (roof: kitGrey, walls: (0.326, 0.048, 0.045)),
  (roof: kitGrey, walls: (0.054, 0.088, 0.326)),
  (roof: kitGrey, walls: (0.083, 0.157, 0.019)),
  (roof: kitGrey, walls: (0.801, 0.508, 0.077)),
  (roof: kitGrey, walls: (0.078, 0.266, 0.326)),
];

/// How a bridge's deck looks: a road on stone.
const BuildingLook bridgeLook = (
  roof: (0.36, 0.36, 0.38),
  walls: (0.60, 0.56, 0.50),
);

/// How thick a bridge's deck is, in metres.
const bridgeSlabM = 1.2;

/// The top of a building: the height of its flat `roof` in the 3D world
/// and its `look`.
typedef BuildingTop = ({double roof, BuildingLook look});

/// How tall a building of [cells] cells is, in metres: a house of one or
/// two cells 5 to 8 m, a block 8, 11 or 14 m (three to five storeys),
/// picked from [seed] so the same building always gets the same.
double buildingHeightM(int cells, int seed) =>
    cells <= 2 ? 5.0 + seed % 4 : 8.0 + seed % 3 * 3;

/// A number of its own for the building whose first cell is ([x], [y]).
int buildingSeed(int x, int y) =>
    ((x * 73856093) ^ (y * 19349663)) & 0x7FFFFFFF;

/// The top of every building of [buildings] (each the cells it stands on,
/// first its north-west one) by cell (`y × width + x`): one roof for all its
/// cells, [buildingHeightM] above the highest ground at their centres
/// ([heightAt]), and one of [kitLooks]. Cells of the same building
/// share the same record.
Map<int, BuildingTop> buildingTops({
  required Iterable<List<(int, int)>> buildings,
  required int width,
  required double cellSizeM,
  required HeightAt heightAt,
}) {
  final tops = <int, BuildingTop>{};
  for (final cells in buildings) {
    if (cells.isEmpty) continue;
    final ground = cells
        .map(
          (cell) => heightAt(
            (cell.$1 + 0.5) * cellSizeM,
            (cell.$2 + 0.5) * cellSizeM,
          ),
        )
        .reduce(math.max);
    final seed = buildingSeed(cells.first.$1, cells.first.$2);
    final top = (
      roof: ground + buildingHeightM(cells.length, seed),
      look: kitLooks[seed % kitLooks.length],
    );
    for (final (x, y) in cells) {
      tops[y * width + x] = top;
    }
  }
  return tops;
}

/// The most vertices a building cell takes: a roof and four walls of four
/// vertices each.
const _cellVertices = 20;

/// The buildings on [cells] (`y × width + x`) as meshes of [maxVertices]
/// vertices at most, so each fits 16-bit indices.
///
/// A cell is a block that fills it, under the flat roof of its building
/// ([topAt], asked for any column and row, those of other chunks and those
/// off the map too, null where no building stands), with a wall on each
/// side where its building is higher than what stands next door. Cells of
/// the same building, or of buildings of the same height, are merged: no
/// wall between them; between two buildings, the step from the higher roof
/// down to the lower one. An outer wall goes [sinkM] metres under the
/// lowest ground along its side, so no slope shows a gap under it.
List<BuildingArrays> buildingArrays({
  required List<int> cells,
  required int width,
  required double cellSizeM,
  required HeightAt heightAt,
  required BuildingTop? Function(int x, int y) topAt,
  double sinkM = 0.5,
  int maxVertices = 24000,
}) {
  final meshes = <BuildingArrays>[];
  var batch = _Batch();

  for (final cell in cells) {
    final x = cell % width;
    final y = cell ~/ width;
    final top = topAt(x, y);
    if (top == null) continue;
    if (batch.vertices + _cellVertices > maxVertices) {
      meshes.add(batch.arrays());
      batch = _Batch();
    }
    final west = x * cellSizeM;
    final east = west + cellSizeM;
    final north = y * cellSizeM;
    final south = north + cellSizeM;
    final roof = top.roof;
    batch.quad(
      Vector3(west, roof, north),
      Vector3(east, roof, north),
      Vector3(east, roof, south),
      Vector3(west, roof, south),
      Vector3(0, 1, 0),
      top.look.roof,
    );

    // A side: the neighbour across it, its two ends (east, south) and the
    // way it faces.
    void side(
      int nx,
      int ny,
      (double, double) a,
      (double, double) b,
      Vector3 out,
    ) {
      final double bottom;
      if (topAt(nx, ny) case final next?) {
        bottom = next.roof;
        if (bottom >= roof - 0.01) return;
      } else {
        bottom = math.min(heightAt(a.$1, a.$2), heightAt(b.$1, b.$2)) - sinkM;
      }
      batch.quad(
        Vector3(a.$1, roof, a.$2),
        Vector3(b.$1, roof, b.$2),
        Vector3(b.$1, bottom, b.$2),
        Vector3(a.$1, bottom, a.$2),
        out,
        top.look.walls,
      );
    }

    side(x, y - 1, (west, north), (east, north), Vector3(0, 0, -1));
    side(x, y + 1, (west, south), (east, south), Vector3(0, 0, 1));
    side(x - 1, y, (west, north), (west, south), Vector3(-1, 0, 0));
    side(x + 1, y, (east, north), (east, south), Vector3(1, 0, 0));
  }
  if (batch.vertices > 0) meshes.add(batch.arrays());
  return meshes;
}

/// Cells seen from above as one straight box, a bridge's deck or a
/// building's outline: its `centre` (east and south, in metres from the
/// map's north-west corner), its `direction` along its main axis (a unit
/// vector, east and south), and its `length` along it and `width` across
/// it, in metres.
typedef OrientedBounds = ({
  (double, double) centre,
  (double, double) direction,
  double length,
  double width,
});

/// The box that covers the [cells] (column, row) of a bridge or a building,
/// of [cellSizeM] metres: along the main axis of their centres (the principal
/// axis, east for a single cell), as long as they reach along it and as
/// wide as the band they make across it, one cell for a straight bridge.
/// A bridge's cells step on a diagonal; its slab does not.
OrientedBounds orientedBounds(List<(int, int)> cells, double cellSizeM) {
  var meanX = 0.0;
  var meanY = 0.0;
  for (final (x, y) in cells) {
    meanX += x;
    meanY += y;
  }
  meanX /= cells.length;
  meanY /= cells.length;
  var xx = 0.0;
  var yy = 0.0;
  var xy = 0.0;
  for (final (x, y) in cells) {
    xx += (x - meanX) * (x - meanX);
    yy += (y - meanY) * (y - meanY);
    xy += (x - meanX) * (y - meanY);
  }
  final angle = math.atan2(2 * xy, xx - yy) / 2;
  final (dx, dy) = (math.cos(angle), math.sin(angle));
  var along0 = double.infinity;
  var along1 = double.negativeInfinity;
  var across0 = double.infinity;
  var across1 = double.negativeInfinity;
  for (final (x, y) in cells) {
    final along = (x - meanX) * dx + (y - meanY) * dy;
    final across = (y - meanY) * dx - (x - meanX) * dy;
    along0 = math.min(along0, along);
    along1 = math.max(along1, along);
    across0 = math.min(across0, across);
    across1 = math.max(across1, across);
  }
  final along = (along0 + along1) / 2;
  final across = (across0 + across1) / 2;
  return (
    centre: (
      (meanX + 0.5 + along * dx - across * dy) * cellSizeM,
      (meanY + 0.5 + along * dy + across * dx) * cellSizeM,
    ),
    direction: (dx, dy),
    length: (along1 - along0 + 1) * cellSizeM,
    width: (across1 - across0 + 1) * cellSizeM,
  );
}

/// The [bridges] as one mesh, each its `slab` with its top at its `deck`
/// height, [bridgeSlabM] thick, in [bridgeLook]: a road on top, stone on
/// the sides and under it. Null without any bridge.
BuildingArrays? bridgeArrays(
  List<({OrientedBounds slab, double deck})> bridges,
) {
  if (bridges.isEmpty) return null;
  final batch = _Batch();
  for (final (:slab, :deck) in bridges) {
    final (cx, cz) = slab.centre;
    final (dx, dz) = slab.direction;
    final along = Vector3(dx, 0, dz);
    final across = Vector3(-dz, 0, dx);
    final halfAlong = along * (slab.length / 2);
    final halfAcross = across * (slab.width / 2);
    final centre = Vector3(cx, deck, cz);
    final under = Vector3(0, -bridgeSlabM, 0);
    // The corners of the top: back left, front left, front right, back
    // right, seen along the bridge.
    final top = [
      centre - halfAlong - halfAcross,
      centre + halfAlong - halfAcross,
      centre + halfAlong + halfAcross,
      centre - halfAlong + halfAcross,
    ];
    final bottom = [for (final corner in top) corner + under];
    batch
      ..quad(top[0], top[1], top[2], top[3], Vector3(0, 1, 0), bridgeLook.roof)
      ..quad(
        bottom[0],
        bottom[1],
        bottom[2],
        bottom[3],
        Vector3(0, -1, 0),
        bridgeLook.walls,
      );
    // The sides: left, front, right and back.
    for (final (a, b, out) in [
      (0, 1, -across),
      (1, 2, along),
      (2, 3, across),
      (3, 0, -along),
    ]) {
      batch.quad(top[a], top[b], bottom[b], bottom[a], out, bridgeLook.walls);
    }
  }
  return batch.arrays();
}

/// The vertices of a mesh being made.
class _Batch {
  final _positions = <double>[];
  final _normals = <double>[];
  final _colors = <double>[];
  final _indices = <int>[];

  int get vertices => _positions.length ~/ 3;

  /// Adds the quad [a], [b], [c], [d] (its corners in a loop), wound
  /// counter-clockwise seen from where [normal] points.
  void quad(
    Vector3 a,
    Vector3 b,
    Vector3 c,
    Vector3 d,
    Vector3 normal,
    (double, double, double) color,
  ) {
    final first = vertices;
    for (final corner in [a, b, c, d]) {
      _positions.addAll([corner.x, corner.y, corner.z]);
      _normals.addAll([normal.x, normal.y, normal.z]);
      _colors.addAll([color.$1, color.$2, color.$3, 1]);
    }
    final outwards = (b - a).cross(c - a).dot(normal) > 0;
    _indices.addAll(
      outwards
          ? [first, first + 1, first + 2, first, first + 2, first + 3]
          : [first, first + 2, first + 1, first, first + 3, first + 2],
    );
  }

  BuildingArrays arrays() => (
    positions: Float32List.fromList(_positions),
    normals: Float32List.fromList(_normals),
    colors: Float32List.fromList(_colors),
    indices: Uint16List.fromList(_indices),
  );
}
