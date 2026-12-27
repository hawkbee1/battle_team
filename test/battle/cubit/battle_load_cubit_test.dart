import 'dart:async';
import 'dart:io';

import 'package:battle_map/battle_map.dart';
import 'package:battle_team/battle/cubit/battle_load_cubit.dart';
import 'package:battle_team/battle/data/battle_loader.dart';
import 'package:battle_team/battle/world/ground_material.dart';
import 'package:battle_team/battle/world/kit_models.dart';
import 'package:battle_team/battle/world/tree_model.dart';
import 'package:battle_team/battle/world/unit_model.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_world.dart';
import '../../helpers/fog.dart';
import '../../helpers/move_previewer.dart';
import '../../helpers/pre_check.dart';

/// The valley, `battle_map`'s own fixture map.
MapData _valley() {
  const source = '../../packages/battle_map/test/fixtures/valley';
  return MapData.fromSource(
    mapYaml: File('$source/$mapFile').readAsStringSync(),
    heightsPng: File('$source/heights.png').readAsBytesSync(),
    terrainPng: File('$source/terrain.png').readAsBytesSync(),
    objectsYaml: File('$source/$objectsFile').readAsStringSync(),
  );
}

void main() {
  group(BattleLoadCubit, () {
    late MapData map;
    late List<String> calls;

    setUp(() {
      map = _valley();
      calls = [];
    });

    BattleLoader loader({Future<MapData> Function()? loadMap}) => BattleLoader(
      bundle: rootBundle,
      loadMap: (_, mapId) {
        calls.add('map $mapId');
        return loadMap?.call() ?? Future.value(map);
      },
      loadBodies: (_) async => testBodies(),
      loadPreCheck: (_) async => testPreCheck(),
      loadMovePreviewer: (_, mapId) async {
        calls.add('previewer $mapId');
        return testMovePreviewer();
      },
      loadSight: (_, mapId) async {
        calls.add('sight $mapId');
        return testSight();
      },
      initialize: () async => calls.add('initialize'),
      loadTrees: (_) async => const [TreeModel(parts: [], baseY: 0)],
      loadKit: (_) async => const KitModels(),
      loadUnits: (_) async => const UnitModels(),
      loadGround: (_) async => const GroundMaterials({}),
      worldBuilder: (map, _, _, _, _, _, _, battleId) {
        calls.add('world $battleId');
        return FakeWorld(map);
      },
    );

    BattleLoadCubit build({Future<MapData> Function()? loadMap}) =>
        BattleLoadCubit(
          loader: loader(loadMap: loadMap),
          mapId: 'valley',
          battleId: 'b-1',
        );

    test('starts loading, nothing done', () {
      expect(build().state, equals(const BattleLoading(0)));
    });

    blocTest<BattleLoadCubit, BattleLoadState>(
      'counts each load done, then holds what the battle plays on',
      build: build,
      act: (cubit) => cubit.load(),
      expect: () => [
        const BattleLoading(0),
        for (var done = 1; done <= BattleLoader.steps; done++)
          BattleLoading(done / BattleLoader.steps),
        isA<BattleLoaded>()
            .having((loaded) => loaded.data.map, 'map', same(map))
            .having(
              (loaded) => loaded.data.stats.of('soldier'),
              'stats',
              isNotNull,
            )
            .having((loaded) => loaded.data.world, 'world', isA<FakeWorld>()),
      ],
      verify: (_) => expect(
        calls,
        equals([
          'map valley',
          'previewer valley',
          'sight valley',
          'initialize',
          'world b-1',
        ]),
      ),
    );

    blocTest<BattleLoadCubit, BattleLoadState>(
      'fails when a load fails, and reports the error',
      build: () => build(loadMap: () async => throw StateError('no map')),
      act: (cubit) => cubit.load(),
      expect: () => const [BattleLoading(0), BattleLoadFailed()],
      errors: () => [isA<StateError>()],
    );

    blocTest<BattleLoadCubit, BattleLoadState>(
      'loads again after a failure',
      build: () {
        var first = true;
        return build(
          loadMap: () async {
            if (first) {
              first = false;
              throw StateError('no map');
            }
            return map;
          },
        );
      },
      act: (cubit) async {
        await cubit.load();
        await cubit.load();
      },
      skip: 2,
      expect: () => [
        const BattleLoading(0),
        for (var done = 1; done <= BattleLoader.steps; done++)
          BattleLoading(done / BattleLoader.steps),
        isA<BattleLoaded>(),
      ],
      errors: () => [isA<StateError>()],
    );

    group('closed while it loads', () {
      test('keeps quiet when the loads end after', () async {
        final loaded = Completer<MapData>();
        final cubit = build(loadMap: () => loaded.future);
        final loading = cubit.load();

        await cubit.close();
        loaded.complete(map);

        await expectLater(loading, completes);
        expect(cubit.state, equals(const BattleLoading(0)));
      });

      test('keeps quiet when a load fails after', () async {
        final loaded = Completer<MapData>();
        final cubit = build(loadMap: () => loaded.future);
        final loading = cubit.load();

        await cubit.close();
        loaded.completeError(StateError('no map'));

        await expectLater(loading, completes);
        expect(cubit.state, equals(const BattleLoading(0)));
      });
    });
  });
}
