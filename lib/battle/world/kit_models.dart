// coverage:ignore-file
// Imports the glTF models through flutter_scene, which needs a GPU context
// that `flutter test` does not have.

import 'package:battle_team/battle/world/kit_buildings.dart';
import 'package:battle_team/battle/world/tree_model.dart';
import 'package:flutter/services.dart' show AssetBundle;

/// {@template kit_models}
/// The Toon Shooter kit's models the buildings are drawn with (M7.36): the
/// [buildings] and the [roofPieces], each measured from its near model, and
/// the parts of each model's [near] drawing and of its [far] one, a box in
/// its main colour, by name. Without any, every building is a block.
/// {@endtemplate}
final class KitModels {
  /// {@macro kit_models}
  const new({
    this.buildings = const [],
    this.roofPieces = const [],
    this.near = const {},
    this.far = const {},
  });

  /// The models a building can be drawn with.
  final List<KitModel> buildings;

  /// The pieces a roof can carry.
  final List<KitModel> roofPieces;

  /// The parts of each model's near drawing, by name.
  final Map<String, List<TreePart>> near;

  /// The parts of each model's far drawing, by name.
  final Map<String, List<TreePart>> far;
}

/// Loads the models of [kitBuildingNames] and [kitRoofNames] from the app's
/// assets.
Future<KitModels> loadKitModels(AssetBundle bundle) async {
  final near = <String, List<TreePart>>{};
  final far = <String, List<TreePart>>{};
  final sizes = <String, KitModel>{};
  for (final name in [...kitBuildingNames, ...kitRoofNames]) {
    final (:parts, :min, :max) = await loadModelParts(
      'assets/3d_models/kit_${name}_near.glb',
    );
    near[name] = parts;
    sizes[name] = (name: name, sizeX: max.x - min.x, sizeZ: max.z - min.z);
    far[name] = (await loadModelParts('assets/3d_models/kit_${name}_far.glb'))
        .parts;
  }
  return KitModels(
    buildings: [for (final name in kitBuildingNames) sizes[name]!],
    roofPieces: [for (final name in kitRoofNames) sizes[name]!],
    near: near,
    far: far,
  );
}
