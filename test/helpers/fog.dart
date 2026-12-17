import 'dart:async';
import 'dart:io';

import 'package:battle_client/battle_client.dart';
import 'package:battle_map/battle_map.dart';
import 'package:battle_pathfinding/battle_pathfinding.dart' as nav;
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_rules/battle_rules.dart' as rules;
import 'package:battle_team/alerts/cubit/alerts_cubit.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/fog/cubit/fog_cubit.dart';
import 'package:battle_team/fog/model/fog_tracker.dart';
import 'package:mocktail/mocktail.dart';

import 'mocks.dart';

/// The plan's own terrain tables, read from the app's folder.
rules.TerrainData testTerrain() =>
    rules.TerrainData.parse(File('plan/data/terrain.yaml').readAsStringSync());

/// The bodies of the plan's own unit types.
UnitBodies testBodies() => UnitBodies.fromUnits(
  rules.UnitsData.parse(File('plan/data/units.yaml').readAsStringSync()),
);

/// A flat map of [width] × [depth] cells of 10 m, all grass, the lines of
/// sight of which nothing blocks, except what `rows` of the fixture format
/// add (`terrain`, `heights`).
String flatMap({int width = 30, int depth = 30, String extra = ''}) {
  String rows(String cell) =>
      List.filled(depth, List.filled(width, cell).join(' ')).join('\n  ');
  return '''
cell 10
legend g grass
terrain
  ${rows('g')}
heights
  ${rows('0')}
$extra
''';
}

/// The ground a unit sees on [map] (a fixture map, [flatMap] by default).
GroundSight testSight({String? map}) => GroundSight(
  map: nav.NavigationFixture.parse(map ?? flatMap()),
  terrain: testTerrain(),
);

/// The ground a unit sees on the valley, the map of `battle_host`'s scripted
/// battle (12 × 8 cells, a floating island, hills, a wood), built by
/// `battle_map` from its own fixture and the plan's own data: the map the
/// recorded streams were played on.
GroundSight valleySight() {
  String plan(String file) => File('plan/data/$file').readAsStringSync();
  const source = '../../packages/battle_map/test/fixtures/valley';
  final data = rules.GameData.parse(
    units: plan('units.yaml'),
    combat: plan('combat.yaml'),
    terrain: plan('terrain.yaml'),
    battle: plan('battle.yaml'),
    economy: File('plan/milestones/economy.yaml').readAsStringSync(),
    medals: plan('medals.yaml'),
  );
  final built = buildMap(
    MapData.fromSource(
      mapYaml: File('$source/$mapFile').readAsStringSync(),
      heightsPng: File('$source/heights.png').readAsBytesSync(),
      terrainPng: File('$source/terrain.png').readAsBytesSync(),
      objectsYaml: File('$source/$objectsFile').readAsStringSync(),
    ),
    data,
  );
  return GroundSight(
    map: HostMapLoader(data.terrain).load((built as MapBuilt).files).navigation,
    terrain: data.terrain,
  );
}

/// The fog tracker on [sight], with the plan's own unit bodies.
FogTracker testTracker({GroundSight? sight}) => FogTracker(
  sight: sight ?? testSight(),
  bodies: testBodies(),
  hq: rules.BattleSettings.parse(
    File('plan/data/battle.yaml').readAsStringSync(),
  ).hq,
);

/// A fog cubit over a mocked repository that follows [snapshots]; started; the
/// caller closes it.
FogCubit fogCubit(Stream<BattleSnapshot> snapshots, {FogTracker? tracker}) {
  final repository = MockBattleRepository();
  when(() => repository.snapshots).thenAnswer((_) => snapshots);
  return FogCubit(repository: repository, tracker: tracker ?? testTracker())
    ..start();
}

/// An alerts cubit over a mocked repository ([repository] when given) that
/// follows [snapshots] and [alerts], at battle time [time]; started; the
/// caller closes it.
AlertsCubit alertsCubit(
  Stream<BattleSnapshot> snapshots, {
  Stream<RelicAlert> alerts = const Stream.empty(),
  Duration? time = const Duration(hours: 1),
  MockBattleRepository? repository,
}) {
  final repo = repository ?? MockBattleRepository();
  when(() => repo.snapshots).thenAnswer((_) => snapshots);
  when(() => repo.alerts).thenAnswer((_) => alerts);
  when(() => repo.battleTime).thenReturn(time);
  return AlertsCubit(repository: repo)..start();
}
