import 'dart:math' as math;

import 'package:battle_team/battle/world/building_mesh.dart';
import 'package:battle_team/battle/world/ground_tiles.dart';
import 'package:vector_math/vector_math.dart';

/// The kit models a building can be drawn with (M7.36), by name: the
/// assets `assets/3d_models/kit_<name>_near.glb` and `kit_<name>_far.glb`.
const kitBuildingNames = [
  'structure_1',
  'structure_2',
  'structure_3',
  'structure_4',
  'container_long',
  'container_small',
];

/// The kit pieces a roof can carry (M7.36), by name, as [kitBuildingNames].
const kitRoofNames = ['watertank_platform', 'pipes'];

/// How much a kit model may be scaled on each side to fill a building: by
/// a third at most, larger or smaller.
const double kitFitChange = 1 / 3;

/// A model of the Toon Shooter kit as `tool/models/kit.mjs` builds it: its
/// `name` (of [kitBuildingNames] or [kitRoofNames]) and its footprint,
/// `sizeX` along the model's X and `sizeZ` along its Z, in metres. It
/// stands on y = 0, its footprint centred on the origin.
typedef KitModel = ({String name, double sizeX, double sizeZ});

/// A kit model and where it stands: the transform from its frame to the
/// world's.
typedef KitPlacement = ({KitModel model, Matrix4 transform});

/// The model of [models] a building whose outline is [bounds] is drawn
/// with: one that scaling to the outline changes by [kitFitChange] at most
/// on each side, its long side along the outline's. Among those, [seed]
/// picks, so the same building always gets the same; null when none fits.
KitModel? kitModelFor(OrientedBounds bounds, int seed, List<KitModel> models) {
  final outline = _longFirst(bounds);
  bool near(double ratio) => (ratio - 1).abs() <= kitFitChange + 1e-9;
  final fits = [
    for (final model in models)
      if (near(outline.length / _long(model)) &&
          near(outline.width / _short(model)))
        model,
  ];
  return fits.isEmpty ? null : fits[seed % fits.length];
}

/// The kit drawing of [model] filling [bounds], standing at the height [y]:
/// scaled to the outline's length and width, and in height by the mean of
/// the two (their geometric mean), its long side along the outline's.
Matrix4 kitFill(KitModel model, OrientedBounds bounds, double y) {
  final outline = _longFirst(bounds);
  return _stand(
    model,
    outline,
    outline.centre,
    y,
    along: outline.length / _long(model),
    across: outline.width / _short(model),
  );
}

/// The kit drawing of [piece] on a roof at the height [y], centred on
/// [centre] (east and south, in metres), its long side along the
/// building's outline [bounds]: at its own size, or smaller to stay within
/// the outline.
Matrix4 kitOnRoof(
  KitModel piece,
  OrientedBounds bounds,
  (double, double) centre,
  double y,
) {
  final outline = _longFirst(bounds);
  final scale = [
    1.0,
    outline.length / _long(piece),
    outline.width / _short(piece),
  ].reduce(math.min);
  return _stand(piece, outline, centre, y, along: scale, across: scale);
}

/// The cell of [cells] nearest their middle, the first of them on a tie.
(int, int) middleCell(List<(int, int)> cells) {
  var east = 0.0;
  var south = 0.0;
  for (final (x, y) in cells) {
    east += x;
    south += y;
  }
  east /= cells.length;
  south /= cells.length;
  double away((int, int) cell) =>
      math.pow(cell.$1 - east, 2) + math.pow(cell.$2 - south, 2).toDouble();
  return cells.reduce((a, b) => away(b) < away(a) ? b : a);
}

double _long(KitModel model) => math.max(model.sizeX, model.sizeZ);

double _short(KitModel model) => math.min(model.sizeX, model.sizeZ);

/// [bounds] with its length the longer of its two sides.
OrientedBounds _longFirst(OrientedBounds bounds) {
  if (bounds.width <= bounds.length) return bounds;
  final (dx, dz) = bounds.direction;
  return (
    centre: bounds.centre,
    direction: (-dz, dx),
    length: bounds.width,
    width: bounds.length,
  );
}

/// [model] at [centre] and the height [y], its long side along [outline]'s
/// direction, scaled by [along] on its long side, [across] on its short
/// one, and by their geometric mean in height.
Matrix4 _stand(
  KitModel model,
  OrientedBounds outline,
  (double, double) centre,
  double y, {
  required double along,
  required double across,
}) {
  final (dx, dz) = outline.direction;
  final longX = model.sizeX >= model.sizeZ;
  // A turn of θ about +Y takes the model's X to (cos θ, 0, −sin θ) and its
  // Z to (sin θ, 0, cos θ): the long one goes along the outline.
  final yaw = longX ? math.atan2(-dz, dx) : math.atan2(dx, dz);
  final up = math.sqrt(along * across);
  return Matrix4.compose(
    Vector3(centre.$1, y, centre.$2),
    Quaternion.axisAngle(Vector3(0, 1, 0), yaw),
    longX ? Vector3(along, up, across) : Vector3(across, up, along),
  );
}

