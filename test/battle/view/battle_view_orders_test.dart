import 'package:battle_map/battle_map.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_rules/battle_rules.dart' show drawnUnitName;
import 'package:battle_team/alerts/bloc/alerts_bloc.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/data/map_assets.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/battle/effects/bloc/battle_effects_bloc.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:battle_team/battle/widgets/action_icons.dart';
import 'package:battle_team/battle/widgets/relic_pots.dart';
import 'package:battle_team/battle/world/battle_camera.dart';
import 'package:battle_team/battle/world/top_down_camera.dart';
import 'package:battle_team/fog/bloc/fog_bloc.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/settings/cubit/settings_cubit.dart';
import 'package:battle_team/settings/data/key_bindings.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' show Vector3;

import '../../helpers/fake_host.dart';
import '../../helpers/fake_world.dart';
import '../../helpers/helpers.dart';
import '../../helpers/move_previewer.dart';
import '../../helpers/real_battle.dart';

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

SectionView _view({List<RelicView>? relics}) => SectionView(
  weather: 'clear',
  at: armedView.at,
  section: armedView.section,
  units: const [blueCommander, blueRifleman, blueGun, _near],
  relics: relics ?? armedView.relics,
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

  group('$BattleView orders: the unit, then the action, then the place', () {
    late FakeHost host;
    late BattleBloc cubit;
    late FakeWorld world;
    late BattleCamera camera;
    late SettingsCubit settings;

    Future<void> play(
      WidgetTester tester, [
      SectionView? view,
      StraightPlanner? planner,
    ]) async {
      host = FakeHost(view: view ?? _view());
      cubit = (await tester.runAsync(
        () async => realBattleBloc(
          host,
          previewer: testMovePreviewer(planner: planner),
        ),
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
      settings = realSettings();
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
              BlocProvider<SettingsCubit>.value(value: settings),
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

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(() => pumpEventQueue(times: 500));
      await tester.pump();
    }

    /// Where the unit [id] shows on the screen now.
    Offset onScreen(WidgetTester tester, String id) {
      final size = tester.getSize(find.byType(BattleView));
      return camera.view(size).project(world.drawn[id]! + Vector3(0, 3, 0))!;
    }

    /// A right-click at [at].
    Future<void> rightClick(WidgetTester tester, Offset at) async {
      await tester.tapAt(at, buttons: kSecondaryMouseButton);
      await settle(tester);
      // The menu opens with an animation.
      await tester.pumpAndSettle();
    }

    // On the ground, clear of the side panel and of the card of the unit.
    const ground = Offset(100, 250);

    testWidgets("decision 270 a right-click on a teammate's unit selects it, "
        'with no menu and no order', (tester) async {
      const mate = UnitView(
        unitId: 'm-near',
        unitType: 'soldier',
        sectionId: 's-green',
        team: 'blue',
        hp: 100,
        maxHp: 100,
        position: Position(48500, 6000, 3000),
        level: 2,
      );
      await play(
        tester,
        SectionView(
          weather: 'clear',
          at: armedView.at,
          section: armedView.section,
          units: const [blueCommander, blueRifleman, blueGun, mate],
          relics: armedView.relics,
          world: armedView.world,
        ),
      );
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);

      await rightClick(tester, onScreen(tester, 'm-near'));

      expect(cubit.state.selectedId, equals('m-near'));
      expect(find.text(tester.l10n.placeMenuClose), findsNothing);
      expect(find.text(tester.l10n.activeUnitLevel(2)), findsOneWidget);
      expect(host.orders, isEmpty);
    });

    testWidgets('M7.17 a right-click lists what the chosen unit can do at '
        'that place, with the cost of each', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('g-1')));
      await settle(tester);

      await rightClick(tester, ground);

      expect(
        find.text('${drawnUnitName('g-1')} (Mortar) · AP 30'),
        findsOneWidget,
      );
      // The second line is where the press was, the third the ground there.
      expect(
        find.textContaining(RegExp(r'^Position \d+ m, \d+ m$')),
        findsOneWidget,
      );
      expect(find.text('Grass'), findsOneWidget);
      expect(find.text('Go here'), findsOneWidget);
      expect(find.text('Pound here'), findsOneWidget);
      // Both have a cost; the mortar has a capture it cannot do here.
      expect(find.textContaining('AP'), findsWidgets);
      // The mortar has capture and push, with no relic here for either.
      expect(find.text('Capture'), findsOneWidget);
      expect(find.text('Push'), findsOneWidget);
      expect(find.text('No relic here'), findsNWidgets(2));
      expect(find.text(tester.l10n.battleCreditsClose), findsOneWidget);
      expect(host.orders, isEmpty);
    });

    testWidgets('M7.17 the place menu lists the actions possible there: an '
        'enemy under the pointer gives Fire', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);

      await rightClick(tester, onScreen(tester, 'r-near'));

      expect(find.text('Fire at Soldier'), findsOneWidget);
      expect(find.text('Go here'), findsOneWidget);
      expect(find.text('Pound here'), findsNothing);
    });

    testWidgets('M7.17 taking a line aims it there: the preview shows, '
        'nothing is sent until Confirm', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('g-1')));
      await settle(tester);

      await rightClick(tester, ground);
      await tester.tap(find.text('Pound here'));
      await settle(tester);
      await tester.pumpAndSettle();

      expect(cubit.state.aiming, UnitAction.pound);
      expect(find.text('Pound this place'), findsOneWidget);
      expect(host.orders, isEmpty);

      await tester.tap(
        find.widgetWithText(FilledButton, tester.l10n.orderPreviewConfirm),
      );
      await settle(tester);
      expect(host.orders.single, isA<FireAtPosition>());
    });

    testWidgets('M7.17 Go here previews the move with its cost; Confirm '
        'sends it', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);

      await rightClick(tester, ground);
      await tester.tap(find.text('Go here'));
      await settle(tester);
      await tester.pumpAndSettle();

      expect(cubit.state.pendingMove, isNotNull);
      expect(world.path, isNotNull);
      expect(host.orders, isEmpty);
      await tester.tap(find.text(tester.l10n.moveConfirm));
      await settle(tester);
      expect(host.orders.single, isA<Move>());
    });

    group('from the list of what is around the unit', () {
      /// The view with a relic 300 m east of the rifleman, further than its AP
      /// take it.
      Future<void> playAround(WidgetTester tester) async {
        await play(
          tester,
          _view(relics: [relicAt(805, 60)]),
          StraightPlanner(everyCell: true),
        );
        await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
        await settle(tester);
      }

      Future<void> tap(WidgetTester tester, Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await settle(tester);
        await tester.pumpAndSettle();
      }

      Future<void> tabTo(WidgetTester tester, Finder target) async {
        for (var tab = 0; tab < 60; tab++) {
          if (Focus.of(tester.element(target)).hasPrimaryFocus) return;
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
        }
        fail('the keyboard never reached $target');
      }

      /// Tabs to [target] and presses Enter.
      Future<void> reach(WidgetTester tester, Finder target) async {
        await tabTo(tester, target);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await settle(tester);
        await tester.pumpAndSettle();
      }

      testWidgets('an enemy chosen there is fired at, once confirmed', (
        tester,
      ) async {
        await playAround(tester);

        await tap(tester, find.byIcon(surroundingsIcon));
        await tap(tester, find.text('20 m west, x 485, y 60, HP 100 of 100'));
        await tap(tester, find.text('Fire at Soldier'));
        expect(host.orders, isEmpty);
        await tap(
          tester,
          find.widgetWithText(FilledButton, tester.l10n.orderPreviewConfirm),
        );

        expect(
          host.orders.single,
          equals(const Fire(unitId: 'u-1', targetId: 'r-near')),
        );
      });

      testWidgets('a relic too far is gone towards, as far as the AP pay '
          'for, without the mouse', (tester) async {
        await playAround(tester);

        await reach(tester, find.byIcon(surroundingsIcon));
        await reach(tester, find.text('Relic 1'));
        await reach(tester, find.text(tester.l10n.placeMenuTowards('30')));
        expect(host.orders, isEmpty);

        // The preview has the keys: no button to look for.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await settle(tester);

        expect(
          host.orders.single,
          isA<Move>().having((move) => (move.to.x, move.to.y), 'to', (535, 65)),
        );
      });

      testWidgets('Enter on the Cancel of a preview cancels it, and sends '
          'nothing', (tester) async {
        await playAround(tester);
        await reach(tester, find.byIcon(surroundingsIcon));
        await reach(tester, find.text('Relic 1'));
        await reach(tester, find.text(tester.l10n.placeMenuTowards('30')));
        expect(cubit.state.awaitsConfirm, isTrue);

        await reach(tester, find.text(tester.l10n.moveCancel));

        expect(cubit.state.awaitsConfirm, isFalse);
        expect(host.orders, isEmpty);
      });

      testWidgets('the Enter that chose a line, still held, does not confirm '
          'its preview', (tester) async {
        await playAround(tester);
        await reach(tester, find.byIcon(surroundingsIcon));
        await reach(tester, find.text('Relic 1'));
        await tabTo(tester, find.text(tester.l10n.placeMenuTowards('30')));

        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await settle(tester);
        await tester.pumpAndSettle();
        expect(cubit.state.awaitsConfirm, isTrue);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
        await settle(tester);

        expect(host.orders, isEmpty);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      });

      testWidgets('a phone has it too', (tester) async {
        tester.view
          ..physicalSize = const Size(400, 800)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await playAround(tester);

        await tap(tester, find.byIcon(surroundingsIcon));
        await tap(tester, find.text('Relic 1'));

        expect(find.text(tester.l10n.placeMenuTowards('30')), findsOneWidget);
      });
    });

    testWidgets('M7.17 a long press opens the same menu', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('g-1')));
      await settle(tester);

      await tester.longPressAt(ground);
      await settle(tester);
      await tester.pumpAndSettle();

      expect(find.text('Go here'), findsOneWidget);
      expect(find.text('Pound here'), findsOneWidget);
    });

    testWidgets('M7.17 a drag pans the map and opens no menu, and a long '
        'press does not move it: they do not fight over the gesture', (
      tester,
    ) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('g-1')));
      await settle(tester);
      final top = camera as TopDownCamera;
      final before = top.target.clone();

      await tester.dragFrom(ground, const Offset(60, 0));
      await settle(tester);

      expect(find.text('Go here'), findsNothing);
      expect(top.target, isNot(before));

      final panned = top.target.clone();
      await tester.longPressAt(ground);
      await settle(tester);
      await tester.pumpAndSettle();

      expect(find.text('Go here'), findsOneWidget);
      expect(top.target, panned);
    });

    testWidgets('M7.17 Escape closes the menu and a line that is off does '
        'nothing', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);

      await rightClick(tester, ground);
      // The rifleman captures, with no relic here: the line stays, off.
      await tester.tap(find.text('Capture'), warnIfMissed: false);
      await settle(tester);
      await tester.pumpAndSettle();
      expect(find.text('Go here'), findsOneWidget);
      expect(cubit.state.aiming, isNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      await tester.pumpAndSettle();
      expect(find.text('Go here'), findsNothing);
      expect(host.orders, isEmpty);
    });

    testWidgets('M7.17 Close closes the menu', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);

      await rightClick(tester, ground);
      await tester.tap(find.text(tester.l10n.battleCreditsClose));
      await settle(tester);
      await tester.pumpAndSettle();

      expect(find.text('Go here'), findsNothing);
      expect(cubit.state.aiming, isNull);
    });

    testWidgets('M7.17 with no unit selected, a right-click opens nothing', (
      tester,
    ) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected(null)));
      await settle(tester);

      await rightClick(tester, ground);
      await tester.longPressAt(ground);
      await settle(tester);

      expect(find.text('Go here'), findsNothing);
      expect(host.orders, isEmpty);
    });

    testWidgets('M7.17 the sky is no place: no menu', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);

      await rightClick(tester, const Offset(400, 2));

      expect(find.text('Go here'), findsNothing);
    });

    group('the cost under the pointer', () {
      /// A mouse pointer on the screen.
      Future<TestGesture> mouse(WidgetTester tester) async {
        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        addTearDown(gesture.removePointer);
        await gesture.addPointer(location: const Offset(700, 500));
        return gesture;
      }

      testWidgets('M7.17 over an enemy a shot shows its type, its distance and '
          'its cost, and the label goes with the pointer', (tester) async {
        await play(tester);
        await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
        await tester.runAsync(
          () => cubit.run(const BattleActionChosen(UnitAction.fire)),
        );
        await settle(tester);
        final gesture = await mouse(tester);

        await gesture.moveTo(onScreen(tester, 'r-near'));
        await tester.pump();
        expect(
          find.text(
            '${drawnUnitName('r-near')} (Soldier) · Distance 20 m · 5 AP',
          ),
          findsOneWidget,
        );

        // Over the ground there is nothing to fire at.
        await gesture.moveTo(ground);
        await tester.pump();
        expect(find.textContaining('Distance'), findsNothing);

        await gesture.moveTo(onScreen(tester, 'r-near'));
        await tester.pump();
        expect(find.textContaining('Distance'), findsOneWidget);
        await gesture.moveTo(const Offset(790, 590));
        await gesture.removePointer();
        await tester.pump();
        expect(find.textContaining('Distance'), findsNothing);
      });

      testWidgets('M7.17 with Move chosen the ground under the pointer shows '
          'what the move would cost, and a path beyond the AP says why', (
        tester,
      ) async {
        await play(tester);
        await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
        await tester.runAsync(
          () => cubit.run(const BattleActionChosen(UnitAction.move)),
        );
        await settle(tester);
        final gesture = await mouse(tester);

        await gesture.moveTo(ground);
        await tester.pump();

        expect(find.textContaining('AP'), findsWidgets);
        expect(find.textContaining('Distance 10 m · 10 AP'), findsOneWidget);
        expect(host.orders, isEmpty);
        expect(cubit.state.pendingMove, isNull);
      });

      testWidgets(
        'COMBAT-06 a move beyond the AP shows why under the pointer',
        (tester) async {
          await play(
            tester,
            SectionView(
              weather: 'clear',
              at: armedView.at,
              section: armedView.section,
              units: [
                blueCommander,
                ownUnit('u-1', x: 505, y: 60, ap: 5),
                _near,
              ],
              relics: armedView.relics,
              world: armedView.world,
            ),
          );
          await tester.runAsync(
            () => cubit.run(const BattleUnitSelected('u-1')),
          );
          await tester.runAsync(
            () => cubit.run(const BattleActionChosen(UnitAction.move)),
          );
          await settle(tester);
          final gesture = await mouse(tester);

          await gesture.moveTo(ground);
          await tester.pump();

          expect(find.textContaining('10 AP · Not enough AP'), findsOneWidget);
        },
      );

      testWidgets('M7.17 a small move of the pointer does not ask again, and '
          'a preview waiting for its confirmation shows no hint', (
        tester,
      ) async {
        await play(tester);
        await tester.runAsync(() => cubit.run(const BattleUnitSelected('g-1')));
        await tester.runAsync(
          () => cubit.run(const BattleActionChosen(UnitAction.pound)),
        );
        await settle(tester);
        final gesture = await mouse(tester);

        await gesture.moveTo(ground);
        await tester.pump();
        expect(find.textContaining('Distance'), findsOneWidget);
        await gesture.moveTo(ground + const Offset(2, 1));
        await tester.pump();
        expect(find.textContaining('Distance'), findsOneWidget);

        await tester.tapAt(ground);
        await settle(tester);
        expect(find.text('Pound this place'), findsOneWidget);
        // The card of the preview says the distance; the hint gives way to it
        // at once, and adds no second when the pointer moves.
        expect(find.textContaining('Distance'), findsOneWidget);
        await gesture.moveTo(ground + const Offset(40, 40));
        await tester.pump();
        expect(find.textContaining('Distance'), findsOneWidget);
      });

      testWidgets('M7.17 nothing aimed, nothing under the pointer', (
        tester,
      ) async {
        await play(tester);
        await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
        await settle(tester);
        final gesture = await mouse(tester);

        await gesture.moveTo(ground);
        await tester.pump();

        expect(find.textContaining('Distance'), findsNothing);
      });

      testWidgets('RELIC-05 over a relic a capture shows its cost, or why it '
          'is refused', (tester) async {
        await play(tester, _view(relics: [relicAt(505, 62)]));
        await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
        await tester.runAsync(
          () => cubit.run(const BattleActionChosen(UnitAction.capture)),
        );
        await settle(tester);
        final gesture = await mouse(tester);
        final size = tester.getSize(find.byType(BattleView));
        final relic = world.surface.heightAt(505, 62);
        final at = camera
            .view(size)
            .project(Vector3(505, relic, 62) + Vector3(0, 3, 0))!;

        await gesture.moveTo(at);
        await tester.pump();

        expect(find.textContaining('Distance'), findsOneWidget);
        expect(find.textContaining('5 AP'), findsOneWidget);
      });
    });

    testWidgets('M7.17 the banner of the aiming says what to choose, and '
        'which key gives up', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await settle(tester);
      expect(find.textContaining('with Soldier'), findsNothing);

      await tester.tap(find.byTooltip('Move'));
      await settle(tester);
      expect(
        find.text(
          'Move with ${drawnUnitName('u-1')} (Soldier): choose a place',
        ),
        findsOneWidget,
      );
      expect(find.text('Escape to cancel'), findsOneWidget);

      await settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.textContaining('with Soldier'), findsNothing);

      // The player's own key shows.
      await settings.rebind(BattleCommand.back, LogicalKeyboardKey.keyB);
      await tester.tap(find.byTooltip('Fire'));
      await settle(tester);
      expect(find.text('B to cancel'), findsOneWidget);
    });

    testWidgets('M7.17 with Fire chosen, a tap on an enemy prepares the shot '
        'and a tap on the ground prepares nothing', (tester) async {
      await play(tester);
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await tester.runAsync(
        () => cubit.run(const BattleActionChosen(UnitAction.fire)),
      );
      await settle(tester);

      await tester.tapAt(ground);
      await settle(tester);
      expect(cubit.state.pendingAction, isNull);

      await tester.tapAt(onScreen(tester, 'r-near'));
      await settle(tester);
      expect(cubit.state.pendingAction, isNotNull);
      expect(host.orders, isEmpty);
    });

    testWidgets('RELIC-05 with Capture chosen, a tap on a relic prepares the '
        'capture; the ground prepares nothing', (tester) async {
      await play(tester, _view(relics: [relicAt(505, 62)]));
      await tester.runAsync(() => cubit.run(const BattleUnitSelected('u-1')));
      await tester.runAsync(
        () => cubit.run(const BattleActionChosen(UnitAction.capture)),
      );
      await settle(tester);

      await tester.tapAt(ground);
      await settle(tester);
      expect(cubit.state.pendingAction, isNull);
      expect(world.aim!.targets.map((target) => target.id), ['relic-1']);

      final size = tester.getSize(find.byType(BattleView));
      final relic = world.surface.heightAt(505, 62);
      final at = camera
          .view(size)
          .project(Vector3(505, relic, 62) + Vector3(0, 3, 0))!;
      await tester.tapAt(at);
      await settle(tester);

      expect(cubit.state.pendingAction?.targetId, 'relic-1');
      expect(find.text('Capture relic-1'), findsOneWidget);
      expect(host.orders, isEmpty);
    });
  });

  group('$BattleView capture pots', () {
    testWidgets('decision 237 the capture pot shows to its team only: the '
        'pot the host sent shows, a relic with none shows nothing', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final host = FakeHost(
        view: _view(
          relics: [
            relicAt(505, 62, capture: const CaptureView(ap: 25, potAp: 50)),
            // Another team may be capturing this one: the host tells this
            // team nothing, and nothing shows.
            relicAt(520, 62, id: 'relic-2'),
          ],
        ),
      );
      final cubit = (await tester.runAsync(() async => realBattleBloc(host)))!;
      final storage = realStorageBloc(cubit);
      final fog = realFogBloc(cubit);
      final alerts = realAlertsBloc(cubit);
      final effects = realEffectsBloc(cubit);
      closeAfter(effects);
      closeAfter(storage);
      closeAfter(fog);
      closeAfter(alerts);
      addTearDown(cubit.close);
      // The real blocs follow the view before it comes.
      await tester.pump();
      await tester.runAsync(() async {
        await cubit.run(const BattleSubscriptionRequested());
        await pumpEventQueue(times: 500);
      });
      final world = FakeWorld(map);
      late void Function(double) tick;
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
              sceneBuilder: (_, _, _, onTick) {
                tick = onTick;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      // A frame of the scene: the labels are drawn once the view knows its
      // size.
      tick(0.1);
      await tester.pump();

      expect(find.byType(RelicPotLabels), findsOneWidget);
      expect(find.text('25'), findsOneWidget);
      expect(find.bySemanticsLabel('Capture pot of relic-1'), findsOneWidget);
      expect(find.bySemanticsLabel('Capture pot of relic-2'), findsNothing);
      handle.dispose();
    });
  });
}
