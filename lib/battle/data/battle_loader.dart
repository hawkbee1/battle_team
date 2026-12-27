import 'package:battle_client/battle_client.dart';
import 'package:battle_map/battle_map.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/battle/world/battle_world.dart';
import 'package:battle_team/battle/world/ground_material.dart';
import 'package:battle_team/battle/world/kit_models.dart';
import 'package:battle_team/battle/world/tree_model.dart';
import 'package:battle_team/battle/world/unit_model.dart';
import 'package:battle_team/battle/world/unit_routes.dart';
import 'package:battle_team/unit_stats/model/unit_type_stats.dart';
import 'package:flutter/services.dart';

/// What a battle plays on, once loaded: its map, the unit types' bodies, what
/// the order pre-check reads, the unit types' values for the stats sheet, the
/// move preview, the ground a unit sees and the 3D world.
typedef BattleData = ({
  MapData map,
  UnitBodies bodies,
  OrderPreCheck preCheck,
  UnitStatsBook stats,
  MovePreviewer previewer,
  GroundSight sight,
  BattleWorld world,
});

/// The 3D world of a map, drawn with the tree models, the kit's models for
/// its buildings, the unit models and bodies and the ground's materials, its
/// moving units along the move preview's paths, its relics as the battle's
/// statues.
typedef BattleWorldBuilder = BattleWorld Function(
  MapData map,
  List<TreeModel> trees,
  KitModels kit,
  UnitModels units,
  UnitBodies bodies,
  GroundMaterials ground,
  UnitRoutes routes,
  String battleId,
);

/// {@template battle_loader}
/// Loads what a battle plays on from [bundle], in [steps] loads, through the
/// functions it is given, so that tests run without a GPU.
/// {@endtemplate}
class BattleLoader {
  /// {@macro battle_loader}
  const new({
    required this.bundle,
    required this.loadMap,
    required this.loadBodies,
    required this.loadPreCheck,
    required this.loadMovePreviewer,
    required this.loadSight,
    required this.initialize,
    required this.loadTrees,
    required this.loadKit,
    required this.loadUnits,
    required this.loadGround,
    required this.worldBuilder,
  });

  /// The number of loads.
  static const steps = 10;

  /// Where the assets are.
  final AssetBundle bundle;

  /// Loads a map from the assets.
  final Future<MapData> Function(AssetBundle bundle, String mapId) loadMap;

  /// Loads the unit types' bodies from the assets.
  final Future<UnitBodies> Function(AssetBundle bundle) loadBodies;

  /// Loads what the order pre-check reads from the assets.
  final Future<OrderPreCheck> Function(AssetBundle bundle) loadPreCheck;

  /// Loads the move preview, which plans a path on the map.
  final Future<MovePreviewer> Function(AssetBundle bundle, String mapId)
  loadMovePreviewer;

  /// Loads the ground a unit sees, which the fog is made of.
  final Future<GroundSight> Function(AssetBundle bundle, String mapId)
  loadSight;

  /// Loads flutter_scene's shaders and shared resources.
  final Future<void> Function() initialize;

  /// Loads the tree models the 3D world draws the trees with.
  final Future<List<TreeModel>> Function(AssetBundle bundle) loadTrees;

  /// Loads the kit's models the 3D world draws the buildings with.
  final Future<KitModels> Function(AssetBundle bundle) loadKit;

  /// Loads the models the 3D world draws the units with.
  final Future<UnitModels> Function(AssetBundle bundle) loadUnits;

  /// Makes the materials the 3D world draws the ground of a map with.
  final Future<GroundMaterials> Function(MapData map) loadGround;

  /// Builds the 3D world.
  final BattleWorldBuilder worldBuilder;

  /// Loads the battle [battleId] on the map [mapId]; calls [onStep] as each
  /// load ends.
  Future<BattleData> load({
    required String mapId,
    required String battleId,
    required void Function() onStep,
  }) async {
    Future<T> step<T>(Future<T> load) async {
      final result = await load;
      onStep();
      return result;
    }

    final map = await step(loadMap(bundle, mapId));
    final bodies = await step(loadBodies(bundle));
    final preCheck = await step(loadPreCheck(bundle));
    final previewer = await step(loadMovePreviewer(bundle, mapId));
    final sight = await step(loadSight(bundle, mapId));
    await step(initialize());
    // After initialize: the models are imported on the GPU.
    final trees = await step(loadTrees(bundle));
    final kit = await step(loadKit(bundle));
    final units = await step(loadUnits(bundle));
    final ground = await step(loadGround(map));
    return (
      map: map,
      bodies: bodies,
      preCheck: preCheck,
      // The pre-check's own unit types and weapons: no load of its own.
      stats: UnitStatsBook.fromData(
        units: preCheck.units,
        combat: preCheck.combat,
      ),
      previewer: previewer,
      sight: sight,
      world: worldBuilder(
        map,
        trees,
        kit,
        units,
        bodies,
        ground,
        UnitRoutes(previewer),
        battleId,
      ),
    );
  }
}
