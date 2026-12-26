import 'dart:async';

import 'package:battle_map/battle_map.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/data/map_assets.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/battle/world/ground_material.dart';
import 'package:battle_team/battle/world/kit_models.dart';
import 'package:battle_team/battle/world/tree_model.dart';
import 'package:battle_team/battle/world/unit_model.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/loading/loading.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/settings/cubit/settings_cubit.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/fake_world.dart';
import '../../helpers/l10n.dart';
import '../../helpers/mocks.dart';
import '../../helpers/names.dart';
import '../../helpers/settings.dart';

const _settings = BattleSettings(
  endpoint: 'http://127.0.0.1:9/v1',
  projectId: 'hawkbee',
  battleId: 'pt-1',
);

void main() {
  late MockAppwriteApiClient apiClient;
  late NamesRepository names;
  // A map of the assets, for the loads a test ends itself: read before the
  // first test, as a widget test's binding does not read it after.
  late MapData saintLo;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    saintLo = await loadMapAsset(rootBundle, 'saint_lo_1km');
  });

  setUp(() {
    names = namesRepository();
    apiClient = MockAppwriteApiClient();
    when(apiClient.createJwt).thenAnswer((_) async => 'jwt');
  });

  Widget appOf(BattleRepository repository, Widget home) =>
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider.value(value: repository),
          RepositoryProvider<NamesRepository>.value(value: names),
        ],
        child: BlocProvider<SettingsCubit>.value(
          value: realSettings(),
          child: MaterialApp(
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: home,
          ),
        ),
      );

  group(BattlePage, () {
    testWidgets('M7.1 loads the map, signs in and plays', (tester) async {
      String? worldBattleId;
      final host = FakeHost();
      final repository = BattleRepository(
        settings: _settings,
        apiClient: apiClient,
        transport: host,
        address: (_) async => Uri.parse('ws://host/v1/socket'),
      );
      await tester.pumpWidget(
        appOf(
          repository,
          BattlePage(
            initialize: () async {},
            loadTrees: (_) async => const [TreeModel(parts: [], baseY: 0)],
            loadKit: (_) async => const KitModels(),
            loadUnits: (_) async => const UnitModels(),
            loadGround: (_) async => const GroundMaterials({}),
            worldBuilder: (map, _, _, _, _, _, _, battleId) {
              worldBattleId = battleId;
              return FakeWorld(map);
            },
            sceneBuilder: (_, _, _, _) => const SizedBox.expand(),
          ),
        ),
      );
      expect(find.byType(LoadingScreen), findsOneWidget);

      // The map of 2 m cells takes a moment to load.
      for (
        var wait = 0;
        wait < 100 && find.textContaining('In battle').evaluate().isEmpty;
        wait++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }

      expect(find.textContaining('In battle'), findsOneWidget);
      verify(apiClient.createJwt).called(1);
      expect(host.sockets, hasLength(1));
      // UNIT-45, UNIT-46: the names of its battle, once.
      verify(() => names.namesOf('pt-1')).called(1);
      // Decision 273: the world draws the relics' statues of its battle.
      expect(worldBattleId, equals('pt-1'));
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    });

    group('while it loads', () {
      late Completer<MapData> map;

      // A battle page whose map loads when the test says, and whose other
      // loads never end. The map's completer is made in the test's zone, so
      // that the test's pumps deliver it.
      Future<void> pumpLoading(WidgetTester tester) {
        map = Completer<MapData>();
        return tester.pumpWidget(
          appOf(
            BattleRepository(settings: _settings, apiClient: apiClient),
            BattlePage(
              loadMap: (_, _) => map.future,
              loadBodies: (_) => Completer<UnitBodies>().future,
            ),
          ),
        );
      }

      testWidgets('shows the loading screen with the share of the loads '
          'done', (tester) async {
        await pumpLoading(tester);

        expect(
          find.widgetWithText(LoadingScreen, tester.l10n.loadingBattle),
          findsOneWidget,
        );
        expect(
          tester.widget<LoadingScreen>(find.byType(LoadingScreen)).progress,
          equals(0),
        );

        map.complete(saintLo);
        // The load ends after the frame; the bar moves in the next.
        await tester.pump();
        await tester.pump();

        expect(
          tester.widget<LoadingScreen>(find.byType(LoadingScreen)).progress,
          equals(1 / 10),
        );
      });

      testWidgets('a load that ends after the page left changes nothing', (
        tester,
      ) async {
        await pumpLoading(tester);
        await tester.pumpWidget(const SizedBox());

        map.complete(saintLo);
        await tester.pump();

        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('M7.1 says why the map did not load', (tester) async {
      final repository = BattleRepository(
        settings: _settings,
        apiClient: apiClient,
      );
      await tester.pumpWidget(
        appOf(
          repository,
          BattlePage(loadMap: (_, _) async => throw StateError('no map')),
        ),
      );
      await tester.pump();

      expect(find.textContaining('no map'), findsOneWidget);
    });
  });
}