/// {@template kit_town}
/// How the buildings of a map are drawn (M7.36): each with the kit model
/// that fits its outline ([kitModelFor]), or, where none fits, as a block
/// made in code under a flat roof ([tops], in the kit's colours) with a
/// kit piece on one roof in three. A destroyed building ([destroy]) is no
/// longer drawn. Only the drawing: a building's cells, hit points and sight
/// blocking stay the map's.
///
/// A building's kit model and roof piece are drawn by the chunk of
/// [chunkCells] cells of its middle cell ([middleCell]), as `objectChunks`
/// draws a bridge.
/// {@endtemplate}
final class KitTown {
  /// {@macro kit_town}
  new({
    required List<List<(int, int)>> buildings,
    required this.width,
    required this.cellSizeM,
    required this.heightAt,
    required List<KitModel> models,
    required List<KitModel> roofPieces,
    this.chunkCells = groundTileQuads,
  }) : _buildings = [
         for (final cells in buildings)
           if (cells.isNotEmpty) cells,
       ] {
    for (final (index, cells) in _buildings.indexed) {
      for (final (x, y) in cells) {
        _buildingAt[y * width + x] = index;
      }
      final (x, y) = middleCell(cells);
      (_byChunk[(x: x ~/ chunkCells, y: y ~/ chunkCells)] ??= []).add(index);
      final bounds = orientedBounds(cells, cellSizeM);
      final seed = buildingSeed(cells.first.$1, cells.first.$2);
      if (kitModelFor(bounds, seed, models) case final model?) {
        _kit[index] = (
          model: model,
          transform: kitFill(model, bounds, _lowestGround(cells)),
        );
      }
    }
    final blocks = [
      for (final (index, cells) in _buildings.indexed)
        if (!_kit.containsKey(index)) cells,
    ];
    _tops.addAll(
      buildingTops(
        buildings: blocks,
        width: width,
        cellSizeM: cellSizeM,
        heightAt: heightAt,
      ),
    );
    if (roofPieces.isEmpty) return;
    for (final (index, cells) in _buildings.indexed) {
      if (_kit.containsKey(index)) continue;
      final seed = buildingSeed(cells.first.$1, cells.first.$2);
      if (seed % 3 != 0) continue;
      final piece = roofPieces[seed ~/ 3 % roofPieces.length];
      final (x, y) = middleCell(cells);
      _roofs[index] = (
        model: piece,
        transform: kitOnRoof(piece, orientedBounds(cells, cellSizeM), (
          (x + 0.5) * cellSizeM,
          (y + 0.5) * cellSizeM,
        ), _tops[y * width + x]!.roof),
      );
    }
  }

  /// The columns of the map.
  final int width;

  /// The side of a cell, in metres.
  final double cellSizeM;

  /// The ground's height.
  final HeightAt heightAt;

  /// The cells along the side of a chunk.
  final int chunkCells;

  final List<List<(int, int)>> _buildings;
  final _buildingAt = <int, int>{};
  final _byChunk = <ChunkId, List<int>>{};
  final _kit = <int, KitPlacement>{};
  final _roofs = <int, KitPlacement>{};
  final _tops = <int, BuildingTop>{};
  final _destroyed = <int>{};

  /// The top of each block still standing, by cell (`y × width + x`), as
  /// `buildingTops` gives them; a building drawn with a kit model or
  /// destroyed has none.
  Map<int, BuildingTop> get tops => _tops;

  /// The kit models and roof pieces the chunk [id] draws, of the buildings
  /// still standing.
  List<KitPlacement> kitIn(ChunkId id) => [
    for (final index in _byChunk[id] ?? const <int>[])
      if (!_destroyed.contains(index)) ...[?_kit[index], ?_roofs[index]],
  ];

  /// Draws no more the buildings standing on any of [cells] (column, row):
  /// the objects the delta layer says were destroyed (MAP-09). Gives the
  /// chunks to make again: those of the buildings' cells and of the cells
  /// around them, whose walls now face the gap, and those that drew their
  /// kit models.
  Set<ChunkId> destroy(Iterable<(int, int)> cells) {
    final changed = <ChunkId>{};
    for (final (x, y) in cells) {
      final index = _buildingAt[y * width + x];
      if (index == null || !_destroyed.add(index)) continue;
      final building = _buildings[index];
      for (final (bx, by) in building) {
        _tops.remove(by * width + bx);
        for (final (nx, ny) in [
          (bx, by),
          (bx - 1, by),
          (bx + 1, by),
          (bx, by - 1),
          (bx, by + 1),
        ]) {
          if (nx < 0 || ny < 0) continue;
          changed.add((x: nx ~/ chunkCells, y: ny ~/ chunkCells));
        }
      }
      final (mx, my) = middleCell(building);
      changed.add((x: mx ~/ chunkCells, y: my ~/ chunkCells));
    }
    return changed;
  }

  double _lowestGround(List<(int, int)> cells) => cells
      .map(
        (cell) =>
            heightAt((cell.$1 + 0.5) * cellSizeM, (cell.$2 + 0.5) * cellSizeM),
      )
      .reduce(math.min);
}
