import 'package:battle_map/battle_map.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_rules/battle_rules.dart' show drawnUnitName;
import 'package:battle_team/alerts/bloc/alerts_bloc.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/data/map_assets.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/battle/effects/bloc/battle_effects_bloc.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:battle_team/battle/shots/shot_effect.dart';
import 'package:battle_team/battle/widgets/weapon_panel.dart';
import 'package:battle_team/battle/world/battle_camera.dart';
import 'package:battle_team/battle/world/battle_space.dart';
import 'package:battle_team/battle/world/top_down_camera.dart';
import 'package:battle_team/fog/bloc/fog_bloc.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/settings/cubit/settings_cubit.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' show Vector3;

import '../../helpers/clock.dart';
import '../../helpers/close_after.dart';
import '../../helpers/fake_host.dart';
import '../../helpers/fake_world.dart';
import '../../helpers/l10n.dart';
import '../../helpers/move_previewer.dart';
import '../../helpers/names.dart';
import '../../helpers/real_battle.dart';
import '../../helpers/settings.dart';

/// An enemy 20 m west of the rifleman: in range, and on screen from above,
/// clear of the panels.
const _near = UnitView(
  unitId: 'r-near',
  unitType: 'soldier',
  sectionId: 's-red',
  team: 'red',
  hp: 100,
  maxHp: 100,
  position: Position(48500, 6000, 3000),
);

final _view = SectionView(
  weather: 'clear',
  at: armedView.at,
  section: armedView.section,
  units: const [blueCommander, blueRifleman, blueGun, _near],
  relics: armedView.relics,
  world: armedView.world,
);

/// A soldier of another section of the blue team, an ally, at [at].
UnitView _ally(String id, Position at) => UnitView(
  unitId: id,
  unitType: 'soldier',
  sectionId: 's-green',
  team: 'blue',
  hp: 100,
  maxHp: 100,
  position: at,
);

/// [_view] with two allies: one 15 m north of the enemy, one 1 m south of it.
final _withAllies = SectionView(
  weather: 'clear',
  at: armedView.at,
  section: armedView.section,
  units: [
    ..._view.units,
    _ally('a-alone', const Position(48500, 4500, 3000)),
    _ally('a-beside', const Position(48500, 6100, 3000)),
  ],
  relics: armedView.relics,
  world: armedView.world,
);

/// [_view] with the red HQ 15 m south of the rifleman, clear of the panels.
final _withRedHq = SectionView(
  weather: 'clear',
  at: armedView.at,
  section: armedView.section,
  units: [
    ..._view.units,
    const UnitView(
      sectionId: null,
      unitId: 'hq-red',
      unitType: 'hq',
      team: 'red',
      position: Position(50500, 7500, 3000),
      hp: 200,
      maxHp: 200,
    ),
  ],
  relics: armedView.relics,
  world: armedView.world,
);

