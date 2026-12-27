import 'package:battle_map/battle_map.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/alerts/bloc/alerts_bloc.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/data/map_assets.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/battle/effects/bloc/battle_effects_bloc.dart';
import 'package:battle_team/fog/bloc/fog_bloc.dart';
import 'package:battle_team/fog/model/fog_model.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/settings/cubit/settings_cubit.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/clock.dart';
import '../../helpers/close_after.dart';
import '../../helpers/fake_host.dart';
import '../../helpers/fake_world.dart';
import '../../helpers/fog.dart';
import '../../helpers/l10n.dart';
import '../../helpers/names.dart';
import '../../helpers/real_battle.dart';
import '../../helpers/settings.dart';

/// The blue section's view with two relics, one of them red, and a victory
/// countdown of red's.
final _view = SectionView(
  weather: 'clear',
  at: blueView.at,
  section: blueView.section,
  units: const [blueCommander, redSoldier],
  relics: const [
    RelicView(
      relicId: 'relic-1',
      position: Position(20500, 30500, 3000),
      owner: 'red',
    ),
    RelicView(relicId: 'relic-2', position: Position(30500, 30500, 3000)),
  ],
  hold: const HoldView(
    team: 'red',
    since: Duration(minutes: 30),
    winsAt: Duration(hours: 25),
  ),
  world: blueView.world,
);

