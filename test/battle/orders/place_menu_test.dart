import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/orders/order_planner.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/helpers.dart';
import '../../helpers/move_previewer.dart';

void main() {
  late OrderPreCheck preCheck;
  late PlaceMenu menu;
  late PlaceMenu blindMenu;

  setUpAll(() {
    preCheck = testPreCheck();
    final planner = OrderPlanner(preCheck);
    menu = PlaceMenu(planner: planner, previewer: testMovePreviewer());
    blindMenu = PlaceMenu(planner: planner);
  });

  List<PlaceOption> optionsOf(
    UnitView unit,
    Position place, {
    UnitView? unitAt,
    UnitView? enemyAt,
    RelicView? relicAt,
    Iterable<UnitAction> actions = const [],
    PlaceMenu? by,
  }) => (by ?? menu).options(
    unit: unit,
    place: place,
    time: unitsNow,
    seen: [unit, ?unitAt],
    unitAt: unitAt,
    enemyAt: enemyAt,
    relicAt: relicAt,
    actions: actions,
  );

  PlaceOption option(List<PlaceOption> options, UnitAction action) =>
      options.firstWhere((option) => option.action == action);

  group(PlaceMenu, () {
    test('M7.17 the place menu lists the actions possible there: move, with '
        'its cost', () {
      final options = optionsOf(ownUnit('u-1'), Position.metres(120, 100, 0));

      expect(options.map((option) => option.action), [UnitAction.move]);
      final move = options.single;
      expect(move.isOn, isTrue);
      // The test planner walks one 10 m step to any other cell.
      expect(move.costAp, 10);
      expect(move.point.place, Position.metres(120, 100, 0));
    });

    test('COMBAT-06 a move beyond the AP stays in the menu, off, with its '
        'cost', () {
      final options = optionsOf(
        ownUnit('u-1', ap: 5),
        Position.metres(120, 100, 0),
      );

      expect(options.single.refusal, 'not_enough_ap');
      expect(options.single.costAp, 10);
      expect(options.single.isOn, isFalse);
    });

    test('a move the client cannot price has no cost', () {
      final options = optionsOf(
        ownUnit('u-1'),
        Position.metres(120, 100, 0),
        by: blindMenu,
      );

      expect(options.single.costAp, isNull);
      expect(options.single.refusal, isNull);
    });

    group('with the way towards the place', () {
      late PlaceMenu onEveryCell;

      setUp(
        () => onEveryCell = PlaceMenu(
          planner: OrderPlanner(preCheck),
          previewer: testMovePreviewer(
            planner: StraightPlanner(everyCell: true),
          ),
        ),
      );

      List<PlaceOption> options(
        UnitView unit,
        Position place, {
        bool towards = true,
        Iterable<UnitView> seen = const [],
      }) => onEveryCell.options(
        unit: unit,
        place: place,
        time: unitsNow,
        seen: seen,
        towards: towards,
      );

      test('COMBAT-06 a place too far for the AP has the move as near to it '
          'as they pay for, and how far that is', () {
        final [whole, nearer] = options(
          ownUnit('u-1', x: 105, y: 105, ap: 35),
          Position.metres(205, 105, 0),
        );

        expect(whole.refusal, equals('not_enough_ap'));
        expect(
          nearer,
          equals(
            PlaceOption(
              action: UnitAction.move,
              point: AimPoint(place: Position.metres(135, 105, 0)),
              costAp: 30,
              towardsM: 30,
            ),
          ),
        );
      });

      test('MAP-50 a taken place has the move to the place before it', () {
        final [whole, nearer] = options(
          ownUnit('u-1', x: 105, y: 105),
          Position.metres(125, 105, 0),
          seen: [
            for (var i = 0; i < 3; i++)
              redUnit('t-$i', type: 'tank', x: 125, y: 105),
          ],
        );

        expect(whole.refusal, equals('occupied'));
        expect(nearer.point.place, equals(Position.metres(115, 105, 0)));
      });

      test('a place the unit can go to needs no other move', () {
        final only = options(
          ownUnit('u-1', x: 105, y: 105),
          Position.metres(125, 105, 0),
        ).single;

        expect(only.isOn, isTrue);
        expect(only.towardsM, isNull);
      });

      test('a place no way leads to has none, nor one with no AP', () {
        expect(
          options(ownUnit('u-1'), const Position(-1, 0, 0)).single.refusal,
          equals('off_map'),
        );
        expect(
          options(ownUnit('u-1', ap: 0), Position.metres(205, 105, 0)),
          hasLength(1),
        );
      });

      test('the menu of a press does not ask for it', () {
        expect(
          options(
            ownUnit('u-1', x: 105, y: 105),
            Position.metres(905, 105, 0),
            towards: false,
          ),
          hasLength(1),
        );
      });
    });

    test('decision 244 the mortar pounds a place: one line, with its cost', () {
      final gun = ownUnit('g-1', type: 'mortar', weapon: 'mortar', rounds: 1);
      final place = Position.metres(300, 100, 0);

      final options = optionsOf(
        gun,
        place,
        actions: [UnitAction.pound, UnitAction.fire],
      );

      final pound = option(options, UnitAction.pound);
      expect(pound.point.place, place);
      expect(pound.costAp, preCheck.weaponType('mortar')!.apPerShot);
      expect(pound.isOn, isTrue);
      // Nothing to fire at there: no Fire line.
      expect(
        options.map((option) => option.action),
        isNot(contains(UnitAction.fire)),
      );
    });

    test('COMBAT-11 an enemy at the place gives a Fire line, off when out of '
        'range', () {
      final shooter = ownUnit('u-1');

      final near = optionsOf(
        shooter,
        Position.metres(120, 100, 0),
        unitAt: redUnit('r-1'),
        actions: [UnitAction.fire],
      );
      final far = optionsOf(
        shooter,
        Position.metres(700, 100, 0),
        unitAt: redUnit('r-1', x: 700),
        actions: [UnitAction.fire],
      );

      expect(option(near, UnitAction.fire).point.unitId, 'r-1');
      expect(option(near, UnitAction.fire).targetType, 'soldier');
      expect(option(near, UnitAction.fire).isOn, isTrue);
      expect(option(far, UnitAction.fire).refusal, 'out_of_range');
    });

    test('COMBAT-15 an enemy HQ at the place gives a Fire line at the HQ', () {
      final options = optionsOf(
        ownUnit('u-1'),
        Position.metres(200, 100, 0),
        enemyAt: hqUnit('red'),
        actions: [UnitAction.fire],
      );
      final own = optionsOf(
        ownUnit('u-1'),
        Position.metres(200, 100, 0),
        unitAt: hqUnit('blue'),
        actions: [UnitAction.fire],
      );

      expect(option(options, UnitAction.fire).point.unitId, 'hq-red');
      expect(option(options, UnitAction.fire).targetType, 'hq');
      expect(own.map((option) => option.action), [UnitAction.move]);
    });

    test('decision 247 an enemy beside a friend still gives a Fire line', () {
      final options = optionsOf(
        ownUnit('u-1'),
        Position.metres(200, 100, 0),
        unitAt: ownUnit('f-1', x: 200),
        enemyAt: redUnit('r-1'),
        actions: [UnitAction.fire],
      );

      expect(option(options, UnitAction.fire).point.unitId, 'r-1');
    });

    test('decision 247 a unit of the own team at the place, of the section or '
        'an ally, is no target to fire at', () {
      for (final friend in [
        ownUnit('f-1', x: 150),
        ownUnit('a-1', x: 150, sectionId: 's-green'),
      ]) {
        final options = optionsOf(
          ownUnit('u-1'),
          Position.metres(150, 100, 0),
          unitAt: friend,
          actions: [UnitAction.fire],
        );

        expect(options.map((option) => option.action), [UnitAction.move]);
      }
    });

    test('UNIT-35 a friend at the place gives a Heal line', () {
      final medic = ownUnit('m-1', type: 'medic');

      final options = optionsOf(
        medic,
        Position.metres(110, 100, 0),
        unitAt: ownUnit('f-1', x: 110),
        actions: [UnitAction.heal],
      );

      expect(option(options, UnitAction.heal).point.unitId, 'f-1');
      expect(option(options, UnitAction.heal).isOn, isTrue);
    });

    test('RELIC-05 a relic at the place gives a Capture line; with none, the '
        'line stays, off, and says so', () {
      final unit = ownUnit('u-1');
      final place = Position.metres(110, 100, 0);

      final withRelic = optionsOf(
        unit,
        place,
        relicAt: relicAt(110, 100),
        actions: [UnitAction.capture, UnitAction.push],
      );
      final without = optionsOf(
        unit,
        place,
        actions: [UnitAction.capture, UnitAction.push],
      );

      expect(option(withRelic, UnitAction.capture).point.relicId, 'relic-1');
      expect(option(withRelic, UnitAction.capture).isOn, isTrue);
      // Not the team's relic: pushing it is refused.
      expect(option(withRelic, UnitAction.push).refusal, 'not_owner');
      expect(option(without, UnitAction.capture).refusal, noRelicHereCode);
      expect(option(without, UnitAction.capture).point, const AimPoint());
    });

    test('an action the place has nothing for gives no line', () {
      final options = optionsOf(
        ownUnit('u-1'),
        Position.metres(120, 100, 0),
        actions: [UnitAction.repair, UnitAction.observe, UnitAction.view],
      );

      expect(options.map((option) => option.action), [UnitAction.move]);
    });

    test('a unit off the field has no menu', () {
      expect(
        optionsOf(
          ownUnit('u-1', place: UnitPlace.stored),
          Position.metres(120, 100, 0),
        ),
        isEmpty,
      );
    });
  });
}
