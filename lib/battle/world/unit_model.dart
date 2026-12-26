// coverage:ignore-file
// Imports the glTF models through flutter_scene, which needs a GPU context
// that `flutter test` does not have.
//
// POC (branch poc/streamed-world).

import 'dart:math' as math;

import 'package:battle_team/battle/world/relic_statues.dart';
import 'package:battle_team/battle/world/soldier_look.dart';
import 'package:battle_team/battle/world/team_colours.dart';
import 'package:battle_team/battle/world/tree_model.dart';
import 'package:battle_team/battle/world/unit_armies.dart';
import 'package:battle_team/battle/world/unit_levels.dart';
import 'package:flutter/services.dart' show AssetBundle;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

/// A kind of unit model: where its near and far models are in the app's
/// assets, and how they stand in the game. A downloaded model keeps the
/// scale and the frame of its download, so it is brought to `sizeM` metres,
/// its height or (when `byLength`) the longer side of its footprint, and
/// turned by `frontYaw` radians around +Y so that its front is on +Z; a null
/// `sizeM` keeps the size of the model, made in metres. The parts of its
/// near model that take the team's colour are `tintParts`, by their place in
/// the model (the order of `loadModelParts`), all of them when null; its far
/// model is tinted whole.
typedef UnitKind = ({
  String near,
  String far,
  double? sizeM,
  bool byLength,
  double frontYaw,
  Set<int>? tintParts,
});

