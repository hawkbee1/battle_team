import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_map/battle_map.dart';
import 'package:battle_team/alerts/cubit/alerts_cubit.dart';
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/battle/data/map_assets.dart';
import 'package:battle_team/battle/data/order_checks.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/battle/sounds/battle_audio.dart';
import 'package:battle_team/battle/sounds/scene_battle_audio.dart';
import 'package:battle_team/battle/sounds/sound_listener.dart';
import 'package:battle_team/battle/view/battle_view.dart';
import 'package:battle_team/battle/world/battle_camera.dart';
import 'package:battle_team/battle/world/battle_world.dart';
import 'package:battle_team/battle/world/ground_material.dart';
import 'package:battle_team/battle/world/kit_models.dart';
import 'package:battle_team/battle/world/scene_battle_world.dart';
import 'package:battle_team/battle/world/tree_model.dart';
import 'package:battle_team/battle/world/unit_model.dart';
import 'package:battle_team/battle/world/unit_routes.dart';
import 'package:battle_team/clock/cubit/battle_clock_cubit.dart';
import 'package:battle_team/fog/cubit/fog_cubit.dart';
import 'package:battle_team/fog/data/ground_sight_loader.dart';
import 'package:battle_team/fog/model/fog_tracker.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/loading/loading.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/share/cubit/share_cubit.dart';
import 'package:battle_team/shop/cubit/shop_cubit.dart';
import 'package:battle_team/storage/cubit/storage_cubit.dart';
import 'package:battle_team/unit_stats/model/unit_type_stats.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_scene/scene.dart';
import 'package:material_ui/material_ui.dart';

/// {@template battle_page}
/// Opens the battle of the [BattleRepository] in the tree as its player:
/// loads the map, the unit types' bodies and what the order pre-check
/// reads (the stats sheet's unit types' values come from it), finds the
/// battle's host and plays. While it loads, the loading screen shows the
/// share of the loads done (`LoadingScreen`). Its map, its
/// 3D world and its scene are built by the functions it is given, so that
/// tests run without a GPU.
/// {@endtemplate}
class BattlePage extends StatefulWidget {
  /// {@macro battle_page}
  const new({
    super.key,
    this.loadMap = loadMapAsset,
    this.loadBodies = loadUnitBodies,
    this.loadPreCheck = loadOrderPreCheck,
    this.loadMovePreviewer = loadMovePreview,
    this.loadSight = loadGroundSight,
    this.initialize = Scene.initializeStaticResources,
    this.loadTrees = loadTreeModels,
    this.loadKit = loadKitModels,
    this.loadUnits = loadUnitModels,
    this.loadGround = loadGroundMaterials,
    this.worldBuilder = SceneBattleWorld.new,
    this.sceneBuilder = buildBattleScene,
    this.audioBuilder = buildBattleAudio,
    this.playerName,
    this.guildName,
  });

  /// The player's name, which a phone shows; null when not known.
  final String? playerName;

  /// The name of the player's guild, which a phone shows; null when the
  /// player has none.
  final String? guildName;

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

  /// The 3D world of a map, drawn with the tree models, the kit's models
  /// for its buildings, the unit models
  /// and bodies and the ground's materials, its moving units along the move
  /// preview's paths, its relics as the battle's statues.
  final BattleWorld Function(
    MapData map,
    List<TreeModel> trees,
    KitModels kit,
    UnitModels units,
    UnitBodies bodies,
    GroundMaterials ground,
    UnitRoutes routes,
    String battleId,
  )
  worldBuilder;

  /// Builds the 3D area.
  final BattleSceneBuilder sceneBuilder;

  /// Builds what plays the battle's sounds in a world.
  final BattleAudio Function(BattleWorld world) audioBuilder;

  @override
  State<BattlePage> createState() => _BattlePageState();
}

class _BattlePageState extends State<BattlePage> {
  /// The loading's steps: the ten loads of `_ready`.
  static const _steps = 10;

  /// How many of the loading's steps are done, for the loading screen's bar.
  final _done = ValueNotifier<int>(0);

  /// [load], counted as one step done when it ends.
  Future<T> _step<T>(Future<T> load) async {
    final result = await load;
    if (mounted) _done.value++;
    return result;
  }

