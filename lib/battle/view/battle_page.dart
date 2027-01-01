import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_map/battle_map.dart';
import 'package:battle_team/alerts/bloc/alerts_bloc.dart';
import 'package:battle_team/battle/bloc/battle_bloc.dart';
import 'package:battle_team/battle/cubit/battle_entry_cubit.dart';
import 'package:battle_team/battle/cubit/battle_load_cubit.dart';
import 'package:battle_team/battle/data/battle_loader.dart';
import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/battle/data/map_assets.dart';
import 'package:battle_team/battle/data/order_checks.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/battle/effects/bloc/battle_effects_bloc.dart';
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
import 'package:battle_team/clock/bloc/battle_clock_bloc.dart';
import 'package:battle_team/fog/bloc/fog_bloc.dart';
import 'package:battle_team/fog/data/ground_sight_loader.dart';
import 'package:battle_team/fog/model/fog_tracker.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/loading/loading.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/share/bloc/share_bloc.dart';
import 'package:battle_team/shop/bloc/shop_bloc.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:battle_team/text_selection/text_selection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_scene/scene.dart';
import 'package:material_ui/material_ui.dart';

/// {@template battle_page}
/// Opens the battle of the [BattleRepository] in the tree as its player:
/// loads the map, the unit types' bodies and what the order pre-check
/// reads (the stats sheet's unit types' values come from it), finds the
/// battle's host and plays. While it loads, the loading screen shows the
/// share of the loads done (`LoadingScreen`); a failed load offers to load
/// again or to switch battle. Its map, its 3D world and its scene are built
/// by the functions it is given, so that tests run without a GPU.
/// {@endtemplate}
class BattlePage extends StatelessWidget {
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

  /// Builds the 3D world (`BattleWorldBuilder`).
  final BattleWorldBuilder worldBuilder;

  /// Builds the 3D area.
  final BattleSceneBuilder sceneBuilder;

  /// Builds what plays the battle's sounds in a world.
  final BattleAudio Function(BattleWorld world) audioBuilder;

  @override
  Widget build(BuildContext context) {
    final repository = context.read<BattleRepository>();
    final loader = BattleLoader(
      bundle: DefaultAssetBundle.of(context),
      loadMap: loadMap,
      loadBodies: loadBodies,
      loadPreCheck: loadPreCheck,
      loadMovePreviewer: loadMovePreviewer,
      loadSight: loadSight,
      initialize: initialize,
      loadTrees: loadTrees,
      loadKit: loadKit,
      loadUnits: loadUnits,
      loadGround: loadGround,
      worldBuilder: worldBuilder,
    );
    return BlocProvider(
      create: (_) {
        final cubit = BattleLoadCubit(
          loader: loader,
          mapId: repository.mapId,
          battleId: repository.battleId,
        );
        unawaited(cubit.load());
        return cubit;
      },
      child: Scaffold(
        body: BlocBuilder<BattleLoadCubit, BattleLoadState>(
          builder: (context, state) => switch (state) {
            BattleLoaded(:final data) => _BattlePlay(
              data: data,
              sceneBuilder: sceneBuilder,
              audioBuilder: audioBuilder,
              playerName: playerName,
              guildName: guildName,
            ),
            BattleLoadFailed() => const _LoadFailed(),
            BattleLoading(:final progress) => LoadingScreen(
              label: context.l10n.loadingBattle,
              progress: progress,
            ),
          },
        ),
      ),
    );
  }
}

/// The battle, played on [data].
class _BattlePlay extends StatelessWidget {
  const new({
    required this.data,
    required this.sceneBuilder,
    required this.audioBuilder,
    required this.playerName,
    required this.guildName,
  });

  final BattleData data;
  final BattleSceneBuilder sceneBuilder;
  final BattleAudio Function(BattleWorld world) audioBuilder;
  final String? playerName;
  final String? guildName;

  @override
  Widget build(BuildContext context) {
    final repository = context.read<BattleRepository>();
    return MultiBlocProvider(
      providers: [
        // The unit types' values, which the stats sheet shows.
        RepositoryProvider.value(value: data.stats),
        // First, and not lazy: it follows the view from the
        // first message the battle cubit makes the repository
        // fetch.
        BlocProvider(
          lazy: false,
          create: (_) =>
              StorageBloc(repository: repository, preCheck: data.preCheck)
                ..add(const StorageSubscriptionRequested()),
        ),
        BlocProvider(
          lazy: false,
          create: (_) =>
              BattleEffectsBloc(repository: repository)
                ..add(const BattleEffectsSubscriptionRequested()),
        ),
        BlocProvider(
          lazy: false,
          create: (_) =>
              AlertsBloc(repository: repository)
                ..add(const AlertsSubscriptionRequested()),
        ),
        BlocProvider(
          lazy: false,
          create: (_) =>
              BattleClockBloc(repository: repository)
                ..add(const BattleClockStarted()),
        ),
        BlocProvider(
          lazy: false,
          create: (_) => FogBloc(
            repository: repository,
            tracker: FogTracker(sight: data.sight, bodies: data.bodies),
          )..add(const FogSubscriptionRequested()),
        ),
        BlocProvider(
          lazy: false,
          create: (_) =>
              ShopBloc(repository: repository, preCheck: data.preCheck)
                ..add(const ShopSubscriptionRequested()),
        ),
        BlocProvider(
          lazy: false,
          create: (_) =>
              ShareBloc(repository: repository, preCheck: data.preCheck)
                ..add(const ShareSubscriptionRequested()),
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
          create: (_) => BattleBloc(
            repository: repository,
            preCheck: data.preCheck,
            movePreviewer: data.previewer,
          )..add(const BattleSubscriptionRequested()),
        ),
      ],
      child: SoundListener(
        world: data.world,
        audioBuilder: audioBuilder,
        child: BattleView(
          map: data.map,
          world: data.world,
          sceneBuilder: sceneBuilder,
          bodies: data.bodies,
          battleName: repository.mapId,
          playerName: playerName,
          guildName: guildName,
        ),
      ),
    );
  }
}

/// A load failed: the player loads again or switches battle.
class _LoadFailed extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            Semantics(
              liveRegion: true,
              child: CopyableArea(
                child: Text(l10n.battleLoadFailed, textAlign: TextAlign.center),
              ),
            ),
            FilledButton(
              onPressed: () =>
                  unawaited(context.read<BattleLoadCubit>().load()),
              child: Text(l10n.battleLoadRetry),
            ),
            TextButton(
              onPressed: () =>
                  unawaited(context.read<BattleEntryCubit>().choose()),
              child: Text(l10n.battleEntrySwitch),
            ),
          ],
        ),
      ),
    );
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
