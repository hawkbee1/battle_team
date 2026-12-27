import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/orders/action_bar.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/helpers.dart';

void main() {
  late OrderPreCheck preCheck;

  List<ActionSlot> barOf(
    UnitView unit, {
    bool canView = true,
    StorePlan store = const StoredNow(),
  }) => ActionBar.of(
    unit: unit,
    preCheck: preCheck,
    time: unitsNow,
    canView: canView,
    store: store,
  );

  Iterable<UnitAction> actionsOf(List<ActionSlot> bar) =>
      bar.map((slot) => slot.action);

  group(ActionBar, () {
    setUpAll(() => preCheck = testPreCheck());

    test("M7.17 a unit's bar lists only its own actions", () {
      expect(actionsOf(barOf(ownUnit('u-1'))), [
        UnitAction.move,
        UnitAction.fire,
        UnitAction.reload,
        UnitAction.capture,
        UnitAction.push,
        UnitAction.view,
        UnitAction.store,
      ]);
    });

    test('M7.17 the mortar has pound and the soldier does not', () {
      final mortar = barOf(
        ownUnit('g-1', type: 'mortar', weapon: 'mortar', rounds: 1),
      );

      expect(actionsOf(mortar), contains(UnitAction.pound));
      expect(actionsOf(mortar), isNot(contains(UnitAction.fire)));
      expect(
        actionsOf(barOf(ownUnit('u-1'))),
        isNot(contains(UnitAction.pound)),
      );
    });

    test('UNIT-38 the role actions are those the type lists', () {
      final scout = actionsOf(barOf(ownUnit('s-1', type: 'scout')));
      final engineer = actionsOf(barOf(ownUnit('e-1', type: 'engineer')));
      final medic = actionsOf(barOf(ownUnit('m-1', type: 'medic')));

      expect(scout, contains(UnitAction.observe));
      expect(scout, isNot(contains(UnitAction.heal)));
      expect(engineer, containsAll([UnitAction.build, UnitAction.repair]));
      expect(medic, contains(UnitAction.heal));
      expect(medic, isNot(contains(UnitAction.repair)));
    });

    test('UNIT-38 an unarmed unit with no actions has move, view, store', () {
      expect(actionsOf(barOf(ownUnit('r-1', type: 'radio', weapon: null))), [
        UnitAction.move,
        UnitAction.view,
        UnitAction.store,
      ]);
    });

    test('the test unit has every action', () {
      final bar = actionsOf(barOf(ownUnit('t-1', type: 'test_unit')));

      expect(
        bar,
        containsAll([
          UnitAction.capture,
          UnitAction.push,
          UnitAction.build,
          UnitAction.repair,
          UnitAction.heal,
          UnitAction.observe,
        ]),
      );
    });

    test('an unarmed unit whose type may carry a weapon has Fire, off', () {
      final slots = barOf(ownUnit('u-1', weapon: null));

      expect(
        slots.firstWhere((slot) => slot.action == UnitAction.fire).refusal,
        'no_weapon',
      );
      expect(actionsOf(slots), isNot(contains(UnitAction.reload)));
    });

    test('a type this client does not know keeps every role action', () {
      final bar = actionsOf(barOf(ownUnit('u-1', type: 'ufo', weapon: null)));

      expect(bar, contains(UnitAction.heal));
      expect(bar, isNot(contains(UnitAction.fire)));
    });

    test('M7.17 a unit that is not on the field has no bar', () {
      expect(barOf(ownUnit('u-1', place: UnitPlace.stored)), isEmpty);
      expect(barOf(redUnit('r-1')), isEmpty);
    });

    test("decision 245 an action beyond the unit's AP is off and says why", () {
      final slots = barOf(ownUnit('u-1', ap: 0.5));
      ActionSlot slot(UnitAction action) =>
          slots.firstWhere((slot) => slot.action == action);

      expect(slot(UnitAction.fire).refusal, 'not_enough_ap');
      expect(slot(UnitAction.capture).refusal, 'not_enough_ap');
      expect(slot(UnitAction.push).refusal, 'not_enough_ap');
      // What costs no AP, or is not an order of AP, stays on.
      expect(slot(UnitAction.move).isOn, isTrue);
      expect(slot(UnitAction.reload).isOn, isTrue);
      expect(slot(UnitAction.view).isOn, isTrue);
    });

    test('decision 245 an action the unit can pay for is on', () {
      final slots = barOf(ownUnit('u-1'));

      expect(slots.every((slot) => slot.isOn), isTrue);
    });

    test('COMBAT-33 an empty magazine turns Fire off, and Reload stays on', () {
      final slots = barOf(ownUnit('u-1', rounds: 0));

      expect(
        slots.firstWhere((slot) => slot.action == UnitAction.fire).refusal,
        'empty_magazine',
      );
      expect(
        slots.firstWhere((slot) => slot.action == UnitAction.reload).isOn,
        isTrue,
      );
    });

    test('COMBAT-06 a heal, a repair and an observation are paid for too', () {
      ActionSlot of(String type, UnitAction action) =>
          barOf(ownUnit('x-1', type: type, ap: 0))
              .firstWhere((slot) => slot.action == action);

      expect(of('medic', UnitAction.heal).refusal, 'not_enough_ap');
      expect(of('engineer', UnitAction.repair).refusal, 'not_enough_ap');
      expect(of('scout', UnitAction.observe).refusal, 'not_enough_ap');
    });

    test(
      'UNIT-33 build is listed and off: choosing what to build comes later',
      () {
        final slots = barOf(ownUnit('e-1', type: 'engineer'));

        expect(
          slots.firstWhere((slot) => slot.action == UnitAction.build).refusal,
          buildLaterCode,
        );
      },
    );

    test('the unit view is off when the battle cannot be seen through it', () {
      final slots = barOf(ownUnit('u-1'), canView: false);

      expect(
        slots.firstWhere((slot) => slot.action == UnitAction.view).refusal,
        'not_on_field',
      );
    });

    test("HQ-31 HQ-32 storing is on, or off with the pre-check's reason", () {
      ActionSlot store(StorePlan plan) => barOf(
        ownUnit('u-1'),
        store: plan,
      ).firstWhere((slot) => slot.action == UnitAction.store);

      expect(store(const StoredNow()).isOn, isTrue);
      expect(store(const RecalledAfter(Duration(hours: 6))).isOn, isTrue);
      expect(
        store(const StoreNotPossible(PreCheckRefusal.neverStored)).refusal,
        'never_stored',
      );
    });

    test('UnitAction names its order and its role action', () {
      expect(UnitAction.pound.orderName, 'fireAtPosition');
      expect(UnitAction.fire.orderName, 'fire');
      expect(UnitAction.heal.role, isNotNull);
      expect(UnitAction.move.role, isNull);
      expect(UnitAction.move.aim, ActionAim.place);
      expect(UnitAction.observe.aim, ActionAim.itself);
    });
  });
}
