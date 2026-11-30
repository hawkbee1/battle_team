// coverage:ignore-file
// Imports the glTF models through flutter_scene, which needs a GPU context
// that `flutter test` does not have.
//
// POC (branch poc/streamed-world).

import 'dart:math' as math;

import 'package:battle_team/battle/world/team_colours.dart';
import 'package:battle_team/battle/world/tree_model.dart';
import 'package:battle_team/battle/world/unit_levels.dart';
import 'package:flutter/services.dart' show AssetBundle;
import 'package:vector_math/vector_math.dart';

/// A kind of unit model: where its near and far models are in the app's
/// assets, and how they stand in the game. The models keep the scale and
/// the frame of their download, so each is brought to `sizeM` metres, its
/// height or (when `byLength`) the longer side of its footprint, and turned
/// by `frontYaw` radians around +Y so that its front is on +Z. The parts of
/// its near model that take the team's colour are `tintParts`, by their place
/// in the model (the order of `loadModelParts`), all of them when null; its
/// far model is tinted whole.
typedef UnitKind = ({
  String near,
  String far,
  double sizeM,
  bool byLength,
  double frontYaw,
  Set<int>? tintParts,
});

/// Every infantry unit, for now: the soldier, 1.8 m tall. Its tunic (part 0),
/// its trousers (1) and its helmet (3) take the team's colour: read on the
/// textures, not seen on the model.
const UnitKind infantryKind = (
  near: 'assets/3d_models/infantry_near.glb',
  far: 'assets/3d_models/infantry_far.glb',
  sizeM: 1.8,
  byLength: false,
  frontYaw: 0,
  tintParts: {0, 1, 3},
);

/// Every vehicle, for now: the tank, 5.85 m long. Its model is longer on X
/// than on Z, so it is turned a quarter.
const UnitKind vehicleKind = (
  near: 'assets/3d_models/vehicle_near.glb',
  far: 'assets/3d_models/vehicle_far.glb',
  sizeM: 5.85,
  byLength: true,
  frontYaw: math.pi / 2,
  tintParts: null,
);

/// The HQ: the building, 12 m tall, which fits inside the ring of its team.
const ({String asset, double heightM}) hqKind = (
  asset: 'assets/3d_models/hq_near.glb',
  heightM: 12,
);

/// The unit types drawn with the vehicle's model; the others take the
/// infantry's. The mortar is on foot, so it is a soldier for now; the scout
/// rides a motorbike (decision 243) and is a vehicle until its own model
/// exists.
const vehicleUnitTypes = {'jeep', 'tank', 'truck', 'scout'};

/// {@template unit_shape}
/// A unit model at one level, flattened into its [parts]. The transform of
/// each part goes from the part to the unit's frame: metres, the feet on
/// the origin, the front on +Z.
/// {@endtemplate}
final class UnitShape {
  /// {@macro unit_shape}
  const new({required this.parts, required this.tint});

  /// The model's primitives.
  final List<TreePart> parts;

  /// For each of [parts], how much of the team's colour it takes: 0 leaves it
  /// as it is, 1 paints it whole, in between it is mixed with white so that
  /// its texture shows (`mixedWithWhite`).
  final List<double> tint;
}

/// {@template unit_models}
/// The models units are drawn with, each at its two levels, and the model
/// of the HQ. A kind left out (in tests, which have no GPU) draws nothing
/// but the disc under the unit; an HQ left out is its ring and its flag.
/// {@endtemplate}
final class UnitModels {
  /// {@macro unit_models}
  const new({this.infantry, this.vehicle, this.hq});

  /// The model of infantry units.
  final Map<UnitLevel, UnitShape>? infantry;

  /// The model of vehicles.
  final Map<UnitLevel, UnitShape>? vehicle;

  /// The model of the HQ, its parts in the HQ's frame: metres, standing on
  /// the origin, centred on it.
  final List<TreePart>? hq;

  /// The model of a unit of [unitType].
  Map<UnitLevel, UnitShape>? of(String unitType) =>
      vehicleUnitTypes.contains(unitType) ? vehicle : infantry;
}

/// Loads the unit models from the app's assets.
Future<UnitModels> loadUnitModels(AssetBundle bundle) async => UnitModels(
  infantry: await _loadKind(infantryKind),
  vehicle: await _loadKind(vehicleKind),
  hq: await _loadHq(),
);

/// The HQ's model, as it is in its file but `hqKind.heightM` tall, centred
/// and standing on the origin.
Future<List<TreePart>> _loadHq() async {
  final (:parts, :min, :max) = await loadModelParts(hqKind.asset);
  if (!min.x.isFinite || max.y <= min.y) return parts;
  final fit = Matrix4.identity()
    ..scaleByDouble(
      hqKind.heightM / (max.y - min.y),
      hqKind.heightM / (max.y - min.y),
      hqKind.heightM / (max.y - min.y),
      1,
    )
    ..translateByVector3(
      Vector3(-(min.x + max.x) / 2, -min.y, -(min.z + max.z) / 2),
    );
  return [
    for (final part in parts)
      (
        geometry: part.geometry,
        material: part.material,
        transform: fit.multiplied(part.transform),
      ),
  ];
}

Future<Map<UnitLevel, UnitShape>> _loadKind(UnitKind kind) async => {
  .near: await _loadShape(kind.near, kind, .near),
  .far: await _loadShape(kind.far, kind, .far),
};

/// Each level is fitted by its own box: lightening a model moves its box a
/// little, and both must stand on the ground.
Future<UnitShape> _loadShape(
  String asset,
  UnitKind kind,
  UnitLevel level,
) async {
  final (:parts, :min, :max) = await loadModelParts(asset);
  final tint = [
    for (final (index, _) in parts.indexed)
      switch (level) {
        .far => 1.0,
        .near => (kind.tintParts?.contains(index) ?? true) ? nearTintMix : 0.0,
      },
  ];
  if (!min.x.isFinite) return UnitShape(parts: parts, tint: tint);
  final size = kind.byLength
      ? math.max(max.x - min.x, max.z - min.z)
      : max.y - min.y;
  final fit =
      Matrix4.compose(
        Vector3.zero(),
        Quaternion.axisAngle(Vector3(0, 1, 0), kind.frontYaw),
        Vector3.all(size > 0 ? kind.sizeM / size : 1),
      )..translateByVector3(
        Vector3(-(min.x + max.x) / 2, -min.y, -(min.z + max.z) / 2),
      );
  return UnitShape(
    parts: [
      for (final part in parts)
        (
          geometry: part.geometry,
          material: part.material,
          transform: fit.multiplied(part.transform),
        ),
    ],
    tint: tint,
  );
}