/// Every unit on foot: the toon soldier, a soldier's 1.8 m tall (each type
/// is drawn at its own height over it, `UnitBodies.drawScaleOf`), facing +Z
/// (its left foot is on +X). Its far model is instanced and tinted whole;
/// its near one is skinned and drawn by `AnimatedSoldiers`, its size fitted
/// by the far model's box, which is baked in the same frame.
const UnitKind soldierKind = (
  near: 'assets/3d_models/toon_soldier_near.glb',
  far: 'assets/3d_models/toon_soldier_far.glb',
  sizeM: 1.8,
  byLength: false,
  frontYaw: 0,
  tintParts: null,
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

/// The model of [army] for the units of type [model]: the designer's, at its
/// own size, its front turned onto +Z by `tool/models/build.sh`. Its near
/// model keeps the colours of its army, the team's colour only tints its far
/// one.
UnitKind armyKind(Army army, String model) => (
  near: 'assets/3d_models/${army.name}_${model}_near.glb',
  far: 'assets/3d_models/${army.name}_${model}_far.glb',
  sizeM: null,
  byLength: false,
  frontYaw: 0,
  tintParts: const {},
);

/// A relic's statue: the parts of its near and of its far model.
typedef StatueModel = ({List<TreePart> near, List<TreePart> far});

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

/// {@template soldier_template}
/// The toon soldier's near model as imported: skinned, with its weapons and
/// its animations, which each near unit on foot is a clone of. [fit] goes
/// from the model's frame to the unit's (`UnitShape`), [teamMaterial] is
/// the material of the parts that take the team's colour.
/// {@endtemplate}
final class SoldierTemplate {
  /// {@macro soldier_template}
  const new({required this.node, required this.fit, this.teamMaterial});

  /// The imported model, which is never added to a scene itself.
  final Node node;

  /// From the model's frame to the unit's.
  final Matrix4 fit;

  /// The material whose parts take the team's colour; null when the model
  /// has none.
  final PhysicallyBasedMaterial? teamMaterial;
}

/// {@template unit_models}
/// The models units are drawn with, each at its two levels, the model of
/// the HQ and the relics' statues. A kind left out (in tests, which have no
/// GPU) draws nothing but the disc under the unit; an HQ left out is its
/// ring and its flag.
/// {@endtemplate}
final class UnitModels {
  /// {@macro unit_models}
  const new({
    this.soldier,
    this.soldierNear,
    this.vehicle,
    this.hq,
    this.statues = const {},
    this.armies = const {},
  });

  /// The toon soldier as instances: its far model only, the near units on
  /// foot being animated clones of [soldierNear].
  final Map<UnitLevel, UnitShape>? soldier;

  /// The toon soldier's near model, which near units on foot are clones of.
  final SoldierTemplate? soldierNear;

  /// The model of vehicles.
  final Map<UnitLevel, UnitShape>? vehicle;

  /// The model of the HQ, its parts in the HQ's frame: metres, standing on
  /// the origin, centred on it.
  final List<TreePart>? hq;

  /// The statues the relics are drawn as, by name (`relicStatueNames`): the
  /// parts of the near and of the far model, in the statue's frame: metres,
  /// standing on the origin, facing +Z. A relic whose statue was not loaded
  /// is its plinth alone.
  final Map<String, StatueModel> statues;

  /// The models of each army, by the unit type they are of
  /// (`armyUnitTypes`).
  final Map<Army, Map<String, Map<UnitLevel, UnitShape>>> armies;

  /// The instanced shapes of [model] (`modelOf`): an army's falls back to
  /// the vehicle when it was not loaded.
  Map<UnitLevel, UnitShape>? of(DrawnModel model) => switch (model) {
    ArmyModel(:final army, :final unitType) =>
      armies[army]?[unitType] ?? vehicle,
    SoldierModel() => soldier,
    VehicleModel() => vehicle,
    // A building is drawn whole, never as an instance.
    BuildingModel() => null,
  };
}

/// Loads the unit models from the app's assets.
Future<UnitModels> loadUnitModels(AssetBundle bundle) async {
  final far = await _loadShape(soldierKind.far, soldierKind, .far);
  return UnitModels(
    soldier: {.far: far.shape},
    soldierNear: await _loadSoldierNear(far.fit),
    vehicle: await _loadKind(vehicleKind),
    hq: await _loadHq(),
    statues: {
      for (final name in relicStatueNames)
        name: (
          near: (await loadModelParts(
            'assets/3d_models/statue_${name}_near.glb',
          )).parts,
          far: (await loadModelParts('assets/3d_models/statue_${name}_far.glb'))
              .parts,
        ),
    },
    armies: {
      for (final MapEntry(key: army, value: unitTypes) in armyUnitTypes.entries)
        army: {
          for (final unitType in unitTypes)
            unitType: await _loadKind(armyKind(army, unitType)),
        },
    },
  );
}

/// The toon soldier's near model, fitted by [fit], its far model's.
Future<SoldierTemplate> _loadSoldierNear(Matrix4 fit) async {
  final node = await Node.fromGlbAsset(soldierKind.near);
  PhysicallyBasedMaterial? team;
  void find(Node at) {
    for (final primitive in at.mesh?.primitives ?? const <MeshPrimitive>[]) {
      if (primitive.material case final PhysicallyBasedMaterial material
          when material.name == soldierTeamMaterial) {
        team = material;
      }
    }
    at.children.forEach(find);
  }

  find(node);
  return SoldierTemplate(node: node, fit: fit, teamMaterial: team);
}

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
  .near: (await _loadShape(kind.near, kind, .near)).shape,
  .far: (await _loadShape(kind.far, kind, .far)).shape,
};

/// Each level is fitted by its own box: lightening a model moves its box a
/// little, and both must stand on the ground. Gives the shape and its fit,
/// from the model's frame to the unit's.
Future<({UnitShape shape, Matrix4 fit})> _loadShape(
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
  if (!min.x.isFinite) {
    final shape = UnitShape(parts: parts, tint: tint);
    return (shape: shape, fit: Matrix4.identity());
  }
  final sizeM = kind.sizeM;
  final size = kind.byLength
      ? math.max(max.x - min.x, max.z - min.z)
      : max.y - min.y;
  final fit =
      Matrix4.compose(
        Vector3.zero(),
        Quaternion.axisAngle(Vector3(0, 1, 0), kind.frontYaw),
        Vector3.all(sizeM != null && size > 0 ? sizeM / size : 1),
      )..translateByVector3(
        Vector3(-(min.x + max.x) / 2, -min.y, -(min.z + max.z) / 2),
      );
  return (
    shape: UnitShape(
      parts: [
        for (final part in parts)
          (
            geometry: part.geometry,
            material: part.material,
            transform: fit.multiplied(part.transform),
          ),
      ],
      tint: tint,
    ),
    fit: fit,
  );
}
