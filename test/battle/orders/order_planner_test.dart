import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/orders/order_planner.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/helpers.dart';

void main() {
  late OrderPreCheck preCheck;
  late OrderPlanner planner;

  setUpAll(() {
    preCheck = testPreCheck();
    planner = OrderPlanner(preCheck);
  });

  PendingAction? plan(
    UnitView unit,
    UnitAction action, {
    UnitView? target,
    RelicView? relic,
    Position? place,
  }) => planner.plan(
    unit: unit,
    action: action,
    time: unitsNow,
    target: target,
    relic: relic,
    place: place,
  );

  group(OrderPlanner, () {
    test('COMBAT-11 a shot at a seen enemy is a Fire with its distance and '
        'cost', () {
      final pending = plan(
        ownUnit('u-1'),
        UnitAction.fire,
        target: redUnit('r-1'),
      );

      expect(pending!.order, const Fire(unitId: 'u-1', targetId: 'r-1'));
      expect(pending.targetId, 'r-1');
      expect(pending.distanceM, 100);
      expect(pending.costAp, preCheck.weaponType('rifle')!.apPerShot);
      expect(pending.isAllowed, isTrue);
    });

    test('COMBAT-15 a shot at a seen enemy HQ is a Fire at its ID', () {
      final pending = planner.plan(
        unit: ownUnit('u-1'),
        action: UnitAction.fire,
        time: unitsNow,
        target: hqUnit('red'),
      );

      expect(pending!.order, const Fire(unitId: 'u-1', targetId: 'hq-red'));
      expect(pending.targetId, 'hq-red');
      expect(pending.place, Position.metres(200, 100, 0));
      expect(pending.costAp, preCheck.weaponType('rifle')!.apPerShot);
      expect(pending.isAllowed, isTrue);
    });

    test(
      'COMBAT-11 a shot beyond the range carries the refusal of the host',
      () {
        final far = redUnit('r-1', x: 100 + 500);

        expect(
          plan(ownUnit('u-1'), UnitAction.fire, target: far)!.refusal,
          'out_of_range',
        );
      },
    );

    test(
      'decision 244 a pound is one FireAtPosition, with its impact zone',
      () {
        final gun = ownUnit('g-1', type: 'mortar', weapon: 'mortar', rounds: 1);
        final at = Position.metres(300, 100, 0);

        final pending = plan(gun, UnitAction.pound, place: at)!;

        expect(pending.order, FireAtPosition(unitId: 'g-1', target: at));
        expect(pending.place, at);
        expect(
          pending.impactRadiusM,
          preCheck.weaponType('mortar')!.splashRadiusM,
        );
        expect(pending.costAp, preCheck.weaponType('mortar')!.apPerShot);
        expect(pending.isAllowed, isTrue);
      },
    );

    test('COMBAT-12 a pound beyond the range, or with a weapon that does not '
        'pound, is refused', () {
      final gun = ownUnit('g-1', type: 'mortar', weapon: 'mortar', rounds: 1);

      expect(
        plan(
          gun,
          UnitAction.pound,
          place: Position.metres(1500, 100, 0),
        )!.refusal,
        'out_of_range',
      );
      expect(
        plan(
          ownUnit('u-1'),
          UnitAction.pound,
          place: Position.metres(150, 100, 0),
        )!.refusal,
        'not_indirect',
      );
    });

    test('RELIC-05 a capture is a Capture of the relic, priced from the '
        'plan', () {
      final relic = relicAt(110, 100);

      final pending = plan(ownUnit('u-1'), UnitAction.capture, relic: relic)!;

      expect(pending.order, const Capture(unitId: 'u-1', relicId: 'relic-1'));
      expect(pending.costAp, preCheck.capture.contributionAp);
      expect(pending.isAllowed, isTrue);
    });

    test(
      'RELIC-05 a relic out of the radius, or of the own team, is refused',
      () {
        expect(
          plan(
            ownUnit('u-1'),
            UnitAction.capture,
            relic: relicAt(500, 100),
          )!.refusal,
          'outside_radius',
        );
        expect(
          plan(
            ownUnit('u-1'),
            UnitAction.capture,
            relic: relicAt(110, 100, owner: 'blue'),
          )!.refusal,
          'already_owned',
        );
      },
    );

    test('RELIC-24 a push is a Push of the own team relic within the '
        'radius', () {
      final mine = relicAt(110, 100, owner: 'blue');

      final pending = plan(ownUnit('u-1'), UnitAction.push, relic: mine)!;

      expect(pending.order, const Push(unitId: 'u-1', relicId: 'relic-1'));
      expect(pending.costAp, preCheck.combat.push.contributionAp);
      expect(pending.isAllowed, isTrue);
    });

    test('RELIC-19 a push of a relic that is not of the team, or out of the '
        'radius, or beyond the AP, is refused in the order of the host', () {
      expect(
        plan(
          ownUnit('u-1'),
          UnitAction.push,
          relic: relicAt(110, 100),
        )!.refusal,
        'not_owner',
      );
      expect(
        plan(
          ownUnit('u-1'),
          UnitAction.push,
          relic: relicAt(500, 100, owner: 'blue'),
        )!.refusal,
        'outside_radius',
      );
      expect(
        plan(
          ownUnit('u-1', ap: 0),
          UnitAction.push,
          relic: relicAt(110, 100, owner: 'blue'),
        )!.refusal,
        'not_enough_ap',
      );
    });

    test('UNIT-35 UNIT-33 a heal and a repair go to a friend, and only a '
        'friend', () {
      final friend = ownUnit('f-1', x: 110);
      final medic = ownUnit('m-1', type: 'medic');
      final engineer = ownUnit('e-1', type: 'engineer');

      expect(
        plan(medic, UnitAction.heal, target: friend)!.order,
        const Heal(unitId: 'm-1', targetId: 'f-1'),
      );
      expect(
        plan(engineer, UnitAction.repair, target: friend)!.order,
        const Repair(unitId: 'e-1', targetId: 'f-1'),
      );
      expect(plan(medic, UnitAction.heal, target: friend)!.isAllowed, isTrue);
      expect(
        plan(medic, UnitAction.heal, target: redUnit('r-1', x: 110))!.refusal,
        'target_not_friendly',
      );
      expect(
        plan(engineer, UnitAction.repair, target: redUnit('r-1'))!.refusal,
        'target_not_friendly',
      );
      // HQ-50 a heal reaches heal_range_m only.
      expect(
        plan(medic, UnitAction.heal, target: redUnit('r-1', x: 200))!.refusal,
        'too_far',
      );
      expect(
        plan(ownUnit('u-1'), UnitAction.heal, target: friend)!.refusal,
        'not_in_actions',
      );
    });

    test('decision 139 the HQ is never healed nor repaired', () {
      final hq = UnitView(
        sectionId: null,
        unitId: 'hq-blue',
        unitType: 'hq',
        team: 'blue',
        hp: 100,
        maxHp: 200,
        position: Position.metres(110, 100, 0),
      );

      expect(
        plan(
          ownUnit('m-1', type: 'medic'),
          UnitAction.heal,
          target: hq,
        )!.refusal,
        'target_not_healable',
      );
      expect(
        plan(
          ownUnit('e-1', type: 'engineer'),
          UnitAction.repair,
          target: hq,
        )!.refusal,
        'target_not_healable',
      );
    });

    test('UNIT-34 an observation needs no target and has its cost', () {
      final scout = ownUnit('s-1', type: 'scout');

      final pending = plan(scout, UnitAction.observe)!;

      expect(pending.order, const Observe(unitId: 's-1'));
      expect(pending.place, isNull);
      expect(
        pending.costAp,
        preCheck.units.unitTypes['scout']!.role.observe!.ap,
      );
      expect(pending.isAllowed, isTrue);
    });

    test('an action that was not given what it asks for plans nothing', () {
      final unit = ownUnit('u-1');

      expect(plan(unit, UnitAction.fire), isNull);
      expect(plan(unit, UnitAction.pound), isNull);
      expect(plan(unit, UnitAction.capture), isNull);
      expect(plan(unit, UnitAction.heal), isNull);
      expect(
        plan(unit, UnitAction.move, place: Position.metres(1, 1, 0)),
        isNull,
      );
      expect(
        plan(ownUnit('u-1', place: UnitPlace.stored), UnitAction.observe),
        isNull,
      );
    });
  });
}