  late final Future<
    ({
      MapData map,
      UnitBodies bodies,
      OrderPreCheck preCheck,
      UnitStatsBook stats,
      MovePreviewer previewer,
      GroundSight sight,
      BattleWorld world,
    })
  >
  _ready = () async {
    final bundle = DefaultAssetBundle.of(context);
    final repository = context.read<BattleRepository>();
    final mapId = repository.mapId;
    final map = await _step(widget.loadMap(bundle, mapId));
    final bodies = await _step(widget.loadBodies(bundle));
    final preCheck = await _step(widget.loadPreCheck(bundle));
    final previewer = await _step(widget.loadMovePreviewer(bundle, mapId));
    final sight = await _step(widget.loadSight(bundle, mapId));
    await _step(widget.initialize());
    // After initialize: the models are imported on the GPU.
    final trees = await _step(widget.loadTrees(bundle));
    final kit = await _step(widget.loadKit(bundle));
    final units = await _step(widget.loadUnits(bundle));
    final ground = await _step(widget.loadGround(map));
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
      world: widget.worldBuilder(
        map,
        trees,
        kit,
        units,
        bodies,
        ground,
        UnitRoutes(previewer),
        repository.battleId,
      ),
    );
  }();

  @override
  Widget build(BuildContext context) {
    final repository = context.read<BattleRepository>();
    return Scaffold(
      body: FutureBuilder(
        future: _ready,
        builder: (context, snapshot) => switch (snapshot) {
          AsyncSnapshot(:final data?) => MultiBlocProvider(
            providers: [
              // The unit types' values, which the stats sheet shows.
              RepositoryProvider.value(value: data.stats),
              // First, and not lazy: it follows the view from the
              // first message the battle cubit makes the repository
              // fetch.
              BlocProvider(
                lazy: false,
                create: (_) => StorageCubit(
                  repository: repository,
                  preCheck: data.preCheck,
                )..start(),
              ),
              BlocProvider(
                lazy: false,
                create: (_) => AlertsCubit(repository: repository)..start(),
              ),
              BlocProvider(
                lazy: false,
                create: (_) =>
                    BattleClockCubit(repository: repository)..start(),
              ),
              BlocProvider(
                lazy: false,
                create: (_) => FogCubit(
                  repository: repository,
                  tracker: FogTracker(sight: data.sight, bodies: data.bodies),
                )..start(),
              ),
              BlocProvider(
                lazy: false,
                create: (_) =>
                    ShopCubit(repository: repository, preCheck: data.preCheck)
                      ..start(),
              ),
              BlocProvider(
                lazy: false,
                create: (_) =>
                    ShareCubit(repository: repository, preCheck: data.preCheck)
                      ..start(),
              ),
              BlocProvider(
                lazy: false,
                create: (context) {
                  final cubit = NamesCubit(
                    repository: context.read<NamesRepository>(),
                    battleId: repository.battleId,
                  );
                  unawaited(cubit.load());
                  return cubit;
                },
              ),
              BlocProvider(
                create: (_) => BattleCubit(
                  repository: repository,
                  preCheck: data.preCheck,
                  movePreviewer: data.previewer,
                )..start(),
              ),
            ],
            child: SoundListener(
              world: data.world,
              audioBuilder: widget.audioBuilder,
              child: BattleView(
                map: data.map,
                world: data.world,
                sceneBuilder: widget.sceneBuilder,
                bodies: data.bodies,
                battleName: repository.mapId,
                playerName: widget.playerName,
                guildName: widget.guildName,
              ),
            ),
          ),
          AsyncSnapshot(:final Object error) => Center(child: Text('$error')),
          _ => ValueListenableBuilder(
            valueListenable: _done,
            builder: (context, done, _) => LoadingScreen(
              label: context.l10n.loadingBattle,
              progress: done / _steps,
            ),
          ),
        },
      ),
    );
  }

  @override
  void dispose() {
    _done.dispose();
    super.dispose();
  }
}

// coverage:ignore-start
// Draws through flutter_scene, which needs a GPU context.

/// The 3D area: [world]'s scene seen from [camera].
Widget buildBattleScene(
  BuildContext context,
  BattleWorld world,
  BattleCamera camera,
  void Function(double seconds) onTick,
) => SceneView(
  (world as SceneBattleWorld).scene,
  cameraBuilder: (_) => PerspectiveCamera(
    position: camera.position,
    target: camera.position + camera.forward,
    fovRadiansY: camera.fovY,
    fovNear: camera.near,
    fovFar: 8000,
  ),
  onTick: (_, seconds) => onTick(seconds),
);

/// The audio of [world]: SoLoud through its scene, or none for a world that
/// is not a scene.
BattleAudio buildBattleAudio(BattleWorld world) => switch (world) {
  SceneBattleWorld(:final scene) => SceneBattleAudio(scene),
  _ => const SilentBattleAudio(),
};
// coverage:ignore-end