void main() {
  late MapData map;
  late UnitBodies bodies;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    map = await loadMapAsset(rootBundle, 'saint_lo_1km');
    bodies = await loadUnitBodies(rootBundle);
  });

  group('$BattleView with the fog and the alerts', () {
    late FakeWorld world;

    /// Plays [host] through the real cubits and shows it.
    Future<void> play(
      WidgetTester tester,
      FakeHost host, {
      Locale? locale,
    }) async {
      final battle = (await tester.runAsync(() async => realBattleBloc(host)))!;
      final storage = realStorageBloc(battle);
      final fog = realFogBloc(
        battle,
        tracker: testTracker(
          sight: testSight(map: flatMap(width: 100, depth: 100)),
        ),
      );
      final alerts = realAlertsBloc(battle);
      final effects = realEffectsBloc(battle);
      closeAfter(effects);
      closeAfter(storage);
      closeAfter(fog);
      closeAfter(alerts);
      addTearDown(battle.close);
      world = FakeWorld(map);
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MultiBlocProvider(
            providers: [
              BlocProvider<StorageBloc>.value(value: storage),
              BlocProvider<FogBloc>.value(value: fog),
              BlocProvider<AlertsBloc>.value(value: alerts),
              BlocProvider<BattleEffectsBloc>.value(value: effects),
              BlocProvider<BattleBloc>.value(value: battle),
              BlocProvider<NamesCubit>.value(value: namesCubit()),
              clockOver(repositoryOf(battle)),
              BlocProvider<SettingsCubit>.value(value: realSettings()),
            ],
            child: BattleView(
              battleName: 'saint_lo_1km',
              map: map,
              bodies: bodies,
              world: world,
              sceneBuilder: (_, _, _, _) => const SizedBox.expand(),
            ),
          ),
        ),
      );
      // The real blocs follow the view before it comes.
      await tester.pump();
      await tester.runAsync(() async {
        await battle.run(const BattleSubscriptionRequested());
        await pumpEventQueue(times: 500);
      });
      await tester.pump();
    }

    testWidgets('decision 237 an enemy out of sight shows neither its weapon '
        'nor its move', (tester) async {
      // A red soldier with a machine gun, running: what the world is told to
      // draw it with (its weapon in its hand, its run until it arrives).
      const running = UnitView(
        unitId: 'r-1',
        unitType: 'soldier',
        sectionId: 's-red',
        team: 'red',
        hp: 100,
        maxHp: 100,
        position: Position(50500, 20000, 3000),
        weapon: 'machine_gun',
        movingUntil: Duration(hours: 1, minutes: 1),
      );
      final host = FakeHost(
        view: SectionView(
          weather: 'clear',
          at: blueView.at,
          section: blueView.section,
          units: const [blueCommander, running],
          relics: const [],
          world: blueView.world,
        ),
      );
      await play(tester, host);
      final shown = world.shown.singleWhere((unit) => unit.unitId == 'r-1');
      expect(shown.weapon, equals('machine_gun'));
      expect(shown.movingUntil, equals(const Duration(hours: 1, minutes: 1)));

      host.sockets.single.deliver(
        const TickUpdate(at: Duration(hours: 1, seconds: 5), gone: ['r-1']),
      );
      await tester.runAsync(() => pumpEventQueue(times: 500));
      await tester.pump();

      expect(world.shown.map((unit) => unit.unitId), isNot(contains('r-1')));
      expect(world.shown.map((unit) => unit.team), everyElement('blue'));
      expect(world.drawn.keys, isNot(contains('r-1')));
    });

    testWidgets('MAP-27 MAP-33 the world is told the ground in the dark '
        'first, then what the units of the section see', (tester) async {
      await play(tester, FakeHost(view: _view));

      expect(world.fogs.first.litCount, 0);
      expect(world.fog!.litCount, greaterThan(0));
      // The commander at (505 m, 55 m) sees around it; the soldier 145 m
      // away, beyond its sight, is not lit.
      expect(world.fog!.levelAt(505, 55), FogLevel.lit);
      expect(world.fog!.levelAt(505, 200), FogLevel.never);
    });

    testWidgets(
      'RELIC-30 MAP-49 the strip shows the owners of the relics in sight '
      'and the countdown of every team, whatever the fog',
      (tester) async {
        await play(tester, FakeHost(view: _view));

        expect(find.text('Relics in sight:'), findsOneWidget);
        expect(find.text('red 1'), findsOneWidget);
        expect(find.text('free 1'), findsOneWidget);
        expect(find.text('red wins in 24.0 h'), findsOneWidget);
      },
    );

    testWidgets('MAP-49 the strip reads in French', (tester) async {
      await play(tester, FakeHost(view: _view), locale: const Locale('fr'));

      expect(find.text('Reliques en vue:'), findsOneWidget);
      expect(find.text('libres 1'), findsOneWidget);
      expect(find.text('red gagne dans 24.0 h'), findsOneWidget);
    });

    testWidgets('RELIC-30 decision 237 a relic gone out of sight is no more '
        'drawn nor counted in the strip', (tester) async {
      final host = FakeHost(view: _view);
      await play(tester, host);
      expect(
        world.relicsShown.map((relic) => relic.relicId),
        unorderedEquals(['relic-1', 'relic-2']),
      );

      host.sockets.single.deliver(
        const TickUpdate(
          at: Duration(hours: 1, seconds: 5),
          relicsGone: ['relic-1'],
        ),
      );
      await tester.runAsync(() => pumpEventQueue(times: 500));
      await tester.pump();

      expect(world.relicsShown.map((relic) => relic.relicId), ['relic-2']);
      expect(find.text('red 1'), findsNothing);
      expect(find.text('free 1'), findsOneWidget);
    });

    testWidgets('RELIC-10 decision 233 the relic alert the host sends on '
        'connecting shows once as a banner, and the player dismisses it', (
      tester,
    ) async {
      const alert = RelicAlert(
        at: Duration(hours: 2),
        relicId: 'relic-9',
        team: 'red',
      );
      await play(tester, FakeHost(view: _view, updates: [alert, alert]));

      expect(find.text('red took the relic relic-9'), findsOneWidget);

      // The countdown the view came with has a banner too: dismiss the one of
      // the relic.
      await tester.tap(
        find.descendant(
          of: find
              .ancestor(
                of: find.text('red took the relic relic-9'),
                matching: find.byType(Row),
              )
              .first,
          matching: find.text(tester.l10n.alertsDismiss),
        ),
      );
      await tester.pump();

      expect(find.text('red took the relic relic-9'), findsNothing);
    });

    testWidgets('RELIC-16 the countdown banner shows for the section when it '
        'connects to a running countdown', (tester) async {
      await play(tester, FakeHost(view: _view));

      expect(
        find.text(
          'red holds the relics: it wins in 24.0 h unless one is taken back',
        ),
        findsOneWidget,
      );
    });
  });
}
