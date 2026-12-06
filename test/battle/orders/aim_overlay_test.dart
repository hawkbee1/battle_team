import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/orders/aim_overlay.dart';
import 'package:battle_team/battle/orders/order_planner.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/helpers.dart';
import '../../helpers/move_previewer.dart';

void main() {
  late OrderPreCheck preCheck;
  late OrderPlanner planner;

  setUpAll(() {
    preCheck = testPreCheck();
    planner = OrderPlanner(preCheck);
  });

  AimOverlay? overlay(
    UnitView unit,
    UnitAction action, {
    Iterable<UnitView> units = const [],
    Iterable<RelicView> relics = const [],
    double? ap = 30,
    MovePreviewer? previewer,
    PendingAction? pending,
  }) => AimOverlay.of(
    unit: unit,
    action: action,
    preCheck: preCheck,
    planner: planner,
    time: unitsNow,
    ap: ap,
    units: units,
    relics: relics,
    previewer: previewer,
    pending: pending,
  );

  group(AimOverlay, () {
    test(
      'COMBAT-06 a move shows how far the AP take the unit on flat ground',
      () {
        final unit = ownUnit('u-1');
        final perMetre = testMovePreviewer().units.unitTypes['soldier']!;
        expect(perMetre, isNotNull);

        final shown = overlay(
          unit,
          UnitAction.move,
          previewer: testMovePreviewer(),
          ap: 30,
        )!;

        // A soldier pays 1 AP a metre on flat grass.
        expect(shown.reachM, 30);
        expect(shown.center, unit.position);
        expect(shown.rangeM, isNull);
      },
    );

    test('a move with no AP known, no previewer or no type shows no reach', () {
      final unit = ownUnit('u-1');

      expect(
        overlay(
          unit,
          UnitAction.move,
          previewer: testMovePreviewer(),
          ap: null,
        )!.reachM,
        isNull,
      );
      expect(overlay(unit, UnitAction.move)!.reachM, isNull);
      expect(
        overlay(
          ownUnit('u-1', type: 'ufo'),
          UnitAction.move,
          previewer: testMovePreviewer(),
        )!.reachM,
        isNull,
      );
    });

    test('COMBAT-11 a shot shows the weapon range and the enemies it can '
        'reach, seen ones only', () {
      final shooter = ownUnit('u-1');
      final near = redUnit('r-1');
      final far = redUnit('r-2', x: 100 + 500);

      final shown = overlay(
        shooter,
        UnitAction.fire,
        units: [
          shooter,
          near,
          far,
          ownUnit('f-1', x: 120),
          // An ally, of another section of the team: no target (decision
          // 247).
          ownUnit('a-1', x: 130, sectionId: 's-green'),
        ],
      )!;

      expect(shown.rangeM, preCheck.weaponType('rifle')!.rangeM);
      expect(shown.targets.map((target) => target.id), ['r-1']);
      expect(shown.targets.single.position, near.position);
    });

    test('decision 237 the aiming shows no unseen target: an enemy the '
        'section does not see is not in the view, so it is not marked', () {
      final shooter = ownUnit('u-1');
      // The view holds the shooter and nothing else: an enemy out of sight
      // is not in it, and the overlay can name nothing of it.
      final shown = overlay(shooter, UnitAction.fire, units: [shooter])!;

      expect(shown.targets, isEmpty);
    });

    test('COMBAT-11 an enemy that left the field is no target', () {
      final shooter = ownUnit('u-1');
      final gone = redUnit('r-1').copyOffField();

      expect(
        overlay(shooter, UnitAction.fire, units: [shooter, gone])!.targets,
        isEmpty,
      );
    });

    test('decision 244 a pound shows its range and, once aimed, its impact '
        'zone', () {
      final gun = ownUnit('g-1', type: 'mortar', weapon: 'mortar', rounds: 1);
      final at = Position.metres(300, 100, 0);
      final pending = planner.plan(
        unit: gun,
        action: UnitAction.pound,
        time: unitsNow,
        place: at,
      );

      final aiming = overlay(gun, UnitAction.pound)!;
      final aimed = overlay(gun, UnitAction.pound, pending: pending)!;

      expect(aiming.rangeM, preCheck.weaponType('mortar')!.rangeM);
      expect(aiming.impact, isNull);
      expect(aimed.impact, at);
      expect(aimed.impactRadiusM, preCheck.weaponType('mortar')!.splashRadiusM);
    });

    test('RELIC-05 a capture marks the relics the unit can add to', () {
      final unit = ownUnit('u-1');
      final near = relicAt(110, 100);
      final far = relicAt(900, 900, id: 'relic-2');

      final shown = overlay(unit, UnitAction.capture, relics: [near, far])!;

      expect(shown.rangeM, preCheck.capture.radiusM);
      expect(shown.targets.map((target) => target.id), ['relic-1']);
    });

    test('RELIC-24 a push marks only the relics of the own team within the '
        'radius', () {
      final unit = ownUnit('u-1');

      final shown = overlay(
        unit,
        UnitAction.push,
        relics: [
          relicAt(110, 100, owner: 'blue'),
          relicAt(110, 110, id: 'relic-2', owner: 'red'),
        ],
      )!;

      expect(shown.targets.map((target) => target.id), ['relic-1']);
    });

    test('UNIT-35 a heal and a repair mark the other friends of the view', () {
      final medic = ownUnit('m-1', type: 'medic');
      final friend = ownUnit('f-1', x: 120);

      final shown = overlay(
        medic,
        UnitAction.heal,
        units: [medic, friend, redUnit('r-1')],
      )!;

      expect(shown.targets.map((target) => target.id), ['f-1']);
    });

    test(
      'an action that is not aimed, or a unit off the field, shows nothing',
      () {
        expect(overlay(ownUnit('u-1'), UnitAction.observe), isNull);
        expect(overlay(ownUnit('u-1'), UnitAction.view), isNull);
        expect(
          overlay(ownUnit('u-1', place: UnitPlace.stored), UnitAction.move),
          isNull,
        );
      },
    );
  });
}

extension on UnitView {
  UnitView copyOffField() => UnitView(
    unitId: unitId,
    unitType: unitType,
    sectionId: sectionId,
    team: team,
    hp: hp,
    maxHp: maxHp,
  );
}
