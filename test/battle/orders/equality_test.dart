import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/orders/action_bar.dart';
import 'package:battle_team/battle/orders/aim_hint.dart';
import 'package:battle_team/battle/orders/aim_overlay.dart';
import 'package:battle_team/battle/orders/order_planner.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/relic_pot.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the values of the orders model', () {
    test('an action slot is equal to the same action and refusal', () {
      const slot = ActionSlot(UnitAction.fire, 'not_enough_ap');

      expect(slot, const ActionSlot(UnitAction.fire, 'not_enough_ap'));
      expect(slot, isNot(const ActionSlot(UnitAction.fire)));
      expect(slot, isNot(const ActionSlot(UnitAction.move, 'not_enough_ap')));
      expect(slot.isOn, isFalse);
      expect(const ActionSlot(UnitAction.move).isOn, isTrue);
    });

    test('a pending action is equal to the same order, target and cost', () {
      const pending = PendingAction(
        action: UnitAction.capture,
        unitId: 'u-1',
        order: Capture(unitId: 'u-1', relicId: 'relic-1'),
        targetId: 'relic-1',
        costAp: 5,
      );

      expect(
        pending,
        const PendingAction(
          action: UnitAction.capture,
          unitId: 'u-1',
          order: Capture(unitId: 'u-1', relicId: 'relic-1'),
          targetId: 'relic-1',
          costAp: 5,
        ),
      );
      expect(
        pending,
        isNot(
          const PendingAction(
            action: UnitAction.capture,
            unitId: 'u-1',
            order: Capture(unitId: 'u-1', relicId: 'relic-1'),
            targetId: 'relic-1',
            costAp: 5,
            refusal: 'outside_radius',
          ),
        ),
      );
      expect(pending.isAllowed, isTrue);
    });

    test('an aim point and a place option are equal to the same ones', () {
      const point = AimPoint(unitId: 'u-1');
      const option = PlaceOption(
        action: UnitAction.fire,
        point: point,
        costAp: 2,
        targetType: 'soldier',
      );

      expect(point, const AimPoint(unitId: 'u-1'));
      expect(point, isNot(const AimPoint(relicId: 'u-1')));
      expect(
        option,
        const PlaceOption(
          action: UnitAction.fire,
          point: AimPoint(unitId: 'u-1'),
          costAp: 2,
          targetType: 'soldier',
        ),
      );
      expect(
        option,
        isNot(
          const PlaceOption(
            action: UnitAction.fire,
            point: AimPoint(unitId: 'u-1'),
            costAp: 2,
            targetType: 'soldier',
            refusal: 'out_of_range',
          ),
        ),
      );
    });

    test('an overlay is equal to the same range, reach and targets', () {
      const overlay = AimOverlay(
        action: UnitAction.fire,
        center: Position(0, 0, 0),
        rangeM: 400,
        targets: [AimTarget('r-1', Position(1, 1, 1))],
        impact: Position(2, 2, 2),
        impactRadiusM: 6,
      );

      expect(
        overlay,
        const AimOverlay(
          action: UnitAction.fire,
          center: Position(0, 0, 0),
          rangeM: 400,
          targets: [AimTarget('r-1', Position(1, 1, 1))],
          impact: Position(2, 2, 2),
          impactRadiusM: 6,
        ),
      );
      expect(
        overlay,
        isNot(
          const AimOverlay(
            action: UnitAction.fire,
            center: Position(0, 0, 0),
            rangeM: 400,
            targets: [AimTarget('r-2', Position(1, 1, 1))],
          ),
        ),
      );
    });

    test('a hint differs by the unit under the pointer', () {
      expect(
        const AimHint(costAp: 2, targetId: 'r-1', targetType: 'soldier'),
        isNot(const AimHint(costAp: 2, targetId: 'r-2', targetType: 'soldier')),
      );
    });

    test('a hint is equal to the same cost, distance, type and refusal', () {
      const hint = AimHint(costAp: 2, distanceM: 20, targetType: 'soldier');

      expect(
        hint,
        const AimHint(costAp: 2, distanceM: 20, targetType: 'soldier'),
      );
      expect(
        hint,
        isNot(
          const AimHint(
            costAp: 2,
            distanceM: 20,
            targetType: 'soldier',
            refusal: 'out_of_range',
          ),
        ),
      );
    });

    test('a relic pot is equal to the same pot', () {
      const pot = RelicPot(
        relicId: 'relic-1',
        position: Position(0, 0, 0),
        ap: 5,
        potAp: 50,
        ordersLeft: 9,
        radiusM: 30,
        ownUnitsNear: 1,
        enemiesNear: 0,
      );

      expect(
        pot,
        const RelicPot(
          relicId: 'relic-1',
          position: Position(0, 0, 0),
          ap: 5,
          potAp: 50,
          ordersLeft: 9,
          radiusM: 30,
          ownUnitsNear: 1,
          enemiesNear: 0,
        ),
      );
      expect(
        pot,
        isNot(
          const RelicPot(
            relicId: 'relic-1',
            position: Position(0, 0, 0),
            ap: 10,
            potAp: 50,
            ordersLeft: 8,
            radiusM: 30,
            ownUnitsNear: 1,
            enemiesNear: 0,
          ),
        ),
      );
    });
  });
}