void main() {
  late MapData map;
  late UnitBodies bodies;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    map = await loadMapAsset(rootBundle, 'saint_lo_1km');
    bodies = await loadUnitBodies(rootBundle);
  });

  group('$BattleView firing, over the real cubit and a fake host', () {
    late FakeHost host;
    late BattleBloc cubit;
    late FakeWorld world;
    late BattleCamera camera;

    /// Plays the battle of [fake] and shows it.
    Future<void> playOn(WidgetTester tester, FakeHost fake) async {
      host = fake;
      cubit = (await tester.runAsync(
        () async => realBattleBloc(host, previewer: testMovePreviewer()),
      ))!;
      final storage = realStorageBloc(cubit);
      closeAfter(storage);
      final fog = realFogBloc(cubit);
      closeAfter(fog);
      final alerts = realAlertsBloc(cubit);
      final effects = realEffectsBloc(cubit);
      closeAfter(effects);
      closeAfter(alerts);
      addTearDown(cubit.close);
      // The real blocs follow the view before it comes.
      await tester.pump();
      await tester.runAsync(() async {
        await cubit.run(const BattleSubscriptionRequested());
        await pumpEventQueue(times: 500);
      });
      world = FakeWorld(map);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MultiBlocProvider(
            providers: [
              BlocProvider<StorageBloc>.value(value: storage),
              BlocProvider<FogBloc>.value(value: fog),
              BlocProvider<AlertsBloc>.value(value: alerts),
              BlocProvider<BattleEffectsBloc>.value(value: effects),
              BlocProvider<BattleBloc>.value(value: cubit),
              BlocProvider<NamesCubit>.value(value: namesCubit()),
              clockOver(repositoryOf(cubit)),
              BlocProvider<SettingsCubit>.value(value: realSettings()),
            ],
            child: BattleView(
              battleName: 'saint_lo_1km',
              map: map,
              bodies: bodies,
              world: world,
              sceneBuilder: (_, _, scene, _) {
                camera = scene;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      await tester.pump();
    }

    /// Plays [_view] and shows it.
    Future<void> play(WidgetTester tester) =>
        playOn(tester, FakeHost(view: _view));

    /// Lets the cubit's orders reach the host and its answers come back.
    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(() => pumpEventQueue(times: 500));
      await tester.pump();
    }

    /// The host sends [message] to the section.
    Future<void> hostSends(WidgetTester tester, HostMessage message) async {
      host.sockets.single.deliver(message);
      await settle(tester);
    }

    /// Where the unit [id] shows on the screen now.
    Offset onScreen(WidgetTester tester, String id) {
      final size = tester.getSize(find.byType(BattleView));
      return camera.view(size).project(world.drawn[id]! + Vector3(0, 3, 0))!;
    }

    /// Presses the icon of [action] in the bar of the selected unit.
    Future<void> press(WidgetTester tester, String tooltip) async {
      await tester.tap(find.byTooltip(tooltip));
      await settle(tester);
    }

    testWidgets('COMBAT-11 Fire: choose the icon, tap an enemy, Confirm', (
      tester,
    ) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);
      expect(world.target, isNull);

      await press(tester, 'Fire');
      expect(cubit.state.aiming, UnitAction.fire);
      expect(
        find.textContaining(
          'Fire with ${drawnUnitName('u-1')} (Soldier): choose a unit',
        ),
        findsOne,
      );
      await tester.tapAt(onScreen(tester, 'r-near'));
      await settle(tester);

      // The tap prepared the shot and marked the target; nothing was sent.
      expect(cubit.state.targetId, 'r-near');
      expect(world.target, 'r-near');
      expect(world.selected, 'u-1');
      expect(
        find.text('Fire at ${drawnUnitName('r-near')} (Soldier)'),
        findsOneWidget,
      );
      expect(find.textContaining('Distance 20 m'), findsOneWidget);
      expect(find.textContaining('Cost 5 AP (30 now)'), findsOneWidget);
      expect(host.orders, isEmpty);

      await tester.tap(
        find.widgetWithText(FilledButton, tester.l10n.orderPreviewConfirm),
      );
      await settle(tester);

      expect(host.orders, [const Fire(unitId: 'u-1', targetId: 'r-near')]);
      expect(find.textContaining('fire accepted'), findsOneWidget);
      // A tap on an enemy moves nothing.
      expect(host.orders.whereType<Move>(), isEmpty);
    });

    testWidgets('decision 247 Fire never aims at a friend: a tap on an ally '
        'aims at nothing, and an enemy beside an ally takes the tap', (
      tester,
    ) async {
      await playOn(tester, FakeHost(view: _withAllies));
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);
      await press(tester, 'Fire');

      final alone = onScreen(tester, 'a-alone');
      expect((alone - onScreen(tester, 'r-near')).distance, greaterThan(28));
      await tester.tapAt(alone);
      await settle(tester);

      expect(cubit.state.targetId, isNull);
      expect(cubit.state.pendingAction, isNull);
      expect(cubit.state.aiming, UnitAction.fire);
      expect(cubit.state.selectedId, 'u-1');

      // Right on the ally beside it, the tap still finds the enemy.
      await tester.tapAt(onScreen(tester, 'a-beside'));
      await settle(tester);

      expect(cubit.state.targetId, 'r-near');
      expect(host.orders, isEmpty);
    });

    testWidgets('COMBAT-15 Fire aims at the enemy HQ under the pointer and '
        'under a tap on its building', (tester) async {
      await playOn(tester, FakeHost(view: _withRedHq));
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);
      await press(tester, 'Fire');
      final size = tester.getSize(find.byType(BattleView));
      final base = worldOf(const Position(50500, 7500, 3000));
      base.y = world.surface.heightAt(base.x, base.z);
      final wall = camera.view(size).project(base + Vector3(0, 6, 0))!;

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(gesture.removePointer);
      await gesture.addPointer(location: const Offset(700, 500));
      await gesture.moveTo(wall);
      await tester.pump();
      expect(find.textContaining('HQ · Distance 15 m'), findsOneWidget);

      await tester.tapAt(wall);
      await settle(tester);

      expect(cubit.state.targetId, 'hq-red');
      expect(find.text('Fire at HQ'), findsOneWidget);
      await tester.tap(
        find.widgetWithText(FilledButton, tester.l10n.orderPreviewConfirm),
      );
      await settle(tester);

      expect(host.orders, [const Fire(unitId: 'u-1', targetId: 'hq-red')]);
    });

    testWidgets('close up a tap anywhere on the body of a unit picks it, its '
        'feet included', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);
      await press(tester, 'Fire');
      // As close as the camera goes, the enemy at the middle of the screen.
      (world.cameras.first as TopDownCamera)
        ..target = world.drawn['r-near']!.clone()
        ..distance = 30;
      await tester.pump();

      final view = camera.view(tester.getSize(find.byType(BattleView)));
      final feet = view.project(world.drawn['r-near']!)!;
      // Taller on the screen than the margin of a tap.
      final above = view.project(world.drawn['r-near']! + Vector3(0, 3, 0))!;
      expect((feet - above).distance, greaterThan(28));
      await tester.tapAt(feet);
      await settle(tester);

      expect(cubit.state.targetId, 'r-near');
    });

    testWidgets('M7.17 a tap on the ground sends no order, with or without a '
        'unit selected', (tester) async {
      await play(tester);

      await tester.tapAt(const Offset(100, 250));
      await settle(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);
      await tester.tapAt(const Offset(100, 250));
      await settle(tester);

      expect(host.orders, isEmpty);
      expect(cubit.state.pendingMove, isNull);
      expect(cubit.state.pendingAction, isNull);
      expect(find.text(tester.l10n.moveConfirm), findsNothing);
    });

    testWidgets('M7.5 the answer to an order shows with its own unit only', (
      tester,
    ) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await tester.runAsync(
        () => cubit.run(const BattleActionChosen(UnitAction.fire)),
      );
      await tester.runAsync(
        () => cubit.run(const BattleAimed(AimPoint(unitId: 'r-near'))),
      );
      await tester.runAsync(() => cubit.run(const BattleConfirmed()));
      await settle(tester);
      expect(find.textContaining('fire accepted'), findsOneWidget);

      // The mortar is not the unit that fired.
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('g-1')));
      await settle(tester);
      expect(find.textContaining('fire accepted'), findsNothing);

      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);
      expect(find.textContaining('fire accepted'), findsOneWidget);
    });

    testWidgets('COMBAT-11 the target is named as the target, in orange, and '
        'no unit but it and the selected one', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await tester.runAsync(
        () => cubit.run(const BattleActionChosen(UnitAction.fire)),
      );
      await tester.runAsync(
        () => cubit.run(const BattleAimed(AimPoint(unitId: 'r-near'))),
      );
      await settle(tester);

      final labels = tester
          .widgetList<Text>(
            find.byWidgetPredicate(
              (widget) =>
                  widget.key is ValueKey<String> &&
                  (widget.key! as ValueKey<String>).value.startsWith(
                    'unit-label-',
                  ),
            ),
          )
          .toList();
      expect(labels, hasLength(2));
      String label(String id) =>
          unitLabel(tester.l10n, const BattleNames(), cubit.state.units[id]!);
      final selected = tester.widget<Text>(
        find.byKey(const ValueKey('unit-label-u-1')),
      );
      final target = tester.widget<Text>(
        find.byKey(const ValueKey('unit-label-r-near')),
      );
      expect(selected.data, equals(label('u-1')));
      expect(selected.style?.color, equals(Colors.white));
      expect(target.data, equals(tester.l10n.battleTarget(label('r-near'))));
      expect(target.style?.color, equals(Colors.deepOrangeAccent));
    });

    testWidgets('decision 237 the aiming shows no unseen target: the world '
        'marks the enemy in view and nothing else', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);
      expect(world.aim, isNull);

      await press(tester, 'Fire');

      final targets = world.aim!.targets;
      expect(targets.map((target) => target.id), ['r-near']);
      expect(
        targets.every((target) => cubit.state.units.containsKey(target.id)),
        isTrue,
      );
      expect(world.aim!.rangeM, isNotNull);

      // Giving up the aiming clears the marks.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(world.aim, isNull);
    });

    testWidgets('decision 244 pound sends one FireAtPosition, once confirmed', (
      tester,
    ) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('g-1')));
      await settle(tester);

      await press(tester, 'Pound');
      expect(cubit.state.aiming, UnitAction.pound);
      expect(
        find.textContaining(
          'Pound with ${drawnUnitName('g-1')} (Mortar): choose a place',
        ),
        findsOneWidget,
      );

      // On the ground, clear of the side panel on the right and of the
      // unit's panel below.
      await tester.tapAt(const Offset(100, 250));
      await settle(tester);
      expect(host.orders, isEmpty);
      expect(find.text('Pound this place'), findsOneWidget);
      expect(find.textContaining('Impact zone: 6 m'), findsOneWidget);
      expect(world.aim!.impact, isNotNull);

      await tester.tap(
        find.widgetWithText(FilledButton, tester.l10n.orderPreviewConfirm),
      );
      await settle(tester);

      final order = host.orders.single as FireAtPosition;
      expect(order.unitId, 'g-1');
      expect(host.orders.whereType<Move>(), isEmpty);
      expect(cubit.state.aiming, isNull);
      expect(find.textContaining('fire at position accepted'), findsOneWidget);
    });

    testWidgets('M7.17 Escape cancels the aiming, the preview first', (
      tester,
    ) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('g-1')));
      await settle(tester);
      await press(tester, 'Pound');
      await tester.tapAt(const Offset(100, 250));
      await settle(tester);
      expect(find.text('Pound this place'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.text('Pound this place'), findsNothing);
      expect(cubit.state.aiming, UnitAction.pound);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(cubit.state.aiming, isNull);
      expect(cubit.state.selectedId, 'g-1');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(cubit.state.selectedId, isNull);
      expect(host.orders, isEmpty);
    });

    testWidgets('M7.17 Enter confirms the preview', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('g-1')));
      await settle(tester);
      await press(tester, 'Pound');
      await tester.tapAt(const Offset(100, 250));
      await settle(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);

      expect(host.orders.single, isA<FireAtPosition>());
    });

    testWidgets('COMBAT-06 Fire is off when the unit cannot pay for the '
        'shot, and its tooltip says why', (tester) async {
      host = FakeHost(
        view: SectionView(
          weather: 'clear',
          at: armedView.at,
          section: armedView.section,
          units: [
            blueCommander,
            UnitView(
              unitId: 'u-1',
              unitType: 'soldier',
              sectionId: 's-blue',
              team: 'blue',
              hp: 100,
              maxHp: 100,
              position: blueRifleman.position,
              weapon: 'rifle',
              private: const UnitPrivate(
                sightRangeM: 60,
                place: UnitPlace.deployed,
                ap: ApView(
                  value: 0.5,
                  at: Duration(hours: 1),
                  perHour: 1,
                  max: 30,
                ),
                morale: 100,
                rounds: 10,
                xpEarned: 0,
                xpUnspent: 0,
              ),
            ),
            _near,
          ],
          relics: armedView.relics,
          world: armedView.world,
        ),
      );
      await playOn(tester, host);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);

      final fire = find.byTooltip('Fire: Not enough AP');
      expect(fire, findsOneWidget);
      await tester.tap(fire);
      await settle(tester);

      expect(cubit.state.aiming, isNull);
      expect(host.orders, isEmpty);
    });

    testWidgets(
      'COMBAT-14 aimed fire from first person sends FireAimed with the '
      "camera's direction",
      (tester) async {
        await play(tester);
        await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
        await settle(tester);
        expect(find.byType(AimReticle), findsNothing);

        await press(tester, 'Unit view');
        expect(find.byType(AimReticle), findsOneWidget);
        // Look around a little, so that the aim is not the default one.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await settle(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await settle(tester);
        await settle(tester);
        final forward = camera.forward.clone();

        await press(tester, 'Fire');

        final order = host.orders.single as FireAimed;
        expect(order.unitId, 'u-1');
        expect(order.aim, directionOf(forward));
        expect(order.aim.z, greaterThan(0), reason: 'it looks up a little');
        expect(order.fireTime, greaterThanOrEqualTo(armedView.at));
      },
    );

    testWidgets('M7.5 the world draws the shots the section sees, no more', (
      tester,
    ) async {
      await play(tester);

      await hostSends(
        tester,
        TickUpdate(
          at: armedView.at + const Duration(seconds: 1),
          events: const [
            Attacked(
              attackerId: 'u-1',
              sectionId: 's-blue',
              weapon: 'rifle',
              hit: true,
              impacts: [
                Impact(
                  targetId: 'r-near',
                  targetType: 'soldier',
                  damage: 12,
                  friendly: false,
                  result: ImpactResult.damaged,
                ),
              ],
            ),
          ],
          // A hit by a shooter it does not see, on its commander.
          unseenHits: const [
            UnseenHit(targetId: 'c-1', damage: 5, result: ImpactResult.damaged),
          ],
          // The enemy fires at something unseen.
          fired: const [
            Fired(
              attackerId: 'r-near',
              sectionId: 's-red',
              weapon: 'rifle',
              shots: 2,
            ),
          ],
        ),
      );

      expect(world.shots, [
        const Tracer(
          from: Position(50500, 6000, 3000),
          to: Position(48500, 6000, 3000),
          weapon: 'rifle',
        ),
        const HitMark(
          at: Position(48500, 6000, 3000),
          result: ImpactResult.damaged,
        ),
        const MuzzleFlash(at: Position(48500, 6000, 3000), weapon: 'rifle'),
        const HitMark(
          at: Position(50500, 5500, 3000),
          result: ImpactResult.damaged,
        ),
      ]);
      // The hit on the commander has no shooter: no tracer ends at it, none
      // starts from anywhere else than the units the section sees.
      final tracers = world.shots.whereType<Tracer>();
      expect(
        tracers.map((tracer) => tracer.to),
        isNot(contains(blueCommander.position)),
      );
    });

    testWidgets('M7.5 a rebuild does not draw the same shot twice', (
      tester,
    ) async {
      await play(tester);
      await hostSends(
        tester,
        TickUpdate(
          at: armedView.at + const Duration(seconds: 1),
          unseenHits: const [
            UnseenHit(targetId: 'c-1', damage: 5, result: ImpactResult.damaged),
          ],
        ),
      );
      expect(world.shots, hasLength(1));

      // Selecting, aiming, a frame: the state changes, the shot does not
      // come back.
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);
      await tester.runAsync(
        () => cubit.run(const BattleActionChosen(UnitAction.fire)),
      );
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));

      expect(world.shots, hasLength(1));
    });
  });
}
